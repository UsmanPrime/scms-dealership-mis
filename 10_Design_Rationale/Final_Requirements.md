# Final requirements and focused acceptance

We treated the additional requirements and enhancements as mandatory. We checked the two course handouts, the receiving acceptance evidence, the role catalogue and the relevant procedures. Saved evidence is used where the implementation was unchanged.

| Project statement | Evidence and remaining scope |
| --- | --- |
| 1. Inquiry and booking | Branch, variant, type and time are recorded. The console filters priority and status. The saved inquiry, assignment, test drive and booking trace proves the main path. The new controls invoke the SQL transition procedure. SQL verified both transitions, the Lost reason and assignment closure. A four-client mixed test committed one operation per workload. The updated browser passed. High-volume throughput remains unmeasured. |
| 2. Sales team | Specialization, branch and capacity are stored. The assignment procedure allocates within the branch and updates consultant load. Status history and the role sales views show activity and performance. |
| 3. Inventory | The existing system tracks new, used, trade-in and individual VINs, parts, accessories, locations and balances. Saved tests cover reservation, transfer, delivery, stock alerts and Purchase movements. We added SQL reconciliation for issued, consumed and returned parts. The intake transaction accepted an eligible trade-in, registered one available vehicle, linked its used-vehicle details and posted the purchase expense once. The updated browser form passed. |
| 4. Service workshop | Free bays and active, urgent and warranty jobs are shown. The job procedure prefers available bays and balances load among workshops in the same city. We tested routing when one workshop had no usable bay, urgent overdue escalation when no bay was free, and placement on an authorized retry after a bay became free. The console invokes escalation on staff request. |
| 5. Finance | Existing payment and ledger flows cover cash, advances, lease settlement, installments, service billing, transport, commission, warranty and procurement. Branch budgets are compared with ledger spend. We added role-scoped recording of trade-in valuations and tested one stock-linked warranty expense reversal. SQL verified trade-in offer acceptance, saleable inventory and a single matching procurement expense. |
| 6. High-volume transactions | Bulk fixture and the saved 50-client same-chassis test show the targeted workload and race protection. A bounded concurrent test committed inquiry submission, booking and reservation, paired parts transfer and a PKR 25 expense. It did not measure high-volume throughput. |
| 7. Secure transactions | Saved commit, rollback, receipt race and atomic invoice, assignment and reservation evidence retained. New SQL operations use the same transaction pattern. |
| 8. RBAC | All five role dashboards and all nine classroom sign-ins tested. The new SQL procedures enforce the existing action permissions and branch or assignment scope. |
| 9. Approvals | The reviewed flows gate discounts, transfers, refunds and procurement, and record decision history. Approved procurement was executed and stock received. Vehicle receipt is available for eligible vehicle orders. The browser creates parts orders only. |
| 10. Data privacy | The genuine account check accepts salted bcrypt hashes. Existing encrypted fields, restricted SQL identities and operation-bound capabilities remain. No classroom or transport secret was copied into source or screenshots. |
| 11. MIS | All five endpoints returned data. We exercised Finance branch filtering, drill-down and CSV export through the browser. The inventory report measures current stock ageing. |
| 12. Audit | Financial changes, approval decisions, receipt and selected operational changes have timestamped audit records. The new valuation and part reconciliation write audit rows. We added timestamped login, logout and failed-password events plus identified mutating requests after capability validation. SQL verified the issuer-only grant, anonymous failure entry and audited single-use action. Dashboard reads and requests rejected before authentication are outside these logs. |
| 13. Database automation | Existing multi-row stock, status and financial audit triggers and role-filtered views remain intact. We verified the Return movement changed branch balance. We reused the existing view versus table comparison. |
| 14. Indexing | Existing single-column and composite indexes, execution plans, latency comparisons and write overhead evidence remain valid for the original workload. We did not rerun unrelated measurements. |
| 15. Frontend | Browser forms, real actions and filtered views are retained. The new visual assets were exercised against the actual backend. The new part reconciliation and trade-in valuation operations are available through role-scoped SQL. We added role-scoped web forms for valuation, acceptance, parts reconciliation and explicit inquiry transitions. Acceptance against the updated HTTP issuer passed. |
| 16. Database design | Existing corrected ERD, schema and normalization are unchanged. The new procedures use existing relations and keys. |
| 17. Rationale | Existing rationale retains the design, transaction, RBAC and indexes discussion. The new workflow note documents the two added transactions. |
| 18. Integration | Saved inquiry-to-service and procurement evidence remains. We tested login, role homes and MIS via the live disposable application. We verified the new SQL paths on the disposable instance and checked one status action through the restricted SQL bridge. Verification on the issuer serving the updated application passed. |
| 19. Advanced rationale | Existing latency, security, trigger and index trade-off evidence retained. |

The handouts require budget tracking, stock ageing, lead priority and approval history. They do not call for a budget editor, historical stock snapshots, or an approval-priority field. They ask for vehicle and parts request and transfer forms and records of manufacturer and parts procurement. They do not specifically name a vehicle procurement draft form.

## Final rubric interpretation

| Handout scope | What the release establishes |
| --- | --- |
| User actions, data changes and approval decisions | Mutation and authentication audit coverage is implemented. Dashboard reads and requests rejected before authentication lack full action auditing. The broad user-action traceability requirement is partially met. |
| High-frequency concurrent operations | The 50-client same-chassis race demonstrates booking conflict prevention. A four-client mixed test demonstrates simultaneous commits across four operations. Sustained, high-volume mixed throughput was not measured, so there is a material evidence gap for that requirement. |
| Workshop escalation handling | Authorized staff can escalate urgent or overdue work, and the SQL procedure reroutes it when capacity allows. This meets the stated escalation-handling requirement. The handout requires automated assignment and does not explicitly require scheduled escalation. |
| Procurement | Vehicle and parts requests or transfers and receipt of eligible orders are covered; the web procurement draft form creates parts orders only. Vehicle purchase-order creation in the console is a scope limitation. The handout calls for manufacturer procurement records and approval handling but does not explicitly require a vehicle purchase-order draft form. |

We used the established course conventions in the new procedures. Our Lab 9 procedure exercises use parameters and explicit error handling. The Lab 10 trigger exercises use inserted and deleted as rowsets. Lab 11 uses BEGIN TRAN, COMMIT and ROLLBACK. Lab 12 uses joins and grouped views. We kept the SQL Server row and range locks because a second receipt, return or concurrent edit must observe a consistent state. We kept the existing capability-bound, parameterized web bridge. No unrelated SQL was rewritten.

See [final browser acceptance](Browser_Acceptance.md).

## Additional decision support

The low-stock alerts and audit trails remain part of the original requirements. The optional Decision Support Centre analyses those records without changing the transactions or their permissions. [Design and evidence](../11_MIS_Reports/Decision_Support.md)
