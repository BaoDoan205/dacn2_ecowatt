from datetime import date, datetime
from decimal import Decimal
from uuid import uuid4

from sqlalchemy import CheckConstraint, DateTime, ForeignKey, Index, Numeric, String, Text, UniqueConstraint, false, true
from sqlalchemy.orm import DeclarativeBase, Mapped, mapped_column


class Base(DeclarativeBase):
    pass


def new_id():
    return str(uuid4())


class Account(Base):
    __tablename__ = "accounts"
    __table_args__ = (
        CheckConstraint("rate_vnd BETWEEN 0 AND 1000000", name="valid_rate"),
        CheckConstraint("monthly_budget_vnd BETWEEN 1 AND 1000000000", name="valid_monthly_budget"),
        CheckConstraint("region IN ('north', 'central', 'south')", name="valid_region"),
        CheckConstraint("role IN ('user', 'admin')", name="valid_role"),
    )

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    email: Mapped[str] = mapped_column(String(254), unique=True)
    name: Mapped[str] = mapped_column(String(80))
    password_hash: Mapped[str]
    rate_vnd: Mapped[Decimal | None] = mapped_column(Numeric(9, 2))
    monthly_budget_vnd: Mapped[int | None]
    region: Mapped[str | None] = mapped_column(String(7))
    bill_alerts: Mapped[bool] = mapped_column(server_default=true())
    budget_alerts: Mapped[bool] = mapped_column(server_default=true())
    role: Mapped[str] = mapped_column(String(16), server_default="user")
    is_active: Mapped[bool] = mapped_column(server_default=true())


class LoginSession(Base):
    __tablename__ = "login_sessions"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    account_id: Mapped[str] = mapped_column(ForeignKey("accounts.id"), index=True)
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))


class AlertRead(Base):
    __tablename__ = "alert_reads"

    account_id: Mapped[str] = mapped_column(ForeignKey("accounts.id"), primary_key=True)
    alert_id: Mapped[str] = mapped_column(String(100), primary_key=True)


class Device(Base):
    __tablename__ = "devices"
    __table_args__ = (
        CheckConstraint("watts > 0 AND watts <= 100000", name="valid_watts"),
        CheckConstraint("minutes BETWEEN 0 AND 1440", name="valid_minutes"),
        CheckConstraint("power_source IN ('manual', 'ocr_confirmed')", name="valid_power_source"),
        CheckConstraint("preferred_period IN ('overnight', 'evening', 'daytime')", name="valid_preferred_period"),
    )

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    account_id: Mapped[str] = mapped_column(ForeignKey("accounts.id"), index=True)
    name: Mapped[str] = mapped_column(String(80))
    category: Mapped[str] = mapped_column(String(24))
    room: Mapped[str] = mapped_column(String(60))
    watts: Mapped[Decimal] = mapped_column(Numeric(9, 2))
    minutes: Mapped[int | None]
    inverter: Mapped[bool]
    archived: Mapped[bool] = mapped_column(server_default=false())
    power_source: Mapped[str] = mapped_column(String(16), server_default="manual")
    preferred_period: Mapped[str | None] = mapped_column(String(16))


class UsageLog(Base):
    __tablename__ = "usage_logs"
    __table_args__ = (
        CheckConstraint("minutes BETWEEN 0 AND 1440", name="valid_usage_minutes"),
        CheckConstraint("watts > 0 AND watts <= 100000", name="valid_usage_watts"),
        Index("ix_usage_logs_day", "day"),
    )

    device_id: Mapped[str] = mapped_column(ForeignKey("devices.id"), primary_key=True)
    day: Mapped[date] = mapped_column(primary_key=True)
    minutes: Mapped[int]
    watts: Mapped[Decimal] = mapped_column(Numeric(9, 2))


class RecommendationAction(Base):
    __tablename__ = "recommendation_actions"

    device_id: Mapped[str] = mapped_column(ForeignKey("devices.id"), primary_key=True)
    rule: Mapped[str] = mapped_column(String(32), primary_key=True)
    applied: Mapped[bool]


class Bill(Base):
    __tablename__ = "electricity_bills"
    __table_args__ = (
        UniqueConstraint("account_id", "period", name="unique_bill_period"),
        CheckConstraint("amount_vnd >= 0", name="valid_bill_amount"),
        CheckConstraint("kwh >= 0", name="valid_bill_energy"),
        CheckConstraint("due_on >= period", name="valid_bill_due_date"),
    )

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    account_id: Mapped[str] = mapped_column(ForeignKey("accounts.id"))
    period: Mapped[date]
    due_on: Mapped[date]
    kwh: Mapped[Decimal] = mapped_column(Numeric(10, 2))
    amount_vnd: Mapped[int]
    paid: Mapped[bool] = mapped_column(server_default=false())


class TariffSchedule(Base):
    __tablename__ = "tariff_schedules"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    decision: Mapped[str] = mapped_column(String(64))
    effective_from: Mapped[date]
    tiers_json: Mapped[str] = mapped_column(Text)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))


class AdminAuditLog(Base):
    __tablename__ = "admin_audit_logs"
    __table_args__ = (
        Index("ix_admin_audit_logs_admin_id", "admin_id"),
        Index("ix_admin_audit_logs_created_at", "created_at"),
    )

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    admin_id: Mapped[str] = mapped_column(ForeignKey("accounts.id"))
    action: Mapped[str] = mapped_column(String(64))
    target_type: Mapped[str] = mapped_column(String(32))
    target_id: Mapped[str | None] = mapped_column(String(100))
    detail: Mapped[str | None] = mapped_column(Text)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
