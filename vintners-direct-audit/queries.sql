-- =====================================================================
-- Vintners Direct: DTC Wine Club Data-Quality Audit & Analytics
-- Author: Aaron Barnett
-- Engine: PostgreSQL
--
-- Conventions
-- Revenue: quantity * unit_price, Completed orders only, quantity > 0,
--   unless a question states otherwise.
-- Export date: 2026-06-30. The date checks (Q12, Q14) measure against
--   it and the time series (Q20, Q21) stops at it. Every other revenue
--   total includes all Completed orders regardless of date.
-- Customer grain: per-customer metrics group on customer_id, never on
--   names, so the duplicate customer in F1 is not merged.
-- F1-F9 refer to findings.md.
-- =====================================================================

-- ---------------------------------------------------------------
-- Q1: Row counts for each table.
-- Result: customers 50, wines 30, orders 180, order_items 458
-- ---------------------------------------------------------------
select count(*) from customers;    -- 50
select count(*) from wines;        -- 30
select count(*) from orders;       -- 180
select count(*) from order_items;  -- 458

-- ---------------------------------------------------------------
-- Q2: Earliest and latest order dates.
-- Result: 2025-01-06 to 2027-03-15. The max is a future-dated
-- order (F6).
-- ---------------------------------------------------------------
select
    min(order_date) as earliest_date,
    max(order_date) as latest_date
from orders;

-- ---------------------------------------------------------------
-- Q3: Distinct varietals. Grouping on the raw value and sorting on
-- lower() puts any case variants next to each other (same check
-- as Q6a).
-- Result: 10 distinct values
-- ---------------------------------------------------------------
select
    varietal,
    count(*) as num_wines
from wines
group by varietal
order by lower(varietal), varietal;

-- ---------------------------------------------------------------
-- Q4: Orders by status, most frequent first. count(*) with no
-- NULL filter, so a NULL status would show as its own row.
-- Result: Completed 140, Pending 15, Refunded 13, Cancelled 12
-- (sums to 180; no NULL statuses)
-- ---------------------------------------------------------------
select
    order_status,
    count(*) as num_orders
from orders
group by order_status
order by num_orders desc;

-- ---------------------------------------------------------------
-- Q5: Total Completed revenue, counted from orders.
-- Result: $119,296
-- ---------------------------------------------------------------
select
    sum(oi.quantity * oi.unit_price) as completed_revenue
from order_items oi
join orders o on o.order_id = oi.order_id
where o.order_status = 'Completed'
  and oi.quantity > 0;

-- ---------------------------------------------------------------
-- Q6a: Category profiling before any grouping (F8).
-- Result: six raw values for three categories: Red, red, RED,
-- White, white, and one sparkling value
-- ---------------------------------------------------------------
select
    category,
    count(*) as num_wines
from wines
group by category
order by lower(category), category;

-- ---------------------------------------------------------------
-- Q6b: Revenue by wine category, case-normalized (F8).
-- Inner join to wines drops item 90026 (F3), yet the total still
-- matches Q5, so that line carries no Completed revenue.
-- Result: red 94,451 | white 19,535 | sparkling 5,310
-- (sums to 119,296 = Q5)
-- ---------------------------------------------------------------
select
    lower(w.category) as wine_category,
    sum(oi.quantity * oi.unit_price) as total_rev
from order_items oi
join orders o on o.order_id = oi.order_id
join wines w on w.product_id = oi.product_id
where o.order_status = 'Completed'
  and oi.quantity > 0
group by lower(w.category)
order by wine_category;

-- ---------------------------------------------------------------
-- Q7: Top 5 customers by total Completed spend.
-- Result: June Sims 7,381 | Carlos Vega 6,381 | Kurt Pace 5,152 |
--         Jack Boyd 4,870 | Cole Kidd 4,816
-- ---------------------------------------------------------------
select
    c.customer_id,
    c.first_name,
    c.last_name,
    sum(oi.quantity * oi.unit_price) as total_rev
from customers c
join orders o on o.customer_id = c.customer_id
join order_items oi on oi.order_id = o.order_id
where o.order_status = 'Completed'
  and oi.quantity > 0
group by c.customer_id, c.first_name, c.last_name
order by total_rev desc
limit 5;

-- ---------------------------------------------------------------
-- Q8: Order count and revenue by channel, Completed orders.
-- Completed orders with no qualifying line item drop out of the
-- join, so the counts total 139 against Q4's 140. The missing order
-- is 5001, whose only lines have quantity -3 and 0 (F4, Q11d).
-- Result: Web 63/52,721 | Tasting Room 31/24,863 |
--         Phone 21/21,334 | Wine Club 24/20,378
-- ---------------------------------------------------------------
select
    o.channel,
    count(distinct o.order_id) as total_orders,
    sum(oi.quantity * oi.unit_price) as total_rev
from orders o
join order_items oi on oi.order_id = o.order_id
where o.order_status = 'Completed'
  and oi.quantity > 0
group by o.channel
order by total_rev desc;

-- =====================================================================
-- DATA-QUALITY AUDIT (findings detailed in findings.md)
-- =====================================================================

-- ---------------------------------------------------------------
-- Q9: Duplicate customers (same name, different customer_id).
-- a.customer_id < b.customer_id returns each pair once. Email and
-- signup date are shown for both records.
-- Result: Tom Ruiz, 1007 and 1042, same email, different signup
-- dates (F1)
-- ---------------------------------------------------------------
select
    a.first_name,
    a.last_name,
    a.customer_id,
    b.customer_id as duplicate_id,
    a.email,
    b.email as duplicate_email,
    a.signup_date,
    b.signup_date as duplicate_signup_date
from customers a
join customers b
  on a.first_name = b.first_name
 and a.last_name = b.last_name
 and a.customer_id < b.customer_id
order by a.last_name, a.first_name;

-- ---------------------------------------------------------------
-- Q10: Order items with invalid quantity (zero, negative, or NULL).
-- Left join keeps items whose order is missing (Q11c); order_status
-- shows whether a bad line touches Completed revenue.
-- Result: item 90001 (qty -3) and item 90002 (qty 0), both on
-- order 5001, which is Completed (F4). No NULL quantities.
-- ---------------------------------------------------------------
select
    oi.order_item_id,
    oi.order_id,
    oi.product_id,
    oi.quantity,
    oi.unit_price,
    o.order_status
from order_items oi
left join orders o on o.order_id = oi.order_id
where oi.quantity <= 0
   or oi.quantity is null
order by oi.order_item_id;

-- ---------------------------------------------------------------
-- Q11a: Orders with no matching customer. NOT EXISTS also flags a
-- NULL customer_id.
-- Result: order 5180 (customer 9999), Completed (F2)
-- ---------------------------------------------------------------
select
    o.order_id,
    o.customer_id,
    o.order_status
from orders o
where not exists (
    select 1
    from customers c
    where c.customer_id = o.customer_id
)
order by o.order_id;

-- ---------------------------------------------------------------
-- Q11b: Order items with no matching wine.
-- Result: item 90026 on order 5013 (product 999), which is
-- Cancelled (F3)
-- ---------------------------------------------------------------
select
    oi.order_item_id,
    oi.order_id,
    oi.product_id,
    o.order_status
from order_items oi
left join orders o on o.order_id = oi.order_id
where not exists (
    select 1
    from wines w
    where w.product_id = oi.product_id
)
order by oi.order_item_id;

-- ---------------------------------------------------------------
-- Q11c: Order items with no matching order.
-- Result: none
-- ---------------------------------------------------------------
select
    oi.order_item_id,
    oi.order_id,
    oi.product_id
from order_items oi
where not exists (
    select 1
    from orders o
    where o.order_id = oi.order_id
)
order by oi.order_item_id;

-- ---------------------------------------------------------------
-- Q11d: Completed orders with no line item where quantity > 0.
-- These are the orders missing from Q8's counts.
-- Result: order 5001 (customer 1008, 2025-09-25, Wine Club) (F4)
-- ---------------------------------------------------------------
select
    o.order_id,
    o.customer_id,
    o.order_date,
    o.channel
from orders o
where o.order_status = 'Completed'
  and not exists (
      select 1
      from order_items oi
      where oi.order_id = o.order_id
        and oi.quantity > 0
  )
order by o.order_id;

-- ---------------------------------------------------------------
-- Q12a: Implausible ages at the 2026-06-30 export date (under 21 or
-- over 110). age() gives completed years. Subtracting birth year
-- overstates age by up to a year and can pass a 20-year-old as 21.
-- Result: 1019 Wei Hunt (born 2009-04-12, age 17), 1033 Lily Quon
-- (born 1899-07-03, age 126) (F7). No other customers. Birth-year
-- subtraction put 1033 at 127.
-- ---------------------------------------------------------------
select
    customer_id,
    first_name,
    last_name,
    birth_date,
    extract(year from age(date '2026-06-30', birth_date)) as age_at_export
from customers
where extract(year from age(date '2026-06-30', birth_date)) < 21
   or extract(year from age(date '2026-06-30', birth_date)) > 110
order by customer_id;

-- ---------------------------------------------------------------
-- Q12b: Orders placed while the customer was under 21 (F7).
-- This is the compliance question: age on the date of sale.
-- Result: 5 orders by 1019, all at age 16: 5093, 5151, 5170, and
-- 5119 Completed; 5140 Refunded
-- ---------------------------------------------------------------
select
    c.customer_id,
    c.first_name,
    c.last_name,
    c.birth_date,
    o.order_id,
    o.order_date,
    o.order_status,
    extract(year from age(o.order_date, c.birth_date)) as age_at_order
from orders o
join customers c on c.customer_id = o.customer_id
where extract(year from age(o.order_date, c.birth_date)) < 21
order by c.customer_id, o.order_date;

-- ---------------------------------------------------------------
-- Q13: Order items priced off the wine's list price.
-- "is distinct from" also catches a NULL price on either side.
-- Result: item 90061 (45.00 vs 30.00, qty 5, Pending order 5025),
-- item 90062 (0.00 vs 22.00, qty 8, Completed order 5026) (F5)
-- ---------------------------------------------------------------
select
    oi.order_item_id,
    oi.order_id,
    o.order_status,
    oi.quantity,
    oi.unit_price as order_price,
    w.price as list_price
from order_items oi
join wines w on w.product_id = oi.product_id
left join orders o on o.order_id = oi.order_id
where oi.unit_price is distinct from w.price
order by oi.order_item_id;

-- ---------------------------------------------------------------
-- Q14: Orders dated after the 2026-06-30 export, with line revenue
-- (quantity > 0) for the Q20 self-check.
-- Result: order 5150, dated 2027-03-15, Completed, revenue 840 (F6)
-- ---------------------------------------------------------------
select
    o.order_id,
    o.order_date,
    o.order_status,
    sum(case when oi.quantity > 0 then oi.quantity * oi.unit_price end) as order_revenue
from orders o
left join order_items oi on oi.order_id = o.order_id
where o.order_date > date '2026-06-30'
group by o.order_id, o.order_date, o.order_status
order by o.order_date;

-- =====================================================================
-- SUBQUERIES, CTEs & ANTI-JOINS
-- =====================================================================

-- ---------------------------------------------------------------
-- Q15: Wines never ordered. "Ordered" means the wine appears on at
-- least one line item, whatever the order's status.
-- Result: 229 Cedar Bench Syrah, 230 Cellar 33 Malbec
-- ---------------------------------------------------------------
select
    w.product_id,
    w.wine_name
from wines w
where not exists (
    select 1
    from order_items oi
    where oi.product_id = w.product_id
)
order by w.product_id;

-- ---------------------------------------------------------------
-- Q16: Customers who have never placed a Completed order.
-- Anti-join via NOT EXISTS; the correlation link and the status
-- condition both live inside the subquery.
-- Result: 9 customers, including 1042, Tom Ruiz's duplicate record (F1)
-- ---------------------------------------------------------------
select
    c.customer_id,
    c.first_name,
    c.last_name
from customers c
where not exists (
    select 1
    from orders o
    where o.customer_id = c.customer_id
      and o.order_status = 'Completed'
)
order by c.customer_id;

-- ---------------------------------------------------------------
-- Q17: Customers whose Completed spend beats the average Completed
-- spend. The population on both sides is the 41 customers with
-- Completed spend; the 9 customers in Q16 are not in the average.
-- (Averaged over all 50, it would be 2,382.08.)
-- Result: 20 customers (average spend 2,904.98)
-- ---------------------------------------------------------------
with totals as (
    select
        c.customer_id,
        c.first_name,
        c.last_name,
        sum(oi.quantity * oi.unit_price) as total_spent
    from customers c
    join orders o on o.customer_id = c.customer_id
    join order_items oi on oi.order_id = o.order_id
    where o.order_status = 'Completed'
      and oi.quantity > 0
    group by c.customer_id, c.first_name, c.last_name
)
select
    customer_id,
    first_name,
    last_name,
    total_spent
from totals
where total_spent > (select avg(total_spent) from totals)
order by total_spent desc;

-- ---------------------------------------------------------------
-- Q18: Customers with 5 or more Completed orders.
-- Result: 10 customers (Elle Chan 7; four at 6; five at 5)
-- ---------------------------------------------------------------
select
    c.customer_id,
    c.first_name,
    c.last_name,
    count(o.order_id) as num_orders
from customers c
join orders o on o.customer_id = c.customer_id
where o.order_status = 'Completed'
group by c.customer_id, c.first_name, c.last_name
having count(o.order_id) >= 5
order by num_orders desc;

-- =====================================================================
-- WINDOW FUNCTIONS
-- =====================================================================

-- ---------------------------------------------------------------
-- Q19: Customers ranked by total Completed spend (RANK). The window
-- runs over the grouped result. Tom Ruiz ranks as two rows (F1).
-- Result: 1 June Sims 7,381 | 2 Carlos Vega 6,381 | 3 Kurt Pace 5,152
-- ---------------------------------------------------------------
select
    rank() over (order by sum(oi.quantity * oi.unit_price) desc) as spend_rank,
    c.customer_id,
    c.first_name,
    c.last_name,
    sum(oi.quantity * oi.unit_price) as total_complete
from customers c
join orders o on o.customer_id = c.customer_id
join order_items oi on oi.order_id = o.order_id
where o.order_status = 'Completed'
  and oi.quantity > 0
group by c.customer_id, c.first_name, c.last_name
order by spend_rank;

-- ---------------------------------------------------------------
-- Q20: Monthly Completed revenue with a running cumulative total,
-- through the 2026-06-30 export date (F6 excludes order 5150).
-- The window runs over the grouped result: sum(sum(revenue)) over.
-- Self-check: the final cumulative total equals Q5 (119,296) minus
-- order 5150's revenue from Q14.
-- Result: 18 months, Jan 2025 through Jun 2026, none empty. Final
-- cumulative_total 118,456 = 119,296 - 840.
-- ---------------------------------------------------------------
select
    order_year,
    order_month,
    sum(revenue) as monthly_revenue,
    sum(sum(revenue)) over (order by order_year, order_month) as cumulative_total
from (
    select
        extract(year from o.order_date) as order_year,
        extract(month from o.order_date) as order_month,
        oi.quantity * oi.unit_price as revenue
    from orders o
    join order_items oi on oi.order_id = o.order_id
    where o.order_status = 'Completed'
      and oi.quantity > 0
      and o.order_date <= date '2026-06-30'
) t
group by order_year, order_month
order by order_year, order_month;

-- ---------------------------------------------------------------
-- Q21: Month-over-month revenue change (LAG), through the export
-- date. LAG compares against the previous row; Q20 has no empty
-- months, so each change covers exactly one month.
-- Result: Feb 2025 +3,654 vs Jan; Mar 2025 -5,455 vs Feb
-- ---------------------------------------------------------------
select
    order_year,
    order_month,
    sum(revenue) as monthly_revenue,
    sum(revenue) - lag(sum(revenue)) over (order by order_year, order_month) as mom_revenue
from (
    select
        extract(year from o.order_date) as order_year,
        extract(month from o.order_date) as order_month,
        oi.quantity * oi.unit_price as revenue
    from orders o
    join order_items oi on oi.order_id = o.order_id
    where o.order_status = 'Completed'
      and oi.quantity > 0
      and o.order_date <= date '2026-06-30'
) t
group by order_year, order_month
order by order_year, order_month;

-- ---------------------------------------------------------------
-- Q22: Each customer's first Completed order (ROW_NUMBER partitioned
-- by customer, filtered to rn = 1 outside the window). order_id
-- breaks same-day ties so the result is repeatable.
-- Result: 41 customers (50 minus the 9 in Q16)
-- ---------------------------------------------------------------
select
    customer_id,
    first_name,
    last_name,
    order_id,
    order_date
from (
    select
        c.customer_id,
        c.first_name,
        c.last_name,
        o.order_id,
        o.order_date,
        row_number() over (
            partition by c.customer_id
            order by o.order_date, o.order_id
        ) as rn
    from customers c
    join orders o on o.customer_id = c.customer_id
    where o.order_status = 'Completed'
) t
where t.rn = 1
order by customer_id;

-- ---------------------------------------------------------------
-- Q23: Spend quartiles (NTILE(4)) on Completed spend. customer_id
-- breaks ties at quartile boundaries.
-- Result: 41 customers, quartile sizes 11/10/10/10
-- ---------------------------------------------------------------
with spend as (
    select
        c.customer_id,
        c.first_name,
        c.last_name,
        sum(oi.quantity * oi.unit_price) as total_spend
    from customers c
    join orders o on o.customer_id = c.customer_id
    join order_items oi on oi.order_id = o.order_id
    where o.order_status = 'Completed'
      and oi.quantity > 0
    group by c.customer_id, c.first_name, c.last_name
)
select
    customer_id,
    first_name,
    last_name,
    total_spend,
    ntile(4) over (order by total_spend desc, customer_id) as quartile
from spend
order by quartile, total_spend desc;

-- =====================================================================
-- SYNTHESIS
-- =====================================================================

-- ---------------------------------------------------------------
-- Q24a: Club tier profile across all 50 customers, with blank and
-- NULL tiers folded into 'Unassigned' (F9).
-- Result: Gold 18 | Silver 17 | Unassigned 11 | Platinum 4.
-- Eight of the 11 Unassigned have Completed spend (Q24b).
-- ---------------------------------------------------------------
select
    coalesce(nullif(club_tier, ''), 'Unassigned') as club_tier,
    count(*) as num_customers
from customers
group by coalesce(nullif(club_tier, ''), 'Unassigned')
order by num_customers desc;

-- ---------------------------------------------------------------
-- Q24b: Revenue, customers, revenue per customer, and percent of
-- total by club tier (F9). pct_revenue is a share of the
-- customer-level total, 119,104 (F2).
-- Result: Gold 46,728/16 | Silver 35,807/14 |
--         Unassigned 27,221/8 (3,402.63 per customer) | Platinum 9,348/3
-- ---------------------------------------------------------------
with club as (
    select
        c.customer_id,
        coalesce(nullif(c.club_tier, ''), 'Unassigned') as club_tier,
        sum(oi.quantity * oi.unit_price) as total_revenue
    from customers c
    join orders o on o.customer_id = c.customer_id
    join order_items oi on oi.order_id = o.order_id
    where o.order_status = 'Completed'
      and oi.quantity > 0
    group by c.customer_id, c.club_tier
),
tiers as (
    select
        club_tier,
        sum(total_revenue) as club_revenue,
        count(customer_id) as num_customers
    from club
    group by club_tier
)
select
    club_tier,
    club_revenue,
    num_customers,
    round(club_revenue::numeric / num_customers, 2) as rev_per_customer,
    round(club_revenue::numeric / (select sum(club_revenue) from tiers) * 100, 2) as pct_revenue
from tiers
order by club_revenue desc;

-- ---------------------------------------------------------------
-- Q25: Signup cohorts (year-month) with customer count and the
-- Completed revenue each cohort generated. Join conditions live in
-- the ON clauses so zero-revenue customers stay in their cohort's
-- headcount; headcounts sum to all 50 customers.
-- Result: customer-level Completed revenue totals 119,104, which is
-- 192 below Q5 (F2, Q26)
-- ---------------------------------------------------------------
with cohort_customers as (
    select
        c.customer_id,
        to_char(date_trunc('month', c.signup_date), 'yyyy-mm') as cohort,
        sum(oi.quantity * oi.unit_price) as total_revenue
    from customers c
    left join orders o
        on o.customer_id = c.customer_id
       and o.order_status = 'Completed'
    left join order_items oi
        on oi.order_id = o.order_id
       and oi.quantity > 0
    group by c.customer_id, c.signup_date
)
select
    cohort,
    count(customer_id) as num_customers,
    coalesce(sum(total_revenue), 0) as revenue
from cohort_customers
group by cohort
order by cohort;

-- ---------------------------------------------------------------
-- Q26: Reconciliation. Order-level and customer-level Completed
-- revenue side by side, with the Completed revenue on orders that
-- have no matching customer. gap and unattributed should be equal.
-- Result: 119,296 | 119,104 | 192 | 192
-- ---------------------------------------------------------------
with order_level as (
    select sum(oi.quantity * oi.unit_price) as revenue
    from orders o
    join order_items oi on oi.order_id = o.order_id
    where o.order_status = 'Completed'
      and oi.quantity > 0
),
customer_level as (
    select sum(oi.quantity * oi.unit_price) as revenue
    from customers c
    join orders o on o.customer_id = c.customer_id
    join order_items oi on oi.order_id = o.order_id
    where o.order_status = 'Completed'
      and oi.quantity > 0
),
unattributed as (
    select sum(oi.quantity * oi.unit_price) as revenue
    from orders o
    join order_items oi on oi.order_id = o.order_id
    where o.order_status = 'Completed'
      and oi.quantity > 0
      and not exists (
          select 1
          from customers c
          where c.customer_id = o.customer_id
      )
)
select
    ol.revenue as order_level,
    cl.revenue as customer_level,
    ol.revenue - cl.revenue as gap,
    u.revenue as unattributed
from order_level ol
cross join customer_level cl
cross join unattributed u;
