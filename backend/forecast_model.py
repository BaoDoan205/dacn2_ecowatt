"""Portable inference for the daily household electricity model (v2)."""

from dataclasses import dataclass
from datetime import date, timedelta
from decimal import Decimal
from functools import cache
import json
from math import cos, isfinite, pi, sin
from pathlib import Path
from statistics import median
from typing import Mapping


LOOKBACK_DAYS = 28
METHOD = "household_ridge_v2"
V1_METHOD = "household_ridge_v1"
BASELINE_METHOD = "recorded_day_mean_v1"
HORIZONS = (7, 30)
FEATURE_COUNT = 16
V1_FEATURE_COUNT = 12
MODEL_DIR = Path(__file__).with_name("ml_assets")
MODEL_PATH = MODEL_DIR / "household-forecast-v2.json"
V1_MODEL_PATH = MODEL_DIR / "household-forecast-v1.json"

# Fixed solar holidays + Lunar Tet / Hung Kings dates (2025-2028)
_FIXED_HOLIDAYS = {(1, 1), (4, 30), (5, 1), (9, 2)}
_LUNAR_HOLIDAYS = {
    # 2025
    date(2025, 1, 28), date(2025, 1, 29), date(2025, 1, 30), date(2025, 1, 31), date(2025, 2, 1),
    date(2025, 4, 7),
    # 2026
    date(2026, 2, 16), date(2026, 2, 17), date(2026, 2, 18), date(2026, 2, 19), date(2026, 2, 20),
    date(2026, 4, 26),
    # 2027
    date(2027, 2, 5), date(2027, 2, 6), date(2027, 2, 7), date(2027, 2, 8), date(2027, 2, 9),
    date(2027, 4, 16),
    # 2028
    date(2028, 1, 25), date(2028, 1, 26), date(2028, 1, 27), date(2028, 1, 28), date(2028, 1, 29),
    date(2028, 4, 4),
}


def is_vietnam_holiday(day: date) -> bool:
    return (day.month, day.day) in _FIXED_HOLIDAYS or day in _LUNAR_HOLIDAYS


def vietnam_context_factor(day: date, region: str | None) -> float:
    """Bounded seasonal & holiday multiplier for Vietnamese households."""
    if region not in ("north", "central", "south"):
        return 1.0
    factor = 1.0
    if is_vietnam_holiday(day):
        factor += 0.04
    month = day.month
    if region == "north":
        if month in (6, 7, 8):
            factor += 0.04
        elif month in (12, 1, 2):
            factor += 0.02
        elif month in (3, 4, 10, 11):
            factor -= 0.02
    elif region == "central":
        if month in (5, 6, 7, 8):
            factor += 0.04
        elif month in (10, 11):
            factor -= 0.01
    elif region == "south":
        if month in (3, 4, 5):
            factor += 0.04
        elif month in (12, 1):
            factor -= 0.01
    return factor


def forecast_daily_mean(totals: Mapping[date, Decimal], before: date) -> Decimal | None:
    known = [totals[day] for day in (before - timedelta(days=lag) for lag in range(1, 8)) if day in totals]
    return sum(known) / len(known) if len(known) >= 3 else None


@dataclass(frozen=True)
class ForecastInputs:
    origin: date
    recorded_days: int
    scale: float
    baseline: float
    last_three: float
    last_fourteen: float
    median_ratio: float
    volatility: float
    last_value: float
    weekday_ratios: tuple[float, ...]
    lag7_ratio: float | None = None

    def features(self, lead: int, feature_count: int = FEATURE_COUNT) -> tuple[float, ...]:
        target_day = self.origin + timedelta(days=lead)
        weekday = target_day.weekday()
        progress = lead / 30
        week = self.baseline / self.scale
        base_12 = (
            self.last_three, week, self.last_fourteen, self.median_ratio, self.volatility,
            self.last_value, self.weekday_ratios[weekday], float(weekday == 5), float(weekday == 6),
            progress, (week - 1) * progress, (self.weekday_ratios[weekday] - 1) * progress,
        )
        if feature_count == V1_FEATURE_COUNT:
            return base_12
        doy = target_day.timetuple().tm_yday
        angle = 2 * pi * doy / 365.25
        trend = self.last_three - self.last_fourteen
        same_weekday = self.lag7_ratio if self.lag7_ratio is not None else self.weekday_ratios[weekday]
        return (*base_12, trend, same_weekday, sin(angle), cos(angle))


def model_inputs(totals: Mapping[date, Decimal | float], origin: date) -> ForecastInputs | None:
    by_lag = {lag: float(totals[day]) for lag in range(1, LOOKBACK_DAYS + 1)
              if (day := origin - timedelta(days=lag)) in totals}
    past_week = [value for lag, value in by_lag.items() if lag <= 7]
    if len(by_lag) < 21 or len(past_week) < 5 or sum(past_week) <= 0:
        return None
    scale = sum(by_lag.values()) / len(by_lag)
    relative = {lag: value / scale for lag, value in by_lag.items()}
    last_three = [value for lag, value in relative.items() if lag <= 3]
    last_fourteen = [value for lag, value in relative.items() if lag <= 14]
    weekdays = [[] for _ in range(7)]
    for lag, value in relative.items():
        weekdays[(origin.weekday() - lag) % 7].append(value)
    return ForecastInputs(
        origin=origin, recorded_days=len(by_lag), scale=scale, baseline=sum(past_week) / len(past_week),
        last_three=sum(last_three) / len(last_three),
        last_fourteen=sum(last_fourteen) / len(last_fourteen), median_ratio=median(relative.values()),
        volatility=(sum((value - 1) ** 2 for value in relative.values()) / len(relative)) ** .5,
        last_value=next(iter(relative.values())),
        weekday_ratios=tuple(sum(values) / len(values) if values else 1.0 for values in weekdays),
        lag7_ratio=relative.get(7),
    )


@dataclass(frozen=True)
class RidgeForecast:
    intercept: float
    weights: tuple[float, ...]
    blend: float

    def project(self, inputs: ForecastInputs, horizon: int, region: str | None = None) -> list[float]:
        values = []
        fcount = len(self.weights)
        for lead in range(1, horizon + 1):
            prediction = self.intercept + sum(
                weight * value for weight, value in zip(self.weights, inputs.features(lead, fcount), strict=True)
            )
            ridge_kwh = max(0.0, prediction * inputs.scale)
            blended = self.blend * ridge_kwh + (1 - self.blend) * inputs.baseline
            if region is not None:
                blended *= vietnam_context_factor(inputs.origin + timedelta(days=lead), region)
            values.append(blended)
        return values


@cache
def load_forecast_models() -> dict[int, RidgeForecast]:
    path = MODEL_PATH if MODEL_PATH.is_file() else V1_MODEL_PATH
    if not path.is_file():
        return {}
    config = json.loads(path.read_text(encoding="utf-8"))
    if config["method"] not in (METHOD, V1_METHOD) or config["lookback_days"] != LOOKBACK_DAYS:
        raise ValueError("Unexpected electricity forecast artifact version")
    expected_features = FEATURE_COUNT if config["method"] == METHOD else V1_FEATURE_COUNT
    models = {}
    for key, model in config["horizons"].items():
        days = int(key)
        weights = tuple(map(float, model["weights"]))
        intercept, blend = float(model["intercept"]), float(model["blend"])
        if (days not in HORIZONS or len(weights) != expected_features or not 0 < blend <= 1
                or not all(map(isfinite, (*weights, intercept)))):
            raise ValueError("Invalid electricity forecast coefficients")
        models[days] = RidgeForecast(intercept, weights, blend)
    return models
