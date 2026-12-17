from collections import defaultdict
from datetime import date, datetime, timedelta, timezone
from decimal import Decimal
from fractions import Fraction
from typing import Annotated, Literal

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, ConfigDict, Field, model_validator
from sqlalchemy import func, select
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.dialects.sqlite import insert as sqlite_insert
from sqlalchemy.orm import Session

from forecast_model import BASELINE_METHOD, LOOKBACK_DAYS, METHOD, forecast_daily_mean, load_forecast_models, model_inputs
from models import Account, Device, LoginSession, RecommendationAction, UsageLog
from savings_plan import ReductionProfile, SavingsGoal, SavingsGoalInput, UnavailableDevice, as_decimal, optimize
from tariffs import TariffEstimate, TariffInput, residential_estimate


def energy_kwh(watts: Decimal, minutes: int) -> Decimal:
    return (watts * minutes / Decimal(60000)).quantize(Decimal("0.000001"))


def vietnam_today() -> date:
    return datetime.now(timezone(timedelta(hours=7))).date()


class UsageInput(BaseModel):
    model_config = ConfigDict(extra="forbid")
    minutes: int = Field(ge=0, le=1440, strict=True)


class UsageEntry(UsageInput):
    day: date
    watts: Decimal
    kwh: Decimal


def usage_entry(row: UsageLog) -> UsageEntry:
    return UsageEntry(day=row.day, watts=row.watts, minutes=row.minutes, kwh=energy_kwh(row.watts, row.minutes))


class EnergyDay(BaseModel):
    day: date
    kwh: Decimal | None = None


class RankedDevice(BaseModel):
    id: str
    name: str
    room: str
    category: str
    archived: bool
    kwh: Decimal


class EnergySummary(BaseModel):
    today: date
    today_kwh: Decimal | None
    rate_vnd: Decimal | None
    today_cost_vnd: Decimal | None
    device_count: int
    series: list[EnergyDay]
    top_devices: list[RankedDevice]


HistoryPeriod = Literal["7d", "30d", "month"]


class EnergyHistory(BaseModel):
    period: HistoryPeriod
    start: date
    end: date
    recorded_days: int
    total_kwh: Decimal | None
    average_daily_kwh: Decimal | None
    estimated_cost_vnd: Decimal | None
    series: list[EnergyDay]


class ForecastCategory(BaseModel):
    category: str
    recorded_days: int
    total_kwh: Decimal


class Forecast(BaseModel):
    days: int
    method: str = BASELINE_METHOD
    recorded_days: int
    model_recorded_days: int | None = None
    history: list[EnergyDay]
    projected: list[EnergyDay]
    total_kwh: Decimal | None
    cost_vnd: Decimal | None
    categories: list[ForecastCategory]


class RateInput(BaseModel):
    model_config = ConfigDict(extra="forbid")
    rate_vnd: Decimal | None = Field(ge=0, le=1000000, decimal_places=2)


class BudgetInput(BaseModel):
    model_config = ConfigDict(extra="forbid")
    limit_vnd: int | None = Field(ge=1, le=1_000_000_000, strict=True)


class BudgetView(BudgetInput):
    month: date
    recorded_days: int
    recorded_kwh: Decimal | None
    estimated_cost_vnd: Decimal | None
    status: Literal["unconfigured", "no_rate", "no_usage", "ok", "near_limit", "reached"]


RULE = "reduce_usage_30m_v1"


class ActionInput(BaseModel):
    model_config = ConfigDict(extra="forbid")
    applied: bool = Field(strict=True)


class Recommendation(ActionInput):
    device_id: str
    device_name: str
    room: str
    recorded_days: int
    mean_minutes: int
    daily_saving_kwh: Decimal
    daily_saving_vnd: Decimal | None


class SavingsInput(BaseModel):
    model_config = ConfigDict(extra="forbid")
    device_id: str = Field(min_length=1, max_length=64)
    days: Literal[7, 30]
    first_reduction_minutes: int = Field(ge=1, le=1440, strict=True)
    second_reduction_minutes: int = Field(ge=1, le=1440, strict=True)

    @model_validator(mode="after")
    def check_order(self):
        if self.first_reduction_minutes >= self.second_reduction_minutes:
            raise ValueError("Mức giảm thứ hai phải lớn hơn mức thứ nhất.")
        return self


class SavingsOption(BaseModel):
    reduction_minutes: int
    total_kwh: Decimal
    saved_kwh: Decimal
    cost_vnd: Decimal | None
    saved_vnd: Decimal | None


class SavingsComparison(BaseModel):
    days: Literal[7, 30]
    basis: Literal["history", "planned"]
    recorded_days: int
    rate_vnd: Decimal | None
    scenarios: list[SavingsOption]


def insert_for(db):
    return sqlite_insert if db.get_bind().dialect.name == "sqlite" else pg_insert


def usage_rows(db: Session, account_id: str, start: date, end: date):
    return db.execute(
        select(UsageLog, Device).join(Device, UsageLog.device_id == Device.id)
        .where(Device.account_id == account_id, UsageLog.day.between(start, end))
    )


def total_by_day(rows) -> dict[date, Decimal]:
    totals: dict[date, Decimal] = {}
    for row, _ in rows:
        totals[row.day] = totals.get(row.day, Decimal(0)) + energy_kwh(row.watts, row.minutes)
    return totals


def forecast_categories(rows, recorded_days: int, days: int, model_total: Decimal | None) -> list[ForecastCategory]:
    totals: dict[str, Decimal] = {}
    category_days: dict[str, set[date]] = {}
    for row, device in rows:
        category = device.category
        totals[category] = totals.get(category, Decimal(0)) + energy_kwh(row.watts, row.minutes)
        category_days.setdefault(category, set()).add(row.day)
    scale = Decimal(days) / recorded_days
    if model_total is not None:
        scale = model_total / sum(totals.values())
    return [
        ForecastCategory(category=category, recorded_days=len(category_days[category]),
                         total_kwh=total * scale)
        for category, total in sorted(totals.items(), key=lambda item: (-item[1], item[0]))
    ]


def day_series(start: date, count: int, totals: dict[date, Decimal]) -> list[EnergyDay]:
    return [
        EnergyDay(day=day, kwh=totals.get(day))
        for day in (start + timedelta(days=offset) for offset in range(count))
    ]


def price(kwh: Decimal | None, rate: Decimal | None):
    return (kwh * rate).quantize(Decimal("0.01")) if kwh is not None and rate is not None else None


def device_observations(device: Device, logs: list[UsageLog]):
    if len(logs) >= 3:
        return "history", [(log.watts, log.minutes) for log in logs]
    if device.minutes is not None:
        return "planned", [(device.watts, device.minutes)]
    return None, []


def household_forecast(
    db: Session, account_id: str, today: date, days: int, rate: Decimal | None, region: str | None = None,
):
    start = today - timedelta(days=7)
    model = load_forecast_models().get(days)
    lookback = today - timedelta(days=LOOKBACK_DAYS) if model else start
    rows = usage_rows(db, account_id, lookback, today - timedelta(days=1)).all()
    week_rows = [(row, device) for row, device in rows if row.day >= start]
    totals = total_by_day(week_rows)
    mean = forecast_daily_mean(totals, today)
    inputs = model_inputs(total_by_day(rows), today) if model and mean else None
    method = BASELINE_METHOD
    total = mean * days if mean is not None else None
    projected = [mean] * days if mean is not None else []
    if model and inputs:
        method = METHOD
        projected = [
            Decimal(str(value)).quantize(Decimal("0.000001"))
            for value in model.project(inputs, days, region=region)
        ]
        total = sum(projected, Decimal(0))
    forecast = Forecast(
        days=days, method=method, recorded_days=len(totals),
        model_recorded_days=inputs.recorded_days if inputs else None,
        history=day_series(start, 7, totals),
        projected=[
            EnergyDay(day=today + timedelta(days=offset), kwh=value)
            for offset, value in enumerate(projected, start=1)
        ],
        total_kwh=total, cost_vnd=price(total, rate),
        categories=forecast_categories(week_rows, len(totals), days, total if inputs else None)
        if mean is not None else [],
    )
    return forecast, week_rows


def monthly_budget(db: Session, account: Account) -> BudgetView:
    today = vietnam_today()
    month = today.replace(day=1)
    totals = total_by_day(usage_rows(db, account.id, month, today))
    recorded_kwh = sum(totals.values(), Decimal(0)) if totals else None
    cost = price(recorded_kwh, account.rate_vnd)
    limit = account.monthly_budget_vnd
    if limit is None:
        status = "unconfigured"
    elif account.rate_vnd is None:
        status = "no_rate"
    elif cost is None:
        status = "no_usage"
    elif cost >= limit:
        status = "reached"
    elif cost * 5 >= limit * 4:
        status = "near_limit"
    else:
        status = "ok"
    return BudgetView(month=month, limit_vnd=limit, recorded_days=len(totals), recorded_kwh=recorded_kwh,
                      estimated_cost_vnd=cost, status=status)


def energy_router(session, authenticated, owned):
    router = APIRouter(prefix="/api/v1")

    @router.post("/energy/savings-goal", response_model=SavingsGoal)
    def savings_goal(
        data: SavingsGoalInput, login: LoginSession = Depends(authenticated), db: Session = Depends(session),
    ):
        devices = [(owned(db, login.account_id, limit.device_id), limit.max_reduction_minutes)
                   for limit in data.devices]
        account = db.get(Account, login.account_id)
        rate = account.rate_vnd
        forecast, week_rows = household_forecast(
            db, login.account_id, vietnam_today(), data.days, rate, region=account.region,
        )
        logs_by_device: dict[str, list[UsageLog]] = defaultdict(list)
        week_kwh = Decimal(0)
        for log, _ in week_rows:
            logs_by_device[log.device_id].append(log)
            week_kwh += energy_kwh(log.watts, log.minutes)
        profiles = []
        unavailable = []
        maximum = Fraction(0)
        for device, minutes in devices:
            logs = logs_by_device[device.id]
            basis, observations = device_observations(device, logs)
            reason = "insufficient_data"
            if basis is not None:
                cap = None
                if basis == "history" and forecast.total_kwh is not None and week_kwh > 0:
                    device_week = sum(energy_kwh(log.watts, log.minutes) for log in logs)
                    cap = Fraction(forecast.total_kwh) * Fraction(device_week) / Fraction(week_kwh)
                profile = ReductionProfile(device.id, device.name, device.room, basis, len(logs),
                                           observations, minutes, cap)
                potential = profile.savings(minutes, data.days)
                if potential > 0:
                    profiles.append(profile)
                    maximum += potential
                    continue
                reason = "no_savings"
            unavailable.append(UnavailableDevice(device_id=device.id, name=device.name, room=device.room, reason=reason))

        target = Fraction(data.target_kwh)
        actions, saved = optimize(profiles, data.days, target)
        shortfall = max(Fraction(0), target - saved)
        saved_kwh = as_decimal(saved)
        status = "below_target" if shortfall else "reached"
        if unavailable and all(item.reason == "insufficient_data" for item in unavailable) and not profiles:
            status = "insufficient_data"
        return SavingsGoal(
            days=data.days, target_kwh=data.target_kwh, status=status, saved_kwh=saved_kwh,
            shortfall_kwh=as_decimal(shortfall), max_savings_kwh=as_decimal(maximum),
            saved_vnd=price(saved_kwh, rate), rate_vnd=rate,
            forecast_total_kwh=forecast.total_kwh,
            forecast_method=forecast.method if forecast.total_kwh is not None else None,
            actions=actions, unavailable_devices=unavailable,
        )

    @router.post("/energy/savings-scenarios", response_model=SavingsComparison)
    def savings_scenarios(
        data: SavingsInput, login: LoginSession = Depends(authenticated), db: Session = Depends(session),
    ):
        device = owned(db, login.account_id, data.device_id)
        today = vietnam_today()
        logs = db.scalars(select(UsageLog).where(
            UsageLog.device_id == device.id,
            UsageLog.day.between(today - timedelta(days=7), today - timedelta(days=1)),
        )).all()
        basis, observations = device_observations(device, logs)
        if basis is None:
            raise HTTPException(422, "Hãy cài thời lượng dự kiến hoặc ghi sử dụng ít nhất 3 ngày trong 7 ngày trước hôm nay.")

        rate = db.get(Account, login.account_id).rate_vnd
        reductions = (0, data.first_reduction_minutes, data.second_reduction_minutes)
        totals = [
            (sum(energy_kwh(watts, max(0, minutes - reduction)) for watts, minutes in observations)
             * data.days / len(observations)).quantize(Decimal("0.000001"))
            for reduction in reductions
        ]
        baseline_cost = price(totals[0], rate)
        scenarios = []
        for reduction, total in zip(reductions, totals):
            cost = price(total, rate)
            scenarios.append(SavingsOption(
                reduction_minutes=reduction, total_kwh=total, saved_kwh=totals[0] - total,
                cost_vnd=cost, saved_vnd=baseline_cost - cost if baseline_cost is not None and cost is not None else None,
            ))
        return SavingsComparison(
            days=data.days, basis=basis, recorded_days=len(logs), rate_vnd=rate, scenarios=scenarios,
        )

    @router.get("/devices/{device_id}/usage", response_model=list[UsageEntry])
    def history(device_id: str, login: LoginSession = Depends(authenticated), db: Session = Depends(session)):
        owned(db, login.account_id, device_id, include_archived=True)
        logs = db.scalars(
            select(UsageLog).where(UsageLog.device_id == device_id).order_by(UsageLog.day.desc()).limit(30)
        )
        return [usage_entry(row) for row in logs]

    @router.put("/devices/{device_id}/usage/{day}", response_model=UsageEntry)
    def record(
        device_id: str, day: date, data: UsageInput,
        login: LoginSession = Depends(authenticated), db: Session = Depends(session),
    ):
        if not date(2000, 1, 1) <= day <= vietnam_today():
            raise HTTPException(422, "Chọn ngày đã qua hoặc hôm nay theo giờ Việt Nam.")
        device = owned(db, login.account_id, device_id, lock=True)
        statement = insert_for(db)(UsageLog).values(
            device_id=device.id, day=day, minutes=data.minutes, watts=device.watts,
        )
        row = db.scalars(
            statement.on_conflict_do_update(
                index_elements=[UsageLog.device_id, UsageLog.day],
                set_={"minutes": statement.excluded.minutes},
            ).returning(UsageLog)
        ).one()
        result = usage_entry(row)
        db.commit()
        return result

    @router.get("/energy/summary", response_model=EnergySummary)
    def summary(login: LoginSession = Depends(authenticated), db: Session = Depends(session)):
        today = vietnam_today()
        start = today - timedelta(days=6)
        rows = usage_rows(db, login.account_id, start, today).all()
        totals = total_by_day(rows)
        today_devices = sorted(
            (RankedDevice(
                id=device.id, name=device.name, room=device.room, category=device.category,
                archived=device.archived, kwh=energy_kwh(row.watts, row.minutes),
            ) for row, device in rows if row.day == today),
            key=lambda entry: (-entry.kwh, entry.name, entry.id),
        )
        rate = db.get(Account, login.account_id).rate_vnd
        device_count = db.scalar(select(func.count()).select_from(Device).where(
            Device.account_id == login.account_id, Device.archived.is_(False),
        ))
        return EnergySummary(
            today=today, today_kwh=totals.get(today), rate_vnd=rate, device_count=device_count,
            today_cost_vnd=price(totals.get(today), rate),
            series=day_series(start, 7, totals), top_devices=today_devices[:5],
        )

    @router.get("/energy/history", response_model=EnergyHistory)
    def energy_history(
        period: HistoryPeriod = "7d",
        login: LoginSession = Depends(authenticated), db: Session = Depends(session),
    ):
        end = vietnam_today()
        start = end.replace(day=1) if period == "month" else end - timedelta(days=6 if period == "7d" else 29)
        totals = total_by_day(usage_rows(db, login.account_id, start, end))
        total = sum(totals.values(), Decimal(0)) if totals else None
        rate = db.get(Account, login.account_id).rate_vnd
        return EnergyHistory(
            period=period, start=start, end=end, recorded_days=len(totals), total_kwh=total,
            average_daily_kwh=total / len(totals) if total is not None else None,
            estimated_cost_vnd=price(total, rate),
            series=day_series(start, (end - start).days + 1, totals),
        )

    @router.get("/forecasts", response_model=Forecast)
    def forecast(
        days: Annotated[int, Query()] = 7,
        login: LoginSession = Depends(authenticated), db: Session = Depends(session),
    ):
        if days not in (7, 30):
            raise HTTPException(422, "Chọn kỳ 7 hoặc 30 ngày.")
        account = db.get(Account, login.account_id)
        result, _ = household_forecast(
            db, login.account_id, vietnam_today(), days, account.rate_vnd, region=account.region,
        )
        return result

    @router.get("/settings/rate", response_model=RateInput)
    def get_rate(login: LoginSession = Depends(authenticated), db: Session = Depends(session)):
        return RateInput(rate_vnd=db.get(Account, login.account_id).rate_vnd)

    @router.put("/settings/rate", response_model=RateInput)
    def set_rate(data: RateInput, login: LoginSession = Depends(authenticated), db: Session = Depends(session)):
        db.get(Account, login.account_id).rate_vnd = data.rate_vnd
        db.commit()
        return data

    @router.get("/settings/budget", response_model=BudgetView)
    def get_budget(login: LoginSession = Depends(authenticated), db: Session = Depends(session)):
        return monthly_budget(db, db.get(Account, login.account_id))

    @router.post("/energy/tariff-estimate", response_model=TariffEstimate)
    def tariff_estimate(data: TariffInput, _: LoginSession = Depends(authenticated), db: Session = Depends(session)):
        return residential_estimate(data.kwh, db=db)

    @router.put("/settings/budget", response_model=BudgetView)
    def set_budget(data: BudgetInput, login: LoginSession = Depends(authenticated), db: Session = Depends(session)):
        account = db.get(Account, login.account_id)
        account.monthly_budget_vnd = data.limit_vnd
        result = monthly_budget(db, account)
        db.commit()
        return result

    @router.get("/recommendations", response_model=list[Recommendation])
    def recommendations(login: LoginSession = Depends(authenticated), db: Session = Depends(session)):
        today = vietnam_today()
        grouped: dict[str, tuple[Device, list[UsageLog]]] = {}
        for row, device in usage_rows(db, login.account_id, today - timedelta(days=7), today - timedelta(days=1)):
            if not device.archived:
                grouped.setdefault(device.id, (device, []))[1].append(row)
        applied = set(db.scalars(
            select(RecommendationAction.device_id).join(Device)
            .where(Device.account_id == login.account_id, RecommendationAction.rule == RULE, RecommendationAction.applied)
        ))
        rate = db.get(Account, login.account_id).rate_vnd
        items = []
        for device, logs in grouped.values():
            count = len(logs)
            duration = sum(log.minutes for log in logs)
            if count < 3 or duration < 60 * count:
                continue
            saving = sum(energy_kwh(log.watts, min(30, log.minutes)) for log in logs) / count
            items.append(Recommendation(
                device_id=device.id, device_name=device.name, room=device.room,
                recorded_days=count, mean_minutes=duration // count,
                daily_saving_kwh=saving, daily_saving_vnd=price(saving, rate),
                applied=device.id in applied,
            ))
        return sorted(items, key=lambda item: (-item.daily_saving_kwh, item.device_id))

    @router.put("/recommendations/{device_id}/status", response_model=ActionInput)
    def set_recommendation(
        device_id: str, data: ActionInput,
        login: LoginSession = Depends(authenticated), db: Session = Depends(session),
    ):
        owned(db, login.account_id, device_id, lock=True)
        statement = insert_for(db)(RecommendationAction).values(
            device_id=device_id, rule=RULE, applied=data.applied,
        )
        db.execute(statement.on_conflict_do_update(
            index_elements=[RecommendationAction.device_id, RecommendationAction.rule],
            set_={"applied": statement.excluded.applied},
        ))
        db.commit()
        return data

    return router
