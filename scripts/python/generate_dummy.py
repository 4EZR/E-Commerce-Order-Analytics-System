#!/usr/bin/env python3
"""Generate synthetic CSV data for the screening schema."""

from __future__ import annotations

import argparse
import csv
import os
import random
from datetime import datetime, timedelta
from pathlib import Path
from typing import Iterable, List, Tuple

from faker import Faker

COUNTRIES = [
    ("US", "United States"),
    ("ID", "Indonesia"),
    ("SG", "Singapore"),
    ("DE", "Germany"),
    ("BR", "Brazil"),
]
CATEGORIES = ["Electronics", "Fashion", "Home & Kitchen", "Sports", "Books"]


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Generate dummy CSV data.")
    default_output = os.getenv("DATA_OUTPUT_DIR", "./data/generated")
    parser.add_argument(
        "--mode",
        choices=["small", "large"],
        default="small",
        help="Dataset size mode.",
    )
    parser.add_argument(
        "--output-dir",
        default=default_output,
        help="Directory to write CSV files.",
    )
    parser.add_argument("--seed", type=int, default=None, help="Random seed.")
    parser.add_argument(
        "--start-date",
        default="2024-01-01",
        help="Start date for orders (YYYY-MM-DD).",
    )
    parser.add_argument(
        "--end-date",
        default="2024-12-31",
        help="End date for orders (YYYY-MM-DD).",
    )
    return parser.parse_args()


def random_datetime(start_dt: datetime, end_dt: datetime, skew: float = 1.0) -> datetime:
    total_seconds = int((end_dt - start_dt).total_seconds())
    if total_seconds <= 0:
        return start_dt
    # Slight skew by raising random() to a power.
    ratio = random.random() ** skew
    offset = int(total_seconds * ratio)
    return start_dt + timedelta(seconds=offset)


def weighted_status() -> str:
    roll = random.random()
    if roll < 0.8:
        return "completed"
    if roll < 0.9:
        return "pending"
    return "cancelled"


def skewed_customer_id(customer_count: int) -> int:
    # Pareto-like skew toward smaller IDs for heavy buyers.
    if customer_count <= 1:
        return 1
    value = random.paretovariate(1.2) - 1.0
    scaled = int(value * customer_count * 0.05)
    cid = max(1, min(customer_count, scaled + 1))
    return cid


def ensure_dir(path: Path) -> None:
    path.mkdir(parents=True, exist_ok=True)


def write_countries(output_dir: Path, start_dt: datetime, end_dt: datetime) -> None:
    path = output_dir / "countries.csv"
    with path.open("w", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(["code", "name", "created_at", "updated_at"])
        for code, name in COUNTRIES:
            created_at = random_datetime(start_dt, end_dt, skew=1.2)
            updated_at = created_at
            writer.writerow([code, name, created_at.isoformat(sep=" "), updated_at.isoformat(sep=" ")])


def write_customers(
    output_dir: Path,
    faker: Faker,
    count: int,
    start_dt: datetime,
    end_dt: datetime,
) -> None:
    path = output_dir / "customers.csv"
    with path.open("w", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(["id", "email", "name", "country_code", "created_at", "updated_at"])
        for i in range(1, count + 1):
            first = faker.first_name().lower()
            last = faker.last_name().lower()
            name = f"{first.title()} {last.title()}"
            email = f"{first}.{last}.{i}@example.com"
            country_code = random.choice(COUNTRIES)[0]
            created_at = random_datetime(start_dt, end_dt, skew=1.1)
            updated_at = created_at
            writer.writerow(
                [
                    i,
                    email,
                    name,
                    country_code,
                    created_at.isoformat(sep=" "),
                    updated_at.isoformat(sep=" "),
                ]
            )


def write_categories(
    output_dir: Path, start_dt: datetime, end_dt: datetime
) -> None:
    path = output_dir / "categories.csv"
    with path.open("w", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(["id", "name", "created_at", "updated_at"])
        for idx, name in enumerate(CATEGORIES, start=1):
            created_at = random_datetime(start_dt, end_dt, skew=1.2)
            updated_at = created_at
            writer.writerow([idx, name, created_at.isoformat(sep=" "), updated_at.isoformat(sep=" ")])


def write_products(
    output_dir: Path,
    faker: Faker,
    count: int,
    category_count: int,
    start_dt: datetime,
    end_dt: datetime,
    stock_max: int,
) -> List[float]:
    path = output_dir / "products.csv"
    prices: List[float] = []
    with path.open("w", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(
            [
                "id",
                "name",
                "category_id",
                "price",
                "stock_quantity",
                "is_active",
                "created_at",
                "updated_at",
            ]
        )
        for i in range(1, count + 1):
            category_id = random.randint(1, category_count)
            word = faker.word().title()
            name = f"{CATEGORIES[category_id - 1]} {word} {i}"
            price = round(random.uniform(5, 500), 2)
            prices.append(price)
            stock_quantity = random.randint(0, stock_max)
            is_active = "TRUE" if random.random() < 0.95 else "FALSE"
            created_at = random_datetime(start_dt, end_dt, skew=1.2)
            updated_at = created_at
            writer.writerow(
                [
                    i,
                    name,
                    category_id,
                    f"{price:.2f}",
                    stock_quantity,
                    is_active,
                    created_at.isoformat(sep=" "),
                    updated_at.isoformat(sep=" "),
                ]
            )
    return prices


def write_orders_and_items(
    output_dir: Path,
    order_count: int,
    customer_count: int,
    product_prices: List[float],
    start_dt: datetime,
    end_dt: datetime,
) -> None:
    orders_path = output_dir / "orders.csv"
    items_path = output_dir / "order_items.csv"
    product_count = len(product_prices)

    item_id = 1
    with orders_path.open("w", newline="") as orders_file, items_path.open(
        "w", newline=""
    ) as items_file:
        orders_writer = csv.writer(orders_file)
        items_writer = csv.writer(items_file)
        orders_writer.writerow(
            [
                "id",
                "customer_id",
                "order_date",
                "status",
                "total_amount",
                "locked",
                "created_at",
                "updated_at",
            ]
        )
        items_writer.writerow(
            [
                "id",
                "order_id",
                "product_id",
                "quantity",
                "unit_price",
                "created_at",
                "updated_at",
            ]
        )

        for order_id in range(1, order_count + 1):
            customer_id = skewed_customer_id(customer_count)
            order_dt = random_datetime(start_dt, end_dt, skew=1.3)
            status = weighted_status()
            locked = "TRUE" if status == "completed" else "FALSE"

            item_count = random.randint(1, 5)
            product_ids = random.sample(range(1, product_count + 1), k=item_count)
            total = 0.0
            for product_id in product_ids:
                qty = random.randint(1, 5)
                unit_price = product_prices[product_id - 1]
                total += qty * unit_price
                items_writer.writerow(
                    [
                        item_id,
                        order_id,
                        product_id,
                        qty,
                        f"{unit_price:.2f}",
                        order_dt.isoformat(sep=" "),
                        order_dt.isoformat(sep=" "),
                    ]
                )
                item_id += 1

            orders_writer.writerow(
                [
                    order_id,
                    customer_id,
                    order_dt.isoformat(sep=" "),
                    status,
                    f"{total:.2f}",
                    locked,
                    order_dt.isoformat(sep=" "),
                    order_dt.isoformat(sep=" "),
                ]
            )


def main() -> None:
    args = parse_args()
    if args.seed is not None:
        random.seed(args.seed)

    faker = Faker("en_US")
    if args.seed is not None:
        faker.seed_instance(args.seed)

    output_dir = Path(args.output_dir)
    ensure_dir(output_dir)

    start_dt = datetime.strptime(args.start_date, "%Y-%m-%d")
    end_dt = datetime.strptime(args.end_date, "%Y-%m-%d")

    if args.mode == "small":
        customer_count = 1_000
        product_count = 500
        order_count = 10_000
        stock_max = 500
    else:
        customer_count = 1_000_000
        product_count = 10_000
        order_count = 10_000_000
        stock_max = 5_000

    write_countries(output_dir, start_dt, end_dt)
    write_categories(output_dir, start_dt, end_dt)
    write_customers(output_dir, faker, customer_count, start_dt, end_dt)
    product_prices = write_products(
        output_dir, faker, product_count, len(CATEGORIES), start_dt, end_dt, stock_max
    )
    write_orders_and_items(
        output_dir, order_count, customer_count, product_prices, start_dt, end_dt
    )


if __name__ == "__main__":
    main()
