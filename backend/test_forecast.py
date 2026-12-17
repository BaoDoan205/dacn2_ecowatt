from datetime import date, timedelta
from decimal import Decimal

from evaluate_forecast import evaluate
from forecast_model import (
    FEATURE_COUNT,
    V1_FEATURE_COUNT,
    is_vietnam_holiday,
    load_forecast_models,
    model_inputs,
    vietnam_context_factor,
)


def test_baseline_scores_only_using_earlier_days():
    # Synthetic fixture for arithmetic, independent of product data.
    first = date(2026, 1, 1)
    observations = {
        first + timedelta(days=offset): Decimal(value)
        for offset, value in enumerate([1, 2, 3, 4])
    }
    result = evaluate(observations)
    assert result["scored_days"] == 1
    assert result["mae_kwh"] == result["rmse_kwh"] == 2


def test_forecast_features_ignore_today_future_and_missing_days():
    origin = date(2026, 11, 11)
    past = {origin - timedelta(days=lag): Decimal(3) for lag in range(1, 29)
            if lag not in (2, 5, 10, 11, 20, 21, 23)}
    inputs = model_inputs(past, origin)
    assert inputs is not None and inputs.recorded_days == 21
    assert inputs.baseline == inputs.scale == 3
    assert inputs == model_inputs({**past, origin: Decimal(1000),
                                   origin + timedelta(days=1): Decimal(2000)}, origin)
    del past[origin - timedelta(days=3)]
    assert model_inputs(past, origin) is None


def test_forecast_v2_features_vietnam_context_and_model():
    origin = date(2026, 7, 1)
    past = {origin - timedelta(days=lag): Decimal("4.5") for lag in range(1, 29)}
    inputs = model_inputs(past, origin)
    assert inputs is not None
    assert len(inputs.features(1)) == FEATURE_COUNT
    assert len(inputs.features(1, V1_FEATURE_COUNT)) == V1_FEATURE_COUNT

    assert is_vietnam_holiday(date(2026, 9, 2)) is True
    assert is_vietnam_holiday(date(2026, 7, 15)) is False
    assert vietnam_context_factor(date(2026, 7, 15), None) == 1.0
    assert vietnam_context_factor(date(2026, 7, 15), "north") > 1.0
    assert vietnam_context_factor(date(2026, 9, 2), "south") > 1.0

    models = load_forecast_models()
    assert 7 in models
    projected_neutral = models[7].project(inputs, 7)
    projected_north_summer = models[7].project(inputs, 7, region="north")
    assert len(projected_neutral) == 7
    assert all(val > 0 for val in projected_neutral)
    assert projected_north_summer[0] > projected_neutral[0]
