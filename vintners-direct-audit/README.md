# Vintners Direct: DTC Wine Club Data-Quality Audit & Analytics

A raw four-table export from a direct-to-consumer wine club, profiled, audited, and analyzed in PostgreSQL. The operations team suspected the data had problems; the audit confirmed nine distinct issue classes, quantified their impact, and reconciled the revenue numbers around them.

## The data

Synthetic dataset, four CSVs:

| Table | Rows | Contents |
|---|---|---|
| customers | 50 | identity, state, birth date, signup date, club tier, referral source |
| wines | 30 | product master: varietal, category, vintage, list price, inventory |
| orders | 180 | order header: customer, date, status, channel |
| order_items | 458 | line items: product, quantity, unit price at time of sale |

Revenue convention throughout: `quantity * unit_price`, Completed orders only, quantity > 0.

## What the audit found

Full detail and downstream consequences in [findings.md](findings.md).

| # | Issue | Records |
|---|---|---|
| F1 | Duplicate customer under two ids | Tom Ruiz, 1007 / 1042 |
| F2 | Order with no matching customer | order 5180 |
| F3 | Line item with no matching product | item 90026 |
| F4 | Zero and negative quantities | items 90001, 90002 |
| F5 | Unit price off list price | items 90061, 90062 |
| F6 | Future-dated order | order 5150 (2027-03-15) |
| F7 | Implausible ages (17 and 127) in an alcohol business | customers 1019, 1033 |
| F8 | Category case variants split GROUP BY results | Red / red / RED |
| F9 | Blank club tier breaks segment reporting | 8 customers |

The audit findings feed directly into the analytics: the future-dated order creates a phantom month in the revenue time series, the orphaned order explains a $192 reconciliation gap between order-level and customer-level revenue, and the duplicate customer is documented against every per-customer metric.

## Techniques

Multi-table joins, aggregation with grouping-grain control, CTEs, anti-joins (`NOT EXISTS` and `LEFT JOIN ... IS NULL`), correlated subqueries, and window functions: `RANK`, `ROW_NUMBER` with partitions, `LAG` for month-over-month change, `NTILE` quartiles, and running totals via `SUM() OVER` applied to grouped results.

## Files

- `queries.sql`: all 25 queries, labeled, with result summaries
- `findings.md`: the data-quality audit write-up
- `customers.csv`, `wines.csv`, `orders.csv`, `order_items.csv`: the dataset

## How to run

Load the four CSVs into PostgreSQL (or SQLite/DuckDB; the few Postgres-specific expressions are `extract`, `to_char`, and `::numeric` casts), then run `queries.sql` top to bottom.
