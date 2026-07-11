# Data-Quality Audit Findings

Vintners Direct order and customer data, audited July 2026. Nine findings, each with the detection query pattern and the downstream consequence if left unfixed. Query numbers refer to `queries.sql`.

## Summary

The dataset fails basic referential and range checks in nine distinct ways. None of the issues is individually large, but three of them (F2, F6, F8) silently distort the revenue reporting that leadership reads, and one (F7) is a compliance exposure rather than an analytics problem. All findings were confirmed by query against the raw tables; nothing below is inferred.

## Findings

**F1: Duplicate customer.** Tom Ruiz exists under customer_id 1007 and 1042 with the same name and email but different signup dates. Detection: self-join on identity fields, excluding self-matches (Q9). Consequence: per-customer metrics split one person's history into two records, understating his lifetime value and overstating the customer count. Handling: documented rather than patched. Fixing it by grouping on names would silently merge any two genuinely different customers who share a name; the correct repair is an explicit id mapping at the data layer, visible and reviewable.

**F2: Orphaned order.** Order 5180 references customer_id 9999, which does not exist in customers. Detection: anti-join from orders to customers (Q11a). Consequence: this is revenue attributable to no known customer. It creates a measurable reconciliation gap: total Completed revenue is $119,296 at order level but $119,104 when built through the customers table. The $192 difference is order 5180 exactly. Any report anchored on customers silently drops it; any report anchored on orders silently includes it. Both totals are "correct" until someone compares them, which is precisely how inventory miscounts hide in physical operations too.

**F3: Orphaned line item.** Order_item 90026 references product_id 999, which does not exist in wines. Detection: anti-join from order_items to wines (Q11b). Consequence: line revenue that cannot be attributed to any product; category and product-level rollups will not sum to the order-level total.

**F4: Invalid quantities.** Item 90001 has quantity -3, item 90002 has quantity 0, both in order 5001. Detection: range check (Q10). Consequence: order 5001 is not Completed, so these lines do not distort completed revenue today, but nothing in the pipeline prevents the same entry error on a Completed order tomorrow. The finding is the missing entry control, not the two rows.

**F5: Price mismatches.** Item 90061 charged 45.00 against a list price of 30.00; item 90062 charged 0.00 against 22.00. Detection: join line items to the product master and compare (Q13). Consequence: without a documented discount or repricing policy, line revenue is misstated in both directions, and the zero-price line is indistinguishable from a giveaway or an entry error.

**F6: Future-dated order.** Order 5150 is dated 2027-03-15, several months past the data's export date. Detection: range check against the reporting date (Q14). Consequence: the monthly revenue series (Q20, Q21) grows a phantom month in 2027, and the month-over-month calculation treats it as the next period after June 2026, producing a nonsense comparison. Time-series work on this data must exclude or correct the row.

**F7: Implausible ages.** Customer 1019 is 17; customer 1033 is 127. Detection: birth-date arithmetic against plausibility bounds (Q12). Consequence: the 127-year-old is a data-entry error; the 17-year-old is a compliance exposure, because this is a direct-to-consumer alcohol business with a legal age floor. This finding routes to compliance, not to a data-cleanup ticket.

**F8: Category case variants.** The wine category column carries Red, red, RED, White, and white as distinct values. Detection: distinct-value profiling before grouping. Consequence: a naive GROUP BY splits category revenue across five or six rows, and any chart built on it double-reports categories. All category queries normalize case first (Q6).

**F9: Blank club tiers.** Eight customers have a blank or missing club_tier. Detection: profiling plus `coalesce(nullif(club_tier, ''), 'Unassigned')` to fold both blank variants into one label (Q24). Consequence: unlabeled, these customers either vanish from tier reporting or appear as a nameless row. Labeled, they turn out to be a real segment: $27,221 of revenue, the third-largest "tier" in the business, at the highest revenue per customer ($3,402.63). The blank is not noise; it is the report's most interesting row.

## Reconciliation note

Two independent totals were maintained through the analysis as a cross-check: order-level Completed revenue ($119,296, Q5) and customer-level Completed revenue ($119,104, Q25). The $192 gap reconciles exactly to finding F2. The habit comes from physical inventory work, where transfer-based book counts are reconciled monthly against floor counts and every unexplained difference is a finding; it transfers to relational data without modification.
