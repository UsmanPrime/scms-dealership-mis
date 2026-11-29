USE ScmsDB;
GO
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
DROP TABLE IF EXISTS #Violations,#History,#DemoSales,#DemoLost,#DemoTransfer,#DemoWarranty,#Checks,#Advance;
DECLARE @scale int=COALESCE(TRY_CONVERT(int,SESSION_CONTEXT(N'scms_bulk_percent')),100);
SELECT @@SERVERNAME server_name,DB_NAME() database_name,SERVERPROPERTY('ProductVersion') product_version,
 CONNECTIONPROPERTY('auth_scheme') auth_scheme,SYSUTCDATETIME() verified_at,@scale expected_bulk_percent;

CREATE TABLE #Violations([Table] nvarchar(517),[Constraint] nvarchar(517),[Where] nvarchar(max));
INSERT #Violations EXEC ('DBCC CHECKCONSTRAINTS WITH ALL_CONSTRAINTS, ALL_ERRORMSGS, NO_INFOMSGS');
SELECT * FROM #Violations;

WITH StatusRows AS (
 SELECT 'Inquiry' entity,h.inquiry_id id,h.history_id,h.from_status,h.to_status,h.changed_at,i.inquiry_at created_at,i.status current_status,i.status_changed_at current_at
 FROM dbo.InquiryStatusHistory h JOIN dbo.Inquiry i ON i.inquiry_id=h.inquiry_id
 UNION ALL
 SELECT 'Vehicle',h.vehicle_id,h.history_id,h.from_status,h.to_status,h.changed_at,v.received_at,v.status,v.status_changed_at
 FROM dbo.VehicleStatusHistory h JOIN dbo.Vehicle v ON v.vehicle_id=h.vehicle_id
)
SELECT *,LAG(to_status) OVER(PARTITION BY entity,id ORDER BY changed_at,history_id) prev,
 ROW_NUMBER() OVER(PARTITION BY entity,id ORDER BY changed_at DESC,history_id DESC) last_row
INTO #History FROM StatusRows;
CREATE CLUSTERED INDEX ix_history ON #History(entity,id);

SELECT CONCAT(c.first_name,' ',c.last_name) customer,ib.branch_code inquiry_branch,bh.branch_code sale_branch,
 i.inquiry_id,CONCAT(e.first_name,' ',e.last_name) consultant,ca.assigned_at,v.chassis_no,m.model_name,va.variant_name,
 b.booking_no,b.status booking_status, inv.invoice_no,inv.total_amount, p.advance,p.balance,p.lease_amount,b.lease_bank bank,
 b.discount_amount,a.status discount_status,d.delivered_at,j.job_no service_job,
 CASE WHEN td.status='Completed' THEN 1 ELSE 0 END completed_test_drive
INTO #DemoSales
FROM dbo.Booking b JOIN dbo.Inquiry i ON i.inquiry_id=b.inquiry_id JOIN dbo.Customer c ON c.customer_id=i.customer_id
JOIN dbo.Branch ib ON ib.branch_id=i.preferred_branch_id JOIN dbo.Branch bh ON bh.branch_id=b.branch_id
JOIN dbo.ConsultantAssignment ca ON ca.inquiry_id=i.inquiry_id JOIN dbo.Employee e ON e.employee_id=ca.consultant_id
JOIN dbo.Vehicle v ON v.vehicle_id=b.vehicle_id JOIN dbo.Variant va ON va.variant_id=v.variant_id
JOIN dbo.VehicleModel m ON m.model_id=va.model_id JOIN dbo.Delivery d ON d.booking_id=b.booking_id
JOIN dbo.Invoice inv ON inv.booking_id=b.booking_id
JOIN dbo.TestDrive td ON td.inquiry_id=i.inquiry_id AND td.vehicle_id=v.vehicle_id
LEFT JOIN dbo.ApprovalRequest a ON a.booking_id=b.booking_id AND a.request_type='Discount'
LEFT JOIN dbo.CustomerVehicle cv ON cv.vehicle_id=v.vehicle_id AND cv.customer_id=c.customer_id
LEFT JOIN dbo.ServiceJob j ON j.customer_vehicle_id=cv.customer_vehicle_id AND j.job_no='JC-DEMO-1'
CROSS APPLY (SELECT SUM(CASE WHEN payment_type='Advance' THEN amount ELSE 0 END) advance,
 SUM(CASE WHEN payment_type<>'Advance' THEN amount ELSE 0 END) balance,
 SUM(CASE WHEN payment_type='LeaseDisbursement' THEN amount ELSE 0 END) lease_amount
 FROM dbo.Payment WHERE invoice_id=inv.invoice_id) p
WHERE b.booking_no IN ('BK-2026-DEMO01','BK-2026-DEMO02');
SELECT * FROM #DemoSales ORDER BY booking_no;

SELECT CONCAT(c.first_name,' ',c.last_name) customer,b.branch_code,i.inquiry_id,m.model_name,i.first_contact_at,
 CONCAT(e.first_name,' ',e.last_name) consultant,a.assigned_at,a.ended_at,i.status,i.lost_reason
INTO #DemoLost
FROM dbo.Inquiry i JOIN dbo.Customer c ON c.customer_id=i.customer_id
JOIN dbo.Branch b ON b.branch_id=i.preferred_branch_id JOIN dbo.ConsultantAssignment a ON a.inquiry_id=i.inquiry_id
JOIN dbo.Employee e ON e.employee_id=a.consultant_id JOIN dbo.Variant v ON v.variant_id=i.variant_id
JOIN dbo.VehicleModel m ON m.model_id=v.model_id WHERE i.notes='P4 demo 3' AND i.status='Lost' AND a.outcome='Lost'
AND NOT EXISTS (SELECT 1 FROM dbo.Booking k WHERE k.inquiry_id=i.inquiry_id);
SELECT * FROM #DemoLost;

SELECT t.transfer_id,v.chassis_no,b.branch_code sending,r.branch_code receiving,t.status,a.status approval,t.requested_at,v.status stock_status
INTO #DemoTransfer
FROM dbo.VehicleTransfer t JOIN dbo.Vehicle v ON v.vehicle_id=t.vehicle_id
JOIN dbo.Branch b ON b.branch_id=t.from_branch_id JOIN dbo.Branch r ON r.branch_id=t.to_branch_id
JOIN dbo.ApprovalRequest a ON a.transfer_id=t.transfer_id
WHERE v.chassis_no='SCMSDEMO000000013' AND v.current_branch_id=t.from_branch_id AND t.status='Requested' AND a.status='Pending';
SELECT * FROM #DemoTransfer;

SELECT CONCAT(c.first_name,' ',c.last_name) customer,j.job_no,w.name workshop,j.bay_no,j.job_type,j.priority,
 j.status,j.promised_at,j.escalation_level,cv.warranty_expires_on,i.sku,p.qty_issued,p.qty_consumed,p.unit_price,s.qty_on_hand,s.reorder_level
INTO #DemoWarranty
FROM dbo.ServiceJob j JOIN dbo.CustomerVehicle cv ON cv.customer_vehicle_id=j.customer_vehicle_id
JOIN dbo.Customer c ON c.customer_id=cv.customer_id JOIN dbo.Workshop w ON w.workshop_id=j.workshop_id
JOIN dbo.ServiceBay b ON b.workshop_id=j.workshop_id AND b.bay_no=j.bay_no
JOIN dbo.ServiceJobPart p ON p.service_job_id=j.service_job_id JOIN dbo.InventoryItem i ON i.item_id=p.item_id
JOIN dbo.BranchStock s ON s.branch_id=w.branch_id AND s.item_id=i.item_id
JOIN dbo.StockMovement m ON m.service_job_id=j.service_job_id AND m.item_id=i.item_id AND m.movement_type='Issue'
WHERE j.job_no='JC-DEMO-4' AND j.priority='Urgent' AND j.promised_at<SYSUTCDATETIME()
AND b.bay_status='Occupied' AND p.is_warranty_claim=1 AND s.qty_on_hand-s.qty_reserved<=s.reorder_level;
SELECT * FROM #DemoWarranty;

SELECT u.username,r.role_name,e.employee_no,e.first_name,e.last_name
FROM dbo.AppUser u JOIN dbo.Role r ON r.role_id=u.role_id JOIN dbo.Employee e ON e.employee_id=u.employee_id
WHERE u.username LIKE 'demo.%' ORDER BY u.username;

CREATE TABLE #Checks(label varchar(100),violations bigint);
OPEN SYMMETRIC KEY SymKeyScms DECRYPTION BY CERTIFICATE CertScms;
INSERT #Checks SELECT '50 tables, 472 columns and 50 primary keys',COUNT_BIG(*) FROM (
SELECT 1 AS violation WHERE (SELECT COUNT(*) FROM sys.tables)<>50 OR (SELECT COUNT(*) FROM sys.columns c JOIN sys.tables t ON t.object_id=c.object_id)<>472 OR (SELECT COUNT(*) FROM sys.key_constraints WHERE type='PK')<>50
) v;

INSERT #Checks SELECT '117 enabled and trusted FKs',COUNT_BIG(*) FROM (
SELECT 1 AS violation WHERE (SELECT COUNT(*) FROM sys.foreign_keys)<>117 OR EXISTS (SELECT 1 AS violation FROM sys.foreign_keys WHERE is_disabled=1 OR is_not_trusted=1)
) v;

INSERT #Checks SELECT '202 enabled and trusted CHECKs, 101 defaults and 24 filtered unique indexes',COUNT_BIG(*) FROM (
SELECT 1 AS violation WHERE (SELECT COUNT(*) FROM sys.check_constraints)<>202 OR EXISTS (SELECT 1 AS violation FROM sys.check_constraints WHERE is_disabled=1 OR is_not_trusted=1) OR (SELECT COUNT(*) FROM sys.default_constraints)<>101 OR (SELECT COUNT(*) FROM sys.indexes WHERE is_unique=1 AND has_filter=1 AND is_disabled=0)<>24
) v;

INSERT #Checks SELECT '102 permissions and 234 grants',COUNT_BIG(*) FROM (
SELECT 1 AS violation WHERE (SELECT COUNT(*) FROM dbo.Permission)<>102 OR (SELECT COUNT(*) FROM dbo.RolePermission)<>234
) v;

INSERT #Checks SELECT 'No FK or CHECK violations (DBCC)',COUNT_BIG(*) FROM (
SELECT 1 AS violation FROM #Violations
) v;

INSERT #Checks SELECT 'No duplicate natural keys (enabled unique indexes and explicit seed keys)',COUNT_BIG(*) FROM (
SELECT 1 AS violation FROM sys.indexes WHERE is_unique=1 AND is_disabled=1
UNION ALL SELECT 1 AS violation FROM dbo.Inquiry WHERE notes LIKE 'P4 B%' GROUP BY notes HAVING COUNT(*)>1
UNION ALL SELECT 1 AS violation FROM dbo.Customer WHERE email LIKE 'bulk%@customers.example' GROUP BY email HAVING COUNT(*)>1
) v;

INSERT #Checks SELECT 'No duplicate active booking or completed delivery per chassis',COUNT_BIG(*) FROM (
SELECT 1 AS violation FROM dbo.Booking WHERE status IN ('Pending','Confirmed','Delivered') GROUP BY vehicle_id HAVING COUNT(*)>1
) v;

INSERT #Checks SELECT 'Booking vehicle, branch, customer and assignment agree',COUNT_BIG(*) FROM (
SELECT 1 AS violation FROM dbo.Booking b JOIN dbo.Vehicle v ON v.vehicle_id=b.vehicle_id JOIN dbo.Inquiry i ON i.inquiry_id=b.inquiry_id JOIN dbo.Customer c ON c.customer_id=i.customer_id
WHERE i.preferred_branch_id<>b.branch_id OR i.variant_id<>v.variant_id OR c.cnic_hash IS NULL
OR (b.status='Delivered' AND (v.status<>'Delivered' OR v.current_branch_id<>b.branch_id OR i.status<>'Delivered'))
OR (b.status IN ('Pending','Confirmed') AND (v.status NOT IN ('Reserved','InTransit','Sold') OR i.status<>'Booked'))
OR NOT EXISTS (SELECT 1 AS violation FROM dbo.ConsultantAssignment a WHERE a.inquiry_id=b.inquiry_id AND a.consultant_id=b.consultant_id AND a.assigned_at<=b.booked_at
AND (a.ended_at IS NULL OR a.ended_at>=b.booked_at))
) v;

SELECT b.booking_id,SUM(p.amount) advance
INTO #Advance
FROM dbo.Booking b JOIN dbo.Invoice i ON i.booking_id=b.booking_id
JOIN dbo.Payment p ON p.invoice_id=i.invoice_id AND p.paid_at<=b.confirmed_at AND p.payment_type<>'Refund'
GROUP BY b.booking_id;
CREATE UNIQUE CLUSTERED INDEX ix_advance ON #Advance(booking_id);

INSERT #Checks SELECT 'Booking chronology, minimum advance and discount approval',COUNT_BIG(*) FROM (
SELECT 1 AS violation FROM dbo.Booking b JOIN dbo.Vehicle v ON v.vehicle_id=b.vehicle_id JOIN dbo.SalesConsultant sc ON sc.employee_id=b.consultant_id
LEFT JOIN #Advance h ON h.booking_id=b.booking_id
WHERE b.booked_at<v.received_at OR (b.cancel_reason='Expired' AND b.cancelled_at<DATEADD(hour,72,b.booked_at))
OR (b.confirmed_at IS NOT NULL AND
(GREATEST(100000,(b.agreed_price-b.discount_amount-b.trade_in_credit)*0.05)>COALESCE(h.advance,0)
OR (b.discount_amount*100>b.agreed_price*sc.discount_limit_pct AND NOT EXISTS (SELECT 1 AS violation FROM dbo.ApprovalRequest a
 WHERE a.booking_id=b.booking_id AND a.request_type='Discount' AND a.status='Executed' AND a.executed_at<=b.confirmed_at))))
) v;

INSERT #Checks SELECT 'Reservations have an active booking',COUNT_BIG(*) FROM (
SELECT 1 AS violation FROM dbo.Vehicle v WHERE v.status IN ('Reserved','Sold') AND NOT EXISTS
(SELECT 1 AS violation FROM dbo.Booking b WHERE b.vehicle_id=v.vehicle_id AND b.status IN ('Pending','Confirmed'))
) v;

INSERT #Checks SELECT 'Delivered vehicles have a settled delivery',COUNT_BIG(*) FROM (
SELECT 1 AS violation FROM dbo.Vehicle v WHERE v.status='Delivered' AND NOT EXISTS
(SELECT 1 AS violation FROM dbo.Booking b JOIN dbo.Delivery d ON d.booking_id=b.booking_id WHERE b.vehicle_id=v.vehicle_id AND b.status='Delivered'
 AND b.fully_paid_at IS NOT NULL AND b.confirmed_at<=b.fully_paid_at AND d.delivered_at>=b.fully_paid_at)
) v;

INSERT #Checks SELECT 'Stock and reservations nonnegative and reconcile to movements',COUNT_BIG(*) FROM (
SELECT 1 AS violation FROM dbo.BranchStock s OUTER APPLY (SELECT SUM(CASE WHEN m.movement_type IN ('Issue','Sale','TransferOut') THEN -m.quantity
 WHEN m.movement_type IN ('Reserve','Release') THEN 0 ELSE m.quantity END) qty,
MAX(m.moved_at) last_at FROM dbo.StockMovement m WHERE m.branch_id=s.branch_id AND m.item_id=s.item_id) m
WHERE s.qty_on_hand<0 OR s.qty_reserved<0 OR s.qty_reserved>s.qty_on_hand OR s.qty_on_hand<>COALESCE(m.qty,0) OR s.last_movement_at<>m.last_at
) v;

INSERT #Checks SELECT 'Service parts, warranty and active bays',COUNT_BIG(*) FROM (
SELECT 1 AS violation FROM dbo.ServiceJobPart p JOIN dbo.ServiceJob j ON j.service_job_id=p.service_job_id
WHERE p.qty_issued<=0 OR p.qty_consumed<0 OR p.qty_returned<0 OR p.qty_consumed+p.qty_returned>p.qty_issued OR p.issued_at<j.started_at
 OR (j.job_type='Warranty' AND (p.is_warranty_claim=0 OR p.unit_price<>0))
UNION ALL SELECT 1 AS violation FROM dbo.ServiceJob j JOIN dbo.CustomerVehicle c ON c.customer_vehicle_id=j.customer_vehicle_id
WHERE j.job_type='Warranty' AND (c.warranty_expires_on IS NULL OR c.warranty_expires_on<CONVERT(date,j.opened_at))
UNION ALL SELECT 1 AS violation FROM dbo.ServiceBay b OUTER APPLY (SELECT COUNT(*) n FROM dbo.ServiceJob j WHERE j.workshop_id=b.workshop_id AND j.bay_no=b.bay_no AND j.status IN ('InProgress','WaitingParts')) j
WHERE (j.n=0 AND b.bay_status='Occupied') OR (j.n>0 AND b.bay_status<>'Occupied') OR j.n>1
) v;

INSERT #Checks
SELECT 'Service part issues and returns match branch, quantities and chronology',COUNT_BIG(*)
FROM dbo.ServiceJobPart p JOIN dbo.ServiceJob j ON j.service_job_id=p.service_job_id
JOIN dbo.Workshop w ON w.workshop_id=j.workshop_id
OUTER APPLY (
    SELECT SUM(CASE WHEN m.movement_type='Issue' THEN m.quantity ELSE 0 END) issued,
           SUM(CASE WHEN m.movement_type='Return' THEN m.quantity ELSE 0 END) returned,
           MIN(CASE WHEN m.movement_type='Return' THEN m.moved_at END) first_return,
           MIN(m.moved_at) first_movement,MAX(m.moved_at) last_movement,
           MIN(m.branch_id) first_branch,MAX(m.branch_id) last_branch
    FROM dbo.StockMovement m WHERE m.service_job_id=p.service_job_id AND m.item_id=p.item_id
    AND m.movement_type IN ('Issue','Return')
) m
WHERE COALESCE(m.issued,0)<>p.qty_issued OR COALESCE(m.returned,0)<>p.qty_returned
OR m.first_movement<>p.issued_at OR m.first_branch<>w.branch_id OR m.last_branch<>w.branch_id OR m.first_return<p.issued_at
OR j.started_at IS NULL OR p.issued_at<j.started_at OR m.last_movement>j.completed_at;

INSERT #Checks
SELECT 'Stock never went below zero in movement history',COUNT_BIG(*)
FROM (
    SELECT branch_id,item_id,SUM(CASE WHEN movement_type IN ('Issue','Sale','TransferOut') THEN -quantity
        WHEN movement_type IN ('Reserve','Release') THEN 0 ELSE quantity END)
        OVER(PARTITION BY branch_id,item_id ORDER BY moved_at,movement_id ROWS UNBOUNDED PRECEDING) on_hand
    FROM dbo.StockMovement
) m WHERE m.on_hand<0 OR NOT EXISTS (SELECT 1 FROM dbo.BranchStock s WHERE s.branch_id=m.branch_id AND s.item_id=m.item_id);

INSERT #Checks
SELECT 'Warranty parts reconcile to branch WorkshopCost',COUNT_BIG(*)
FROM (
    SELECT j.service_job_id,w.branch_id,SUM(p.qty_consumed*i.unit_cost) cost
    FROM dbo.ServiceJob j JOIN dbo.Workshop w ON w.workshop_id=j.workshop_id
    JOIN dbo.ServiceJobPart p ON p.service_job_id=j.service_job_id
    JOIN dbo.InventoryItem i ON i.item_id=p.item_id
    WHERE j.job_type='Warranty' AND p.qty_consumed>0
    GROUP BY j.service_job_id,w.branch_id
) p
FULL JOIN (
    SELECT service_job_id,branch_id,SUM(amount) amount
    FROM dbo.FinancialTransaction WHERE sub_category='WorkshopCost' AND description IN
       (N'Phase 4 warranty parts consumed',N'Warranty sensor charged to dealership')
    GROUP BY service_job_id,branch_id
) t ON t.service_job_id=p.service_job_id AND t.branch_id=p.branch_id
WHERE p.cost IS NULL OR t.amount IS NULL OR p.cost<>t.amount;

INSERT #Checks
SELECT 'Audit repair and warranty parts appear on settled invoices without extra charges',COUNT_BIG(*)
FROM dbo.ServiceJobPart p JOIN dbo.InventoryItem item ON item.item_id=p.item_id
LEFT JOIN dbo.Invoice i ON i.service_job_id=p.service_job_id
LEFT JOIN dbo.InvoiceLine l ON l.invoice_id=i.invoice_id AND l.item_id=p.item_id AND l.line_type='Part'
WHERE item.sku LIKE 'P4-WS-%'
AND (i.invoice_id IS NULL OR i.status<>'Paid' OR l.invoice_id IS NULL
     OR l.quantity<>p.qty_consumed OR l.unit_price<>0 OR p.unit_price<>0);

INSERT #Checks
SELECT 'Full audit preserves delivered, pending and available vehicle workload',COUNT_BIG(*)
WHERE @scale=100 AND ((SELECT COUNT(*) FROM dbo.Vehicle WHERE status='Delivered')<>39000
   OR (SELECT COUNT(*) FROM dbo.Vehicle WHERE status='Available')<>988
   OR (SELECT COUNT(*) FROM dbo.Vehicle WHERE status='Reserved')<>12
   OR (SELECT COUNT(*) FROM dbo.Booking WHERE status='Pending')<>12
   OR (SELECT COUNT(*) FROM dbo.Delivery)<>39000);

INSERT #Checks SELECT 'Inquiry and vehicle histories follow transitions and timestamps',COUNT_BIG(*) FROM (
SELECT 1 AS violation FROM #History h LEFT JOIN dbo.StatusTransition t
 ON t.entity_name=h.entity AND t.from_status=COALESCE(h.from_status,'(start)') AND t.to_status=h.to_status
WHERE t.entity_name IS NULL OR ISNULL(h.prev,'')<>ISNULL(h.from_status,'') OR h.changed_at<h.created_at
 OR (h.last_row=1 AND (h.to_status<>h.current_status OR h.changed_at<>h.current_at))
UNION ALL SELECT 1 AS violation FROM dbo.Inquiry i WHERE NOT EXISTS (SELECT 1 AS violation FROM #History h WHERE h.entity='Inquiry' AND h.id=i.inquiry_id)
UNION ALL SELECT 1 AS violation FROM dbo.Vehicle v WHERE NOT EXISTS (SELECT 1 AS violation FROM #History h WHERE h.entity='Vehicle' AND h.id=v.vehicle_id)
) v;

INSERT #Checks SELECT 'Invoice lines, payments and booking settlement reconcile',COUNT_BIG(*) FROM (
SELECT 1 AS violation FROM dbo.Invoice i LEFT JOIN dbo.Booking b ON b.booking_id=i.booking_id
LEFT JOIN (SELECT invoice_id,SUM(quantity*unit_price) amount FROM dbo.InvoiceLine GROUP BY invoice_id) l ON l.invoice_id=i.invoice_id
LEFT JOIN (SELECT invoice_id,SUM(CASE WHEN payment_type='Refund' THEN -amount ELSE amount END) net,
 SUM(CASE WHEN payment_type='Refund' THEN amount ELSE 0 END) refund,MIN(paid_at) first_at,
 MAX(CASE WHEN payment_type<>'Refund' THEN paid_at END) last_at
 FROM dbo.Payment GROUP BY invoice_id) p ON p.invoice_id=i.invoice_id
WHERE i.total_amount<>COALESCE(l.amount,-1)+i.tax_amount OR p.net<0 OR p.net>i.total_amount OR p.first_at<i.issued_at
OR (i.status='Paid' AND i.total_amount<>COALESCE(p.net,0)) OR (i.status='Void' AND COALESCE(p.net,0)<>0)
OR (b.status='Delivered' AND (i.status<>'Paid' OR b.fully_paid_at<>p.last_at OR i.total_amount<>b.agreed_price-b.discount_amount-b.trade_in_credit))
UNION ALL SELECT 1 AS violation FROM dbo.Booking b WHERE b.status='Delivered' AND NOT EXISTS (SELECT 1 AS violation FROM dbo.Invoice i WHERE i.booking_id=b.booking_id)
) v;

INSERT #Checks SELECT 'Payment ledger signs, unique posting and refund approval',COUNT_BIG(*) FROM (
SELECT 1 AS violation FROM dbo.Payment p JOIN dbo.Invoice i ON i.invoice_id=p.invoice_id
LEFT JOIN dbo.FinancialTransaction t ON t.payment_id=p.payment_id LEFT JOIN dbo.ApprovalRequest a ON a.approval_request_id=p.approval_request_id
WHERE t.txn_id IS NULL OR t.branch_id<>i.branch_id OR t.txn_at<>p.paid_at OR t.amount<>p.amount OR t.amount<=0
OR (p.payment_type='Refund' AND (t.category<>'Refund' OR t.direction<>'Out' OR t.sub_category<>'BookingRefund' OR a.request_type<>'Refund'
   OR a.booking_id<>i.booking_id OR a.status<>'Executed' OR a.requested_amount<>p.amount OR a.executed_at<>p.paid_at))
OR (p.payment_type<>'Refund' AND (t.category<>'Sale' OR t.direction<>'In'))
UNION ALL SELECT 1 AS violation FROM dbo.FinancialTransaction WHERE payment_id IS NOT NULL GROUP BY payment_id HAVING COUNT(*)<>1
UNION ALL SELECT 1 AS violation FROM dbo.FinancialTransaction WHERE amount<=0 OR (reverses_txn_id IS NULL AND direction<>CASE WHEN category='Sale' THEN 'In' ELSE 'Out' END)
) v;

INSERT #Checks SELECT 'Expense and procurement spend within existing branch budgets',COUNT_BIG(*) FROM (
SELECT 1 AS violation FROM dbo.FinancialTransaction t
LEFT JOIN dbo.BranchBudget b ON b.branch_id=t.branch_id AND b.budget_category=CASE WHEN t.category='Procurement' THEN 'Procurement' ELSE t.sub_category END
 AND b.budget_month=DATEFROMPARTS(YEAR(DATEADD(hour,5,t.txn_at)),MONTH(DATEADD(hour,5,t.txn_at)),1)
WHERE t.category IN ('Expense','Procurement') GROUP BY t.branch_id,b.budget_id,b.amount
HAVING b.budget_id IS NULL OR SUM(CASE WHEN t.direction='Out' THEN t.amount ELSE -t.amount END)>b.amount
) v;

INSERT #Checks SELECT 'Approval decisions come from a different employee and authorized role',COUNT_BIG(*) FROM (
SELECT 1 AS violation FROM dbo.ApprovalAction a JOIN dbo.ApprovalRequest q ON q.approval_request_id=a.approval_request_id
JOIN dbo.ApprovalPolicy p ON p.policy_id=q.policy_id JOIN dbo.AppUser requester ON requester.app_user_id=q.requested_by_user_id
LEFT JOIN dbo.AppUser actor ON actor.app_user_id=a.acted_by_user_id LEFT JOIN dbo.Role r ON r.role_id=actor.role_id
WHERE a.action IN ('Approved','Rejected') AND (actor.app_user_id IS NULL OR requester.employee_id=actor.employee_id
 OR (actor.role_id<>p.approver_role_id AND r.role_name<>'Administrator') OR a.acted_at<>q.decided_at)
) v;

INSERT #Checks SELECT 'Demo bcrypt format and five role assignments',COUNT_BIG(*) FROM (
SELECT 1 AS violation FROM dbo.AppUser u JOIN dbo.Role r ON r.role_id=u.role_id WHERE u.username LIKE 'demo.%'
AND (LEN(u.password_hash)<>60 OR LEFT(u.password_hash,7)<>'$2b$12$' OR SUBSTRING(u.password_hash,8,53) COLLATE Latin1_General_100_BIN2 LIKE '%[^./A-Za-z0-9]%'
 OR r.role_name<>CASE u.username WHEN 'demo.admin' THEN 'Administrator' WHEN 'demo.finance' THEN 'FinanceOfficer'
 WHEN 'demo.workshop.peshawar' THEN 'WorkshopManager' WHEN 'demo.workshop' THEN 'WorkshopManager' WHEN 'demo.inventory' THEN 'InventoryManager' ELSE 'SalesConsultant' END)
UNION ALL SELECT 1 AS violation WHERE (SELECT COUNT(*) FROM dbo.AppUser WHERE username LIKE 'demo.%')<>9 OR
 (SELECT COUNT(DISTINCT employee_id) FROM dbo.AppUser WHERE username IN ('demo.sales','demo.sales.training'))<>1
) v;

INSERT #Checks SELECT 'Authorized decryption, domain and normalized hashes',COUNT_BIG(*) FROM (
SELECT 1 AS violation FROM dbo.Customer c WHERE c.cnic_enc IS NOT NULL AND
 (dbo.fn_DecryptText(c.cnic_enc) IS NULL OR dbo.fn_MaskCnic(dbo.fn_DecryptText(c.cnic_enc))='[masked]' OR dbo.fn_HashText(dbo.fn_DecryptText(c.cnic_enc))<>c.cnic_hash)
UNION ALL SELECT 1 AS violation FROM dbo.CustomerPhone p WHERE dbo.fn_DecryptText(p.phone_enc) IS NULL OR
 dbo.fn_MaskPhone(dbo.fn_DecryptText(p.phone_enc))='[masked]' OR dbo.fn_HashText(dbo.fn_DecryptText(p.phone_enc))<>p.phone_hash
UNION ALL SELECT 1 AS violation FROM dbo.Employee e WHERE dbo.fn_DecryptText(e.cnic_enc) IS NULL OR
 dbo.fn_MaskCnic(dbo.fn_DecryptText(e.cnic_enc))='[masked]' OR dbo.fn_HashText(dbo.fn_DecryptText(e.cnic_enc))<>e.cnic_hash
 OR (e.phone_enc IS NOT NULL AND (dbo.fn_DecryptText(e.phone_enc) IS NULL OR dbo.fn_MaskPhone(dbo.fn_DecryptText(e.phone_enc))='[masked]'))
UNION ALL SELECT 1 AS violation FROM dbo.Payment p WHERE p.payment_type='LeaseDisbursement' AND
 (dbo.fn_DecryptText(p.lease_reference_enc) IS NULL OR dbo.fn_HashText(dbo.fn_DecryptText(p.lease_reference_enc))<>p.lease_reference_hash)
UNION ALL SELECT 1 AS violation FROM dbo.TestDrive d WHERE d.status='Completed' AND dbo.fn_DecryptText(d.driving_licence_enc) IS NULL
) v;

INSERT #Checks SELECT 'Five demo stories reconstructed',COUNT_BIG(*) FROM (
SELECT 1 AS violation WHERE (SELECT COUNT(*) FROM #DemoSales)<>2 OR NOT EXISTS (SELECT 1 AS violation FROM #DemoSales WHERE customer='Hamza Siddiqui' AND chassis_no='NFBFE1650NR012345' AND bank='Meezan' AND service_job='JC-DEMO-1' AND completed_test_drive=1 AND lease_amount>0)
OR NOT EXISTS (SELECT 1 AS violation FROM #DemoSales WHERE sale_branch='LHR-01' AND discount_amount>0 AND discount_status='Executed' AND completed_test_drive=1)
OR NOT EXISTS (SELECT 1 AS violation FROM #DemoLost) OR NOT EXISTS (SELECT 1 AS violation FROM #DemoTransfer) OR NOT EXISTS (SELECT 1 AS violation FROM #DemoWarranty)
) v;

INSERT #Checks SELECT 'Requested load scale',COUNT_BIG(*) FROM (
SELECT 1 AS violation WHERE @scale NOT BETWEEN 0 AND 100
OR (SELECT COUNT(*) FROM dbo.Branch)<>12 OR (SELECT COUNT(*) FROM dbo.Employee)<>CASE WHEN @scale=0 THEN 20 ELSE 300 END
OR (SELECT COUNT(*) FROM dbo.Customer)<>24+49976*@scale/100
OR (SELECT COUNT(*) FROM dbo.Vehicle)<>24+39976*@scale/100
OR (SELECT COUNT(*) FROM dbo.Inquiry)<>24+299976*@scale/100
OR (SELECT COUNT(*) FROM dbo.Booking)<>3+59997*@scale/100
OR (SELECT COUNT(*) FROM dbo.ServiceJob)<>2+79998*@scale/100
OR (SELECT COUNT(*) FROM dbo.FinancialTransaction)<>8+499992*@scale/100+
    (SELECT COUNT(*) FROM dbo.FinancialTransaction WHERE description=N'Phase 4 warranty parts consumed')
OR (@scale=100 AND (SELECT COUNT(*) FROM dbo.ServiceJobPart p JOIN dbo.InventoryItem i ON i.item_id=p.item_id
     WHERE i.sku LIKE 'P4-WS-%')<2500)
OR (@scale>0 AND ABS((SELECT COUNT(*) FROM dbo.InquiryStatusHistory)-10000*@scale)>1200*@scale)
) v;
INSERT #Checks
SELECT 'Closed jobs have a paid invoice',COUNT_BIG(*)
FROM dbo.ServiceJob j LEFT JOIN dbo.Invoice i ON i.service_job_id=j.service_job_id
WHERE j.status='Closed' AND (i.invoice_id IS NULL OR i.status<>'Paid' OR i.issued_at<j.completed_at OR j.closed_at<i.issued_at);

INSERT #Checks
SELECT 'Discount request is raised by the consultant on the booking',COUNT_BIG(*)
FROM dbo.ApprovalRequest a JOIN dbo.Booking b ON b.booking_id=a.booking_id
JOIN dbo.AppUser u ON u.app_user_id=a.requested_by_user_id
WHERE a.request_type='Discount' AND u.employee_id<>b.consultant_id;
CLOSE SYMMETRIC KEY SymKeyScms;

SELECT label,CASE WHEN violations=0 THEN 'PASS' ELSE 'FAIL' END result,violations FROM #Checks ORDER BY label;
SELECT SUM(CASE WHEN violations=0 THEN 1 ELSE 0 END) passed,SUM(CASE WHEN violations<>0 THEN 1 ELSE 0 END) failed FROM #Checks;
IF EXISTS (SELECT 1 FROM #Checks WHERE violations<>0) THROW 50008,'Generated-data validation failed.',1;
GO
