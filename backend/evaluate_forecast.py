import argparse
import csv
from datetime import date
from decimal import Decimal
import json
from pathlib import Path

from forecast_model import BASELINE_METHOD, forecast_daily_mean


def evaluate(observations: dict[date, Decimal]) -> dict:
    errors = []
    for day, actual in sorted(observations.items()):
        estimate = forecast_daily_mean(observations, day)
        if estimate is not None:
            errors.append(estimate - actual)
    count = len(errors)
    return {
        "method": BASELINE_METHOD,
        "observations": len(observations),
        "scored_days": count,
        "mae_kwh": float(sum(map(abs, errors)) / count) if count else None,
        "rmse_kwh": float((sum(value * value for value in errors) / count).sqrt()) if count else None,
    }


def main():
    parser = argparse.ArgumentParser(description="Đánh giá dự báo theo thứ tự thời gian.")
    parser.add_argument("csv_path", type=Path, help="CSV của một hộ, cột day,kwh.")
    args = parser.parse_args()
    observations = {}
    with args.csv_path.open(encoding="utf-8-sig", newline="") as source:
        reader = csv.DictReader(source)
        if not reader.fieldnames or not {"day", "kwh"}.issubset(reader.fieldnames):
            parser.error("CSV cần hai cột day,kwh.")
        for row in reader:
            day = date.fromisoformat(row["day"])
            kwh = Decimal(row["kwh"])
            if day in observations or not kwh.is_finite() or kwh < 0:
                parser.error(f"Dữ liệu không hợp lệ hoặc trùng ngày ở dòng {reader.line_num}.")
            observations[day] = kwh
    print(json.dumps(evaluate(observations), indent=2))


if __name__ == "__main__":
    main()
