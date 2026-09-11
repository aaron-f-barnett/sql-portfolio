# Vintners Direct: DTC Wine Club Data-Quality Audit & Analytics

**Synthetic dataset.** Vintners Direct is not a real company. The four tables below were generated for this exercise with defects deliberately built into them. No client, employer, or customer data appears in this repository.

The data is a four-table export modeled on a direct-to-consumer wine club. I came to it cold in PostgreSQL, found what was wrong, put a downstream cost on each problem, and reconciled revenue across the tables. The audit found nine issues.

## The data

| Table | Rows | Contents |
|---|---|---|
| customers | 50 | identity, state, birth date, signup date, club tier, referral source |
| wines | 30 | product master: varietal, category, vintage, list price, inventory |
| orders | 180 | order header: customer, date, status, channel |
| order_items | 458 | line items: product, quantity, unit price at time of sale |

Revenue convention throughout: `quantity * unit_price`, Completed orders only, quantity > 0. The export date, 2026-06-30, is the cutoff for the date checks and the monthly time series.

## What the audit found

Full detail and downstream consequences are in [findings.md](findings.md).

| # | Issue | Records |
|---|---|---|
| F1 | Duplicate customer under two ids | Tom Ruiz, 1007 / 1042 |
| F2 | Order with no matching customer | order 5180 |
| F3 | Line item with no matching product | item 90026 |
| F4 | Zero and negative quantities on a Completed order | items 90001, 90002 (order 5001) |
| F5 | Unit price off list price | items 90061, 90062 |
| F6 | Future-dated order | order 5150 (2027-03-15) |
| F7 | Implausible ages (17 and 126); 1019 placed orders at 16 | customers 1019, 1033 |
| F8 | Category case variants split GROUP BY results | Red / red / RED, White / white |
| F9 | Blank club tier breaks segment reporting | 11 customers, 8 with Completed spend |

Three of the findings shape the analytics. The future-dated order would add a phantom March 2027 to the monthly revenue series, so Q20 and Q21 stop at the export date. The orphaned order accounts for the full $192 gap between order-level and customer-level revenue, and Q26 checks it. The duplicate customer stays as two records: every per-customer query groups on customer_id, because grouping on name would also merge any two different customers who share a name.

## Techniques

Multi-table joins with grain control, CTEs, correlated `NOT EXISTS` anti-joins, window functions (`RANK`, `ROW_NUMBER` with partitions, `LAG` for month-over-month change, `NTILE` quartiles, and running totals via `SUM() OVER` on grouped results), exact age with `age()`, and NULL-safe comparison with `IS DISTINCT FROM`.

## Files

- `queries.sql`: 32 labeled queries across 26 questions, each with its recorded result
- `findings.md`: the data-quality audit write-up
- `customers.csv`, `wines.csv`, `orders.csv`, `order_items.csv`: the dataset

## How to run

Load the four CSVs into PostgreSQL, then run `queries.sql` top to bottom. It was written for PostgreSQL and tested on version 16.
