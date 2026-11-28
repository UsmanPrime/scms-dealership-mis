# Decision Support Centre

The course statement requires low-stock warnings and financial audit trails. SCMS already provides those features. This addition uses the same data to help staff choose a next step and review discrepancies. MIS describes recorded activity. The Decision Support Centre interprets related records using fixed SQL rules.

## Inventory replenishment

We start with items whose on-hand stock minus reserved units is below the branch reorder level. We subtract only unreceived quantities from ordered parts and accessory lines at the destination. For each other active branch, transferable units equal available units minus that branch's own threshold, floored at zero. A windowed sum ranks eligible sources and caps each contribution at the remaining shortage.

The report recommends waiting for ordered stock, transferring from one or more sources, transferring and procuring the remainder, or procuring the full remainder. Suggestions for different destinations are independent. They may share a source, so management must confirm its current balance before approving a transfer. Outstanding orders can be late or cancelled. We do not treat them as on-hand stock or as source surplus. The existing transfer path still checks available stock when it executes.

## Financial reconciliation

We use one row per check. SQL counts linked records and compares the branch, amounts, direction or status required by the posting rule. The summary counts eligible checks, reconciled checks and exceptions. The detail views show filtered exceptions or all eligible checks. Open a reference to see related identifiers and, where the role has access, navigate to the related SCMS record. Export applies to the displayed page and filters.

| Check | Expected event |
| --- | --- |
| Payment ledger | One original posting for each recorded payment, with its type, branch, amount and direction. An advance or installment does not have to settle the invoice. |
| Procurement expense | One original expense for a received order at the sum of its line costs. An ordered or partly received line does not require this final posting. |
| Executed refund | A refund receipt tied to the executed approval, booking and approved amount. Its ledger posting is also checked in the payment category. |
| Trade-in expense | One linked purchase expense when acceptance creates a saleable vehicle. The reference uses the description written by the acceptance procedure. |
| Warranty postings | Positive-cost issues match their expense. Returned units match an inflow linked to the original warranty expense. |
| Procurement stock | Posted purchase quantities equal received units to date. Orders with repeated item lines have no movement line key, so this check skips those ambiguous lines. |
| Vehicle delivery | A delivered booking and vehicle agree with the delivery record and required settlement and documents. Delivered vehicles without a linked delivery path are exceptions. |
| Paired stock transfer | A transfer movement has one opposite movement with the same reference, item and quantity. |

The checks ignore unrelated ledger reversals when counting original postings. The warranty check verifies the explicit reversal relationship. Older records missing the reference convention may need manual review. These checks do not cover an external bank statement, arbitrary ledger reversals or the physical delivery date of incoming orders.

## SQL and access

The two stored procedures, `usp_DssReplenishment` and `usp_DssReconciliation`, are installed by the existing web bridge script. They use joins, grouped counts and sums, `CASE`, `EXISTS`, and scoped temporary results. Existing stock views and the operation-bound read capability remain in place. There are no persistent schema changes or new application grants. Administrators can filter across branches. Inventory and Finance use their own branch for the respective module. Inventory source proposals show only the suggested quantity and branch reference. The reports never execute a transfer, approve an order, or post a financial entry. [Canonical bridge SQL](../db/24_web.sql)

## Focused acceptance

On the disposable verification database, rollback-only SQL fixtures exercised no shortage, sufficient transfer, partial transfer plus purchase, no donor, reservations, protected source minimum, and ordered incoming quantities. A missing procurement posting, duplicate posting and incorrect amount all produced exceptions. A valid partial stock receipt reconciled, and draft and cancelled orders were excluded from final expense checks. Role and branch restrictions passed. The fixture left no test orders behind and kept integrity checks enabled.

The browser showed six shortages and 38 eligible, reconciled financial checks with zero exceptions in the settled dataset. The exception detection cases existed only inside the rollback fixture. Live tests passed date and category filters, an authorized drill-down, CSV export, mobile navigation, and role and branch denials. Stock, movement and ledger fingerprints matched across the browser reads. [Replenishment](../09_Frontend/screenshots/dss-replenishment.png) · [Financial reconciliation](../09_Frontend/screenshots/dss-reconciliation.png) · [Mobile](../09_Frontend/screenshots/dss-mobile.png)

The saved results use a fixture pinned to the historical `ScmsDB_ReceiptTest` database and its synthetic receipt dataset. The fixture requires that dataset and is outside the fresh-install path. It cannot run against the protected databases. [Focused SQL fixture](../db/tests/09_decision_support_fixture.sql)

## Viva walkthrough

1. As Administrator, open Inventory replenishment and select Recommendations. Pick a branch and item and explain the shortage, reservations and incoming units. Switch to Suggested source branches to show the quantities proposed by branch. Ask, “Can two destinations commit these suggestions together?” No. The same surplus can appear in both proposals, so staff check and submit them through the existing workflow.
2. Open Financial reconciliation, choose Procurement expense and switch to All eligible checks. Expand a reference and open the related order. Run the guarded fixture separately to demonstrate missing, duplicate and mismatched postings. Ask, “Why is an ordered line excluded from the expense check?” Receipt can be partial and the expense rule applies at completion. The received quantity can still be checked against stock movements.

The rubric does not promise extra marks for these additions.

## Procedure interface

| Procedure | Inputs | Outputs |
| --- | --- | --- |
| usp_DssReplenishment | Optional authorized destination branch, page offset and view | Shortage summary, recommendation detail or proposed source quantities |
| usp_DssReconciliation | Optional authorized branch, business-date range, category, page offset and view | Counts, exceptions or eligible checks with amounts, quantities and references |

Both use the current authenticated SQL actor. Detail and CSV use the same filtered report. [Runtime and report diagrams](../docs/Architecture_and_Workflows.md)
