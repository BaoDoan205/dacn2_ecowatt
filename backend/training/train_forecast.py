"""Train and evaluate daily electricity forecasts on public meter readings."""

import argparse
from collections import Counter, defaultdict
import csv
from dataclasses import asdict
from datetime import date, datetime, timedelta, timezone
from io import TextIOWrapper
import json
from pathlib import Path
from random import Random
import sys
from zipfile import ZipFile

import h5py
import numpy as np
from sklearn.linear_model import Ridge

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from forecast_model import HORIZONS, LOOKBACK_DAYS, METHOD, RidgeForecast, model_inputs


def uci_daily(path):
    minute_counts = Counter()
    sums = defaultdict(float)
    with ZipFile(path) as archive:
        member = next(name for name in archive.namelist() if name.endswith("household_power_consumption.txt"))
        with TextIOWrapper(archive.open(member), encoding="ascii", newline="") as source:
            for day, _, active_kw, *_ in csv.reader(source, delimiter=";"):
                if active_kw in ("", "?") or day == "Date":
                    continue
                value = float(active_kw)
                if np.isfinite(value) and value >= 0:
                    minute_counts[day] += 1
                    sums[day] += value / 60
    return {datetime.strptime(day, "%d/%m/%Y").date(): sums[day]
            for day, count in minute_counts.items() if count == 1440}


def opsd_daily(path):
    columns = ("DE_KN_residential2_grid_import", "DE_KN_residential5_grid_import")
    totals = {name: defaultdict(list) for name in columns}
    previous = {}
    with path.open(encoding="utf-8", newline="") as source:
        for row in csv.DictReader(source):
            timestamp = datetime.fromisoformat(row["utc_timestamp"].replace("Z", "+00:00"))
            interpolated = set(row["interpolated"].casefold().split(";"))
            for name in columns:
                value = float(row[name]) if row[name] and name.casefold() not in interpolated else float("nan")
                if name in previous:
                    last_time, last_value = previous[name]
                    delta = value - last_value
                    if timestamp - last_time == timedelta(hours=1) and np.isfinite(delta) and delta >= 0:
                        totals[name][last_time.date()].append(delta)
                previous[name] = timestamp, value
    return {name: {day: sum(values) for day, values in days.items() if len(values) == 24}
            for name, days in totals.items()}


def wpuq_daily(path):
    households = {}
    with h5py.File(path, "r") as source:
        for house, group in source["NO_PV"].items():
            meter = group["HOUSEHOLD"]["table"].fields(["index", "P_TOT"])[:]
            timestamps = meter["index"]
            watts = meter["P_TOT"]
            by_day = defaultdict(list)
            for timestamp, value in zip(timestamps, watts, strict=True):
                if np.isfinite(value) and value >= 0:
                    day = datetime.fromtimestamp(int(timestamp), timezone.utc).date()
                    by_day[day].append(float(value) / 1000)
            households[house] = {day: sum(values) for day, values in by_day.items() if len(values) == 24}
    return households


def samples(series, horizon, start=None, end=None):
    rows = []
    for name, values in sorted(series.items()):
        if not values:
            continue
        origin = max(min(values) + timedelta(days=LOOKBACK_DAYS), start or date.min)
        last_origin = min(max(values), end or date.max) - timedelta(days=horizon)
        while origin <= last_origin:
            inputs = model_inputs(values, origin)
            target = [values.get(origin + timedelta(days=lead)) for lead in range(1, horizon + 1)]
            if inputs is not None and all(value is not None for value in target):
                rows.append((name, inputs, target))
            origin += timedelta(days=1)
    if not rows:
        raise ValueError("No complete forecast windows in the split")
    return rows


def regression_data(rows, horizon):
    features = np.asarray([entry.features(lead) for _, entry, _ in rows for lead in range(1, horizon + 1)])
    relative = np.asarray([min(actual / entry.scale, 5.0) for _, entry, target in rows for actual in target])
    return features, relative


def metrics(actual, prediction):
    error = prediction - actual
    period_error = error.sum(axis=1)
    return {
        "daily_mae_kwh": float(np.mean(abs(error))),
        "daily_rmse_kwh": float(np.sqrt(np.mean(error ** 2))),
        "period_mae_kwh": float(np.mean(abs(period_error))),
        "period_rmse_kwh": float(np.sqrt(np.mean(period_error ** 2))),
    }


def predictions(rows, horizon, model=None):
    actual = np.asarray([target for _, _, target in rows])
    baseline = np.asarray([[entry.baseline] * horizon for _, entry, _ in rows])
    candidate = np.asarray([model.project(entry, horizon) for _, entry, _ in rows]) if model else baseline
    return actual, baseline, candidate


def choose_model(training, validation, horizon):
    x, y = regression_data(training, horizon)
    actual, baseline, _ = predictions(validation, horizon)
    reference = metrics(actual, baseline)
    selection = []
    for alpha in (5, 50, 500):
        estimator = Ridge(alpha=alpha).fit(x, y)
        for blend in (.25, .50, .75, 1.0):
            candidate = RidgeForecast(float(estimator.intercept_), tuple(map(float, estimator.coef_)), blend)
            _, _, projected = predictions(validation, horizon, candidate)
            score = metrics(actual, projected)
            objective = (.7 * score["period_mae_kwh"] / reference["period_mae_kwh"]
                         + .3 * score["daily_mae_kwh"] / reference["daily_mae_kwh"])
            selection.append((objective, alpha, candidate, score))
    _, alpha, model, score = min(selection, key=lambda option: option[0])
    return model, {"alpha": alpha, "baseline": reference, "candidate": score}


def evaluate(rows, horizon, model):
    actual, baseline, projected = predictions(rows, horizon, model)
    return {"households": len({house for house, _, _ in rows}), "windows": len(rows),
            "baseline": metrics(actual, baseline), "candidate": metrics(actual, projected)}


def gate(held_out, external):
    comparison = ("daily_mae_kwh", "period_mae_kwh", "period_rmse_kwh")
    return (
        all(held_out["candidate"][key] < held_out["baseline"][key] for key in comparison)
        and all(result["candidate"][key] <= result["baseline"][key] * 1.10
                for result in external for key in comparison)
    )


def train(data, output):
    source_2019 = wpuq_daily(data / "wpuq-2019.hdf5")
    source_2020 = wpuq_daily(data / "wpuq-2020.hdf5")
    homes = sorted(house for house in source_2019.keys() & source_2020.keys()
                   if len(source_2019[house]) >= 270 and len(source_2020[house]) >= 270)
    if len(homes) < 10:
        raise ValueError("Insufficient WPuQ households with adequate coverage")
    Random(82).shuffle(homes)
    group_size = len(homes) // 5
    validation_ids, test_ids, training_ids = homes[:group_size], homes[group_size:group_size * 2], homes[group_size * 2:]
    train_homes = {house: source_2019[house] for house in training_ids}
    validation_homes = {house: source_2020[house] for house in validation_ids}
    test_homes = {house: source_2020[house] for house in test_ids}
    external = {"uci": {"sceaux": uci_daily(data / "uci-household.zip")},
                "opsd": opsd_daily(data / "opsd-households.csv")}
    config = {"method": METHOD, "lookback_days": LOOKBACK_DAYS, "horizons": {}}
    report = {
        "method": METHOD, "lookback_days": LOOKBACK_DAYS,
        "households": {"wpuq_train_2019": sorted(training_ids),
                       "wpuq_validation_first_half_2020": sorted(validation_ids),
                       "wpuq_test_second_half_2020": sorted(test_ids)},
        "retained_days": {key: {home: len(values) for home, values in series.items()} for key, series in
                          (("wpuq_train", train_homes), ("wpuq_validation", validation_homes),
                           ("wpuq_test", test_homes), *external.items())},
        "horizons": {},
    }
    for horizon in HORIZONS:
        training = samples(train_homes, horizon, date(2019, 1, 1), date(2019, 12, 31))
        validation = samples(validation_homes, horizon, date(2020, 1, 1), date(2020, 6, 30))
        testing = samples(test_homes, horizon, date(2020, 7, 1), date(2020, 12, 31))
        model, validation_score = choose_model(training, validation, horizon)
        primary = evaluate(testing, horizon, model)
        external_scores = {name: evaluate(samples(series, horizon), horizon, model) for name, series in external.items()}
        enabled = gate(primary, external_scores.values())
        if enabled:
            config["horizons"][str(horizon)] = asdict(model)
        report["horizons"][str(horizon)] = {
            "enabled": enabled, "training_windows": len(training), "validation_windows": len(validation),
            "model": asdict(model), "validation": validation_score, "wpuq_test": primary,
            **external_scores,
        }
        print(f"{horizon} days: {len(training)} train windows, {primary['windows']} WPuQ test windows, enabled={enabled}",
              flush=True)
    output.mkdir(parents=True, exist_ok=True)
    for name, contents in (("household-forecast-v2.json", config), ("forecast-model-v2-evaluation.json", report)):
        (output / name).write_text(json.dumps(contents, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("data", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    train(args.data, args.output)
