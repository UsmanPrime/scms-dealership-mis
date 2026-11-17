USE ScmsDB;
GO
SET NOCOUNT ON;

SELECT @@SERVERNAME server_name,DB_NAME() database_name,SERVERPROPERTY('ProductVersion') product_version,
 CONNECTIONPROPERTY('auth_scheme') auth_scheme,SYSUTCDATETIME() captured_utc;
SELECT t.name,SUM(p.row_count) row_count
FROM sys.tables t JOIN sys.dm_db_partition_stats p ON p.object_id=t.object_id AND p.index_id IN (0,1)
GROUP BY t.name ORDER BY t.name;

WITH Targets AS (
  SELECT * FROM (VALUES ('Branch',12),('Employee',300),('Customer',50000),('Vehicle',40000),
    ('Inquiry',300000),('InquiryStatusHistory',1000000),('Booking',60000),('FinancialTransaction',500000),('ServiceJob',80000)) x(table_name,target)
)
SELECT x.table_name,x.target,SUM(p.row_count) actual,SUM(p.row_count)-x.target difference
FROM Targets x JOIN sys.tables t ON t.name=x.table_name
JOIN sys.dm_db_partition_stats p ON p.object_id=t.object_id AND p.index_id IN (0,1)
GROUP BY x.table_name,x.target ORDER BY x.table_name;

WITH InquiryCounts AS (
    SELECT COUNT_BIG(*) total_inquiries FROM dbo.Inquiry
), BookingCounts AS (
    SELECT inquiry_id,COUNT_BIG(*) booking_count,
           MAX(CASE WHEN status='Delivered' THEN 1 ELSE 0 END) delivered
    FROM dbo.Booking
    GROUP BY inquiry_id
)
SELECT i.total_inquiries,SUM(b.booking_count) booking_rows,COUNT_BIG(*) distinct_booked_inquiries,
 CONVERT(decimal(6,2),100.0*COUNT_BIG(*)/i.total_inquiries) inquiry_to_booking_pct,
 SUM(b.delivered) delivered_inquiries,
 CONVERT(decimal(6,2),100.0*SUM(b.delivered)/i.total_inquiries) inquiry_to_delivery_pct,
 SUM(CASE WHEN b.booking_count>1 THEN 1 ELSE 0 END) repeat_booking_inquiries
FROM BookingCounts b CROSS JOIN InquiryCounts i GROUP BY i.total_inquiries;

SELECT status,COUNT_BIG(*) inquiries FROM dbo.Inquiry GROUP BY status ORDER BY status;
WITH ApprovedBookingStatus AS (
    SELECT DISTINCT to_status status FROM dbo.StatusTransition WHERE entity_name='Booking'
)
SELECT s.status,COUNT_BIG(b.booking_id) bookings
FROM ApprovedBookingStatus s LEFT JOIN dbo.Booking b ON b.status=s.status
GROUP BY s.status ORDER BY s.status;
SELECT cancel_reason,COUNT_BIG(*) bookings FROM dbo.Booking WHERE status='Cancelled' GROUP BY cancel_reason ORDER BY cancel_reason;
SELECT b.branch_code,b.city,
 (SELECT COUNT_BIG(*) FROM dbo.Inquiry i WHERE i.preferred_branch_id=b.branch_id) inquiries,
 (SELECT COUNT_BIG(*) FROM dbo.Vehicle v WHERE v.current_branch_id=b.branch_id) vehicle_units,
 (SELECT COUNT_BIG(*) FROM dbo.Booking x WHERE x.branch_id=b.branch_id AND x.status='Delivered') delivered_sales,
 (SELECT COUNT_BIG(*) FROM dbo.ServiceJob j JOIN dbo.Workshop w ON w.workshop_id=j.workshop_id WHERE w.branch_id=b.branch_id) service_jobs
FROM dbo.Branch b ORDER BY b.branch_code;

SELECT m.name make_name,COUNT_BIG(*) vehicle_units,
 SUM(CASE WHEN b.status='Delivered' THEN 1 ELSE 0 END) delivered_units,
 SUM(CASE WHEN b.status='Delivered' THEN b.agreed_price-b.discount_amount-b.trade_in_credit ELSE 0 END) sales_pkr
FROM dbo.Vehicle v JOIN dbo.Variant a ON a.variant_id=v.variant_id JOIN dbo.VehicleModel k ON k.model_id=a.model_id
JOIN dbo.Make m ON m.make_id=k.make_id LEFT JOIN dbo.Booking b ON b.vehicle_id=v.vehicle_id AND b.status='Delivered'
GROUP BY m.name ORDER BY delivered_units DESC,m.name;

SELECT category,sub_category,direction,COUNT_BIG(*) transactions,SUM(amount) total_pkr
FROM dbo.FinancialTransaction GROUP BY category,sub_category,direction ORDER BY category,sub_category,direction;

DECLARE @anchor date='20261118';
SELECT job_type,priority,status,COUNT_BIG(*) jobs,
 SUM(CASE WHEN status IN ('Queued','InProgress','WaitingParts') AND promised_at<@anchor THEN 1 ELSE 0 END) overdue_at_anchor
FROM dbo.ServiceJob GROUP BY job_type,priority,status ORDER BY job_type,priority,status;
SELECT CASE WHEN x.days<=30 THEN '0 to 30' WHEN x.days<=60 THEN '31 to 60'
 WHEN x.days<=90 THEN '61 to 90' ELSE 'Over 90' END age_days,COUNT_BIG(*) available_units
FROM dbo.Vehicle v CROSS APPLY (SELECT DATEDIFF(day,v.received_at,@anchor) days) x
WHERE v.status='Available' GROUP BY CASE WHEN x.days<=30 THEN '0 to 30' WHEN x.days<=60 THEN '31 to 60'
 WHEN x.days<=90 THEN '61 to 90' ELSE 'Over 90' END;

SELECT MIN(inquiry_at) first_inquiry_utc,MAX(inquiry_at) last_inquiry_utc,COUNT(DISTINCT CONVERT(date,inquiry_at)) inquiry_dates,
 SUM(CASE WHEN DATEDIFF(day,'20250901',CONVERT(date,DATEADD(hour,5,inquiry_at)))%7 IN (5,6) THEN 1 ELSE 0 END) weekend_inquiries,
 SUM(CASE WHEN DATEPART(hour,DATEADD(hour,5,inquiry_at)) BETWEEN 17 AND 21 THEN 1 ELSE 0 END) evening_inquiries
FROM dbo.Inquiry;

SELECT COUNT_BIG(*) service_job_parts,COUNT(DISTINCT service_job_id) jobs_with_parts FROM dbo.ServiceJobPart;

WITH Parts AS (SELECT DISTINCT service_job_id FROM dbo.ServiceJobPart)
SELECT COALESCE(j.job_type,'Total') job_type,COUNT_BIG(*) eligible_jobs,COUNT(p.service_job_id) with_parts,
 CONVERT(decimal(6,2),100.0*COUNT(p.service_job_id)/COUNT_BIG(*)) coverage_pct
FROM dbo.ServiceJob j LEFT JOIN Parts p ON p.service_job_id=j.service_job_id
WHERE j.job_type IN ('Repair','Warranty') AND j.status IN ('InProgress','WaitingParts','Completed','Closed')
GROUP BY GROUPING SETS ((j.job_type),());

SELECT movement_type,COUNT_BIG(*) movements,SUM(quantity) recorded_quantity
FROM dbo.StockMovement GROUP BY movement_type ORDER BY movement_type;

SELECT b.branch_code,COUNT(s.item_id) stock_items,SUM(s.qty_on_hand) on_hand,
 SUM(CASE WHEN s.qty_on_hand-s.qty_reserved<=s.reorder_level THEN 1 ELSE 0 END) at_or_below_reorder,
 SUM(CASE WHEN s.qty_on_hand-s.qty_reserved<s.reorder_level THEN 1 ELSE 0 END) below_reorder,
 SUM(CASE WHEN s.qty_on_hand-s.qty_reserved=0 THEN 1 ELSE 0 END) out_of_stock
FROM dbo.Branch b LEFT JOIN dbo.BranchStock s ON s.branch_id=b.branch_id
GROUP BY b.branch_code ORDER BY b.branch_code;

SELECT b.branch_code,i.sku,s.qty_on_hand-s.qty_reserved available,s.reorder_level
FROM dbo.BranchStock s JOIN dbo.Branch b ON b.branch_id=s.branch_id
JOIN dbo.InventoryItem i ON i.item_id=s.item_id
WHERE s.qty_on_hand-s.qty_reserved<=s.reorder_level ORDER BY b.branch_code,i.sku;

SELECT b.branch_code,w.name workshop,j.status,COUNT_BIG(*) active_jobs,
 SUM(CASE WHEN j.promised_at<@anchor THEN 1 ELSE 0 END) overdue_at_anchor,
 SUM(CASE WHEN j.promised_at<SYSUTCDATETIME() THEN 1 ELSE 0 END) overdue_now
FROM dbo.ServiceJob j JOIN dbo.Workshop w ON w.workshop_id=j.workshop_id
JOIN dbo.Branch b ON b.branch_id=w.branch_id WHERE j.status IN ('Queued','InProgress','WaitingParts')
GROUP BY b.branch_code,w.name,j.status ORDER BY b.branch_code,j.status;

WITH OrderLines AS (SELECT procurement_order_id,COUNT_BIG(*) line_count FROM dbo.ProcurementOrderLine GROUP BY procurement_order_id)
SELECT o.status,COUNT_BIG(*) orders,SUM(COALESCE(l.line_count,0)) order_lines,
 SUM(CASE WHEN l.line_count IS NULL THEN 1 ELSE 0 END) orders_without_lines
FROM dbo.ProcurementOrder o LEFT JOIN OrderLines l ON l.procurement_order_id=o.procurement_order_id
GROUP BY o.status ORDER BY o.status;

SELECT f.type_desc,f.size/128.0 size_mb,v.volume_mount_point,v.available_bytes/1048576 free_mb
FROM sys.database_files f CROSS APPLY sys.dm_os_volume_stats(DB_ID(),f.file_id) v;
SELECT total_log_size_in_bytes/1048576.0 log_mb,used_log_space_in_percent
FROM sys.dm_db_log_space_usage;
SELECT name,recovery_model_desc,log_reuse_wait_desc FROM sys.databases WHERE database_id=DB_ID();
GO
