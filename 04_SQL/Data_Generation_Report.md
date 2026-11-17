# Phase 4 data generation

We loaded the demo and performance data into ScmsDB on SQL Server 2022 Developer. The execution log contains the starting counts, rehearsal, batch timings and final SQL results. The validation output includes the joined demo stories. [Load report](data_load_report.txt) | [Validation output](../db/tests/02_data_validation_output.txt)

## Load design

We keep the existing Phase 3 lookup records and add missing branches and catalogue entries by natural keys. The sample uses fictional Pakistani names, locations, vehicle trims and rupee amounts. It uses the approved encryption key and lookup hash function. The demo password list contains unique synthetic passwords. [Demo accounts](../docs/credentials.md)

We use numbered source rows and deterministic weights for the bulk load. Each band adds roughly 1 percent of the high-volume data. The first band also adds the employee roster and monthly budgets so every branch can take part in the rehearsal. Inquiry source numbers are mapped to their inserted identities. Each band commits with its own first inquiry marker. Reruns skip committed bands. A rollback removes the marker along with all writes from the failed band. Keep the `P4 Bnnn #1` inquiry markers for later reruns. The application lock serializes the two data scripts.

We measure two rates. Booking conversion counts distinct inquiries with one or more bookings of any status. It is 60,000 out of 300,000, or 20.00 percent. Delivery conversion counts distinct inquiries with a delivered booking. It is 39,000 out of 300,000, or 13.00 percent. The final validation checks that those bookings are fully settled and have corresponding deliveries. The 60,000 bookings include 20,988 cancellations and 12 pending reservations. There are no inquiries with repeated bookings.

The approved model allows a lead to book again after cancellation. The booking rate is two percentage points above the approximate 18 percent target. We kept the validated links, histories and financial records. Reaching 18 percent with 60,000 rows would require 6,000 booking rows beyond the first booking per inquiry.

The load includes 1,099,220 inquiry history rows, 2,495 test drives and 988 Available vehicles. The inquiry workload covers 196 dates. Lahore and Karachi have the busiest branches. Toyota and Suzuki account for about 69 percent of completed sales. Changan and KIA are represented in available stock. The bulk dataset contains one InProgress job and the demo contains one WaitingParts job. Both were overdue at the 18 November seed reference date. The final workshop audit adds deterministic examples of parts usage and returns to a subset of closed repairs and warranty jobs. The full loader applies this extension once based on existing job-part rows. It reconciles physical stock and records warranty costs. Closed repair consumables are included in the existing charge. Existing invoice totals and payments stay as loaded.

We seed payment ledger rows, approval actions, inquiry and vehicle history, stock movements and current bay occupancy directly. A completed no-charge warranty inspection closes with a paid zero-balance invoice and no payment entry. We will exercise the real side effects through procedures and triggers in Phases 6 and 7. Those objects should act on new DML events when installed. They should not replay these baseline rows.

## Final workshop audit

We define eligible jobs as repair or warranty jobs in progress, waiting for parts, completed or closed. Coverage rose from 1 of 16,710 (0.01 percent) to 3,145 of 16,710 (18.82 percent). The final counts include 1,319 of 5,281 repairs and 1,826 of 11,429 warranty jobs. The periodic demo service brings the overall count to 3,146 jobs with parts.

The extension adds five parts, 60 opening stock balances and 3,647 movements. We seed opening counts before the first job and issue parts after the job starts. Unused parts return before completion. The stock history stays within physical availability. Twelve branch-item balances are at or below reorder level, eight are strictly below and all have some stock. Procurement still has 102 orders and 102 lines. The Peshawar warranty job and Karachi Clifton periodic job remain the two active and overdue examples.

The extension posts 1,825 warranty expenses totalling PKR 262,740 to the workshops' branch budgets. The ledger now has 501,825 rows against the approximate 500,000 target. Each audit part appears on its paid service invoice as an included or warranty item with zero additional charge.

Parts, usage, returns and stock levels now support workshop joins, low-stock and allocation views, trigger fixtures and branch MIS summaries. The large inquiry, booking, job and ledger tables remain the main indexing workloads. Active workshop jobs and repeat bookings are sparse scenarios in the seed.

## SSMS 22 verification

1. Connect to `localhost\SCMS2022` with Windows Authentication. Expand **Databases**, **ScmsDB**, then **Tables**. Capture the server and table list in Object Explorer.
2. Open and run `tools/data/phase4_summary.sql` in Query Editor. Capture the engine and target counts, then the branch, sales and workshop summaries.
3. Open and run `db/tests/02_data_validation.sql` as the deployment owner in a fresh window. Capture the two sales, the Karachi lead, the transfer and the Peshawar warranty job from the result grids.
4. Capture the application role list and the final PASS rows for DBCC, the schema, encryption and bcrypt format. The script prints verification outcomes without displaying hashes, ciphertext or plaintext identifiers.

The saved evidence is from live SQL execution. We started the installed SSMS 22 executable. A connected Query Editor window was unavailable for capture during the run. We give the screenshot steps above.
