from datetime import date, timedelta
from decimal import Decimal

from fastapi import APIRouter, Depends, HTTPException, Response
from pydantic import BaseModel, ConfigDict, Field, model_validator
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from energy import vietnam_today
from models import Bill, LoginSession


class BillInput(BaseModel):
    model_config = ConfigDict(extra="forbid")
    period: date
    due_on: date
    kwh: Decimal = Field(ge=0, le=1000000, decimal_places=2)
    amount_vnd: int = Field(ge=0, le=1000000000, strict=True)

    @model_validator(mode="after")
    def valid_dates(self):
        if self.period.day != 1 or not date(2000, 1, 1) <= self.period <= vietnam_today():
            raise ValueError("Chọn ngày đầu kỳ hóa đơn đã qua hoặc hôm nay.")
        if self.due_on < self.period:
            raise ValueError("Hạn thanh toán phải từ ngày bắt đầu kỳ.")
        return self


class BillPayment(BaseModel):
    model_config = ConfigDict(extra="forbid")
    paid: bool = Field(strict=True)


class BillView(BillInput, BillPayment):
    model_config = ConfigDict(from_attributes=True)
    id: str
    status: str
    source: str = "manual"


def bill_view(bill: Bill) -> BillView:
    today = vietnam_today()
    if bill.paid:
        status = "paid"
    elif bill.due_on < today:
        status = "overdue"
    elif bill.due_on <= today + timedelta(days=7):
        status = "due_soon"
    else:
        status = "unpaid"
    return BillView(
        id=bill.id, period=bill.period, due_on=bill.due_on, kwh=bill.kwh,
        amount_vnd=bill.amount_vnd, paid=bill.paid, status=status,
    )


def bills_router(session, authenticated):
    router = APIRouter(prefix="/api/v1/bills", tags=["Hóa đơn nhập tay"])

    def owned_bill(db: Session, account_id: str, bill_id: str, *, lock=False) -> Bill:
        query = select(Bill).where(Bill.id == bill_id, Bill.account_id == account_id)
        row = db.scalar(query.with_for_update() if lock else query)
        if row is None:
            raise HTTPException(404, "Không tìm thấy hóa đơn.")
        return row

    def commit_bill(db: Session):
        try:
            db.commit()
        except IntegrityError:
            db.rollback()
            raise HTTPException(409, "Kỳ này đã có hóa đơn.") from None

    @router.get("", response_model=list[BillView])
    def list_bills(login: LoginSession = Depends(authenticated), db: Session = Depends(session)):
        rows = db.scalars(
            select(Bill).where(Bill.account_id == login.account_id).order_by(Bill.period.desc())
        )
        return [bill_view(row) for row in rows]

    @router.post("", status_code=201, response_model=BillView)
    def create_bill(data: BillInput, login: LoginSession = Depends(authenticated), db: Session = Depends(session)):
        row = Bill(account_id=login.account_id, **data.model_dump())
        db.add(row)
        commit_bill(db)
        return bill_view(row)

    @router.get("/{bill_id}", response_model=BillView)
    def get_bill(bill_id: str, login: LoginSession = Depends(authenticated), db: Session = Depends(session)):
        return bill_view(owned_bill(db, login.account_id, bill_id))

    @router.put("/{bill_id}", response_model=BillView)
    def edit_bill(bill_id: str, data: BillInput, login: LoginSession = Depends(authenticated), db: Session = Depends(session)):
        row = owned_bill(db, login.account_id, bill_id, lock=True)
        for key, value in data.model_dump().items():
            setattr(row, key, value)
        commit_bill(db)
        return bill_view(row)

    @router.delete("/{bill_id}", status_code=204)
    def remove_bill(bill_id: str, login: LoginSession = Depends(authenticated), db: Session = Depends(session)):
        db.delete(owned_bill(db, login.account_id, bill_id, lock=True))
        db.commit()
        return Response(status_code=204)

    @router.patch("/{bill_id}/payment", response_model=BillView)
    def mark_paid(
        bill_id: str, data: BillPayment, login: LoginSession = Depends(authenticated),
        db: Session = Depends(session),
    ):
        row = owned_bill(db, login.account_id, bill_id, lock=True)
        row.paid = data.paid
        db.commit()
        return bill_view(row)

    return router
