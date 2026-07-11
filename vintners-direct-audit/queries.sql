-- =====================================================================
-- Vintners Direct: DTC Wine Club Data-Quality Audit & Analytics
-- Author: Aaron Barnett
-- Engine: PostgreSQL
-- Revenue convention: quantity * unit_price, Completed orders only,
-- quantity > 0, unless a question states otherwise.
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
-- order (see audit finding F6).
-- ---------------------------------------------------------------
select
max(order_date) as latest_date,
min(order_date) as earliest_date
from orders;

-- ---------------------------------------------------------------
-- Q3: Distinct varietals, alphabetical.
-- Result: 10 varietals
-- ---------------------------------------------------------------
select distinct
varietal
from wines w
order by varietal asc;

-- ---------------------------------------------------------------
-- Q4: Orders by status, most frequent first.
-- Result: Completed 140, Pending 15, Refunded 13, Cancelled 12
-- ---------------------------------------------------------------
select
order_status,
count(order_status) as num_stat
from orders o
where o.order_status is not null
group by o.order_status
order by num_stat desc;

-- ---------------------------------------------------------------
-- Q5: Total revenue from Completed orders.
-- Result: $119,296
-- ---------------------------------------------------------------
select
	sum(rev)
	from(
	select
	(oi.quantity * oi.unit_price) as rev
	from order_items oi
	join orders o
	on o.order_id = oi.order_id
	where o.order_status = 'Completed'
	and oi.quantity > 0) t;

-- ---------------------------------------------------------------
-- Q6: Revenue by wine category, case-normalized.
-- The category column carries case variants (Red / red / RED);
-- grouping on the raw value splits categories (finding F8).
-- Result: red 94,451 | white 19,535 | sparkling 5,310
-- ---------------------------------------------------------------
with cte as ((select
	w.category as category,
	sum(oi.quantity * oi.unit_price) as rev
	from order_items oi
	join orders o
	on oi.order_id = o.order_id
	join wines w
	on w.product_id = oi.product_id
	where o.order_status = 'Completed' and
	oi.quantity > 0
	group by w.category ))
select
	lower(cte.category) as wine_category,
	SUM(cte.rev) as total_rev
	from cte
	group by lower(cte.category )
	order by wine_category ;

-- ---------------------------------------------------------------
-- Q7: Top 5 customers by total Completed spend.
-- Result: June Sims 7,381 | Carlos Vega 6,381 | Kurt Pace 5,152 |
--         Jack Boyd 4,870 | Cole Kidd 4,816
-- ---------------------------------------------------------------
select
	first_name,
	last_name,
	sum(rev) as total_rev
	from (
	select
	c.first_name,
	c.last_name,
	sum(oi.quantity * oi.unit_price) as rev
	from order_items oi
	join orders o
	on oi.order_id = o.order_id
	join customers c
	on c.customer_id = o.customer_id
	where o.order_status = 'Completed' and
	oi.quantity > 0
	group by c.first_name , c.last_name ) t
	group by first_name, last_name
	order by total_rev  desc
	limit 5;

-- ---------------------------------------------------------------
-- Q8: Order count and revenue by channel, Completed orders.
-- Result: Web 63/52,721 | Tasting Room 31/24,863 |
--         Phone 21/21,334 | Wine Club 24/20,378
-- ---------------------------------------------------------------
select
	channel,
	count(order_id) as total_orders,
	sum(rev) as total_rev
	from (
	select
	o.channel,
	o.order_id,
	sum(oi.quantity * oi.unit_price) as rev
	from order_items oi
	join orders o
	on oi.order_id = o.order_id
	where o.order_status = 'Completed' and
	oi.quantity > 0
	group by o.channel, o.order_id  ) t
	group by channel
	order by total_rev  desc;

-- =====================================================================
-- DATA-QUALITY AUDIT (findings detailed in findings.md)
-- =====================================================================

-- ---------------------------------------------------------------
-- Q9: Duplicate customers (same person, different customer_id).
-- Result: Tom Ruiz, customer_ids 1007 and 1042 (finding F1)
-- ---------------------------------------------------------------
select distinct
a.first_name,
a.last_name,
a.customer_id,
(case when a.customer_id <> b.customer_id
and a.first_name = b.first_name
and a.last_name = b.last_name then b.customer_id else 0 end) as duplicate_id
from customers a
join customers b
on a.first_name = b.first_name and a.last_name = b.last_name
where (case when a.customer_id <> b.customer_id
and a.first_name = b.first_name
and a.last_name = b.last_name then b.customer_id else null end) is not null
order by a.last_name ;

-- ---------------------------------------------------------------
-- Q10: Order items with invalid quantity (zero or negative).
-- Result: item 90001 (qty -3), item 90002 (qty 0) (finding F4)
-- ---------------------------------------------------------------
select
oi.*
from order_items oi
join orders o
on oi.order_id = o.order_id
where oi.quantity <= 0
order by oi.order_item_id ;

-- ---------------------------------------------------------------
-- Q11: Orphaned records.
-- (a) orders with no matching customer, (b) order_items with no
-- matching wine.
-- Result: (a) order 5180 (customer 9999); (b) item 90026 in
-- order 5013 (product 999) (findings F2, F3)
-- ---------------------------------------------------------------
select
empty_cust_order_id,
empty_product_order_id
from( select
(case when  c.customer_id  is null then o.order_id else null end) as  empty_cust_order_id,
(case when w.product_id is null then oi.order_id else null end) as  empty_product_order_id
from orders o
left join customers c
on o.customer_id = c.customer_id
left join order_items as oi
on oi.order_id = o.order_id
left join wines w
on w.product_id = oi.product_id) t
where t.empty_cust_order_id is not null or t.empty_product_order_id is not null
order by empty_cust_order_id , empty_product_order_id ;

-- ---------------------------------------------------------------
-- Q12: Implausible customer ages (under 21 or over 110 as of 2026).
-- Result: 1019 Wei Hunt (17), 1033 Lily Quon (127) (finding F7)
-- ---------------------------------------------------------------
select
first_name,
last_name,
customer_id,
extract(year from birth_date) as birth_year,
(2026 - extract(year from birth_date)) as age
from customers
where (2026 - extract(year from birth_date))  < 21 or (2026 - extract(year from birth_date)) > 110
group by first_name , last_name , customer_id , birth_date
order by first_name , last_name , customer_id ;

-- ---------------------------------------------------------------
-- Q13: Order items priced off the wine's list price.
-- Result: item 90061 (45.00 vs 30.00), item 90062 (0.00 vs 22.00)
-- (finding F5)
-- ---------------------------------------------------------------
select
oi.order_item_id as order_items,
oi.unit_price as order_price,
w.price as real_price
from order_items oi
join wines w
on w.product_id = oi.product_id
where w.price <> oi.unit_price
order by oi.order_item_id ;

-- ---------------------------------------------------------------
-- Q14: Orders dated in the future (after 2026-06-30).
-- Result: order 5150, dated 2027-03-15 (finding F6)
-- ---------------------------------------------------------------
select
order_id,
order_date
from orders
where ('2026-06-30' < order_date );

-- =====================================================================
-- SUBQUERIES, CTEs & ANTI-JOINS
-- =====================================================================

-- ---------------------------------------------------------------
-- Q15: Wines never ordered.
-- Result: 229 Cedar Bench Syrah, 230 Cellar 33 Malbec
-- ---------------------------------------------------------------
select
w.wine_name as wine_name,
w.product_id as product_id
from wines w
left join order_items oi
on w.product_id = oi.product_id
left join orders o
on oi.order_id = o.order_id
where o.order_date is null ;

-- ---------------------------------------------------------------
-- Q16: Customers who have never placed a Completed order.
-- Anti-join via NOT EXISTS; the correlation link and the status
-- condition both live inside the subquery.
-- Result: 9 customers
-- ---------------------------------------------------------------
select
c.first_name as first_name,
c.last_name as last_name,
c.customer_id as i
from customers c
where not exists (
	select 1
	from orders o
	where o.customer_id = c.customer_id
	and o.order_status = 'Completed'
	);

-- ---------------------------------------------------------------
-- Q17: Customers whose Completed spend beats the average
-- customer's Completed spend. Both sides of the comparison use
-- the same population and the same revenue definition.
-- Result: 20 customers (average spend 2,904.98)
-- ---------------------------------------------------------------
with total as (
    select
        c.customer_id,
        c.first_name,
        c.last_name,
        sum(oi.quantity * oi.unit_price) as total_spent
    from customers c
    join orders o on o.customer_id = c.customer_id
    join order_items oi on oi.order_id = o.order_id
    where oi.quantity > 0 and o.order_status = 'Completed'
    group by c.customer_id, c.first_name, c.last_name
)
select first_name, last_name, total_spent
from total
where total_spent  > (select avg(total_spent) from total)
order by total.total_spent  desc;

-- ---------------------------------------------------------------
-- Q18: Customers with 5 or more Completed orders.
-- Result: 10 customers (Elle Chan 7; four at 6; five at 5)
-- ---------------------------------------------------------------
select
c.customer_id ,
c.first_name,
c.last_name,
count(o.order_id) as num_orders
from customers c
left join orders o  on c.customer_id = o.customer_id
where o.order_status = 'Completed'
group by c.customer_id, c.first_name , c.last_name
having count(o.order_id) >= 5
order by num_orders desc
;

-- =====================================================================
-- WINDOW FUNCTIONS
-- =====================================================================

-- ---------------------------------------------------------------
-- Q19: Customers ranked by total Completed spend (RANK).
-- Result: 1 June Sims 7,381 | 2 Carlos Vega 6,381 | 3 Kurt Pace 5,152
-- ---------------------------------------------------------------
select
rank() over ( order by t.total_complete desc ) as rn,
t.first_name,
t.last_name,
t.total_complete
from (
	select
	c.first_name,
	c.last_name,
	SUM(oi.quantity * oi.unit_price) as total_complete
	from customers c
	join orders o on o.customer_id = c.customer_id
	join order_items oi on oi.order_id = o.order_id
	where o.order_status = 'Completed' and oi.quantity > 0
	group by c.first_name , c.last_name ) t
order by rn asc
;

-- ---------------------------------------------------------------
-- Q20: Monthly Completed revenue with a running cumulative total.
-- The window runs over the grouped result: SUM(SUM(revenue)) OVER.
-- Self-check: the final cumulative row equals total Completed
-- revenue from Q5 (119,296).
-- ---------------------------------------------------------------
select
order_year,
order_month,
sum(revenue) as monthly_revenue,
sum(sum(revenue)) over (order by order_year, order_month) as cumulative_total
from (
		select
		o.order_id,
		extract(year from o.order_date) as order_year,
		extract(month from o.order_date) as order_month,
		(oi.quantity * oi.unit_price) as revenue
		from orders o
		join order_items oi
		on o.order_id = oi.order_id
		where o.order_status = 'Completed' and oi.quantity > 0) t
group by order_year, order_month
order by order_year, order_month ;

-- ---------------------------------------------------------------
-- Q21: Month-over-month revenue change (LAG).
-- Result: Feb 2025 +3,654 vs Jan; Mar 2025 -5,455 vs Feb
-- ---------------------------------------------------------------
select
	order_year,
	order_month,
	sum(revenue) as monthly_revenue,
	(sum(revenue) - lag(sum(revenue)) over (order by order_year, order_month asc)) as mom_revenue
	from (
		select
		o.order_id,
		extract(year from o.order_date) as order_year,
		extract(month from o.order_date) as order_month,
		(oi.quantity * oi.unit_price) as revenue
		from orders o
		join order_items oi
		on o.order_id = oi.order_id
		where o.order_status = 'Completed' and oi.quantity > 0)
	group by order_year, order_month
	order by order_year, order_month asc;

-- ---------------------------------------------------------------
-- Q22: Each customer's first Completed order (ROW_NUMBER
-- partitioned by customer, filtered to rn = 1 outside the window).
-- ---------------------------------------------------------------
select
	customer_id,
	first_name,
	last_name,
	order_date
	from (
		select
		c.customer_id,
		c.first_name,
		c.last_name,
		o.order_date  as order_date,
		row_number() over (partition by c.customer_id order by o.order_date asc) as rn
		from customers c
		join orders o on c.customer_id = o.customer_id
		where o.order_status = 'Completed' ) t
where t.rn = 1
;

-- ---------------------------------------------------------------
-- Q23: Spend quartiles (NTILE(4)) on Completed spend.
-- Result: 41 customers, quartile sizes 11/10/10/10
-- ---------------------------------------------------------------
with ranks as (
			select
				c.customer_id ,
				c.first_name as first_name,
				c.last_name as last_name,
				sum(oi.quantity * oi.unit_price) as total_spend
			from customers c
			join orders o on o.customer_id = c.customer_id
			join order_items oi on oi.order_id = o.order_id
			where oi.quantity > 0 and o.order_status = 'Completed'
			group by c.customer_id , c.first_name , c.last_name
			)
select
first_name,
last_name,
total_spend,
ntile(4) over (order by total_spend desc) as quartile
from ranks ;

-- =====================================================================
-- SYNTHESIS
-- =====================================================================

-- ---------------------------------------------------------------
-- Q24: Revenue, customers, revenue per customer, and percent of
-- total by club tier. Blank and NULL tiers are folded into one
-- 'Unassigned' label with coalesce(nullif()).
-- Result: Gold 46,728/16 | Silver 35,807/14 |
--         Unassigned 27,221/8 | Platinum 9,348/3
-- ---------------------------------------------------------------
with club as (
	select
	c.customer_id ,
	c.first_name,
	c.last_name,
	coalesce(nullif(c.club_tier,''), 'Unassigned') as club_tier,
	sum(oi.quantity*oi.unit_price) as total_revenue
	from customers c
	join orders o
	on c.customer_id = o.customer_id
	join order_items oi
	on oi.order_id = o.order_id
	where o.order_status = 'Completed' and oi.quantity > 0
	group by c.customer_id , c.first_name , c.last_name , c.club_tier ),
brk as (
select
club_tier,
sum(total_revenue ) as club_revenue,
count(customer_id  ) as num_customers
from club
group by club_tier)
select
a.club_tier,
a.club_revenue,
a.num_customers,
round(((a.club_revenue::numeric)/ (a.num_customers::numeric)), 2) as rev_per_customer,
round((a.club_revenue::numeric / (select sum(b.club_revenue) from brk  b)::numeric)*100.0, 2) as pct_revenue
from brk a
group by a.club_tier , a.club_revenue , a.num_customers
order by a.club_revenue desc;

-- ---------------------------------------------------------------
-- Q25: Signup cohorts (year-month) with customer count and the
-- Completed revenue each cohort generated. Join conditions live
-- in the ON clauses so zero-revenue customers stay in their
-- cohort's headcount; headcounts sum to all 50 customers.
-- Note: customer-level revenue totals 119,104 vs 119,296 at
-- order level; the 192 gap is the orphaned order 5180 (see
-- findings.md, F2).
-- ---------------------------------------------------------------
with custom as (
	select
	c.customer_id,
	to_char(date_trunc('month', c.signup_date), 'yyyy-mm') as cohort,
	sum(oi.quantity*oi.unit_price) as total_revenue
	from customers c
	left join orders o on o.customer_id = c.customer_id and o.order_status = 'Completed'
	left join order_items oi on o.order_id = oi.order_id and oi.quantity > 0
	group by c.customer_id, c.signup_date )
select
cohort ,
count(customer_id) as num_customers,
sum(total_revenue) as revenue
from custom
group by  cohort
order by cohort;
