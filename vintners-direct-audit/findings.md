# Data-quality audit findings

Vintners Direct order and customer data, exported 2026-06-30 and audited in July 2026. Nine findings, each with the query that detects it and what it breaks downstream if nobody fixes it. Query numbers refer to `queries.sql`.

## Revenue and compliance exposure

The data fails referential and range checks in nine places. None of them is large on its own. Three change the revenue a report shows depending on how the report is built: F2 depends on which table you count from, F6 on whether the time series stops at the export date, and F8 on whether categories are case-normalized before grouping. F7 is four Completed sales of alcohol to a 16-year-old, and it goes to compliance. Every figure below traces to a query in `queries.sql`.

## Findings

### F1: Duplicate customer

Tom Ruiz exists as customer_id 1007 and 1042, with the same email and signup dates of 2024-04-09 and 2025-04-18. Detection: self-join on first and last name, one row per pair, with email and signup date shown for both records (Q9). Consequence: his orders are split across the two records. His one Completed order sits on 1007 and his two Pending orders sit on 1042, so the customer count is one too high and 1042 shows up in Q16 as a customer who has never completed an order. His spend splits too as soon as either Pending order completes.

I documented this instead of patching it. Grouping on name would merge his two records, and it would also merge any two different customers who share a name. The fix belongs at the data layer, as an explicit id mapping a reviewer can check. Until that exists, every per-customer query in this audit groups on customer_id.

### F2: Orphaned order

Order 5180 references customer_id 9999, which doesn't exist in customers. Detection: anti-join from orders to customers (Q11a). Consequence: $192 of Completed revenue has no customer attached. Counted from orders, total Completed revenue is $119,296 (Q5). Counted through customers, it's $119,104 (Q25). The $192 difference is order 5180 (Q26). Anything built on the customer table, Q25 included, drops the order without a warning.

### F3: Orphaned line item

Order_item 90026 references product_id 999, which doesn't exist in wines. Detection: anti-join from order_items to wines (Q11b). Consequence: none yet in Completed revenue. The line sits on order 5013, which is Cancelled, and Q6b's category totals add up to $119,296, the same as Q5. The pipeline has no check that keeps a bad product id off a Completed order, and when one gets through, category and product rollups will come in short of the order total.

### F4: Invalid quantities on a Completed order

Item 90001 has quantity -3 and item 90002 has quantity 0. They are the only two lines on order 5001, which is Completed. Detection: range check on quantity (Q10), and anti-join from Completed orders to line items with quantity > 0 (Q11d). Consequence: the revenue convention's quantity > 0 filter drops both lines without flagging them, so order 5001 counts as Completed with $0 of revenue. Q4 counts 140 Completed orders, but any query that joins to line items finds 139, which is why Q8's channel counts come up one short. Average order value is $852.11 across 140 orders and $858.24 across 139. Nothing at order entry rejects a quantity of zero or less.

### F5: Price mismatches

Item 90061 was charged $45.00 against a $30.00 list price on 5 units, in Pending order 5025. Item 90062 was charged $0.00 against $22.00 on 8 units, in Completed order 5026. Detection: join line items to the product master and compare prices (Q13). Consequence: with no documented discount or repricing policy, nobody can tell whether either price was intentional. Measured against list price, the zero-price line already understates Completed revenue by $176, and the $45.00 line will overstate it by $75 if order 5025 completes. A zero-price line can't be told apart from a giveaway or an entry error.

### F6: Future-dated order

Order 5150 is dated 2027-03-15, eight and a half months after the export. It's a Completed order worth $840, so it shows up in the Completed revenue series. Detection: range check against the export date (Q14). Consequence: left in, it adds a March 2027 row to the monthly series, and Q21 treats March 2027 as the month after June 2026. Time-series work has to exclude or correct the row.

Q20 and Q21 filter to orders on or before the export date, so Q20's final running total is $118,456: Q5's $119,296 minus this order's $840. Revenue totals outside the time series still include it.

### F7: Implausible ages

Customer 1019 was born 2009-04-12 and customer 1033 was born 1899-07-03. Detection: exact age at the export date checked against a 21-to-110 range (Q12a), and age on each order date (Q12b). Q12a finds 1019 at 17 and 1033 at 126, and no one else. Birth-year subtraction puts 1033 at 127 and can miss anyone within a year of 21. Consequence: 1033's birth date is an entry error and goes on the cleanup list. 1019 is a compliance matter. Vintners Direct sells alcohol direct to consumers, and 1019 placed five orders at age 16: four Completed (5093, 5151, 5170, 5119) and one Refunded (5140). That's $3,739 of Completed spend, twelfth-highest of 41 customers (Q19).

### F8: Category case variants

The category column holds six values for three categories: Red, red, RED, White, white, and Sparkling. Detection: distinct-value profiling before any grouping (Q6a). Consequence: every variant carries Completed revenue, so grouping on the raw column splits red across three rows and white across two, and a chart built on that shows each piece as a separate category. Q6b normalizes case before grouping.

### F9: Blank club tiers

Eleven customers have a blank or NULL club_tier (Q24a), and eight of them have Completed spend. Detection: profiling, then `coalesce(nullif(club_tier, ''), 'Unassigned')` to fold blanks and NULLs into one label (Q24a, Q24b). Consequence: tier reports either drop these customers or show them as a row with no name. Q24b labels the eight with spend Unassigned, which puts them at $27,221 of revenue, more than Platinum's $9,348, and $3,402.63 per customer, the highest of any tier. Someone should find out why that group has no tier assigned.

## Reconciliation

I carried two Completed revenue totals through the whole analysis as a cross-check: $119,296 counted from orders (Q5) and $119,104 counted through customers (Q25). Q26 puts them side by side with the revenue on orphaned orders, and the $192 gap is order 5180 (F2). The habit comes from winery inventory work, where I reconciled transfer-based books against a physical count every month. Any difference I couldn't explain went on the list.
