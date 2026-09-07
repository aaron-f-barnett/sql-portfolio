# SQL Portfolio — Aaron Barnett

Data analysis and data-quality work in PostgreSQL.

**All data in this repository is synthetic.** The Vintners Direct dataset was generated for this exercise. No client, employer, or customer data appears anywhere in it.

I spent eight years in regulated beverage production, running a QC lab, owning the monthly federal excise (TTB) filing, and leading a 100,000-record system migration validated against source. What came out of that is a habit of checking whether two numbers that ought to agree actually do, and finding out why when they don't. These projects apply that to relational data.

## Vintners Direct: DTC Wine Club Data-Quality Audit and Analytics

A synthetic four-table export from a direct-to-consumer wine club, profiled, audited, and analyzed in PostgreSQL.

**The audit** turned up nine findings: orphaned records, a duplicate customer, price mismatches, a future-dated order, and category case traps. Each is written up with the reporting consequence it causes downstream. A defect nobody can trace to a wrong number tends not to get fixed.

**The analytics** use window functions for rankings, running totals, month-over-month change, quartiles, and cohort views.

**The reconciliation** is the piece I would point at first. Order-level revenue and customer-level revenue disagree by $192. The query traces the entire gap to one orphaned record.

## Running it

Written for PostgreSQL. Load the setup script first, then work down the worksheet in order.

## Elsewhere

[8 Week SQL Challenge](https://github.com/aaron-f-barnett/8-week-sql-challenge). Case studies 1 and 2. The second is a deliberately messy dataset with a row-identity defect that silently multiplies joined rows.

[Power BI portfolio](https://github.com/aaron-f-barnett/powerbi-portfolio). A US wine industry monitor built on TTB data, and a BLS analysis of workplace violence in healthcare.

## Contact

aaronfbarnett@gmail.com · Leesburg, VA
