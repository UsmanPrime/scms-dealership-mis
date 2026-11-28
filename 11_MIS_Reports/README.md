# Management reports

We ran these reports in the SQL Server 2022 verification clone on 24 November 2026. The figures represent classroom data, including retained verification fixtures. The exported summaries use all branches and dates. We use Pakistan time for day and month boundaries.

| Report | Main finding | PDF | SQL summary CSV | Edge preview |
| --- | --- | --- | --- | --- |
| Sales performance | 39,015 non-cancelled bookings, 39,003 deliveries and PKR 298,161,770,000 in paid invoiced sales. Suzuki Cultus led with 6,007 deliveries. | [PDF](Sales_Report.pdf) | [CSV](mis-sales-summary.csv) | [Screenshot](screenshots/sales-live.png) |
| Inventory and ageing | 985 Available, 12 Reserved, zero Sold and 39,003 historical Delivered vehicles. 768 available vehicles are over 90 days old. Eleven part balances are at or below reorder. | [PDF](Inventory_Report.pdf) | [CSV](mis-inventory-summary.csv) | [Screenshot](screenshots/inventory-live.png) |
| Lead response and delivery | 300,010 inquiries, 19,196 open uncontacted hot leads, 719.99 minutes average response and 95.99 hours average booking to delivery. | [PDF](Leads_Delivery_Report.pdf) | [CSV](mis-leads-summary.csv) | [Screenshot](screenshots/leads-live.png) |
| Financial management | PKR 298,298,945,668 net receipts and PKR 298,135,490,237 net cash movement after expense and procurement activity. No outstanding invoices in this extract. | [PDF](Financial_Report.pdf) | [CSV](mis-finance-summary.csv) | [Screenshot](screenshots/finance-live.png) |
| Approval workflow | Two pending, 109 approved or executed, one rejected and a 99.09% approval rate among decided requests. | [PDF](Approvals_Report.pdf) | [CSV](mis-approvals-summary.csv) | [Screenshot](screenshots/approvals-live.png) |

## Read the figures

- Sales filters use booking dates for booking and delivery outcomes and inquiry dates for booking conversion. The Delivery month rows assign completed sales to the actual delivery month within the filtered booking cohort. Invoiced sales sums paid booking invoices once per completed delivery. The branch filter uses selling branch for bookings and preferred branch for conversion. Vehicle and inquiry make and model can differ. Booking conversion uses one qualifying booking outcome per inquiry.
- Inventory applies receipt dates and current branch, make or model to vehicles. Ageing uses current age from receipt, so a date filter is a receipt cohort. Available stock over 90 days is the slow-moving measure. Utilization is Reserved plus Sold divided by Available plus Reserved plus Sold. Reorder and bay numbers are current branch snapshots. Bay utilization divides Occupied by usable bays in active workshops.
- Leads use inquiry date and preferred branch. The latest assignment supplies the consultant. First response uses the recorded first-contact timestamp or the earliest Contacted history event if needed. We count converted inquiry IDs once and use the booking tied to the first completed delivery when several bookings exist. Service inquiries are included in the lead report. A next-day response can still be counted for an inquiry selected by its original date.
- Finance signs ledger amounts by direction. Sale receipts exclude expense, procurement and refund categories. Net receipts subtract net refunds. Net cash includes signed expense and procurement activity. Outstanding balances subtract all signed payments from the selected non-void invoices. Budget comparisons use full calendar months and compare categories to net posted expense or procurement. An invoice dated inside a filter can have a later payment.
- Approvals use request dates and branch. Executed requests count among approvals. The rate uses approved and rejected decisions. Mean decision time uses recorded timestamps. Decision makers come from the latest Approved or Rejected action. A pending request with a positive policy threshold and an amount at or above it is the priority proxy.

## Verify the results

We compared additive summary fields against the branch partitions and independent base-table queries. Sales invoice totals, counts by vehicle status, inquiry volume, signed ledger amounts, outstanding balances and approval counts reconciled. We ran branch, date, make and model, and consultant filter cases and all drill-down types on the clone. Our `ISB-01` November 2026 date sample returned 155 bookings and 154 deliveries between 1 and 24 November inclusive.

For the historical `ScmsDB_WebVerify` environment, the reviewer used [Verify_Clone.sql](Verify_Clone.sql). It reads source tables and catalogs and checks that a scoped consultant receives error 50012 when requesting company sales. The independently executed report reads use `dbo.usp_WebRead` through the SQL audit connection with the active report actor in `SESSION_CONTEXT('app_user_id')`. The app uses the short-lived capability path for that actor.

## Live acceptance

For these saved MIS figures, we signed in as Administrator at `http://127.0.0.1:3080/`. The protected issuer and runner sent each read to `ScmsDB_WebVerify`. We compared the entire live response and the browser-generated CSV for each report with a direct query of `dbo.usp_WebRead` and its MIS source in [db/25_mis.sql](../db/25_mis.sql). All five live captures and PDF figures use the all-branch, all-date snapshot taken before the tagged workflow smoke.

| Report | Protected GET route | All-branch CSV rows | ISB-01 summary rows | Live screenshot |
| --- | --- | ---: | ---: | --- |
| Sales | `/api/data/mis-sales` | 184 | 52 | [Edge](screenshots/sales-live.png) |
| Inventory | `/api/data/mis-inventory` | 13 | 2 | [Edge](screenshots/inventory-live.png) |
| Leads | `/api/data/mis-leads` | 148 | 32 | [Edge](screenshots/leads-live.png) |
| Finance | `/api/data/mis-finance` | 32 | 21 | [Edge](screenshots/finance-live.png) |
| Approvals | `/api/data/mis-approvals` | 20 | 7 | [Edge](screenshots/approvals-live.png) |

All five passed an ISB-01 branch filter, two 50-row detail pages, ID sorting and an empty detail selection for 1 January 1900. We checked the 1280 by 720 layout, print output, HTTP 422 for an invalid date, refresh recovery after a simulated disconnect, and HTTP 401 after logout. Administrator and Finance could open all five reports. Inventory could open Inventory and Approvals. The Sales and Workshop accounts received HTTP 403 for all five company report endpoints.

The earlier screenshots linked in the first table are labeled SQL export previews. We keep the five PDFs and CSVs as dated evidence. Each complete live CSV was compared independently with SQL. Summary exports include all filtered summary rows. Detail exports contain the displayed page.

## Reconciliation after the tagged workflow

One additional booking and completed delivery brought the clone to 39,016 non-cancelled bookings, 39,004 deliveries and PKR 298,166,642,000 in paid invoiced sales. Available vehicles fell to 984. Reserved stayed at 12, Sold stayed at zero, and 768 available vehicles remained over 90 days old. The clone has 300,013 inquiries, 19,196 open uncontacted hot leads and a 719.99-minute mean first response. Approval totals are two pending, 112 approved or executed and one rejected.

After the smoke, the ledger shows PKR 298,448,948,668 in signed Sale receipts, PKR 145,131,000 in net refunds and PKR 163,455,431 in expenses and procurement. Subtracting refunds gives PKR 298,303,817,668 net receipts. Subtracting expenses and procurement gives PKR 298,140,362,237 net cash movement. The paid invoiced sales total follows delivered booking invoices. The ledger also includes other receipts and adjustments. The tagged invoice settled PKR 4,872,000 through two payments and two ledger postings. The outstanding balance across the clone remained zero.

## Decision support

The Decision Support Centre adds replenishment proposals and related-record reconciliation to the existing MIS screens. [Design and acceptance](Decision_Support.md)
