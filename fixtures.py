"""Synthetic API responses. Prices are integer cents, dates are UTC calendar dates."""
from dataclasses import dataclass


@dataclass(frozen=True)
class Source:
    columns: tuple[str, ...]
    key: tuple[str, ...]
    rows: tuple[tuple, ...]


SOURCES = {
    "products": Source(
        ("batch_id", "product_id", "version", "name", "category"), ("product_id",),
        ((1, "P1", 1, "T-shirt", "apparel"), (1, "P2", 1, "Cap", "accessory"),
         (2, "P1", 1, "T-shirt", "apparel"), (4, "P2", 2, "Cap", "apparel"),
         (5, "P2", 1, "Cap", "accessory"))),
    "orders": Source(
        ("batch_id", "order_id", "line_id", "version", "order_date", "product_id", "qty", "unit_price_cents", "status"),
        ("order_id", "line_id"),
        ((1, "O100", "1", 1, "2026-12-01", "P1", 2, 1000, "PAID"),
         (1, "O100", "2", 1, "2026-12-01", "P2", 1, 1500, "PAID"),
         (1, "O101", "1", 1, "2026-12-02", "P1", 1, 1000, "PAID"),
         (1, "O102", "1", 1, "2026-12-02", "P2", 1, 2000, "CANCELLED"),
         (2, "O100", "1", 1, "2026-12-01", "P1", 2, 1000, "PAID"),
         (2, "O100", "1", 1, "2026-12-01", "P1", 2, 1000, "PAID"),
         (3, "O103", "1", 1, "2026-12-01", "P2", 1, 1500, "PAID"),
         (4, "O100", "1", 2, "2026-12-01", "P1", 2, 1100, "PAID"),
         (4, "O101", "1", 2, "2026-12-02", "P1", 1, 1000, "CANCELLED"),
         (5, "O101", "1", 1, "2026-12-02", "P1", 1, 1000, "PAID"),
         (6, "O100", "1", 2, "2026-12-01", "P1", 2, 9999, "PAID"))),
    "shipments": Source(
        ("batch_id", "order_id", "version", "shipping_status"), ("order_id",),
        ((1, "O100", 1, "SHIPPED"), (1, "O101", 1, "PENDING"),
         (3, "O103", 1, "PENDING"), (4, "O100", 2, "DELIVERED"),
         (5, "O100", 1, "SHIPPED"))),
}

SCENARIOS = {1: "initial", 2: "duplicate", 3: "late_order", 4: "correction", 5: "stale_replay", 6: "conflict"}
# (paid distinct orders, paid lines, paid cents, delivered paid lines)
EXPECTED = {
    1: [("2026-12-01", 1, 2, 3500, 0), ("2026-12-02", 1, 1, 1000, 0)],
    2: [("2026-12-01", 1, 2, 3500, 0), ("2026-12-02", 1, 1, 1000, 0)],
    3: [("2026-12-01", 2, 3, 5000, 0), ("2026-12-02", 1, 1, 1000, 0)],
    4: [("2026-12-01", 2, 3, 5200, 2), ("2026-12-02", 0, 0, 0, 0)],
    5: [("2026-12-01", 2, 3, 5200, 2), ("2026-12-02", 0, 0, 0, 0)],
}
