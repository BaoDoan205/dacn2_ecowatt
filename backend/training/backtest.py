"""Backtest rolling-origin của các phương pháp dự báo trên một chuỗi ngày.

So sánh baseline đang chạy trong app (trung bình 7 ngày), median 7 ngày,
trung bình theo thứ trong 28 ngày và model Ridge trong ml_assets.

    python training/backtest.py --email user1@gmail.com
    python training/backtest.py --uci training/data/forecast/uci-household.zip
    python training/backtest.py --opsd training/data/forecast/opsd-households.csv --json report.json
"""

import argparse
from collections import Counter, defaultdict
import csv
from dataclasses import dataclass
from datetime import date, datetime, timedelta
from io import TextIOWrapper
import json
from math import isfinite, sqrt
from pathlib import Path
from statistics import median
import sys
from zipfile import ZipFile

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from forecast_model import (  # noqa: E402
    LOOKBACK_DAYS, forecast_daily_mean, load_forecast_models, model_inputs,
)

METHODS = ("mean7", "median7", "weekday28", "ridge_v1")
BASELINE = "mean7"


def uci_daily(path: Path) -> dict[date, float]:
    minute_counts = Counter()
    sums = defaultdict(float)
    with ZipFile(path) as archive:
        member = next(name for name in archive.namelist() if name.endswith("household_power_consumption.txt"))
        with TextIOWrapper(archive.open(member), encoding="ascii", newline="") as source:
            for day, _, active_kw, *_ in csv.reader(source, delimiter=";"):
                if active_kw in ("", "?") or day == "Date":
                    continue
                value = float(active_kw)
                if isfinite(value) and value >= 0:
                    minute_counts[day] += 1
                    sums[day] += value / 60
    return {datetime.strptime(day, "%d/%m/%Y").date(): sums[day]
            for day, count in minute_counts.items() if count == 1440}


def opsd_daily(path: Path) -> dict[str, dict[date, float]]:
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
                    if timestamp - last_time == timedelta(hours=1) and isfinite(delta) and delta >= 0:
                        totals[name][last_time.date()].append(delta)
                previous[name] = timestamp, value
    return {name: {day: sum(values) for day, values in days.items() if len(values) == 24}
            for name, days in totals.items()}


def database_series(email: str) -> dict[date, float]:
    import os

    from dotenv import load_dotenv
    from sqlalchemy import create_engine, select
    from sqlalchemy.orm import Session

    backend = Path(__file__).resolve().parents[1]
    load_dotenv(backend / ".env")
    from models import Account, Device, UsageLog  # noqa: E402

    engine = create_engine(os.environ["DATABASE_URL"])
    with Session(engine) as db:
        account = db.scalar(select(Account).where(Account.email == email.strip().lower()))
        if account is None:
            raise SystemExit(f"Không tìm thấy tài khoản {email!r}.")
        rows = db.execute(
            select(UsageLog).join(Device, UsageLog.device_id == Device.id)
            .where(Device.account_id == account.id)
        ).scalars()
        totals: dict[date, float] = defaultdict(float)
        for row in rows:
            totals[row.day] += float(row.watts) * row.minutes / 60_000
    return dict(totals)


@dataclass
class Tally:
    horizon: int
    daily_abs: list[float]
    daily_sq: list[float]
    signed: list[float]
    actual: list[float]
    period_abs: list[float]
    period_sq: list[float]
    lead_abs: list[list[float]]

    @classmethod
    def create(cls, horizon: int) -> "Tally":
        return cls(horizon, [], [], [], [], [], [], [[] for _ in range(horizon)])

    def add(self, actual: list[float], predicted: list[float]) -> None:
        for lead, (truth, guess) in enumerate(zip(actual, predicted, strict=True)):
            error = guess - truth
            self.daily_abs.append(abs(error))
            self.daily_sq.append(error * error)
            self.signed.append(error)
            self.actual.append(truth)
            self.lead_abs[lead].append(abs(error))
        period = sum(predicted) - sum(actual)
        self.period_abs.append(abs(period))
        self.period_sq.append(period * period)

    def metrics(self) -> dict:
        count = len(self.daily_abs)
        if not count:
            return {}
        total_actual = sum(self.actual)
        return {
            "windows": len(self.period_abs),
            "daily_mae_kwh": sum(self.daily_abs) / count,
            "daily_rmse_kwh": sqrt(sum(self.daily_sq) / count),
            "daily_bias_kwh": sum(self.signed) / count,
            "wmape_pct": (sum(self.daily_abs) / total_actual * 100) if total_actual else None,
            "period_mae_kwh": sum(self.period_abs) / len(self.period_abs),
            "period_rmse_kwh": sqrt(sum(self.period_sq) / len(self.period_sq)),
            "lead_mae_kwh": [sum(values) / len(values) for values in self.lead_abs],
        }


def weekly_profile(series: dict[date, float], origin: date, lead: int, fallback: float) -> float:
    weekday = (origin + timedelta(days=lead)).weekday()
    values = [series[origin - timedelta(days=lag)] for lag in range(1, 29)
              if origin - timedelta(days=lag) in series
              and (origin - timedelta(days=lag)).weekday() == weekday]
    return sum(values) / len(values) if values else fallback


def predictions(series, origin, horizon, model) -> dict[str, list[float]] | None:
    baseline = forecast_daily_mean(series, origin)
    if baseline is None:
        return None
    inputs = model_inputs(series, origin) if model else None
    if model and inputs is None:
        return None
    week = [series[origin - timedelta(days=lag)] for lag in range(1, 8)
            if origin - timedelta(days=lag) in series]
    middle = median(week) if len(week) >= 3 else baseline
    result = {
        "mean7": [baseline] * horizon,
        "median7": [middle] * horizon,
        "weekday28": [weekly_profile(series, origin, lead, baseline)
                      for lead in range(1, horizon + 1)],
    }
    if inputs is not None:
        result["ridge_v1"] = model.project(inputs, horizon)
    return result


def evaluate(series: dict[date, float], horizon: int, model):
    tallies: dict[str, Tally] = {}
    windows = 0
    day = min(series) + timedelta(days=LOOKBACK_DAYS)
    last = max(series) - timedelta(days=horizon)
    while day <= last:
        target = [series.get(day + timedelta(days=lead)) for lead in range(1, horizon + 1)]
        if all(value is not None for value in target):
            projected = predictions(series, day, horizon, model)
            if projected is not None:
                windows += 1
                for name, values in projected.items():
                    tallies.setdefault(name, Tally.create(horizon)).add(target, values)
        day += timedelta(days=1)
    return windows, tallies


def print_report(name: str, series: dict[date, float], horizon: int, windows: int, tallies: dict[str, Tally]):
    span = f"{min(series)} → {max(series)}" if series else "—"
    print(f"\nNguồn: {name} — {len(series)} ngày ({span})")
    print(f"Kỳ {horizon} ngày · {windows} cửa sổ trượt")
    if not windows:
        print("  Không đủ dữ liệu để backtest.")
        return
    scores = {method: tallies[method].metrics() for method in METHODS if method in tallies}
    base = scores[BASELINE]["daily_mae_kwh"]
    print(f"  {'Phương pháp':<12} {'MAE/ngày':>9} {'RMSE/ngày':>10} {'wMAPE':>7} "
          f"{'Bias':>7} {'MAE/kỳ':>8} {'Skill':>7}")
    for method, score in scores.items():
        skill = 1 - score["daily_mae_kwh"] / base
        wmape = "—" if score["wmape_pct"] is None else f"{score['wmape_pct']:.1f}%"
        print(f"  {method:<12} {score['daily_mae_kwh']:>9.3f} {score['daily_rmse_kwh']:>10.3f} "
              f"{wmape:>7} {score['daily_bias_kwh']:>+7.3f} {score['period_mae_kwh']:>8.3f} "
              f"{skill:>+6.1%}")
    if "ridge_v1" in scores:
        ridge = scores["ridge_v1"]
        checks = ("daily_mae_kwh", "period_mae_kwh", "period_rmse_kwh")
        passed = all(ridge[key] < scores[BASELINE][key] for key in checks)
        print(f"  Gate: ridge {'ĐẠT' if passed else 'KHÔNG ĐẠT'} "
              f"(MAE/ngày {ridge['daily_mae_kwh'] / base - 1:+.1%}, "
              f"MAE/kỳ {ridge['period_mae_kwh'] / scores[BASELINE]['period_mae_kwh'] - 1:+.1%})")
    else:
        print("  Không có model cho kỳ này — app đang dùng baseline.")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--email", help="tài khoản EcoWatt để lấy nhật ký từ PostgreSQL")
    parser.add_argument("--uci", type=Path, help="file uci-household.zip")
    parser.add_argument("--opsd", type=Path, help="file opsd-households.csv")
    parser.add_argument("--horizon", type=int, nargs="+", default=[7, 30])
    parser.add_argument("--json", type=Path, help="ghi báo cáo JSON")
    args = parser.parse_args()

    sources: dict[str, dict[date, float]] = {}
    if args.email:
        sources[f"tài khoản {args.email.lower()}"] = database_series(args.email)
    if args.uci:
        sources["UCI (Sceaux)"] = uci_daily(args.uci)
    if args.opsd:
        sources.update({f"OPSD {name}": values for name, values in opsd_daily(args.opsd).items()})
    if not sources:
        parser.error("Chọn ít nhất một nguồn: --email, --uci hoặc --opsd.")

    models = load_forecast_models()
    report = {"lookback_days": LOOKBACK_DAYS, "baseline": BASELINE, "sources": {}}
    for name, series in sources.items():
        if not series:
            print(f"\nNguồn: {name} — không có dữ liệu, bỏ qua.")
            continue
        entry = {"days": len(series), "first": str(min(series)), "last": str(max(series)), "horizons": {}}
        for horizon in args.horizon:
            windows, tallies = evaluate(series, horizon, models.get(horizon))
            print_report(name, series, horizon, windows, tallies)
            entry["horizons"][str(horizon)] = {
                "windows": windows,
                "methods": {method: tallies[method].metrics() for method in METHODS if method in tallies},
            }
        report["sources"][name] = entry

    if args.json:
        args.json.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"\nĐã ghi báo cáo: {args.json}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
