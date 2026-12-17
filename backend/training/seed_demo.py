"""Seed plausible history for a demo account without touching existing logs.

Only days before the oldest existing usage log are filled, and rows that already
exist are never overwritten. Runs as a dry run unless --apply is passed.
"""

import argparse
from datetime import date, timedelta
from decimal import Decimal
from pathlib import Path
import random
import sys

from dotenv import load_dotenv
import os
from sqlalchemy import create_engine, func, select
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.orm import Session

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from models import Account, Device, UsageLog  # noqa: E402

MONTH_FACTOR = {
    "ac": {1: 0.2, 2: 0.3, 3: 0.6, 4: 1.0, 5: 1.3, 6: 1.45, 7: 1.5, 8: 1.45,
           9: 1.25, 10: 1.0, 11: 0.7, 12: 0.4},
    "fan": {1: 0.5, 2: 0.55, 3: 0.7, 4: 0.9, 5: 1.05, 6: 1.1, 7: 1.1, 8: 1.05,
            9: 1.0, 10: 0.9, 11: 0.8, 12: 0.65},
    "cooker": {},
    "other": {},
}
WEEKEND_FACTOR = {"ac": 1.15, "fan": 1.1, "other": 1.05, "cooker": 1.3}
LOW_DAY_CHANCE = {"fan": 0.25, "ac": 0.08}
LOW_DAY_RANGE = {"fan": (45, 90), "ac": (20, 45)}


def round_minutes(value: int) -> int:
    return max(0, min(1440, int(round(value / 5) * 5)))


def device_minutes(device: Device, day: date, rng: random.Random, daily: float) -> int:
    base = device.minutes if device.minutes is not None else 60
    factor = MONTH_FACTOR.get(device.category, {}).get(day.month, 1.0)
    weekend = WEEKEND_FACTOR.get(device.category, 1.0) if day.weekday() >= 5 else 1.0
    if rng.random() < LOW_DAY_CHANCE.get(device.category, 0):
        low, high = LOW_DAY_RANGE[device.category]
        return round_minutes(rng.uniform(low, high))
    noise = rng.uniform(0.8, 1.2)
    return round_minutes(base * factor * weekend * daily * noise)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--email", required=True)
    parser.add_argument("--days", type=int, default=90, help="history length ending yesterday")
    parser.add_argument("--apply", action="store_true", help="write rows; default is a dry run")
    parser.add_argument("--seed", type=int, default=20261124)
    args = parser.parse_args()

    load_dotenv(Path(__file__).resolve().parents[1] / ".env")
    engine = create_engine(os.environ["DATABASE_URL"])
    rng = random.Random(args.seed)
    today = date.today()
    start = today - timedelta(days=args.days)

    with Session(engine) as db:
        account = db.scalar(select(Account).where(Account.email == args.email.strip().lower()))
        if account is None:
            print(f"Không tìm thấy tài khoản {args.email!r}.")
            return 1
        devices = db.scalars(
            select(Device).where(Device.account_id == account.id).order_by(Device.name)
        ).all()
        if not devices:
            print("Tài khoản chưa có thiết bị nào.")
            return 1
        oldest = db.scalar(
            select(func.min(UsageLog.day)).where(UsageLog.device_id.in_([d.id for d in devices]))
        )
        end = min(today - timedelta(days=1), (oldest or today) - timedelta(days=1))
        if end < start:
            print(f"Đã có dữ liệu từ {oldest}; không có ngày trống để thêm.")
            return 0
        days = [start + timedelta(days=offset) for offset in range((end - start).days + 1)]
        existing = set(db.scalars(
            select(UsageLog.day).where(
                UsageLog.device_id.in_([d.id for d in devices]), UsageLog.day.in_(days),
            )
        ))
        print(f"Tài khoản: {account.email} (region={account.region})")
        print(f"Thiết bị: {', '.join(d.name for d in devices)}")
        print(f"Thêm {len(days) - len(existing)} ngày: {days[0]} → {days[-1]} "
              f"({'GHI THẬT' if args.apply else 'DRY RUN'})")

        rows = []
        for day in days:
            if day in existing:
                continue
            daily = rng.uniform(0.85, 1.15)
            for device in devices:
                rows.append({
                    "device_id": device.id, "day": day,
                    "minutes": device_minutes(device, day, rng, daily),
                    "watts": device.watts,
                })

        by_month: dict[str, Decimal] = {}
        for row in rows:
            key = row["day"].strftime("%Y-%m")
            by_month[key] = by_month.get(key, Decimal(0)) + (
                row["watts"] * row["minutes"] / Decimal(60000)
            )
        for key, total in sorted(by_month.items()):
            print(f"  {key}: {total:.1f} kWh")
        print(f"Tổng: {sum(by_month.values()):.1f} kWh trên {len(rows) // len(devices)} ngày")

        if not args.apply:
            print("Chưa ghi gì. Thêm --apply để ghi vào database.")
            return 0

        statement = pg_insert(UsageLog).on_conflict_do_nothing(
            index_elements=[UsageLog.device_id, UsageLog.day]
        )
        for offset in range(0, len(rows), 500):
            db.execute(statement, rows[offset:offset + 500])
        db.commit()
        print(f"Đã ghi {len(rows)} bản ghi.")
        return 0


if __name__ == "__main__":
    raise SystemExit(main())
