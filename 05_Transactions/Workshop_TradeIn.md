# Workshop part reconciliation and trade-in valuation

The two operations use the existing database tables and SQL role permissions. They are available as SQL procedures. The browser forms are unchanged.

- Reconcile an active job's issued part with dbo.usp_ReconcileJobPart. Pass the job ID, item ID, final consumed quantity and final returned quantity. The total must equal issued units. A replay with the same values does not add another movement. The job row is locked during the operation, and workshop staff are scoped to their branch. A Return movement restores stock through the existing trigger. Consumed units do not deduct stock a second time. A warranty return uses the existing ledger reversal link when the issue expense can be attributed unambiguously.
- Record an offer with dbo.usp_RecordTradeInValuation using a contacted trade-in inquiry. The inquiry supplies the customer, branch and variant. An active assigned consultant at the branch or an Administrator can record the offer. The procedure returns its valuation ID and audits that ID. The quote retains the market value internally. This operation records an offer. Acceptance and vehicle intake still require an operational workflow.
- Run direct SQL only using an authorized role and trusted application user context in the disposable database. Do not run the acceptance examples against either protected database.

Our SQL Server fixture recorded valuation 2 and denied the unassigned consultant. The workshop return moved stock from one to two and created one linked expense reversal. Over-reconciliation and cross-branch attempts failed. Repeating the return left one movement and one reversal. A separate consumed unit was recorded without a second stock deduction.

These changes add two procedures and four procedure EXECUTE grants. Table, trigger and index definitions are unchanged. We regenerated the academic procedure and trigger bundle from the numbered SQL sources.
