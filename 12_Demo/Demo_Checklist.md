# Demo checklist

## Before opening the console

- [ ] Confirm `ScmsDB_Classroom` is online. Confirm the runner and issuer started from the protected copy and that both startup messages identify the same classroom database.
- [ ] Open the console on loopback. Sign in privately. Confirm the expected role and branch.
- [ ] Choose a seeded customer, available vehicle, eligible consultant and branch with workshop staff. Keep a second independently assigned inquiry for the duplicate attempt.
- [ ] Reserve references and record returned IDs. Do not reuse a reference for a different action.
- [ ] Keep the five exported MIS PDFs open for the report discussion.

## Reconcile a completed trace

Connect a reviewer-authorized SQL session to the classroom database and use the booking reference from this demonstration. The example shows the saved verification trace `BK-2026-80efb699` with invoice `INV-ISB-01-2026-000016` and job `JC-80efb699`.

```sql
DECLARE @booking_no varchar(20) = 'BK-2026-80efb699';
SELECT k.booking_id,k.inquiry_id,k.status,v.status AS vehicle_status,d.delivery_id
FROM dbo.Booking k JOIN dbo.Vehicle v ON v.vehicle_id=k.vehicle_id
LEFT JOIN dbo.Delivery d ON d.booking_id=k.booking_id
WHERE k.booking_no=@booking_no;

SELECT i.invoice_no,i.status,i.total_amount,
       SUM(CASE WHEN p.payment_type='Refund' THEN -p.amount ELSE p.amount END) AS signed_payments,
       COUNT(p.payment_id) AS payments,COUNT(t.txn_id) AS postings
FROM dbo.Booking k JOIN dbo.Invoice i ON i.booking_id=k.booking_id
LEFT JOIN dbo.Payment p ON p.invoice_id=i.invoice_id
LEFT JOIN dbo.FinancialTransaction t ON t.payment_id=p.payment_id
WHERE k.booking_no=@booking_no
GROUP BY i.invoice_no,i.status,i.total_amount;

SELECT job_no,status FROM dbo.ServiceJob WHERE job_no='JC-80efb699';
```

- [ ] Confirm one delivery, a paid invoice, signed payments equal to the invoice total and one posting for every payment.
- [ ] Confirm the inventory transfer has a matched send and receive. Confirm the workshop issue appears once.
- [ ] Test a denied operation from an ineligible role and sign out.
- [ ] Record the instance, branch, time and resulting IDs for a new run. Keep customer identity and classroom credentials out of recordings and exports.

## Decision support

- [ ] Verify the authorized DSS role and branch in the disposable classroom runtime.
- [ ] Show a replenishment proposal and a suggested source. Explain independent proposals.
- [ ] Show a financial category, an expanded reference and a CSV export. Keep the rollback-fixture results available. [DSS walkthrough](Demo_Script.md#decision-support-centre)
