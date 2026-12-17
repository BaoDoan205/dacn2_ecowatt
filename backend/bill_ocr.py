from datetime import date
from decimal import Decimal
import re
import unicodedata

from pydantic import BaseModel, ConfigDict, Field


class OcrText(BaseModel):
    model_config = ConfigDict(extra="forbid")
    text: str = Field(min_length=1, max_length=16_000)


class BillDraft(BaseModel):
    period: date | None = None
    due_on: date | None = None
    kwh: Decimal | None = None
    amount_vnd: int | None = None


def plain(value: str) -> str:
    value = unicodedata.normalize("NFKD", value.casefold().replace("đ", "d"))
    return "".join(char for char in value if not unicodedata.combining(char))


def labeled_values(lines: list[str], label: str):
    for index, line in enumerate(lines):
        match = re.search(rf"\b(?:{label})\b", line)
        if match:
            value = line[match.end():].lstrip(" :=")
            value = re.sub(r"^\((?:d|vnd|dong|kwh)\)\s*[:=]?\s*", "", value)
            if value:
                yield value
            elif index + 1 < len(lines):
                yield lines[index + 1]


def unique(values):
    candidates = {value for value in values if value is not None}
    return candidates.pop() if len(candidates) == 1 else None


def calendar_date(year: int, month: int, day: int) -> date | None:
    if not 2000 <= year <= 2100:
        return None
    try:
        return date(year, month, day)
    except ValueError:
        return None


def read_period(value: str) -> date | None:
    match = re.fullmatch(r"(?:(?:\d{1,2}\s+)?thang\s+)?(\d{1,2})(?:\s*/\s*|\s*-\s*|\s+nam\s+)(\d{4})", value)
    return calendar_date(int(match[2]), int(match[1]), 1) if match else None


def read_due(value: str) -> date | None:
    match = re.fullmatch(r"(?:ngay\s+)?(\d{1,2})[/.-](\d{1,2})[/.-](\d{4})", value)
    return calendar_date(int(match[3]), int(match[2]), int(match[1])) if match else None


def read_amount(value: str) -> int | None:
    match = re.fullmatch(r"(\d{1,10}|\d{1,3}(?:[., ]\d{3}){1,3})(?:\s*(?:vnd|d|dong))?", value)
    if not match:
        return None
    digits = re.sub(r"[., ]", "", match[1])
    amount = int(digits)
    return amount if amount <= 1_000_000_000 else None


def read_energy(value: str) -> Decimal | None:
    match = re.fullmatch(r"(?:\(kwh\)\s*[:=]?\s*)?(\d{1,7}(?:[,.]\d{1,2})?)\s*(?:kwh)?", value)
    if not match:
        return None
    energy = Decimal(match[1].replace(",", "."))
    return energy if energy <= 1_000_000 else None


def parse_bill(text: str, today: date) -> BillDraft:
    lines = [" ".join(line.split()) for line in plain(text).splitlines() if line.strip()]
    period = unique(map(read_period, labeled_values(lines, r"ky (?:hoa don|thanh toan|tien dien)")))
    due = unique(map(read_due, labeled_values(lines, r"han thanh toan|thanh toan truoc(?: ngay)?")))
    energy = unique(map(read_energy, labeled_values(lines, r"(?:tong )?(?:dien nang|san luong|dien)(?: dien)? tieu thu")))
    amount = unique(map(read_amount, labeled_values(
        lines, r"tong(?: cong| so)?(?: tien)?(?: phai)? thanh toan|so tien phai thanh toan|tien dien phai thanh toan|tong tien phai tra",
    )))
    if period is not None and period > today:
        period = None
    if due is not None and period is not None and due < period:
        due = None
    return BillDraft(period=period, due_on=due, kwh=energy, amount_vnd=amount)
