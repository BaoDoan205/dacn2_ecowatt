"""Choose the smallest total daily time reduction that reaches an energy goal."""

from dataclasses import dataclass
from decimal import Decimal
from fractions import Fraction
from heapq import heappop, heappush
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field, model_validator


ZERO = Fraction(0)


class DeviceLimit(BaseModel):
    model_config = ConfigDict(extra="forbid")
    device_id: str = Field(min_length=1, max_length=64)
    max_reduction_minutes: int = Field(ge=1, le=1440, strict=True)


class SavingsGoalInput(BaseModel):
    model_config = ConfigDict(extra="forbid")
    days: Literal[7, 30]
    target_kwh: Decimal = Field(ge=Decimal("0.01"), le=100_000, decimal_places=2)
    devices: list[DeviceLimit] = Field(min_length=1, max_length=50)

    @model_validator(mode="after")
    def distinct_devices(self):
        if len({limit.device_id for limit in self.devices}) != len(self.devices):
            raise ValueError("Mỗi thiết bị chỉ được chọn một lần.")
        return self


class PlannedReduction(BaseModel):
    device_id: str
    name: str
    room: str
    basis: Literal["history", "planned"]
    recorded_days: int
    reduction_minutes: int
    saved_kwh: Decimal


class UnavailableDevice(BaseModel):
    device_id: str
    name: str
    room: str
    reason: Literal["insufficient_data", "no_savings"]


class SavingsGoal(BaseModel):
    days: Literal[7, 30]
    target_kwh: Decimal
    status: Literal["reached", "below_target", "insufficient_data"]
    saved_kwh: Decimal
    shortfall_kwh: Decimal
    max_savings_kwh: Decimal
    saved_vnd: Decimal | None
    rate_vnd: Decimal | None
    forecast_total_kwh: Decimal | None
    forecast_method: str | None
    actions: list[PlannedReduction]
    unavailable_devices: list[UnavailableDevice]


@dataclass(frozen=True)
class ReductionProfile:
    device_id: str
    name: str
    room: str
    basis: Literal["history", "planned"]
    recorded_days: int
    observations: list[tuple[Decimal, int]]
    max_minutes: int
    forecast_cap: Fraction | None

    def savings(self, minutes: int, days: int) -> Fraction:
        watt_minutes = sum(watts * min(minutes, used) for watts, used in self.observations)
        saving = Fraction(watt_minutes) * days / (60_000 * len(self.observations))
        return min(saving, self.forecast_cap) if self.forecast_cap is not None else saving


def as_decimal(value: Fraction) -> Decimal:
    return Decimal(value.numerator) / value.denominator


def optimize(profiles: list[ReductionProfile], days: int, target: Fraction) -> tuple[list[PlannedReduction], Fraction]:
    queue: list[tuple[Fraction, str, int]] = []
    indexed = {profile.device_id: profile for profile in profiles}
    minutes = dict.fromkeys(indexed, 0)
    saved = dict.fromkeys(indexed, ZERO)

    def queue_next(profile: ReductionProfile):
        count = minutes[profile.device_id]
        if count < profile.max_minutes:
            following = profile.savings(count + 1, days)
            marginal = following - saved[profile.device_id]
            if marginal > 0:
                heappush(queue, (-marginal, profile.device_id, count + 1))

    for profile in profiles:
        queue_next(profile)
    total = ZERO
    # Marginal kWh never rises as more minutes are cut from the same device.
    # Each step costs one minute, so taking the largest available gain minimizes minutes.
    while queue and total < target:
        negative_gain, device_id, count = heappop(queue)
        minutes[device_id] = count
        saved[device_id] -= negative_gain
        total -= negative_gain
        queue_next(indexed[device_id])

    actions = [
        PlannedReduction(device_id=profile.device_id, name=profile.name, room=profile.room,
                         basis=profile.basis, recorded_days=profile.recorded_days,
                         reduction_minutes=minutes[profile.device_id], saved_kwh=as_decimal(saved[profile.device_id]))
        for profile in profiles if minutes[profile.device_id]
    ]
    return sorted(actions, key=lambda action: (-action.saved_kwh, action.device_id)), total
