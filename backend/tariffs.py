from datetime import date
from decimal import Decimal
import json

from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import select
from sqlalchemy.orm import Session

from models import TariffSchedule


EFFECTIVE_FROM = date(2026, 11, 1)
DECISION = "2892/QĐ-BCT"
# Upper bounds in cumulative kWh. The final tier has no upper bound.
RESIDENTIAL_TIERS = ((100, 1901), (200, 2289), (400, 2894), (700, 3456), (None, 3844))


class TariffInput(BaseModel):
    model_config = ConfigDict(extra="forbid")
    kwh: Decimal = Field(ge=0, le=1_000_000, decimal_places=6)


class TariffTier(BaseModel):
    tier: int
    rate_vnd: int
    kwh: Decimal
    amount_vnd: Decimal


class TariffEstimate(TariffInput):
    decision: str
    effective_from: date
    subtotal_vnd: Decimal
    tiers: list[TariffTier]


def active_tariff(db: Session | None = None):
    if db is not None:
        row = db.scalar(select(TariffSchedule).order_by(TariffSchedule.updated_at.desc()).limit(1))
        if row is not None:
            raw_tiers = json.loads(row.tiers_json)
            tiers = tuple((item["upper"], int(item["rate_vnd"])) for item in raw_tiers)
            return row.decision, row.effective_from, tiers, "database"
    return DECISION, EFFECTIVE_FROM, RESIDENTIAL_TIERS, "default"


def residential_estimate(kwh: Decimal, db: Session | None = None) -> TariffEstimate:
    decision, effective_from, schedule_tiers, _ = active_tariff(db)
    tiers = []
    lower = 0
    for index, (upper, rate) in enumerate(schedule_tiers, start=1):
        upper_used = kwh if upper is None else min(kwh, Decimal(upper))
        used = max(Decimal(0), upper_used - lower)
        tiers.append(TariffTier(tier=index, rate_vnd=rate, kwh=used, amount_vnd=used * rate))
        if upper is not None:
            lower = upper
    return TariffEstimate(kwh=kwh, decision=decision, effective_from=effective_from,
                          subtotal_vnd=sum((tier.amount_vnd for tier in tiers), Decimal(0)), tiers=tiers)
