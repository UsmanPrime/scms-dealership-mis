IF DB_NAME() <> 'ScmsDB_WebVerify' THROW 50012,'Verification clone required.',1;
SET NOCOUNT ON;
SELECT name,state_desc FROM sys.databases WHERE name='ScmsDB_WebVerify';
SELECT COUNT(*) AS active_demo_users FROM dbo.AppUser WHERE is_active=1;
SELECT COUNT(*) AS enabled_triggers FROM sys.triggers WHERE is_disabled=0;
SELECT COUNT(*) AS report_views FROM sys.views;
SELECT name AS phase9_index FROM sys.indexes WHERE name IN
 ('IX_Vehicle_current_branch_id_status_variant_id','IX_FinancialTransaction_txn_at');
SELECT USER_NAME(grantee_principal_id) AS principal,OBJECT_NAME(major_id) AS entry_point,permission_name,state_desc
FROM sys.database_permissions WHERE grantee_principal_id IN (USER_ID('scms_web_issuer_test'),USER_ID('scms_web_runner_test'))
ORDER BY principal,entry_point;
SELECT COUNT(*) AS report_direct_grants FROM sys.database_permissions WHERE major_id=OBJECT_ID('dbo.usp_MisReport');
SELECT COUNT(*) AS duplicate_ledger_payment_links
FROM (SELECT payment_id FROM dbo.FinancialTransaction WHERE payment_id IS NOT NULL
      GROUP BY payment_id HAVING COUNT(*)>1) x;
SELECT COUNT(*) AS duplicate_booking_delivery_links
FROM (SELECT booking_id FROM dbo.Delivery GROUP BY booking_id HAVING COUNT(*)>1) x;
SELECT COUNT(*) AS unmatched_parts_transfers
FROM (
    SELECT transfer_ref FROM dbo.StockMovement WHERE transfer_ref IS NOT NULL
    GROUP BY transfer_ref
    HAVING COUNT(*)<>2 OR SUM(CASE WHEN movement_type='TransferIn' THEN quantity
                                  WHEN movement_type='TransferOut' THEN -quantity ELSE 0 END)<>0
) x;
SELECT i.invoice_no,i.status,i.total_amount,COUNT(p.payment_id) AS payments,COUNT(t.txn_id) AS postings,
       SUM(CASE WHEN p.payment_type='Refund' THEN -p.amount ELSE p.amount END) AS signed_payments
FROM dbo.Booking b JOIN dbo.Invoice i ON i.booking_id=b.booking_id
JOIN dbo.Payment p ON p.invoice_id=i.invoice_id
LEFT JOIN dbo.FinancialTransaction t ON t.payment_id=p.payment_id
WHERE b.booking_no='BK-2026-80efb699'
GROUP BY i.invoice_no,i.status,i.total_amount;

SELECT COUNT(*) AS bookings FROM dbo.Booking WHERE status<>'Cancelled';
SELECT COUNT(*) AS completed_deliveries,
       SUM(CASE WHEN i.status='Paid' THEN i.total_amount ELSE 0 END) AS invoiced_sales_pkr
FROM dbo.Delivery d JOIN dbo.Booking b ON b.booking_id=d.booking_id AND b.status='Delivered'
LEFT JOIN dbo.Invoice i ON i.booking_id=b.booking_id;
SELECT status,COUNT(*) AS vehicles FROM dbo.Vehicle GROUP BY status;
SELECT COUNT(*) AS inquiries FROM dbo.Inquiry;
SELECT COUNT(*) AS ledger_postings,
       SUM(CASE WHEN category='Sale' AND direction='In' THEN amount WHEN category='Sale' THEN -amount ELSE 0 END) AS sales_receipts_pkr,
       SUM(CASE WHEN category IN ('Expense','Procurement') AND direction='Out' THEN amount
                WHEN category IN ('Expense','Procurement') THEN -amount ELSE 0 END) AS expenses_pkr,
       SUM(CASE WHEN category='Refund' AND direction='Out' THEN amount WHEN category='Refund' THEN -amount ELSE 0 END) AS refunds_pkr,
       SUM(CASE WHEN direction='In' THEN amount ELSE -amount END) AS net_cash_pkr
FROM dbo.FinancialTransaction;
SELECT COUNT(*) AS outstanding_invoices,
       COALESCE(SUM(i.total_amount-COALESCE(p.receipts,0)),0) AS outstanding_pkr
FROM dbo.Invoice i
LEFT HASH JOIN (SELECT invoice_id,SUM(CASE WHEN payment_type='Refund' THEN -amount ELSE amount END) AS receipts
                FROM dbo.Payment GROUP BY invoice_id) p ON p.invoice_id=i.invoice_id
WHERE i.status<>'Void' AND i.total_amount>COALESCE(p.receipts,0);
SELECT status,COUNT(*) AS approval_requests FROM dbo.ApprovalRequest GROUP BY status;

DECLARE @restricted int=(SELECT TOP (1) u.app_user_id FROM dbo.AppUser u JOIN dbo.Role r ON r.role_id=u.role_id
                          WHERE u.is_active=1 AND r.role_name='SalesConsultant' ORDER BY u.app_user_id);
EXEC sys.sp_set_session_context 'app_user_id',@restricted;
BEGIN TRY
    EXEC dbo.usp_WebRead 'mis-sales',NULL,0,'[null,null,null,null,null,0]';
    THROW 50012,'Unexpected report access for the scoped consultant.',1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER()<>50012 OR ERROR_MESSAGE()='Unexpected report access for the scoped consultant.' THROW;
    SELECT ERROR_NUMBER() AS consultant_report_denied;
END CATCH;
EXEC sys.sp_set_session_context 'app_user_id',NULL;
GO
