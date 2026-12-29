
"""Exercise 3: ingest data from two public REST APIs into PostgreSQL.

1. Open-Meteo: hourly weather forecast for Coimbatore
2. DummyJSON: product catalogue with pagination and nested JSON

Raw JSON is saved first under data/raw/ before transformation.
Run: python api_ingest.py
"""

import json
import time
import datetime as dt
from pathlib import Path

import pandas as pd
import requests
from sqlalchemy import create_engine, text

import config

RAW = Path("data/raw")
TODAY = dt.date.today().isoformat()


def get_json(url, params=None, max_tries=5):
    """GET API data with retry for network errors, 429 and 5xx."""
    wait = 2

    for attempt in range(1, max_tries + 1):
        try:
            resp = requests.get(url, params=params, timeout=20)

        except requests.exceptions.RequestException as e:
            print(f"   network error ({type(e).__name__}), retrying in {wait}s")

        else:
            if resp.status_code == 200:
                return resp.json()

            if resp.status_code == 429 or resp.status_code >= 500:
                wait = int(resp.headers.get("Retry-After", wait))
                print(f"   HTTP {resp.status_code}, waiting {wait}s (attempt {attempt})")

            else:
                resp.raise_for_status()

        time.sleep(wait)
        wait *= 2

    raise RuntimeError(f"Gave up after {max_tries} tries: {url}")


def save_raw(source, name, payload):
    """Save original API response."""
    folder = RAW / source / f"date={TODAY}"
    folder.mkdir(parents=True, exist_ok=True)

    path = folder / name
    path.write_text(json.dumps(payload, indent=1), encoding="utf-8")

    return path


# --------------------------------------------------
# 1. WEATHER DATA
# --------------------------------------------------

def ingest_weather():

    url = "https://api.open-meteo.com/v1/forecast"

    params = {
        "latitude": 11.0168,
        "longitude": 76.9558,
        "timezone": "Asia/Kolkata",
        "hourly": "temperature_2m,precipitation,relative_humidity_2m,wind_speed_10m",
        "forecast_days": 3
    }

    data = get_json(url, params)

    save_raw("open_meteo", "coimbatore_hourly.json", data)

    hourly = data["hourly"]

    df = pd.DataFrame(hourly)

    df["time"] = pd.to_datetime(df["time"])

    df = df.rename(columns={
        "time": "forecast_time",
        "temperature_2m": "temp_c",
        "precipitation": "rain_mm",
        "relative_humidity_2m": "humidity_pct",
        "wind_speed_10m": "wind_kmh"
    })

    df["city"] = "Coimbatore"
    df["ingested_at"] = pd.Timestamp.now()

    print(
        f"weather: {len(df)} hourly rows, "
        f"{df['forecast_time'].min()} to {df['forecast_time'].max()}"
    )

    return df


# --------------------------------------------------
# 2. PRODUCT DATA
# --------------------------------------------------

def ingest_products(page_size=30):

    url = "https://dummyjson.com/products"

    products = []
    skip = 0
    page = 1

    while True:

        data = get_json(url, {"limit": page_size, "skip": skip})

        save_raw("dummyjson", f"products_page_{page:02d}.json", data)

        products.extend(data["products"])

        print(
            f"   page {page}: got {len(data['products'])} "
            f"products ({len(products)}/{data['total']})"
        )

        skip += page_size
        page += 1

        if skip >= data["total"] or not data["products"]:
            break

        time.sleep(0.3)

    # Flatten product data
    prod = pd.json_normalize(products, sep="_")

    keep = [
        "id",
        "title",
        "category",
        "brand",
        "price",
        "discountPercentage",
        "rating",
        "stock",
        "dimensions_width",
        "dimensions_height",
        "dimensions_depth",
        "availabilityStatus"
    ]

    prod = prod[[c for c in keep if c in prod.columns]].rename(
        columns={
            "id": "product_id",
            "discountPercentage": "discount_pct",
            "availabilityStatus": "availability"
        }
    )

    # Extract reviews separately
    reviews = pd.json_normalize(
        products,
        record_path="reviews",
        meta=["id"]
    ).rename(
        columns={
            "id": "product_id",
            "reviewerName": "reviewer",
            "reviewerEmail": "reviewer_email"
        }
    )

    # Remove unnecessary personal information
    if "reviewer_email" in reviews.columns:
        reviews = reviews.drop(columns=["reviewer_email"])

    print(
        f"products: {len(prod)} rows · "
        f"reviews: {len(reviews)} rows"
    )

    return prod, reviews


# --------------------------------------------------
# 3. LOAD DATA INTO POSTGRESQL
# --------------------------------------------------

def load(df, table, engine):

    df.to_sql(
        table,
        engine,
        if_exists="replace",
        index=False
    )

    with engine.connect() as con:

        count = con.execute(
            text(f"SELECT COUNT(*) FROM {table}")
        ).scalar()

        print(f"   loaded {count} rows into {table}")


# --------------------------------------------------
# 4. MAIN PROGRAM
# --------------------------------------------------

if __name__ == "__main__":

    engine = create_engine(config.DB_URL)

    print("1) Open-Meteo weather")

    load(
        ingest_weather(),
        "weather_hourly",
        engine
    )

    print("2) DummyJSON products")

    prod, reviews = ingest_products()

    load(prod, "products", engine)

    load(reviews, "product_reviews", engine)

    print("Done. Raw JSON saved under", RAW.resolve())
