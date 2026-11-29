# Operational query catalog

We ran the 35 read-only reports on SQL Server 2022 Developer, instance `localhost\SCMS2022`, using Windows authentication. We used the full generated dataset, which has 50,000 customers, 40,000 vehicles, 300,000 inquiries, 1,099,220 inquiry history rows, 60,000 bookings, 80,000 workshop jobs and 501,825 ledger postings. Amounts are in PKR. We use Pakistan time for report days and months, and show exact event timestamps in UTC.

We used the local Elmasri and Navathe Chapter 6 and 7 slides for joins, subqueries, set operations, division and grouping. The reports also use SQL Server window functions, common table expressions and `PIVOT`.

## A. Inquiries and Leads

| Query | Business question | SQL concept | Tables | How to read the result |
|---|---|---|---|---|
| Q01 | Which hot sales leads still need first contact after two hours? | INNER JOIN, date arithmetic | Inquiry, Branch | One row per New lead with stored Hot priority and no first contact. We use the two-hour target from the query evaluation brief. The deadline is measured from `inquiry_at`. The model records first contact on New to Contacted. |
| Q02 | How many inquiries did each branch receive, and which exceeded the branch average? | LEFT JOIN, GROUP BY, CASE, window AVG | Branch, Inquiry | We count inquiries by preferred branch, including branches with zero. Each branch has equal weight in the chain average. |
| Q03 | Which active consultants have more open assignments than their branch average? | Ordinary CTE, LEFT JOIN, partitioned AVG | SalesConsultant, Employee, Branch, ConsultantAssignment | An assignment is open while `ended_at` is NULL. Active consultants with zero open assignments count in the branch average. |
| Q04 | Which customers made several inquiries, and when was their latest one? | GROUP BY, HAVING, ROW_NUMBER | Inquiry | Each customer ID appears once with its inquiry count and latest inquiry. The larger inquiry ID breaks a timestamp tie. |
| Q05 | How many sales leads were in each status at the end of each month? | Recursive calendar CTE, UNION ALL, GROUP BY, running SUM | Inquiry, InquiryStatusHistory, StatusTransition | Each history event adds one to the new status and subtracts one from the previous status if present. Running sums give the stock of leads as of each completed month end. Delivered and Lost leads remain in their final status. |
| Q06 | Which open sales inquiries have neither a completed test drive nor any booking? | UNION, IN, NOT EXISTS | Inquiry, Branch, TestDrive, Booking | We combine the two kinds of activity into one set of inquiry IDs and exclude that set from open sales leads. Even a cancelled booking counts as a booking attempt. |
| Q07 | How did each inquiry progress, and how long elapsed between status changes? | LAG, window partitioning, date arithmetic | InquiryStatusHistory | Each history event shows the recorded transition and time since the previous event for that inquiry. The initial event has a NULL elapsed time. We use the history ID to order tied timestamps. |

## B. Bookings and Sales

| Query | Business question | SQL concept | Tables | How to read the result |
|---|---|---|---|---|
| Q08 | How much did each branch invoice for delivered sales by vehicle model? | INNER JOIN, GROUP BY, SUM | Delivery, Booking, Invoice, Branch, Vehicle, Variant, VehicleModel, Make | We count delivered vehicles with fully paid bookings and Paid invoices. We sum each invoice once at the selling branch. The billed amount reflects booked discounts and trade-in credits. |
| Q09 | Which variants rank in the top three for delivered units within each make? | EXISTS, GROUP BY, RANK | Booking, Vehicle, Variant, VehicleModel, Make, Delivery | The delivery existence check confirms the sale. Equal unit counts share a rank. A stable variant ID orders ties without changing the rank. |
| Q10 | How many vehicle deliveries did each branch complete in each month of 2026? | PIVOT, LEFT JOIN, date arithmetic | Delivery, Booking, Vehicle, Branch | Each row shows January through December unit counts at the selling branch. The delivery timestamp assigns the Pakistan calendar month. |
| Q11 | Which customers placed a successful new booking after an earlier cancellation? | CTE, MIN, ROW_NUMBER | Booking, Inquiry, Delivery, Vehicle | For each customer we show the earliest qualifying delivery. Its booking was placed strictly after the customer's first cancellation. |
| Q12 | Which active bookings still have money outstanding? | CTE, LEFT JOIN, conditional SUM | Booking, Branch, Invoice, Payment | We subtract net payments from agreed price less discount and trade-in credit. An active booking with no collectible invoice yet can still have a contractual balance. |
| Q13 | What share of sales inquiries led to a booking and what share led to a completed sale? | Conditional aggregation, GROUPING SETS | Booking, Vehicle, Delivery, Inquiry, Branch | Each sales inquiry contributes at most once to either count. Any booking qualifies for booking conversion. Completed sale conversion requires delivery and fully paid status. Both rates use all sales inquiries as the denominator, by inquiry branch and for the whole chain. |
| Q14 | Which customers completed a test drive of every SUV variant available at ISB-01? | Relational division, nested correlated NOT EXISTS | Vehicle, Branch, Variant, VehicleModel, TestDrive, Inquiry, Customer | The denominator is every distinct SUV variant with an Available vehicle currently at ISB-01. A qualifying drive must be Completed and uses the actual driven vehicle's variant. TestDrive has no historical branch field, so we accept completed drives anywhere. If the denominator is empty, every customer meets the universal condition. |

## C. Inventory

| Query | Business question | SQL concept | Tables | How to read the result |
|---|---|---|---|---|
| Q15 | How many vehicles are available at each branch, by make and model? | INNER JOIN, GROUP BY | Vehicle, Branch, Variant, VehicleModel, Make | The result counts Available vehicles at their current branch. Branch and model combinations with no stock are absent. |
| Q16 | How old is the current available stock at each branch? | LEFT JOIN, conditional aggregation, date arithmetic | Branch, Vehicle | We measure from the original receipt date to the current Pakistan date. The buckets are 0 to 30, 31 to 60, 61 to 90 and over 90 days. A separate count catches future or missing receipt dates. |
| Q17 | Which 50 available vehicles have been in stock the longest beyond 90 days? | TOP with ORDER BY, date arithmetic, CASE | Vehicle, Branch, Variant, VehicleModel | This report uses stock age as a review signal. The oldest vehicles come first and a second band highlights vehicles older than 180 days. |
| Q18 | Which active showroom branches are missing an active variant from available stock? | CROSS JOIN, correlated NOT EXISTS | Branch, Variant, VehicleModel, Vehicle | We check each active showroom and active variant pair for a matching Available unit. Popularity and minimum stock provide context for prioritizing replenishment. |
| Q19 | Which stocked parts or accessories have reached their branch reorder level? | INNER JOIN, CASE | BranchStock, Branch, InventoryItem | Available quantity is on hand less reserved. We apply BR25 to recorded stock rows and show a Critical alert for popular or zero-available items. |
| Q20 | How much vehicle transfer activity is recorded for each route, and what is still open? | Two joins to Branch, GROUP BY, conditional aggregation | VehicleTransfer, Branch | Each row separates approval, dispatch and receipt queues from finished transfers. The oldest open request timestamp gives the route an operational starting point. |
| Q21 | Which available variants do ISB-01 and LHR-01 share, and which are unique to each? | INTERSECT, EXCEPT, UNION ALL | Vehicle, Branch, Variant, VehicleModel | The report compares sets of variants. Several vehicles of the same variant at one site still count as one variant. |

## D. Workshops

| Query | Business question | SQL concept | Tables | How to read the result |
|---|---|---|---|---|
| Q22 | How many active and overdue workshop jobs does each branch have by priority? | IN, GROUP BY, conditional aggregation | ServiceJob, Workshop, Branch | The active queue includes Queued, InProgress and WaitingParts. A job is overdue after its promised time passes. We count missing promises separately. |
| Q23 | Which service bays are occupied by active jobs, and which are free or out of service? | LEFT JOIN on a composite key, partitioned SUM | ServiceBay, Workshop, Branch, ServiceJob | We show each bay's recorded status, currently assigned job and workshop capacity. Only InProgress and WaitingParts jobs occupy bays under BR22. |
| Q24 | How many completed repairs did each branch handle under warranty and outside warranty? | IN, conditional aggregation | ServiceJob, Workshop, Branch | We count Completed or Closed Warranty jobs and compare them with Repair and Accident jobs. Periodic maintenance lies outside the repair totals. |
| Q25 | What stock is available for parts recorded against jobs that are waiting for parts? | LEFT JOIN, CASE | ServiceJob, Workshop, Branch, ServiceJobPart, InventoryItem, BranchStock | Each row shows a part already recorded on a WaitingParts job and its branch stock. A job with no part line still appears. The schema records issued parts and has no list of unissued requests, so the output cannot identify an unrecorded shortage. |
| Q26 | Which parts account for the most units consumed on workshop jobs? | TOP with ORDER BY, GROUP BY, conditional SUM | ServiceJobPart, InventoryItem | We measure units consumed and count the jobs that used each part, with warranty units shown separately. |
| Q27 | Which completed jobs took more than twice the average turnaround for their workshop and type? | CTE, partitioned AVG, TOP with ORDER BY | ServiceJob, Workshop, Branch | Turnaround runs from opening to completion. We use the actual workshop and job type as the peer group and report up to 50 jobs above twice its average. |
| Q28 | How are workshops and service bays organized under their branches? | Recursive CTE, UNION ALL, cycle guard | Branch, Workshop, ServiceBay, Employee | The employee model has no supervisor relationship. We follow the actual branch to workshop to bay hierarchy. Branches are roots even when a manager is missing. The bay node uses its composite key. The path rejects repeated nodes, and SQL Server limits recursion. |

## E. Finance

| Query | Business question | SQL concept | Tables | How to read the result |
|---|---|---|---|---|
| Q29 | What were the monthly cash inflows, outflows and net amounts by branch and category? | GROUP BY, conditional SUM, date arithmetic | FinancialTransaction, Branch | In adds to net cash and Out subtracts. We show category totals so sales receipts, refunds, expenses and procurement remain visible. Reversals contribute once at their posting time with their recorded direction. |
| Q30 | How does monthly spending compare with the budget for each branch and category? | FULL OUTER JOIN, CTE, CASE | FinancialTransaction, BranchBudget, Branch | The outer join keeps unused budgets and spending without a budget. We group all procurement subcategories under Procurement and net any In corrections against Out spending. |
| Q31 | Which booking invoices disagree with the booking price or recorded payment settlement? | CTE, LEFT JOIN, CASE, conditional SUM | Booking, Branch, Invoice, Payment | We compare invoice totals, net receipts and settlement states. A Void invoice has zero collectible balance. Valid unpaid balances appear in Q12. This report lists exceptions such as overpayment, a missing invoice on a confirmed sale or a Paid invoice with an outstanding balance. |
| Q32 | Which ledger entries are refunds or reversals, and what earlier transactions relate to them? | Self join, LEFT JOIN, GROUP BY, UNION ALL | FinancialTransaction, Payment, Invoice, Branch | A reversal points directly to its original ledger entry. A refund points to an invoice through Payment. We list the earlier positive receipt count and amount on that invoice and show the receipt ID only when there is exactly one. |
| Q33 | How does each branch's net cash movement accumulate across ledger days? | Ordinary CTE, running SUM OVER, window partitioning | FinancialTransaction, Branch | We compute daily net movement and accumulate it within each branch at Pakistan day boundaries. Days with no postings are absent. |
| Q34 | Which above-average ledger postings are largest, and how do they compare with monthly averages? | TOP with ORDER BY, correlated subqueries, ALL, ANY | FinancialTransaction, Branch | We take the 50 largest original postings above their branch's overall average amount. ALL tests whether a posting beats every monthly branch average. ANY tests whether it beats at least one. We compare posting magnitude across categories. |
| Q35 | How often did each role approve or reject each request type, and how long did it take? | INNER JOIN, GROUP BY, AVG, date arithmetic | ApprovalAction, ApprovalRequest, AppUser, Role | We count Approved and Rejected actions and average the time from request to decision. The role is the deciding account's current role, since action history stores the actor ID. |

## Course concept coverage

| Concept | Example queries |
|---|---|
| INNER JOIN | Q01, Q08, Q15, Q22, Q29 |
| LEFT JOIN | Q02, Q12, Q23, Q25, Q31 |
| FULL OUTER JOIN | Q30 |
| Self join | Q32 |
| GROUP BY | Q02, Q08, Q20, Q24, Q29 |
| HAVING | Q04 |
| Nested subquery | Q14, Q34 |
| Correlated subquery | Q09, Q14, Q18, Q34 |
| EXISTS | Q09 |
| NOT EXISTS | Q06, Q14, Q18 |
| IN | Q06, Q20, Q22, Q24, Q35 |
| ALL | Q34 |
| ANY | Q34 |
| UNION | Q06 |
| EXCEPT | Q21 |
| INTERSECT | Q21 |
| CASE | Q02, Q13, Q17, Q19, Q30, Q31 |
| Ordinary CTE | Q03, Q04, Q11, Q33 |
| Recursive CTE | Q05, Q28 |
| RANK | Q09 |
| ROW_NUMBER | Q04, Q11 |
| LAG | Q07 |
| Running totals with SUM OVER | Q05, Q33 |
| PIVOT | Q10 |
| Date arithmetic | Q01, Q07, Q10, Q16, Q17, Q35 |
| Conditional aggregation | Q13, Q16, Q20, Q22, Q24, Q26, Q29 |
| Relational division with nested NOT EXISTS | Q14 |
| TOP with ORDER BY | Q17, Q26, Q27, Q34 |
| Window partitioning | Q03, Q04, Q05, Q07, Q09, Q11, Q23, Q27, Q33 |

## Live validation

We executed each batch and read every output row. We saved the exact result count and up to ten rows per query in [query_results.txt](query_results.txt). All 35 ran successfully. We got 32 nonempty results and three valid empty results. The whole submission also ran successfully in sqlcmd from `master`. The existing full data audit passed all 29 checks with zero violations.

- Q14 checked Fortuner Legender (3 available units), Sportage FWD (3), HS Essence (3) and H6 HEV (5). We separately counted completed drives by customer across this set. Of 443 customers with at least one qualifying drive, the highest coverage was two of the four variants. No customer completed the full set.
- Q27 checked 79,998 completed jobs. Their opening-to-completion times follow the seed pattern. The largest ratio to the matching workshop and type average was 1.000 to three decimal places, below the 2.0 cutoff.
- Q31 found no exceptions. We separately reconciled 39,000 Paid booking invoices to net receipts of PKR 298,148,120,000.00. The 100 Void booking invoices had zero net receipts. We matched all 146,770 payments to one equal signed ledger posting per payment.
- Q13 matched the independent count of 60,000 distinct booked inquiries and 39,000 distinct delivered inquiries from 300,000 sales inquiries. The chain rates were 20.00% and 13.00%. Q15 and Q16 accounted for the same 988 currently Available vehicles.
- Q05 matched an independent October 2026 check that took each inquiry's last history row before the month ended. The seven status counts were 1,571 Booked, 28,250 Contacted, 35,650 Delivered, 159,851 Lost, 48,197 Negotiation, 19,233 New and 1 TestDrive.
- Q30 had 540 budget rows and actual spending in 437 branch, month and category combinations. All spending combinations had a budget, and none reached 90% of its allocation. Net spending was PKR 163,455,430.00.
- Q32 found 100 approved refunds totalling PKR 145,130,000.00. The live seed has no ledger reversal entries, so the reversal branch ran against an empty input. The refund layout links the earlier receipts through their invoice.
- Q33 matched each of the 12 closing branch totals to an independent sum of signed ledger entries.

The first Q05 run took about 84 seconds. We combined month and status changes before adding calendar rows so SQL Server could build the history aggregate once. The final run took less than one second. We reduced Q14 from about 17 seconds to under two seconds by filtering customers who have a drive in the required set before evaluating the division. The full four-variant test remains in place.

The result file summarizes the actual plans for Q07, Q34, Q14 and Q05. Q07 scanned and sorted the 1,099,220 history rows before computing LAG. It had the longest end-to-end time because the runner read the full history result. Q34 uses multiple ledger scans and aggregates for its branch and monthly benchmarks. Q14 uses several vehicle and drive lookups to resolve the anti-joins. Q05 aggregates history changes and combines them with the calendar before calculating the running counts. We saw no spill warnings in those plans.

## SSMS 22 viva

1. Connect to `localhost\SCMS2022` with Windows Authentication. Select `ScmsDB` in the database dropdown. For this local instance, select **Trust server certificate** if the connection dialog requires it.
2. Use **File > Open > File** to open [queries.sql](queries.sql). Use **Ctrl+F** to find the comment for the query.
3. Select the comment, any DECLARE lines and the whole SQL statement up to the next `GO`. Press **Ctrl+D** for Results to Grid and **F5** to execute the selection.
4. Capture the query comment, visible result columns and the SQL Server status line. For a plan demonstration, toggle **Ctrl+M**, run the selection again and open the Execution Plan tab.

We captured these seven grids after executing the queries in SSMS 22 against the live database.

| SSMS screenshot | What we show |
|---|---|
| [Q01](SSMS_Evidence/Q01.png) | A lead's first-contact deadline and time waiting. |
| [Q08](SSMS_Evidence/Q08.png) | Billed sales grouped by selling branch and vehicle model. |
| [Q10](SSMS_Evidence/Q10.png) | Twelve delivery-month columns produced by PIVOT. |
| [Q13](SSMS_Evidence/Q13.png) | The chain row with 20.00% booking and 13.00% completed sale conversion. |
| [Q16](SSMS_Evidence/Q16.png) | All four ageing buckets for the current available stock. |
| [Q22](SSMS_Evidence/Q22.png) | The active jobs and the overdue count by priority. |
| [Q33](SSMS_Evidence/Q33.png) | Daily signed movements and their running totals for a branch. |
