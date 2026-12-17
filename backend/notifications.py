from datetime import date, timedelta
from decimal import Decimal
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException, Response
from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import select
from sqlalchemy.orm import Session

from energy import insert_for, monthly_budget, vietnam_today
from models import Account, AlertRead, Bill, LoginSession


class AlertPreferences(BaseModel):
    model_config = ConfigDict(extra="forbid", from_attributes=True)
    bill_alerts: bool = Field(strict=True)
    budget_alerts: bool = Field(strict=True)


class Alert(BaseModel):
    id: str
    kind: Literal["bill_due", "bill_overdue", "budget_near", "budget_reached"]
    date: date
    amount_vnd: Decimal
    limit_vnd: int | None = None
    read: bool = False


class Inbox(BaseModel):
    preferences: AlertPreferences
    items: list[Alert]


def current_alerts(db: Session, account: Account) -> list[Alert]:
    today = vietnam_today()
    items = []
    if account.bill_alerts:
        bills = db.scalars(select(Bill).where(
            Bill.account_id == account.id, Bill.paid.is_(False), Bill.due_on <= today + timedelta(days=7),
        ).order_by(Bill.due_on, Bill.id))
        for bill in bills:
            kind = "bill_overdue" if bill.due_on < today else "bill_due"
            items.append(Alert(id=f"{kind}:{bill.id}:{bill.due_on}", kind=kind,
                               date=bill.due_on, amount_vnd=bill.amount_vnd))
    if account.budget_alerts:
        budget = monthly_budget(db, account)
        if budget.status in ("near_limit", "reached"):
            kind = "budget_near" if budget.status == "near_limit" else "budget_reached"
            items.append(Alert(id=f"{kind}:{budget.month}", kind=kind, date=budget.month,
                               amount_vnd=budget.estimated_cost_vnd, limit_vnd=budget.limit_vnd))
    return items


def notifications_router(session, authenticated):
    router = APIRouter(prefix="/api/v1/notifications", tags=["Thông báo trong ứng dụng"])

    @router.get("", response_model=Inbox)
    def inbox(login: LoginSession = Depends(authenticated), db: Session = Depends(session)):
        account = db.get(Account, login.account_id)
        items = current_alerts(db, account)
        if items:
            read_ids = set(db.scalars(select(AlertRead.alert_id).where(
                AlertRead.account_id == account.id, AlertRead.alert_id.in_([item.id for item in items]),
            )))
            for item in items:
                item.read = item.id in read_ids
        return Inbox(preferences=AlertPreferences.model_validate(account), items=items)

    @router.put("/preferences", response_model=AlertPreferences)
    def set_preferences(data: AlertPreferences, login: LoginSession = Depends(authenticated), db: Session = Depends(session)):
        account = db.get(Account, login.account_id)
        account.bill_alerts = data.bill_alerts
        account.budget_alerts = data.budget_alerts
        db.commit()
        return data

    @router.patch("/{alert_id}/read", status_code=204)
    def mark_read(alert_id: str, login: LoginSession = Depends(authenticated), db: Session = Depends(session)):
        account = db.get(Account, login.account_id)
        if not any(item.id == alert_id for item in current_alerts(db, account)):
            raise HTTPException(404, "Không tìm thấy thông báo.")
        statement = insert_for(db)(AlertRead).values(account_id=account.id, alert_id=alert_id)
        db.execute(statement.on_conflict_do_nothing(index_elements=[AlertRead.account_id, AlertRead.alert_id]))
        db.commit()
        return Response(status_code=204)

    return router
