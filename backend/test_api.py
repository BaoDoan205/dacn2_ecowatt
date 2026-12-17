from datetime import date, timedelta
from decimal import Decimal
from io import BytesIO
import os
from pathlib import Path

from alembic import command
from alembic.config import Config
from fastapi.testclient import TestClient
from PIL import Image
from sqlalchemy import create_engine, text

from forecast_model import BASELINE_METHOD, METHOD
from main import create_app


def test_account_and_device_flow(tmp_path, monkeypatch):
    monkeypatch.setattr("ai.vietnam_today", lambda: date(2026, 11, 10))
    url = os.getenv("ECOWATT_REBUILD_TEST_URL") or "sqlite:///" + (tmp_path / "test.db").as_posix()
    secret = "test-only-ecowatt-rebuild-signing-key"
    monkeypatch.setenv("DATABASE_URL", url)
    monkeypatch.setenv("JWT_SECRET", secret)
    command.upgrade(Config(str(Path(__file__).with_name("alembic.ini"))), "head")
    client = TestClient(create_app(url, secret))
    base = "/api/v1"
    assert client.get(base + "/health").status_code == 200
    assert client.get(base + "/devices").status_code == 401
    tariff = base + "/energy/tariff-estimate"
    assert client.post(tariff, json={"kwh": "250"}).status_code == 401

    def sign_in(email):
        credentials = {"email": email, "password": "sample-password"}
        region = "north" if email == "owner@example.com" else None
        registration = client.post(base + "/auth/register", json={"name": "Lan", "region": region, **credentials})
        assert registration.status_code == 201
        assert registration.json()["region"] == region
        assert "password_hash" not in registration.json()
        result = client.post(base + "/auth/login", json=credentials)
        assert result.status_code == 200
        return {"Authorization": "Bearer " + result.json()["access_token"]}

    owner = sign_in("owner@example.com")
    other = sign_in("other@example.com")
    ai = base + "/ai"
    text_from_bill = {"text": "Kỳ hóa đơn: 10/2026\nHạn thanh toán: 14/11/2026\nĐiện năng tiêu thụ (kWh): 125,5\nTổng cộng tiền thanh toán (đ):\n301.250\nThuế GTGT: 24.000"}
    assert client.post(ai + "/parse-bill", json=text_from_bill).status_code == 401
    parsed = client.post(ai + "/parse-bill", json=text_from_bill, headers=owner)
    assert parsed.json() == {"period": "2026-10-01", "due_on": "2026-11-14", "kwh": "125.5", "amount_vnd": 301250}
    conflicting = client.post(ai + "/parse-bill", json={"text": "Tổng thanh toán: 90.000\nTổng thanh toán: 99.000\nHạn thanh toán: 31/02/2026"}, headers=owner)
    assert all(value is None for value in conflicting.json().values())
    assert client.get(base + "/bills", headers=owner).json() == []
    suggest = client.post(ai + "/suggest-appliance-from-label", json={"text": "ĐIỀU HÒA 1.200W"}, headers=owner)
    assert suggest.json() == {"category": "ac", "method": "label_keywords_v1", "score": None}
    ambiguous = client.post(ai + "/suggest-appliance-from-label", json={"text": "Điều hòa / Máy giặt"}, headers=owner)
    assert ambiguous.json()["category"] is None
    recognize = ai + "/recognize-appliance"
    assert client.post(recognize, content=b"image").status_code == 401
    assert client.post(recognize, content=b"not an image", headers=owner).status_code == 422
    assert client.post(recognize, content=b"x" * (5 * 1024 * 1024 + 1), headers=owner).status_code == 413
    image = BytesIO()
    Image.new("RGB", (96, 96), "white").save(image, format="PNG")
    result = client.post(recognize, content=image.getvalue(), headers=owner)
    assert result.status_code == 200
    assert result.json() == {"category": None, "method": "ecowatt-mobilenetv2-appliances-v1", "score": None}
    for consumption, expected in [(0, 0), (100, 190100), (200, 419000), (250, 563700),
                                  (400, 997800), (700, 2034600), ("700.5", 2036522)]:
        estimate = client.post(tariff, json={"kwh": consumption}, headers=owner)
        assert estimate.status_code == 200
        result = estimate.json()
        assert Decimal(result["subtotal_vnd"]) == expected
        assert sum(Decimal(tier["kwh"]) for tier in result["tiers"]) == Decimal(consumption)
        assert result["effective_from"] == "2026-11-01"
    assert client.post(tariff, json={"kwh": "-1"}, headers=owner).status_code == 422
    assert client.post(tariff, json={"kwh": "0.0000001"}, headers=owner).status_code == 422
    data = {
        "name": "Quạt", "room": "Phòng ngủ", "category": "fan",
        "watts": "75", "minutes": 120, "inverter": True,
    }
    response = client.post(base + "/devices", json=data, headers=owner)
    assert response.status_code == 201
    assert Decimal(response.json()["daily_kwh"]) == Decimal("0.15")
    assert response.json()["preferred_period"] is None
    detail = base + "/devices/" + response.json()["id"]
    scenarios = base + "/energy/savings-scenarios"
    scenario_input = {
        "device_id": response.json()["id"], "days": 30,
        "first_reduction_minutes": 30, "second_reduction_minutes": 180,
    }
    assert client.post(scenarios, json=scenario_input).status_code == 401
    assert client.post(scenarios, json=scenario_input, headers=other).status_code == 404
    assert client.post(scenarios, json={**scenario_input, "days": 10}, headers=owner).status_code == 422
    assert client.post(scenarios, json={**scenario_input, "second_reduction_minutes": 30}, headers=owner).status_code == 422
    planned = client.post(scenarios, json=scenario_input, headers=owner)
    assert planned.status_code == 200
    comparison = planned.json()
    assert comparison["basis"] == "planned" and comparison["recorded_days"] == 0
    assert [Decimal(option["total_kwh"]) for option in comparison["scenarios"]] == [
        Decimal("4.5"), Decimal("3.375"), Decimal(0),
    ]
    assert comparison["rate_vnd"] is None
    assert all(option["cost_vnd"] is None and option["saved_vnd"] is None for option in comparison["scenarios"])
    goals = base + "/energy/savings-goal"
    goal_data = {"days": 30, "target_kwh": "0.06",
                 "devices": [{"device_id": response.json()["id"], "max_reduction_minutes": 30}]}
    assert client.post(goals, json=goal_data).status_code == 401
    assert client.post(goals, json=goal_data, headers=other).status_code == 404
    assert client.post(goals, json={**goal_data, "target_kwh": "0.001"}, headers=owner).status_code == 422
    assert client.post(goals, json={**goal_data, "devices": goal_data["devices"] * 2}, headers=owner).status_code == 422
    goal = client.post(goals, json=goal_data, headers=owner).json()
    assert goal["status"] == "reached" and goal["saved_vnd"] is None and goal["forecast_total_kwh"] is None
    assert goal["actions"][0]["basis"] == "planned" and goal["actions"][0]["reduction_minutes"] == 2
    assert Decimal(goal["saved_kwh"]) == Decimal("0.075")
    below = client.post(goals, json={**goal_data, "target_kwh": "10"}, headers=owner).json()
    assert below["status"] == "below_target" and below["actions"][0]["reduction_minutes"] == 30
    assert Decimal(below["max_savings_kwh"]) == Decimal(below["saved_kwh"]) == Decimal("1.125")
    assert Decimal(below["shortfall_kwh"]) == Decimal("8.875")
    assert client.get(base + "/devices", headers=other).json() == []
    assert client.put(detail, json={**data, "preferred_period": "evening"}, headers=other).status_code == 404
    assert client.delete(detail, headers=other).status_code == 404
    assert client.put(detail, json={**data, "minutes": 1441}, headers=owner).status_code == 422
    assert client.put(detail, json={**data, "preferred_period": "unknown"}, headers=owner).status_code == 422
    scheduled = client.put(detail, json={**data, "preferred_period": "evening"}, headers=owner)
    assert scheduled.status_code == 200
    assert scheduled.json()["preferred_period"] == "evening"
    assert client.get(base + "/devices", headers=owner).json()[0]["preferred_period"] == "evening"
    updated = client.put(detail, json={**data, "minutes": None}, headers=owner)
    assert updated.json()["daily_kwh"] is None
    assert updated.json()["preferred_period"] == "evening"
    assert client.post(scenarios, json=scenario_input, headers=owner).status_code == 422
    missing = client.post(goals, json=goal_data, headers=owner).json()
    assert missing["status"] == "insufficient_data" and missing["actions"] == []
    assert missing["unavailable_devices"][0]["reason"] == "insufficient_data"
    cleared = client.put(detail, json={**data, "preferred_period": None}, headers=owner)
    assert cleared.json()["preferred_period"] is None
    assert client.delete(detail, headers=owner).status_code == 204
    assert client.post(goals, json=goal_data, headers=owner).status_code == 404
    assert client.post(base + "/auth/logout", headers=owner).status_code == 204
    assert client.get(base + "/auth/me", headers=owner).status_code == 401

    profile = base + "/auth/me"
    change = base + "/auth/change-password"
    credentials = {"email": "owner@example.com", "password": "sample-password"}

    def owner_session():
        response = client.post(base + "/auth/login", json=credentials)
        assert response.status_code == 200
        return {"Authorization": "Bearer " + response.json()["access_token"]}

    owner = owner_session()
    second_session = owner_session()
    assert client.patch(profile, json={"name": "Lan mới"}).status_code == 401
    assert client.patch(profile, json={"name": "  "}, headers=owner).status_code == 422
    assert client.patch(profile, json={"name": "Lan", "email": "new@example.com"}, headers=owner).status_code == 422
    assert client.patch(profile, json={"name": "Lan", "region": "west"}, headers=owner).status_code == 422
    updated = client.patch(profile, json={"name": "  Lan mới  "}, headers=owner)
    assert updated.status_code == 200
    assert set(updated.json()) == {"id", "name", "email", "region"}
    assert updated.json()["region"] == "north"
    assert client.patch(profile, json={"name": "Lan mới", "region": "central"}, headers=owner).json()["region"] == "central"
    assert client.patch(profile, json={"name": "Lan mới", "region": None}, headers=owner).json()["region"] is None
    assert client.get(profile, headers=second_session).json()["name"] == "Lan mới"
    assert client.get(profile, headers=other).json()["name"] == "Lan"

    passwords = {"current_password": "sample-password", "new_password": "new-sample-password"}
    assert client.post(change, json=passwords).status_code == 401
    assert client.post(change, json={**passwords, "current_password": "wrong-password"}, headers=owner).status_code == 400
    assert client.post(change, json={**passwords, "new_password": "sample-password"}, headers=owner).status_code == 400
    assert client.get(profile, headers=second_session).status_code == 200
    assert client.post(change, json=passwords, headers=owner).status_code == 204
    assert client.get(profile, headers=owner).status_code == 401
    assert client.get(profile, headers=second_session).status_code == 401
    assert client.get(profile, headers=other).status_code == 200
    assert client.post(base + "/auth/login", json=credentials).status_code == 401
    assert client.post(base + "/auth/login", json={**credentials, "password": passwords["new_password"]}).status_code == 200


def test_usage_migrates_existing_accounts_and_preserves_history(tmp_path, monkeypatch):
    today = date(2026, 11, 3)
    monkeypatch.setattr("energy.vietnam_today", lambda: today)
    monkeypatch.setattr("bills.vietnam_today", lambda: today)
    monkeypatch.setattr("notifications.vietnam_today", lambda: today)
    url = os.getenv("ECOWATT_REBUILD_TEST_URL") or "sqlite:///" + (tmp_path / "usage.db").as_posix()
    secret = "test-only-ecowatt-rebuild-signing-key"
    monkeypatch.setenv("DATABASE_URL", url)
    monkeypatch.setenv("JWT_SECRET", secret)
    config = Config(str(Path(__file__).with_name("alembic.ini")))
    if not os.getenv("ECOWATT_REBUILD_TEST_URL"):
        command.upgrade(config, "0001_core")
        engine = create_engine(url)
        with engine.begin() as db:
            db.execute(text(
                "INSERT INTO accounts (id, email, name, password_hash) "
                "VALUES ('existing', 'existing@example.com', 'Lan', 'legacy-hash')"
            ))
            db.execute(text(
                "INSERT INTO devices (id, account_id, name, category, room, watts, minutes, inverter) "
                "VALUES ('old-fan', 'existing', 'Quạt cũ', 'fan', 'Bếp', 75, 60, false)"
            ))
        command.upgrade(config, "head")
        with engine.connect() as db:
            assert db.scalar(text("SELECT rate_vnd FROM accounts WHERE id = 'existing'")) is None
            assert db.scalar(text("SELECT monthly_budget_vnd FROM accounts WHERE id = 'existing'")) is None
            assert db.scalar(text("SELECT region FROM accounts WHERE id = 'existing'")) is None
            assert db.scalar(text("SELECT bill_alerts FROM accounts WHERE id = 'existing'"))
            assert not db.scalar(text("SELECT archived FROM devices WHERE id = 'old-fan'"))
            assert db.scalar(text("SELECT preferred_period FROM devices WHERE id = 'old-fan'")) is None
        engine.dispose()

    client = TestClient(create_app(url, secret))
    base = "/api/v1"

    def account(email):
        credentials = {"email": email, "password": "sample-password"}
        assert client.post(base + "/auth/register", json={"name": "Lan", **credentials}).status_code == 201
        token = client.post(base + "/auth/login", json=credentials).json()["access_token"]
        return {"Authorization": "Bearer " + token}

    owner = account("usage-owner@example.com")
    stranger = account("usage-stranger@example.com")
    device = {"name": "Quạt", "category": "fan", "room": "Phòng ngủ", "watts": "75"}
    created = client.post(base + "/devices", json={**device, "power_source": "ocr_confirmed"}, headers=owner).json()
    assert created["power_source"] == "ocr_confirmed"
    detail = base + "/devices/" + created["id"]
    assert client.put(detail, json=device, headers=owner).json()["power_source"] == "ocr_confirmed"
    path = f"{detail}/usage/{today}"
    summary = base + "/energy/summary"
    budget = base + "/settings/budget"
    assert client.get(summary, headers=owner).json()["today_kwh"] is None
    empty_prediction = client.get(base + "/forecasts", headers=owner).json()
    assert empty_prediction["total_kwh"] is None and empty_prediction["categories"] == []
    assert client.get(budget).status_code == 401
    assert client.put(budget, json={"limit_vnd": True}, headers=owner).status_code == 422
    assert client.put(budget, json={"limit_vnd": 0}, headers=owner).status_code == 422
    assert client.put(budget, json={"limit_vnd": 1100}, headers=owner).json()["status"] == "no_rate"
    assert client.get(budget, headers=stranger).json()["limit_vnd"] is None
    assert client.put(base + "/settings/rate", json={"rate_vnd": "2500"}, headers=owner).status_code == 200
    assert client.get(budget, headers=owner).json()["status"] == "no_usage"
    assert client.put(path, json={"minutes": 120}, headers=stranger).status_code == 404
    assert client.get(detail + "/usage", headers=stranger).status_code == 404
    assert client.put(f"{detail}/usage/{today + timedelta(days=1)}", json={"minutes": 10}, headers=owner).status_code == 422
    assert client.put(path, json={"minutes": True}, headers=owner).status_code == 422
    assert client.put(path, json={"minutes": 120}, headers=owner).status_code == 200
    assert client.put(detail, json={**device, "watts": "100"}, headers=owner).json()["power_source"] == "manual"
    edited = client.put(path, json={"minutes": 60}, headers=owner).json()
    assert Decimal(edited["watts"]) == Decimal("75")
    assert Decimal(edited["kwh"]) == Decimal("0.075")
    assert len(client.get(detail + "/usage", headers=owner).json()) == 1
    for days_ago, minutes in [(1, 60), (2, 120), (3, 0)]:
        historical_day = today - timedelta(days=days_ago)
        assert client.put(f"{detail}/usage/{historical_day}", json={"minutes": minutes}, headers=owner).status_code == 200
    scenario_input = {
        "device_id": created["id"], "days": 30,
        "first_reduction_minutes": 30, "second_reduction_minutes": 60,
    }
    scenarios = base + "/energy/savings-scenarios"
    comparison = client.post(scenarios, json=scenario_input, headers=owner)
    assert comparison.status_code == 200
    result = comparison.json()
    assert result["basis"] == "history" and result["recorded_days"] == 3
    assert [(item["reduction_minutes"], Decimal(item["total_kwh"]),
             Decimal(item["saved_kwh"]), Decimal(item["cost_vnd"]), Decimal(item["saved_vnd"]))
            for item in result["scenarios"]] == [
        (0, 3, 0, 7500, 0),
        (30, 2, 1, 5000, 2500),
        (60, 1, 2, 2500, 5000),
    ]
    report = client.get(summary, headers=owner).json()
    assert len(report["series"]) == 7
    assert report["series"][0]["kwh"] is None
    assert Decimal(report["series"][-4]["kwh"]) == 0
    assert Decimal(report["today_cost_vnd"]) == Decimal("187.50")
    assert client.get(summary, headers=stranger).json()["today_kwh"] is None
    prediction = client.get(base + "/forecasts?days=30", headers=owner).json()
    assert prediction["method"] == BASELINE_METHOD
    assert prediction["model_recorded_days"] is None
    assert prediction["recorded_days"] == 3
    assert len(prediction["projected"]) == 30
    assert Decimal(prediction["total_kwh"]) == 3
    assert prediction["categories"][0]["category"] == "fan"
    assert Decimal(prediction["categories"][0]["total_kwh"]) == 3
    actual = client.get(budget, headers=owner).json()
    assert actual["month"] == "2026-11-01" and actual["recorded_days"] == 3
    assert actual["status"] == "near_limit" and Decimal(actual["estimated_cost_vnd"]) == Decimal("937.50")
    assert Decimal(actual["recorded_kwh"]) == Decimal("0.375")
    assert client.put(budget, json={"limit_vnd": 900}, headers=owner).json()["status"] == "reached"
    assert client.put(budget, json={"limit_vnd": None}, headers=owner).json()["status"] == "unconfigured"
    recommendations = base + "/recommendations"
    items = client.get(recommendations, headers=owner).json()
    assert len(items) == 1
    assert Decimal(items[0]["daily_saving_kwh"]) == Decimal(1) / 30
    status = f"{recommendations}/{created['id']}/status"
    assert client.put(status, json={"applied": True}, headers=stranger).status_code == 404
    assert client.put(status, json={"applied": True}, headers=owner).status_code == 200
    assert client.get(recommendations, headers=owner).json()[0]["applied"]
    assert client.delete(detail, headers=owner).status_code == 204
    assert client.post(scenarios, json=scenario_input, headers=owner).status_code == 404
    assert client.get(base + "/devices", headers=owner).json() == []
    assert client.get(summary, headers=owner).json()["top_devices"][0]["archived"]
    assert len(client.get(detail + "/usage", headers=owner).json()) == 4
    assert client.put(path, json={"minutes": 90}, headers=owner).status_code == 404
    assert client.get(recommendations, headers=owner).json() == []

    ac = client.post(base + "/devices", json={**device, "category": "ac", "watts": "1000"}, headers=owner).json()
    october = today - timedelta(days=3)
    assert client.put(f"{base}/devices/{ac['id']}/usage/{october}", json={"minutes": 60}, headers=owner).status_code == 200
    prediction = client.get(base + "/forecasts?days=30", headers=owner).json()
    assert [(item["category"], item["recorded_days"], Decimal(item["total_kwh"])) for item in prediction["categories"]] == [
        ("ac", 1, Decimal(10)), ("fan", 3, Decimal(3)),
    ]
    assert Decimal(prediction["total_kwh"]).quantize(Decimal("0.000001")) == 13
    assert Decimal(client.get(budget, headers=owner).json()["estimated_cost_vnd"]) == Decimal("937.50")
    assert client.get(base + "/forecasts", headers=stranger).json()["categories"] == []

    older = today - timedelta(days=10)
    assert client.put(f"{base}/devices/{ac['id']}/usage/{older}", json={"minutes": 60}, headers=owner).status_code == 200
    history = base + "/energy/history"
    assert client.get(history).status_code == 401
    assert client.get(history, params={"period": "365d"}, headers=owner).status_code == 422
    week = client.get(history, headers=owner).json()
    assert week["period"] == "7d" and len(week["series"]) == 7
    assert week["recorded_days"] == 4 and Decimal(week["total_kwh"]) == Decimal("1.375")
    last_30 = client.get(history, params={"period": "30d"}, headers=owner).json()
    assert last_30["start"] == "2026-10-05" and last_30["end"] == "2026-11-03"
    assert len(last_30["series"]) == 30 and last_30["recorded_days"] == 5
    assert Decimal(last_30["total_kwh"]) == Decimal("2.375")
    assert Decimal(last_30["average_daily_kwh"]) == Decimal("0.475")
    month = client.get(history, params={"period": "month"}, headers=owner).json()
    assert month["start"] == "2026-11-01" and month["recorded_days"] == 3
    assert Decimal(month["estimated_cost_vnd"]) == Decimal("937.50")
    assert last_30["series"][0]["kwh"] is None
    empty = client.get(history, params={"period": "30d"}, headers=stranger).json()
    assert empty["recorded_days"] == 0 and empty["total_kwh"] is None
    assert all(day["kwh"] is None for day in empty["series"])

    bills = base + "/bills"
    record = {
        "period": today.replace(day=1).isoformat(), "due_on": today.isoformat(),
        "kwh": "120.50", "amount_vnd": 301250,
    }
    response = client.post(bills, headers=owner, json=record)
    assert response.status_code == 201
    bill = response.json()
    assert bill["status"] == "due_soon" and bill["source"] == "manual"
    assert client.post(bills, headers=owner, json=record).status_code == 409
    assert client.get(bills, headers=stranger).json() == []
    bill_url = f"{bills}/{bill['id']}"
    assert client.get(bill_url, headers=stranger).status_code == 404
    assert client.put(bill_url, headers=stranger, json=record).status_code == 404
    assert client.delete(bill_url, headers=stranger).status_code == 404

    inbox = base + "/notifications"
    assert client.get(inbox).status_code == 401
    assert client.put(budget, json={"limit_vnd": 1100}, headers=owner).status_code == 200
    alerts = client.get(inbox, headers=owner).json()
    assert alerts["preferences"] == {"bill_alerts": True, "budget_alerts": True}
    assert [item["kind"] for item in alerts["items"]] == ["bill_due", "budget_near"]
    bill_read = f"{inbox}/{alerts['items'][0]['id']}/read"
    assert client.patch(bill_read, headers=stranger).status_code == 404
    assert client.patch(bill_read, headers=owner).status_code == 204
    assert client.patch(bill_read, headers=owner).status_code == 204
    assert client.get(inbox, headers=owner).json()["items"][0]["read"]
    changed = client.put(bill_url, headers=owner, json={**record, "due_on": "2026-11-02", "amount_vnd": 321000})
    assert changed.status_code == 200 and changed.json()["status"] == "overdue"
    refreshed = client.get(inbox, headers=owner).json()["items"][0]
    assert refreshed["kind"] == "bill_overdue" and not refreshed["read"]
    assert Decimal(refreshed["amount_vnd"]) == 321000
    assert client.put(inbox + "/preferences", headers=owner, json={"bill_alerts": False, "budget_alerts": True}).status_code == 200
    assert [item["kind"] for item in client.get(inbox, headers=owner).json()["items"]] == ["budget_near"]
    assert client.get(inbox, headers=stranger).json()["items"] == []
    assert client.put(inbox + "/preferences", headers=owner, json={"bill_alerts": True, "budget_alerts": False}).status_code == 200
    payment = bill_url + "/payment"
    assert client.patch(payment, headers=stranger, json={"paid": True}).status_code == 404
    assert client.patch(payment, headers=owner, json={"paid": True}).json()["status"] == "paid"
    assert client.get(inbox, headers=owner).json()["items"] == []
    assert client.delete(bill_url, headers=owner).status_code == 204
    assert client.get(bill_url, headers=owner).status_code == 404

    for lag in range(1, 29):
        day = today - timedelta(days=lag)
        assert client.put(f"{base}/devices/{ac['id']}/usage/{day}",
                          json={"minutes": 60 + lag % 5 * 10}, headers=owner).status_code == 200
    for horizon in (7, 30):
        response = client.get(base + "/forecasts", params={"days": horizon}, headers=owner)
        assert response.status_code == 200
        forecast = response.json()
        active = horizon == 7
        assert forecast["method"] == (METHOD if active else BASELINE_METHOD)
        assert forecast["model_recorded_days"] == (28 if active else None)
        assert forecast["recorded_days"] == len(forecast["history"]) == 7
        points = forecast["projected"]
        assert [item["day"] for item in points] == [
            (today + timedelta(days=offset)).isoformat() for offset in range(1, horizon + 1)
        ]
        values = [Decimal(item["kwh"]) for item in points]
        assert all(value >= 0 for value in values)
        total = Decimal(forecast["total_kwh"])
        assert abs(total - sum(values)) < Decimal("0.000001")
        assert abs(total - sum(Decimal(row["total_kwh"]) for row in forecast["categories"])) < Decimal("0.000001")
        goal = client.post(base + "/energy/savings-goal", headers=owner, json={
            "days": horizon, "target_kwh": 1000,
            "devices": [{"device_id": ac["id"], "max_reduction_minutes": 1440}],
        }).json()
        assert goal["status"] == "below_target" and goal["forecast_method"] == forecast["method"]
        assert Decimal(goal["forecast_total_kwh"]) == total
        assert 0 < Decimal(goal["saved_kwh"]) <= total
        assert Decimal(goal["saved_vnd"]) > 0
        assert goal["actions"][0]["basis"] == "history"
