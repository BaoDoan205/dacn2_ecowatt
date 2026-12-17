from datetime import date
from decimal import Decimal
import os
from pathlib import Path

from alembic import command
from alembic.config import Config
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, select
from sqlalchemy.orm import Session

from main import create_app
from models import Account


def test_admin_endpoints_and_ui_isolation(tmp_path, monkeypatch):
    url = os.getenv("ECOWATT_REBUILD_TEST_URL") or "sqlite:///" + (tmp_path / "admin_test.db").as_posix()
    secret = "test-only-ecowatt-rebuild-signing-key"
    monkeypatch.setenv("DATABASE_URL", url)
    monkeypatch.setenv("JWT_SECRET", secret)
    command.upgrade(Config(str(Path(__file__).with_name("alembic.ini"))), "head")

    client = TestClient(create_app(url, secret))
    base = "/api/v1"

    # Web Admin UI is served at /admin without affecting /api/v1
    ui_res = client.get("/admin")
    assert ui_res.status_code == 200
    assert "EcoWatt AI Admin" in ui_res.text

    def register_and_login(email, name="User"):
        creds = {"email": email, "password": "sample-password"}
        reg = client.post(base + "/auth/register", json={"name": name, "region": "north", **creds})
        assert reg.status_code == 201
        res = client.post(base + "/auth/login", json=creds)
        assert res.status_code == 200
        return res.json()["user"]["id"], {"Authorization": "Bearer " + res.json()["access_token"]}

    admin_id, admin_headers = register_and_login("admin@example.com", "Admin")
    user_id, user_headers = register_and_login("user@example.com", "Normal User")

    # Unauthenticated and normal user are blocked from admin endpoints
    assert client.get(base + "/admin/overview").status_code == 401
    assert client.get(base + "/admin/overview", headers=user_headers).status_code == 403

    # Promote admin@example.com in DB
    engine = create_engine(url)
    with Session(engine) as db:
        acc = db.scalar(select(Account).where(Account.id == admin_id))
        acc.role = "admin"
        db.commit()

    # Overview works for admin
    overview = client.get(base + "/admin/overview", headers=admin_headers)
    assert overview.status_code == 200
    ov = overview.json()
    assert ov["db_ok"] is True
    assert ov["accounts_total"] == 2
    assert ov["accounts_admin"] == 1
    assert ov["tariff_source"] == "default"

    # Cannot self-demote or self-deactivate
    assert client.patch(
        f"{base}/admin/accounts/{admin_id}", json={"role": "user"}, headers=admin_headers
    ).status_code == 400
    assert client.patch(
        f"{base}/admin/accounts/{admin_id}", json={"is_active": False}, headers=admin_headers
    ).status_code == 400

    # List & filter accounts
    listed = client.get(base + "/admin/accounts?q=user@", headers=admin_headers)
    assert listed.status_code == 200
    assert len(listed.json()) == 1
    assert listed.json()[0]["email"] == "user@example.com"

    # Lock user -> existing session invalidated, login blocked -> unlock -> login works
    lock_res = client.patch(
        f"{base}/admin/accounts/{user_id}", json={"is_active": False}, headers=admin_headers
    )
    assert lock_res.status_code == 200
    assert lock_res.json()["is_active"] is False
    assert client.get(base + "/auth/me", headers=user_headers).status_code == 401
    assert client.post(
        base + "/auth/login", json={"email": "user@example.com", "password": "sample-password"}
    ).status_code == 403

    unlock_res = client.patch(
        f"{base}/admin/accounts/{user_id}", json={"is_active": True}, headers=admin_headers
    )
    assert unlock_res.status_code == 200
    relogin = client.post(
        base + "/auth/login", json={"email": "user@example.com", "password": "sample-password"}
    )
    assert relogin.status_code == 200
    user_headers = {"Authorization": "Bearer " + relogin.json()["access_token"]}

    # Sessions listing & revocation
    sessions = client.get(base + "/admin/sessions", headers=admin_headers)
    assert sessions.status_code == 200
    assert len(sessions.json()) >= 2
    revoked = client.post(f"{base}/admin/accounts/{user_id}/revoke-sessions", headers=admin_headers)
    assert revoked.status_code == 200
    assert revoked.json()["revoked"] >= 1
    assert client.get(base + "/auth/me", headers=user_headers).status_code == 401

    # Tariff update & verification against /energy/tariff-estimate
    new_tariff = {
        "decision": "9999/QĐ-TEST",
        "effective_from": date(2026, 12, 1).isoformat(),
        "tiers": [
            {"upper": 100, "rate_vnd": 2000},
            {"upper": None, "rate_vnd": 3000},
        ],
    }
    put_tariff = client.put(base + "/admin/tariffs", json=new_tariff, headers=admin_headers)
    assert put_tariff.status_code == 200
    assert put_tariff.json()["source"] == "database"

    est = client.post(base + "/energy/tariff-estimate", json={"kwh": "150"}, headers=admin_headers)
    assert est.status_code == 200
    assert est.json()["decision"] == "9999/QĐ-TEST"
    assert Decimal(est.json()["subtotal_vnd"]) == Decimal("350000")

    # Devices, Bills, AI status, Audit logs
    assert client.get(base + "/admin/devices", headers=admin_headers).status_code == 200
    assert client.get(base + "/admin/bills", headers=admin_headers).status_code == 200
    ai_st = client.get(base + "/admin/ai-status", headers=admin_headers)
    assert ai_st.status_code == 200
    assert "appliance_model" in ai_st.json()
    audits = client.get(base + "/admin/audit-logs", headers=admin_headers)
    assert audits.status_code == 200
    assert len(audits.json()) >= 4
