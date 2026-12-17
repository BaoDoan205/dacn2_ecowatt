import argparse
from datetime import date, datetime, timezone
from decimal import Decimal
import json
from pathlib import Path
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException, Query, Response
from pydantic import BaseModel, ConfigDict, Field, model_validator
from sqlalchemy import create_engine, delete, func, select, text
from sqlalchemy.orm import Session

from ai import APPLIANCE_CONFIG, APPLIANCE_MODEL, MODEL_DIR, _label_patterns
from energy import RULE, energy_kwh, vietnam_today
from forecast_model import LOOKBACK_DAYS
from models import (
    Account,
    AdminAuditLog,
    Bill,
    Device,
    LoginSession,
    RecommendationAction,
    TariffSchedule,
    UsageLog,
)
from tariffs import active_tariff


class AccountUpdate(BaseModel):
    model_config = ConfigDict(extra="forbid")
    role: Literal["user", "admin"] | None = None
    is_active: bool | None = None


class TierConfig(BaseModel):
    model_config = ConfigDict(extra="forbid")
    upper: int | None = Field(default=None, gt=0)
    rate_vnd: int = Field(ge=0, le=100_000)


class TariffConfigInput(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)
    decision: str = Field(min_length=1, max_length=64)
    effective_from: date
    tiers: list[TierConfig] = Field(min_length=1, max_length=10)

    @model_validator(mode="after")
    def validate_tiers(self):
        prev = 0
        for index, tier in enumerate(self.tiers):
            is_last = index == len(self.tiers) - 1
            if is_last:
                if tier.upper is not None:
                    raise ValueError("Bậc cuối cùng phải không giới hạn (upper = null).")
            else:
                if tier.upper is None or tier.upper <= prev:
                    raise ValueError("Ngưỡng các bậc kWh phải tăng dần.")
                prev = tier.upper
        return self


def record_audit(
    db: Session,
    admin_id: str,
    action: str,
    target_type: str,
    target_id: str | None = None,
    detail: str | None = None,
):
    db.add(
        AdminAuditLog(
            admin_id=admin_id,
            action=action,
            target_type=target_type,
            target_id=target_id,
            detail=detail,
            created_at=datetime.now(timezone.utc),
        )
    )


def admin_router(session, authenticated):
    router = APIRouter(prefix="/api/v1/admin", tags=["Quản trị hệ thống"])

    def require_admin(
        login: LoginSession = Depends(authenticated),
        db: Session = Depends(session),
    ) -> Account:
        account = db.get(Account, login.account_id)
        if account is None or not account.is_active or account.role != "admin":
            raise HTTPException(403, "Yêu cầu quyền quản trị viên.")
        return account

    @router.get("/overview")
    def overview(_: Account = Depends(require_admin), db: Session = Depends(session)):
        db_ok = True
        try:
            db.execute(text("SELECT 1"))
        except Exception:
            db_ok = False

        now = datetime.now(timezone.utc)
        today = vietnam_today()
        accounts_total = db.scalar(select(func.count(Account.id))) or 0
        accounts_active = db.scalar(select(func.count(Account.id)).where(Account.is_active.is_(True))) or 0
        accounts_admin = db.scalar(select(func.count(Account.id)).where(Account.role == "admin")) or 0
        active_sessions = db.scalar(select(func.count(LoginSession.id)).where(LoginSession.expires_at > now)) or 0
        devices_active = db.scalar(select(func.count(Device.id)).where(Device.archived.is_(False))) or 0
        devices_archived = db.scalar(select(func.count(Device.id)).where(Device.archived.is_(True))) or 0
        usage_logs_total = db.scalar(select(func.count()).select_from(UsageLog)) or 0

        total_kwh = Decimal(0)
        for watts, minutes in db.execute(select(UsageLog.watts, UsageLog.minutes)):
            total_kwh += energy_kwh(watts, minutes)

        bills_total = db.scalar(select(func.count(Bill.id))) or 0
        bills_overdue = (
            db.scalar(select(func.count(Bill.id)).where(Bill.paid.is_(False), Bill.due_on < today)) or 0
        )

        ml_files = [
            "ecowatt-appliances.onnx",
            "appliance-model.json",
            "mobilenetv2-12.onnx",
            "household-forecast-v2.json",
            "household-forecast-v1.json",
        ]
        ml_assets = []
        for name in ml_files:
            path = MODEL_DIR / name
            present = path.is_file()
            ml_assets.append({
                "name": name,
                "present": present,
                "size_kb": round(path.stat().st_size / 1024, 1) if present else 0,
            })

        decision, effective_from, _, source = active_tariff(db)
        return {
            "db_ok": db_ok,
            "accounts_total": accounts_total,
            "accounts_active": accounts_active,
            "accounts_admin": accounts_admin,
            "active_sessions": active_sessions,
            "devices_active": devices_active,
            "devices_archived": devices_archived,
            "usage_logs_total": usage_logs_total,
            "total_recorded_kwh": str(total_kwh.quantize(Decimal("0.01"))),
            "bills_total": bills_total,
            "bills_overdue": bills_overdue,
            "ml_assets": ml_assets,
            "tariff_decision": decision,
            "tariff_effective_from": effective_from.isoformat(),
            "tariff_source": source,
        }

    @router.get("/accounts")
    def list_accounts(
        q: str | None = Query(default=None, max_length=100),
        region: Literal["north", "central", "south"] | None = None,
        role: Literal["user", "admin"] | None = None,
        limit: int = Query(default=50, ge=1, le=200),
        offset: int = Query(default=0, ge=0),
        _: Account = Depends(require_admin),
        db: Session = Depends(session),
    ):
        stmt = select(Account)
        if q:
            like = f"%{q.strip().lower()}%"
            stmt = stmt.where(func.lower(Account.email).like(like) | func.lower(Account.name).like(like))
        if region:
            stmt = stmt.where(Account.region == region)
        if role:
            stmt = stmt.where(Account.role == role)
        rows = db.scalars(stmt.order_by(Account.email).offset(offset).limit(limit)).all()

        now = datetime.now(timezone.utc)
        device_counts = dict(db.execute(select(Device.account_id, func.count(Device.id)).group_by(Device.account_id)).all())
        bill_counts = dict(db.execute(select(Bill.account_id, func.count(Bill.id)).group_by(Bill.account_id)).all())
        session_counts = dict(
            db.execute(
                select(LoginSession.account_id, func.count(LoginSession.id))
                .where(LoginSession.expires_at > now)
                .group_by(LoginSession.account_id)
            ).all()
        )

        return [
            {
                "id": acc.id,
                "email": acc.email,
                "name": acc.name,
                "region": acc.region,
                "role": acc.role,
                "is_active": acc.is_active,
                "rate_vnd": str(acc.rate_vnd) if acc.rate_vnd is not None else None,
                "monthly_budget_vnd": acc.monthly_budget_vnd,
                "device_count": device_counts.get(acc.id, 0),
                "bill_count": bill_counts.get(acc.id, 0),
                "active_session_count": session_counts.get(acc.id, 0),
            }
            for acc in rows
        ]

    @router.patch("/accounts/{account_id}")
    def update_account(
        account_id: str,
        data: AccountUpdate,
        admin: Account = Depends(require_admin),
        db: Session = Depends(session),
    ):
        target = db.get(Account, account_id, with_for_update=True)
        if target is None:
            raise HTTPException(404, "Không tìm thấy tài khoản.")
        if target.id == admin.id:
            if data.role == "user":
                raise HTTPException(400, "Không thể tự hạ quyền quản trị viên của chính mình.")
            if data.is_active is False:
                raise HTTPException(400, "Không thể tự khóa tài khoản của chính mình.")

        changes = []
        if data.role is not None and data.role != target.role:
            changes.append(f"role: {target.role} -> {data.role}")
            target.role = data.role
        if data.is_active is not None and data.is_active != target.is_active:
            changes.append(f"is_active: {target.is_active} -> {data.is_active}")
            target.is_active = data.is_active
            if not target.is_active:
                db.execute(delete(LoginSession).where(LoginSession.account_id == target.id))

        if changes:
            record_audit(db, admin.id, "update_account", "account", target.id, ", ".join(changes))
        db.commit()
        return {
            "id": target.id,
            "email": target.email,
            "role": target.role,
            "is_active": target.is_active,
        }

    @router.post("/accounts/{account_id}/revoke-sessions")
    def revoke_account_sessions(
        account_id: str,
        admin: Account = Depends(require_admin),
        db: Session = Depends(session),
    ):
        target = db.get(Account, account_id)
        if target is None:
            raise HTTPException(404, "Không tìm thấy tài khoản.")
        result = db.execute(delete(LoginSession).where(LoginSession.account_id == account_id))
        revoked = result.rowcount or 0
        record_audit(db, admin.id, "revoke_sessions", "account", account_id, f"revoked={revoked}")
        db.commit()
        return {"revoked": revoked}

    @router.get("/sessions")
    def list_sessions(
        limit: int = Query(default=100, ge=1, le=200),
        _: Account = Depends(require_admin),
        db: Session = Depends(session),
    ):
        now = datetime.now(timezone.utc)
        rows = db.execute(
            select(LoginSession, Account)
            .join(Account, LoginSession.account_id == Account.id)
            .where(LoginSession.expires_at > now)
            .order_by(LoginSession.expires_at.desc())
            .limit(limit)
        ).all()
        return [
            {
                "id": sess.id,
                "account_id": acc.id,
                "email": acc.email,
                "name": acc.name,
                "role": acc.role,
                "expires_at": sess.expires_at.isoformat(),
            }
            for sess, acc in rows
        ]

    @router.delete("/sessions/{session_id}", status_code=204)
    def delete_session(
        session_id: str,
        admin: Account = Depends(require_admin),
        db: Session = Depends(session),
    ):
        sess = db.get(LoginSession, session_id)
        if sess is None:
            raise HTTPException(404, "Không tìm thấy phiên đăng nhập.")
        account_id = sess.account_id
        db.delete(sess)
        record_audit(db, admin.id, "revoke_session", "session", session_id, f"account_id={account_id}")
        db.commit()
        return Response(status_code=204)

    @router.get("/tariffs")
    def get_tariffs(_: Account = Depends(require_admin), db: Session = Depends(session)):
        decision, effective_from, tiers, source = active_tariff(db)
        return {
            "decision": decision,
            "effective_from": effective_from.isoformat(),
            "source": source,
            "tiers": [{"upper": upper, "rate_vnd": rate} for upper, rate in tiers],
        }

    @router.put("/tariffs")
    def update_tariffs(
        data: TariffConfigInput,
        admin: Account = Depends(require_admin),
        db: Session = Depends(session),
    ):
        tiers_payload = [{"upper": t.upper, "rate_vnd": t.rate_vnd} for t in data.tiers]
        entry = TariffSchedule(
            decision=data.decision,
            effective_from=data.effective_from,
            tiers_json=json.dumps(tiers_payload),
            updated_at=datetime.now(timezone.utc),
        )
        db.add(entry)
        record_audit(
            db,
            admin.id,
            "update_tariff",
            "tariff",
            entry.id,
            f"decision={data.decision}, effective_from={data.effective_from}",
        )
        db.commit()
        return {
            "decision": entry.decision,
            "effective_from": entry.effective_from.isoformat(),
            "source": "database",
            "tiers": tiers_payload,
        }

    @router.get("/devices")
    def list_devices(
        limit: int = Query(default=100, ge=1, le=200),
        _: Account = Depends(require_admin),
        db: Session = Depends(session),
    ):
        rows = db.execute(
            select(Device, Account.email)
            .join(Account, Device.account_id == Account.id)
            .order_by(Device.name, Device.id)
            .limit(limit)
        ).all()
        return [
            {
                "id": dev.id,
                "name": dev.name,
                "category": dev.category,
                "room": dev.room,
                "watts": str(dev.watts),
                "minutes": dev.minutes,
                "inverter": dev.inverter,
                "power_source": dev.power_source,
                "archived": dev.archived,
                "owner_email": email,
            }
            for dev, email in rows
        ]

    @router.get("/bills")
    def list_bills(
        limit: int = Query(default=100, ge=1, le=200),
        _: Account = Depends(require_admin),
        db: Session = Depends(session),
    ):
        today = vietnam_today()
        rows = db.execute(
            select(Bill, Account.email)
            .join(Account, Bill.account_id == Account.id)
            .order_by(Bill.period.desc(), Bill.due_on.desc())
            .limit(limit)
        ).all()
        return [
            {
                "id": bill.id,
                "period": bill.period.isoformat(),
                "due_on": bill.due_on.isoformat(),
                "kwh": str(bill.kwh),
                "amount_vnd": bill.amount_vnd,
                "paid": bill.paid,
                "overdue": (not bill.paid) and (bill.due_on < today),
                "owner_email": email,
            }
            for bill, email in rows
        ]

    @router.get("/ai-status")
    def ai_status(_: Account = Depends(require_admin), db: Session = Depends(session)):
        appliance_meta = {}
        if APPLIANCE_CONFIG.is_file():
            appliance_meta = json.loads(APPLIANCE_CONFIG.read_text(encoding="utf-8"))

        v2_path = MODEL_DIR / "household-forecast-v2.json"
        v1_path = MODEL_DIR / "household-forecast-v1.json"
        forecast_path = v2_path if v2_path.is_file() else v1_path
        forecast_meta = {"name": forecast_path.stem, "lookback_days": LOOKBACK_DAYS}
        if forecast_path.is_file():
            raw = json.loads(forecast_path.read_text(encoding="utf-8"))
            forecast_meta["version"] = raw.get("method", "v2")

        total_actions = db.scalar(select(func.count()).select_from(RecommendationAction)) or 0
        applied_count = (
            db.scalar(
                select(func.count())
                .select_from(RecommendationAction)
                .where(RecommendationAction.applied.is_(True))
            )
            or 0
        )
        rate_pct = round((applied_count / total_actions) * 100, 1) if total_actions else 0.0

        return {
            "appliance_model": {
                "onnx_present": APPLIANCE_MODEL.is_file(),
                **appliance_meta,
            },
            "label_patterns": _label_patterns,
            "forecast_model": forecast_meta,
            "recommendations": {
                "rule": RULE,
                "min_days": 3,
                "min_avg_minutes": 60,
                "total_actions": total_actions,
                "applied_count": applied_count,
                "adoption_rate_pct": rate_pct,
            },
        }

    @router.get("/audit-logs")
    def list_audit_logs(
        limit: int = Query(default=100, ge=1, le=200),
        _: Account = Depends(require_admin),
        db: Session = Depends(session),
    ):
        rows = db.execute(
            select(AdminAuditLog, Account.email)
            .join(Account, AdminAuditLog.admin_id == Account.id)
            .order_by(AdminAuditLog.created_at.desc())
            .limit(limit)
        ).all()
        return [
            {
                "id": log.id,
                "admin_email": email,
                "action": log.action,
                "target_type": log.target_type,
                "target_id": log.target_id,
                "detail": log.detail,
                "created_at": log.created_at.isoformat(),
            }
            for log, email in rows
        ]

    return router


def bootstrap_admin(email: str, password: str | None = None, name: str = "EcoWatt Admin"):
    from pwdlib import PasswordHash
    from main import load_config

    database_url, _ = load_config()
    engine = create_engine(database_url, pool_pre_ping=True)
    passwords = PasswordHash.recommended()
    normalized = email.strip().lower()
    with Session(engine) as db:
        account = db.scalar(select(Account).where(Account.email == normalized))
        if account is None:
            if not password or len(password) < 8:
                raise ValueError("Tài khoản mới cần mật khẩu ít nhất 8 ký tự.")
            account = Account(
                email=normalized,
                name=name.strip() or "EcoWatt Admin",
                password_hash=passwords.hash(password),
                role="admin",
                is_active=True,
            )
            db.add(account)
            db.commit()
            print(f"Đã tạo tài khoản admin mới: {normalized}")
        else:
            account.role = "admin"
            account.is_active = True
            if password:
                if len(password) < 8:
                    raise ValueError("Mật khẩu cần ít nhất 8 ký tự.")
                account.password_hash = passwords.hash(password)
            db.commit()
            print(f"Đã cấp quyền admin cho tài khoản: {normalized}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Tạo hoặc cấp quyền admin cho tài khoản EcoWatt AI.")
    parser.add_argument("--email", required=True, help="Email tài khoản admin")
    parser.add_argument("--password", default=None, help="Mật khẩu (>= 8 ký tự, bắt buộc nếu tạo mới)")
    parser.add_argument("--name", default="EcoWatt Admin", help="Tên hiển thị nếu tạo mới")
    args = parser.parse_args()
    bootstrap_admin(args.email, args.password, args.name)
