# Phase 8 Views and Performance Comparison

Usman Ibrahim (24i-2038) and Alishba Inam (24i-2036)

Smart Car Showroom Management Information System

## 1. Views and their purpose

We used ordinary SQL Server views to give each role a defined set of columns and to reuse joins and totals. The full definitions and grants are in the accompanying `views.sql`. We used the data already loaded in ScmsDB.

| View | Definition and authorized SQL role |
| --- | --- |
| `vw_Consultant_VehicleStock` | Consultant. One row per available vehicle, joining branch, variant, model and make. The offer is the asking price when present and the variant list price otherwise. |
| `vw_Finance_LedgerSummary` | Finance. One row per branch, Pakistan calendar month and ledger category. Counts postings, sums inflows and outflows, and calculates net cash in PKR. |
| `vw_Report_SalesByBranchModel` | Admin and Finance. One row per selling branch and model. Counts delivered sales with a settled booking and paid invoice, and sums paid invoice totals in PKR. |
| `vw_Inventory_BranchStock` | Inventory. One row per branch and stocked active item. Joins the item and branch labels and subtracts reserved quantity from on-hand quantity. |
| `vw_Workshop_JobBoard` | Workshop. One row per queued, in-progress or waiting-parts job in the branch of the employee resolved from trusted session context. Checks the active application identity and `servicejob.read`. |

### Read examples

```sql
SELECT branch_code, make_name, model_name, offer_price_pkr
FROM dbo.vw_Consultant_VehicleStock
WHERE branch_code = 'KHI-02';

SELECT model_name, delivered_sales, invoiced_sales_pkr
FROM dbo.vw_Report_SalesByBranchModel
WHERE branch_code = 'KHI-02';
```

## 2. Security and validation

We granted SELECT on each dbo-owned view to its listed roles. With the same dbo owner on the base objects, SQL Server checks the right to read the view and can follow the ownership chain. The existing direct base-table denials still apply to direct queries. The consultant projection has no purchase cost, margin, customer CNIC, phone or payment reference. The workshop board also omits customer and financial details.

The sales report contains branch-wide financial totals. Its grants are limited to Admin and Finance, whose existing report permission covers all sales. Consultants have an own-sales scope. This view would expose other consultants' results if granted to them.

We verified that the workshop view returns no rows when application context is missing. With valid trusted context, it returns only open jobs in the branch linked to the resolved employee. The view checks the active WorkshopManager identity and read grant. It accepts no branch parameter.

Backend authentication and connection pooling have yet to be implemented or tested. A direct SQL caller with Workshop-role credentials can potentially supply another application identity through writable session context. The future backend must keep database credentials inaccessible to clients, authenticate each user and derive `app_user_id` from the authenticated server-side session. It must set that context on the same SQL connection used for the view query and replace or clear the context on connection reuse. We must test sequential users, unauthorized identities, failed requests and connection reuse. If we later allow untrusted direct Workshop-role SQL connections, we must revisit the security design because session context alone cannot establish the caller's identity.

We used the five existing test users and ran 25 view SELECT attempts. The six allowed combinations succeeded and the other 19 were denied. We also tested five sensitive base columns under each user. All 25 reads were denied, including Finance's direct ledger read. Selecting `purchase_cost` from the consultant view produced SQL Server error 207.

We deployed the submission script twice, reconciled report counts and money totals against base data, and checked the existing 42 EXECUTE grants across 18 procedure entry points. A transaction exercised booking and reservation, full payment and invoice posting, and parts stock reservation. We rolled back the business rows and verified that availability returned to its original value. SQL Server may still consume identity and sequence values during rolled-back tests.

### Actual output excerpts

| Query | Example from the live result |
| --- | --- |
| Available vehicles | KHI-02, Honda Civic Oriel, model year 2025, offer PKR 8,700,000 |
| Monthly cash ledger | KHI-02, September 2025 Expense, 3,748 postings, net PKR -1,688,670 |
| Delivered sales | KHI-02, Toyota Corolla, 461 sales, PKR 2,766,000,000 invoiced |
| Parts and accessory stock | KHI-02, DEMO-FILTER, 300 on hand, 0 reserved, 300 available |
| Open workshop jobs | PSH-01, JC-DEMO-4, bay 1, Urgent, WaitingParts |

## 3. Measured latency

We ran the pairs on local SQL Server 2022 Developer (16.0.1000.6, compatibility 160). The loaded data included 40,000 vehicles, 60,000 bookings, 39,000 deliveries, 501,825 ledger entries and 80,000 service jobs. We verified that the existing full backup was readable with RESTORE VERIFYONLY.

We used KHI-02 for the first four pairs and one active PSH-01 workshop identity for the fifth. Each direct query inlined the view's joins, columns, predicates and grouping and used the same outer filter. We compared all result values in both directions with EXCEPT and checked row counts. Each result has a unique row key based on its IDs or grouping columns.

We warmed both forms, then ran 11 timed executions per form in alternating order. SQL Server measured statement wall time using SYSUTCDATETIME and DATEDIFF_BIG around each SELECT. These intervals include result production and can reflect waits during output. We captured actual execution-plan XML separately with SET STATISTICS XML ON. We left the existing cache and indexes in place.

| Query | Rows each | View median (ms) | Direct median (ms) | View range (ms) | Direct range (ms) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Available vehicles | 161 | 13.587 | 14.047 | 10.185 to 15.004 | 7.075 to 15.016 |
| Monthly cash ledger | 43 | 78.956 | 77.795 | 69.708 to 122.572 | 67.369 to 177.246 |
| Delivered sales | 11 | 176.063 | 177.496 | 171.770 to 185.961 | 167.930 to 201.591 |
| Parts and accessory stock | 6 | Below timer resolution | Below timer resolution | Below resolution to 1.007 | Below resolution to 1.509 |
| Open workshop jobs | 1 | 37.189 | 40.405 | 34.142 to 43.086 | 36.095 to 41.854 |

### Actual execution-plan observations

| Query | Plan hash for both forms | Main operators |
| --- | --- | --- |
| Available vehicles | `0xCB39C6F87725EBA2` | Nested Loops with index seeks and a clustered index scan. |
| Monthly cash ledger | `0xCB55D4D15E60396C` | Parallel plan with Hash Match and a clustered index scan. |
| Delivered sales | `0x701CBBC50583AD3D` | Stream Aggregate after Sort and joins including Hash Match. |
| Parts and accessory stock | `0x2DB6136D5A800BD4` | Nested Loops with index seeks. |
| Open workshop jobs | `0x56C0A6A71B9B69D2` | Nested Loops with a clustered index scan. |

The two forms had the same plan hash and physical operator sequence in all five pairs. SQL Server expanded each ordinary view into its defining query. The sales pair was the slowest median and joined multiple tables before grouping. The ledger plan used parallel workers, and even those identical plans had a wide timing spread. For the six-row stock query, most runs of each form finished within one timer tick. A recorded zero indicates unchanged timestamps. We label those medians and range minima as below the observed timer resolution.

## 4. Viva and conclusion

**Why use a view when the plan stays the same?** We write the joins once, give callers a stable set of columns, and grant access to a named projection. SQL Server can still optimize the complete query.

**Why does hiding purchase cost in the view matter?** The view has no such column, and direct reads of the underlying column also fail under the existing SQL role. Both checks are needed for that boundary.

**Why count sales after joining Delivery and Invoice?** A delivery identifies a finished handover, and the paid invoice supplies the amount. Each booking has at most one delivery and one booking invoice. The joins count each eligible sale once before grouping by branch and model.

**Why can two timings differ with the same plan?** Cached data, worker scheduling and result output affect elapsed time. The workshop result had a lower median through the view in this run, while its separate plan capture took 40 ms through the view and 38 ms directly.

**What did we learn?** On this workload the view and direct forms produced the same rows and physical plans. We use the views for abstraction, reuse and controlled access. Indexes, query shape and workload affect performance. The results cover warm cache, one local instance, representative filters and no concurrent load test. The stock and workshop results were small. We did not measure cold cache or an indexed view.

### Reproducing the comparison

We load the project environment with `. .\tools\env\Enter-SCMS.ps1`, deploy `07_Views/views.sql` and run `python tools/bench/view_latency.py` with Windows authentication. The benchmark prints the result samples, timings and plan summaries. We run `db/tests/07_views_test.sql` for the role, reporting and workflow checks.

Course links include textbook sections 7.1 and 7.3 for joins and views, and section 30.2 for privileges. The project deliverables rubric lists this comparison under Deliverable 7.
