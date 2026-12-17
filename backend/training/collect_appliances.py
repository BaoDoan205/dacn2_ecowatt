"""Collect licensed appliance photos with an auditable per-image manifest."""

import argparse
from collections import Counter, defaultdict
from concurrent.futures import ThreadPoolExecutor
import csv
from hashlib import sha256
from html import unescape
from io import BytesIO, TextIOWrapper
import json
from pathlib import Path
from random import Random
import re
from urllib.error import URLError
from urllib.parse import quote, unquote, urlencode, urlsplit
from urllib.request import Request, urlopen

from PIL import Image, ImageOps


OPEN_IMAGES = "https://storage.googleapis.com/openimages"
COMMONS = "https://commons.wikimedia.org"
USER_AGENT = (
    "EcoWattAI/1.0 (https://wikimediafoundation.org/what-we-do/wikimedia-projects/commons/; "
    "academic appliance image study)"
)
FAN_CATEGORIES = (
    "Household_fans", "Pedestal_fans", "Tower_fans", "Wall-mounted_fans", "Box_fans",
    "Desk_fans", "Floor_fans",
)
CLASSES = {
    "Television": "tv", "Refrigerator": "fridge", "Washing machine": "washer",
    "Microwave oven": "other", "Toaster": "other", "Vacuum cleaner": "other",
    "Laptop": "other", "Oven": "other", "Coffee maker": "other",
}
EXCLUDED_LABELS = {"Electric fan", "Ceiling fan", "Mechanical fan"}
APPLIANCES_WITH_BOXES = {"Television", "Refrigerator", "Washing machine"}
MANIFEST_FIELDS = ("id", "category", "file", "source", "author", "author_url", "title", "page", "license")
MAX_DOWNLOAD = 16 * 1024 * 1024
SOURCE_ERRORS = (URLError, OSError, ValueError)


def request(url):
    return urlopen(Request(url, headers={"User-Agent": USER_AGENT}), timeout=12)


def read(url, limit):
    with request(url) as response:
        content = response.read(limit + 1)
    if len(content) > limit:
        raise ValueError("Response exceeds size limit")
    return content


def csv_rows(url):
    with request(url) as response:
        yield from csv.DictReader(TextIOWrapper(response, encoding="utf-8", newline=""))


def open_images_candidates():
    names = read(f"{OPEN_IMAGES}/v7/oidv7-class-descriptions.csv", 2_000_000)
    label_names = dict(csv.reader(names.decode("utf-8").splitlines()))
    by_category = defaultdict(list)
    for split, code in (("validation", "val"), ("test", "test")):
        labels = defaultdict(set)
        for row in csv_rows(f"{OPEN_IMAGES}/v7/oidv7-{code}-annotations-human-imagelabels.csv"):
            name = label_names.get(row["LabelName"])
            if row["Confidence"] == "1" and (name in CLASSES or name in EXCLUDED_LABELS):
                labels[row["ImageID"]].add(CLASSES.get(name, "fan"))
        boxes = defaultdict(set)
        for row in csv_rows(f"{OPEN_IMAGES}/v5/{split}-annotations-bbox.csv"):
            name = label_names.get(row["LabelName"])
            if name not in APPLIANCES_WITH_BOXES or any(
                row[flag] == "1" for flag in ("IsGroupOf", "IsDepiction", "IsInside", "IsTruncated")
            ):
                continue
            left, right, top, bottom = map(float, (row["XMin"], row["XMax"], row["YMin"], row["YMax"]))
            if (right - left) * (bottom - top) >= .10:
                boxes[row["ImageID"]].add(CLASSES[name])
        for image_id, categories in boxes.items():
            labels[image_id].update(categories)
        for row in csv_rows(f"{OPEN_IMAGES}/2018_04/{split}/{split}-images-with-rotation.csv"):
            matches = labels.get(row["ImageID"])
            if not matches or len(matches) != 1 or "fan" in matches:
                continue
            category = next(iter(matches))
            if category != "other" and category not in boxes.get(row["ImageID"], ()):
                continue
            page = row["OriginalLandingURL"]
            if urlsplit(page).hostname != "www.flickr.com" or not row["Author"] or not row["AuthorProfileURL"]:
                continue
            by_category[category].append({
                "id": row["ImageID"], "category": category, "source": "Open Images V7",
                "author": row["Author"], "author_url": row["AuthorProfileURL"],
                "title": row["Title"], "page": page,
                "license": row["License"].replace("http:", "https:").rstrip("/"),
                "download": f"https://open-images-dataset.s3.amazonaws.com/{split}/{row['ImageID']}.jpg",
            })
    return by_category


def allowed_license(url):
    return bool(re.fullmatch(
        r"https://creativecommons\.org/(?:licenses/by(?:-sa)?/[234]\.0(?:/[a-z-]+)?|publicdomain/zero/1\.0)/?",
        url,
    ))


def commons_candidates():
    titles = set()
    for category in FAN_CATEGORIES:
        page = f"{COMMONS}/wiki/Category:{category}"
        try:
            html = read(page, 3_000_000).decode("utf-8")
        except SOURCE_ERRORS as error:
            print(f"Commons {category}: {error}", flush=True)
            continue
        for name in re.findall(r'href="/wiki/(File:[^"#?]+\.(?:jpe?g|png|webp))"', html, flags=re.I):
            titles.add(unquote(unescape(name)).replace("_", " "))

    ordered = sorted(titles)
    Random(82).shuffle(ordered)
    candidates = []
    for start in range(0, len(ordered), 15):
        query = urlencode({
            "action": "query", "format": "json", "prop": "imageinfo", "iiprop": "url|extmetadata",
            "titles": "|".join(ordered[start:start + 15]), "formatversion": "2",
        })
        try:
            result = json.loads(read(f"{COMMONS}/w/api.php?{query}", 5_000_000))
        except SOURCE_ERRORS as error:
            print(f"Commons metadata batch {start // 15 + 1}: {error}", flush=True)
            continue
        for page in result.get("query", {}).get("pages", []):
            if not page.get("imageinfo"):
                continue
            info = page["imageinfo"][0]
            metadata = info["extmetadata"]
            license_url = metadata.get("LicenseUrl", {}).get("value", "").rstrip("/")
            artist = metadata.get("Artist", {}).get("value", "")
            if not allowed_license(license_url) or not artist:
                continue
            author = unescape(re.sub(r"<[^>]*>", "", artist)).strip()
            if not author:
                continue
            author_link = re.search(r'href="([^"]+)"', artist)
            author_url = unescape(author_link[1]) if author_link else ""
            if author_url.startswith("//"):
                author_url = "https:" + author_url
            if author_url.startswith("/"):
                author_url = COMMONS + author_url
            candidates.append({
                "id": "commons-" + str(page["pageid"]), "category": "fan", "source": "Wikimedia Commons",
                "author": author, "author_url": author_url, "title": page["title"][5:],
                "page": info.get("descriptionurl", COMMONS + "/wiki/" + quote(page["title"])),
                "license": license_url, "download": info["url"],
            })
    return candidates


def obtain(record, destination):
    try:
        if record["source"] == "Open Images V7":
            if not allowed_license(record["license"]):
                return None
            html = read(record["page"], 3_000_000).decode("utf-8")
            licenses = set(re.findall(r'"license"\s*:\s*"(https://creativecommons\.org/[^"]+)"', html))
            if record["license"] not in {url.rstrip("/") for url in licenses}:
                return None
        payload = read(record["download"], MAX_DOWNLOAD)
        with Image.open(BytesIO(payload)) as opened:
            if min(opened.size) < 140 or opened.width * opened.height > 40_000_000:
                return None
            photo = ImageOps.exif_transpose(opened).convert("RGB")
            photo.thumbnail((1024, 1024))
            output = BytesIO()
            photo.save(output, format="JPEG", quality=90)
        data = output.getvalue()
        name = sha256(data).hexdigest() + ".jpg"
        (destination / name).write_bytes(data)
    except (URLError, OSError, ValueError, Image.DecompressionBombError):
        return None
    return {field: name if field == "file" else record[field] for field in MANIFEST_FIELDS}


def collect(destination, limit, selected):
    destination.mkdir(parents=True, exist_ok=True)
    manifest = destination / "manifest.csv"
    if manifest.exists():
        raise SystemExit(f"Use a new output directory. Manifest already exists: {manifest}")
    with ThreadPoolExecutor(max_workers=2) as sources:
        open_images = sources.submit(open_images_candidates) if selected - {"fan"} else None
        fans = sources.submit(commons_candidates) if "fan" in selected else None
        candidates = open_images.result() if open_images else {}
        if fans:
            candidates["fan"] = fans.result()
    seen = set()
    counts = Counter()
    with manifest.open("x", encoding="utf-8", newline="") as file:
        writer = csv.DictWriter(file, fieldnames=MANIFEST_FIELDS)
        writer.writeheader()
        for category, rows in sorted(candidates.items()):
            if category not in selected:
                continue
            print(f"{category}: {len(rows)} candidate photos", flush=True)
            Random(82).shuffle(rows)
            with ThreadPoolExecutor(max_workers=1 if category == "fan" else 3) as pool:
                for start in range(0, len(rows), 12):
                    batch = rows[start:start + 12]
                    for record in pool.map(lambda row: obtain(row, destination), batch):
                        if record is None or record["file"] in seen or counts[category] >= limit:
                            continue
                        seen.add(record["file"])
                        counts[category] += 1
                        writer.writerow(record)
                    file.flush()
                    if counts[category] >= limit:
                        break
            print(f"{category}: {counts[category]} verified and downloaded", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path)
    parser.add_argument("--per-class", type=int, default=85)
    parser.add_argument("--categories", nargs="+", choices=("fan", "fridge", "other", "tv", "washer"))
    options = parser.parse_args()
    if options.per_class < 1:
        parser.error("--per-class must be positive")
    collect(options.destination, options.per_class, set(options.categories or ("fan", "fridge", "other", "tv", "washer")))
