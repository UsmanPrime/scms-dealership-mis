# SCMS live demonstration

Open the approved loopback console. Sign in with the privately supplied classroom fixture. Use a new clone-only reference for every new booking, receipt, job and transfer. Copy the IDs from the success notices and keep the same inquiry, vehicle, booking and invoice throughout. In the table below, the action names are the labels in the **New operation** menu. The workspace uses a single browser route, `/`.

| Step and role | Screen and action | Expected database evidence |
| --- | --- | --- |
| 1. Administrator | Sign in and open **Administrator sales** | User role and branch appear. Record a screenshot after sign-in. See [sales dashboard](../09_Frontend/screenshots/final-dashboard-desktop.png). |
| 2. Administrator | **Sales → Open inquiries**. Choose **New inquiry**. Use a seeded customer and note the inquiry ID. | One `Inquiry` and its initial `InquiryStatusHistory`. Search **Open inquiries** by the returned ID. |
| 3. Administrator | Choose **Assign sales consultant** with that inquiry and branch. | `usp_AssignConsultant` creates an active `ConsultantAssignment` where a consultant is eligible. Note its employee ID. |
| 4. Assigned consultant | **Open inquiries**. Choose **Mark inquiry contacted**. | `Inquiry.first_contact_at` and a Contacted history row record the event. |
| 5. Assigned consultant | **Sales → Test drives**. Choose **Schedule test drive**, **Start test drive**, then **Complete test drive**. | One `TestDrive` moves from Scheduled through InProgress to Completed. Search the returned drive ID. |
| 6. Assigned consultant | **Inventory → Available vehicles**. Pick an Available vehicle and choose **Book vehicle**. Use BankLease for the financed path or Cash for the full-payment path. Use the on-screen offer price. | `usp_BookVehicle` creates one `Booking` and sets `Vehicle.status` to Reserved. |
| 7. Administrator | Choose **Book vehicle** for the same chassis and a separate eligible assigned inquiry. | The attempt is rejected and the vehicle still has one non-cancelled booking. The unavailable vehicle path can return 50010. The [two-session evidence](../05_Transactions/SSMS_Evidence/T5_fifty_clients.png) shows the separate race. |
| 8. Finance officer | **Finance → Invoices**. Choose **Record payment** and select Advance for the active booking. | `usp_RecordPayment` creates or updates the invoice and records one `Payment` and one ledger posting. |
| 9. Finance officer | **Invoices**. Open the invoice ID to see **Invoice details**. | `InvoiceLine` entries sum to the issued amount with the documented tax and discount convention. [Finance ledger](../09_Frontend/screenshots/final-finance-dashboard.png). |
| 10. Finance officer | **Record payment** using the correct settlement type for the booking and the unpaid balance. | `Invoice.status='Paid'` and the booking is fully paid. Check the signed payments against the invoice. |
| 11. Assigned consultant | **Sales → Bookings**. Choose **Deliver vehicle** and confirm handover details. | One `Delivery`, a Delivered booking and vehicle, and a linked `CustomerVehicle`. |
| 12. Workshop manager at selling branch | **Service → Workshop board**. Choose **Open service job** using the CustomerVehicle ID from delivery. | One `ServiceJob` at the relevant branch. [Workshop board](../09_Frontend/screenshots/final-workshop-desktop.png). |
| 13. Workshop manager | Choose **Issue a part to a service job** for a stocked item. Review **Parts and accessories**. | The issue procedure posts one movement. Available quantity and job value reflect the issue. |
| 14. Inventory manager | **Inventory → Parts and accessories**. Choose **Transfer parts or accessories** and inspect **Stock movements** by item. | Two `StockMovement` entries with one reference and equal opposing deltas. [Inventory screen](../09_Frontend/screenshots/final-inventory-dashboard.png). |
| 15. Finance officer | Compare **Invoices**, **Invoice details** and **Monthly ledger**. If reviewing an approval, open **Approval queue** and use an eligible separate employee. | Show invoice balance zero and one ledger posting per payment. A self-decision from the same account or employee is denied. [Approval screen](../09_Frontend/screenshots/console-approval.png). |
| 16. Administrator or finance officer | **MIS reports**. Open each of the five screens. Apply a branch, use a detail view, export CSV and open print preview. | Summary and detail return from the clone. Compare the report to [the exported results](../11_MIS_Reports/README.md). |

Use the same branch for the workshop role and delivered customer vehicle. If a complete new trace is impractical during the viva, start from the retained, previously verified evidence listed in the checklist.

## Decision Support Centre

1. As Administrator or Inventory Manager, open **Inventory replenishment**. Select **Recommendations**, pick a shortage and talk through available, incoming and proposed units. Switch to **Suggested source branches**. Explain that suggestions for multiple destinations can share the same surplus.
2. As Administrator or Finance Officer, open **Financial reconciliation**. Compare the three summary counts, filter **Procurement expense**, select **All eligible checks**, and expand an order reference. Open the related record and export the displayed page.
3. Show the saved rollback-fixture results for missing, duplicate and incorrect postings. Run that fixture only in its approved disposable setup. The settled browser data showed zero exceptions. [DSS design and viva](../11_MIS_Reports/Decision_Support.md)

## Team roles for the viva

Usman Ibrahim (24i-2038), Project Lead & Database Developer, introduces the project and can walk through the transaction, authorization and financial reconciliation examples. Alishba Inam (24i-2036), Database & Frontend Developer, can explain the ERD and normalization and demonstrate the console, MIS and inventory replenishment. These are suggested presentation responsibilities. Both members can explain the integrated workflows and verification results. [Team responsibilities and contribution record](../docs/Contributions.md)
