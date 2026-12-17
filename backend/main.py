from datetime import datetime, timedelta, timezone
from decimal import Decimal
import os
from pathlib import Path
from typing import Annotated, Literal

from dotenv import load_dotenv
from fastapi import Depends, FastAPI, HTTPException, Response
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import HTMLResponse, JSONResponse
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
import jwt
from pwdlib import PasswordHash
from pydantic import BaseModel, ConfigDict, EmailStr, Field
from sqlalchemy import create_engine, delete, select, text
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from admin import admin_router
from ai import ai_router
from bills import bills_router
from notifications import notifications_router
from energy import energy_kwh, energy_router
from models import Account, Device, LoginSession


def load_config():
    load_dotenv(Path(__file__).with_name(".env"))
    return os.environ["DATABASE_URL"], os.environ["JWT_SECRET"]


class Input(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)


Password = Annotated[str, Field(min_length=8, max_length=128)]
DisplayName = Annotated[str, Field(min_length=1, max_length=80, pattern=r"\S")]
Region = Literal["north", "central", "south"]


class Credentials(Input):
    email: EmailStr
    password: Password

    model_config = ConfigDict(extra="forbid")


class Registration(Credentials):
    name: DisplayName
    region: Region | None = None


class ProfileUpdate(Input):
    name: DisplayName
    region: Region | None = None


class PasswordChange(Input):
    current_password: Password
    new_password: Password


class Profile(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: str
    name: str
    email: EmailStr
    region: Region | None


class SignIn(BaseModel):
    access_token: str
    user: Profile


class DeviceInput(Input):
    name: str = Field(min_length=1, max_length=80)
    room: str = Field(min_length=1, max_length=60)
    category: Literal["ac", "fridge", "fan", "tv", "heater", "washer", "cooker", "other"]
    watts: Decimal = Field(gt=0, le=100000, decimal_places=2)
    minutes: int | None = Field(default=None, ge=0, le=1440, strict=True)
    inverter: bool = False
    power_source: Literal["manual", "ocr_confirmed"] = "manual"
    preferred_period: Literal["overnight", "evening", "daytime"] | None = None


class DeviceView(DeviceInput):
    model_config = ConfigDict(from_attributes=True)
    id: str
    daily_kwh: Decimal | None


def device_view(row: Device) -> DeviceView:
    fields = {name: getattr(row, name) for name in DeviceInput.model_fields}
    daily = None if row.minutes is None else energy_kwh(row.watts, row.minutes)
    return DeviceView(id=row.id, daily_kwh=daily, **fields)


def create_app(database_url=None, secret=None):
    if database_url is None or secret is None:
        database_url, secret = load_config()
    if len(secret.encode()) < 32:
        raise ValueError("JWT_SECRET cần ít nhất 32 byte.")
    engine = create_engine(database_url, pool_pre_ping=True, hide_parameters=True)
    app = FastAPI(title="EcoWatt AI")
    cors_raw = os.getenv(
        "CORS_ORIGINS",
        "http://127.0.0.1:8012,http://localhost:8012,http://localhost:5173,http://localhost:3000",
    )
    cors_origins = [origin.strip() for origin in cors_raw.split(",") if origin.strip()]
    app.add_middleware(
        CORSMiddleware,
        allow_origins=cors_origins,
        allow_credentials=True,
        allow_methods=["*"],
        allow_headers=["*"],
    )
    bearer = HTTPBearer(auto_error=False)
    passwords = PasswordHash.recommended()
    dummy_hash = passwords.hash("dummy-account-password")
    prefix = "/api/v1"

    @app.exception_handler(RequestValidationError)
    async def invalid_request(request, error):
        return JSONResponse(status_code=422, content={"detail": "Dữ liệu nhập chưa hợp lệ."})

    def session():
        with Session(engine) as db:
            yield db

    def authenticated(
        credentials: HTTPAuthorizationCredentials | None = Depends(bearer),
        db: Session = Depends(session),
    ) -> LoginSession:
        denied = HTTPException(401, "Phiên đã hết hạn.", headers={"WWW-Authenticate": "Bearer"})
        if credentials is None:
            raise denied
        try:
            claims = jwt.decode(
                credentials.credentials, secret, algorithms=["HS256"],
                audience="ecowatt-rebuild", options={"require": ["exp", "sub", "sid"]},
            )
        except jwt.InvalidTokenError:
            raise denied from None
        login = db.get(LoginSession, claims["sid"])
        if login is None or login.account_id != claims["sub"]:
            raise denied
        account = db.get(Account, login.account_id)
        if account is None or not account.is_active:
            raise denied
        return login

    @app.get(prefix + "/health")
    def health(db: Session = Depends(session)):
        db.execute(text("SELECT 1"))
        return {"status": "ok"}

    @app.post(prefix + "/auth/register", status_code=201, response_model=Profile)
    def register(data: Registration, db: Session = Depends(session)):
        account = Account(name=data.name.strip(), email=data.email.lower(), password_hash=passwords.hash(data.password),
                          region=data.region)
        db.add(account)
        try:
            db.commit()
        except IntegrityError:
            db.rollback()
            raise HTTPException(409, "Email đã được đăng ký.") from None
        return account

    @app.post(prefix + "/auth/login", response_model=SignIn)
    def login(data: Credentials, db: Session = Depends(session)):
        account = db.scalar(select(Account).where(Account.email == data.email.lower()))
        checked_hash = account.password_hash if account else dummy_hash
        valid = passwords.verify(data.password, checked_hash)
        if not valid or account is None:
            raise HTTPException(401, "Email hoặc mật khẩu chưa đúng.")
        if not account.is_active:
            raise HTTPException(403, "Tài khoản đã bị khóa.")
        # Serialize session creation with password changes without holding a lock during password verification.
        db.refresh(account, with_for_update=True)
        if account.password_hash != checked_hash:
            raise HTTPException(401, "Email hoặc mật khẩu chưa đúng.")
        expires = datetime.now(timezone.utc) + timedelta(hours=12)
        logged_in = LoginSession(account_id=account.id, expires_at=expires)
        db.add(logged_in)
        db.flush()
        token = jwt.encode(
            {"sub": account.id, "sid": logged_in.id, "aud": "ecowatt-rebuild", "exp": expires},
            secret, algorithm="HS256",
        )
        db.commit()
        return SignIn(access_token=token, user=Profile.model_validate(account))

    @app.get(prefix + "/auth/me", response_model=Profile)
    def me(login: LoginSession = Depends(authenticated), db: Session = Depends(session)):
        return db.get(Account, login.account_id)

    @app.patch(prefix + "/auth/me", response_model=Profile)
    def update_me(data: ProfileUpdate, login: LoginSession = Depends(authenticated), db: Session = Depends(session)):
        account = db.get(Account, login.account_id)
        account.name = data.name
        if "region" in data.model_fields_set:
            account.region = data.region
        db.commit()
        return account

    @app.post(prefix + "/auth/change-password", status_code=204)
    def change_password(data: PasswordChange, login: LoginSession = Depends(authenticated), db: Session = Depends(session)):
        account = db.get(Account, login.account_id, with_for_update=True)
        if db.scalar(select(LoginSession.id).where(LoginSession.id == login.id)) is None:
            raise HTTPException(401, "Phiên đã hết hạn.")
        if not passwords.verify(data.current_password, account.password_hash):
            raise HTTPException(400, "Mật khẩu hiện tại chưa đúng.")
        if data.new_password == data.current_password:
            raise HTTPException(400, "Mật khẩu mới cần khác mật khẩu hiện tại.")
        account.password_hash = passwords.hash(data.new_password)
        db.execute(delete(LoginSession).where(LoginSession.account_id == account.id))
        db.commit()
        return Response(status_code=204)

    @app.post(prefix + "/auth/logout", status_code=204)
    def logout(login: LoginSession = Depends(authenticated), db: Session = Depends(session)):
        db.delete(login)
        db.commit()
        return Response(status_code=204)

    def owned(db: Session, account_id: str, device_id: str, *, include_archived=False, lock=False):
        statement = select(Device).where(Device.id == device_id, Device.account_id == account_id)
        if not include_archived:
            statement = statement.where(Device.archived.is_(False))
        if lock:
            statement = statement.with_for_update()
        row = db.scalar(statement)
        if row is None:
            raise HTTPException(404, "Không tìm thấy thiết bị.")
        return row

    @app.get(prefix + "/devices", response_model=list[DeviceView])
    def devices(login: LoginSession = Depends(authenticated), db: Session = Depends(session)):
        rows = db.scalars(select(Device).where(
            Device.account_id == login.account_id, Device.archived.is_(False),
        ).order_by(Device.name, Device.id))
        return [device_view(row) for row in rows]

    @app.post(prefix + "/devices", status_code=201, response_model=DeviceView)
    def add_device(data: DeviceInput, login: LoginSession = Depends(authenticated), db: Session = Depends(session)):
        row = Device(account_id=login.account_id, **data.model_dump())
        db.add(row)
        db.commit()
        return device_view(row)

    @app.put(prefix + "/devices/{device_id}", response_model=DeviceView)
    def update_device(device_id: str, data: DeviceInput, login: LoginSession = Depends(authenticated), db: Session = Depends(session)):
        row = owned(db, login.account_id, device_id, lock=True)
        changes = data.model_dump()
        if "power_source" not in data.model_fields_set and data.watts == row.watts:
            changes.pop("power_source")
        if "preferred_period" not in data.model_fields_set:
            changes.pop("preferred_period")
        for key, value in changes.items():
            setattr(row, key, value)
        db.commit()
        return device_view(row)

    @app.delete(prefix + "/devices/{device_id}", status_code=204)
    def delete_device(device_id: str, login: LoginSession = Depends(authenticated), db: Session = Depends(session)):
        owned(db, login.account_id, device_id, lock=True).archived = True
        db.commit()
        return Response(status_code=204)

    app.include_router(energy_router(session, authenticated, owned))
    app.include_router(bills_router(session, authenticated))
    app.include_router(notifications_router(session, authenticated))
    app.include_router(ai_router(authenticated))
    app.include_router(admin_router(session, authenticated))

    admin_index = Path(__file__).with_name("admin_ui") / "index.html"

    @app.get("/admin", response_class=HTMLResponse, include_in_schema=False)
    @app.get("/admin/", response_class=HTMLResponse, include_in_schema=False)
    def admin_ui():
        if not admin_index.is_file():
            raise HTTPException(404, "Giao diện quản trị chưa sẵn sàng.")
        return HTMLResponse(admin_index.read_text(encoding="utf-8"))

    return app
