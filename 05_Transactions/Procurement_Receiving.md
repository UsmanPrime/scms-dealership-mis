# Receiving against a procurement order

We receive one existing order line at a time. A parts line covers a part or an accessory. A vehicle line covers one separately identified new vehicle per submit. Vehicle draft and ordering screens are outside this change. Receiving uses an eligible order already in the database. The draft parts screen still creates one line. The receipt procedure works with several lines on an order.

| Viva question | Answer |
| --- | --- |
| Why receive separately? | Approving and ordering authorizes the purchase. Delivery of stock is a later event. We update stock only when stock arrives. |
| Which procedure owns the transaction? | db/20_procedures.sql defines usp_ReceiveProcurement. It checks the authenticated user and locks ProcurementOrder with UPDLOCK and HOLDLOCK before reading the line. |
| How do we avoid receiving twice? | We compare the expected received count from the selected line with the locked current count. A retry with the same count after a successful receipt is stale. We reject anything bigger than the outstanding quantity. Both checks happen under the order lock. |
| What changes the balance? | A Purchase row in StockMovement makes trg_StockMovement_Apply update BranchStock. The procedure updates ProcurementOrderLine and leaves branch balance updates to the trigger. For vehicles we insert Vehicle and reuse chassis and engine uniqueness, status history and the vehicle outbox trigger path. |
| How does approval work? | Ordered status and ordered time are required. When an approval exists it must be executed and match the amount and branch. With no request, the active policy must allow the total under the existing direct-order rule. All web-created parts orders still follow approval. |
| Who may receive? | The pre-existing procurement.receive permission covers Administrator across branches and Inventory Manager at the order branch. The web bridge redeems the existing actor-bound capability, dispatches the allowed operation, and SQL checks permission and scope again. |
| When do we post the amount? | Approval and its execution do not post a live procurement ledger row. The sample data links completed receipts to procurement postings. We post the sum of line quantities times unit cost when all lines are filled. Intermediate receipts affect inventory and audit. A matching existing posting is reused. A conflicting posting requires Finance review. |
| What if the budget guard rejects the last receipt? | The whole final transaction rolls back, including the stock movement or vehicle, line update and audit changes. Earlier committed receipts remain. The rollback outcome is logged separately. |
| Which records show the result? | Reconcile Order Line, BranchStock or Vehicle, StockMovement or VehicleStatusHistory, AuditLog, FinancialTransaction and TransactionLog. The existing stock and finance triggers still handle alerts and financial audit. |

No core tables, columns, keys, triggers, views or indexes changed. The diagram, typed schema and normalization files still apply. The saved transaction and trigger PDFs describe the earlier tested scenarios. This companion documents the additional scenario. The [receipt evidence](Procurement_Receiving_Evidence.md) records our disposable SQL and browser acceptance. Use the [walkthrough](../12_Demo/Procurement_Receiving.md) on an approved test build.
