USE ScmsDB;
GO

-- A. Inquiries and Leads

-- Q01. Which hot sales leads still need first contact after two hours?
DECLARE @as_of_utc datetime2(3) = SYSUTCDATETIME();

SELECT i.inquiry_id, b.branch_code, i.status, i.channel, i.lead_score,
       i.inquiry_at, DATEADD(hour, 2, i.inquiry_at) AS contact_due_at,
       DATEDIFF_BIG(second, i.inquiry_at, @as_of_utc) / 3600.0 AS hours_waiting
FROM dbo.Inquiry AS i
INNER JOIN dbo.Branch AS b ON b.branch_id = i.preferred_branch_id
WHERE i.inquiry_type <> 'Service' AND i.priority = 'Hot' AND i.status = 'New'
  AND i.first_contact_at IS NULL
  AND i.inquiry_at <= DATEADD(hour, -2, @as_of_utc)
ORDER BY i.inquiry_at, i.inquiry_id;
GO

-- Q02. How many inquiries did each branch receive, and which exceeded the branch average?
WITH BranchTotals AS (
    SELECT b.branch_code, COUNT(i.inquiry_id) AS inquiry_count
    FROM dbo.Branch AS b
    LEFT JOIN dbo.Inquiry AS i ON i.preferred_branch_id = b.branch_id
    GROUP BY b.branch_code
)
SELECT branch_code, inquiry_count, CAST(chain_average AS decimal(12,2)) AS average_per_branch,
       CASE WHEN inquiry_count > chain_average THEN 'Yes' ELSE 'No' END AS above_average
FROM (
    SELECT branch_code, inquiry_count,
           AVG(CAST(inquiry_count AS decimal(12,2))) OVER () AS chain_average
    FROM BranchTotals
) AS comparison
ORDER BY inquiry_count DESC, branch_code;
GO

-- Q03. Which active consultants have more open assignments than their branch average?
WITH ConsultantLoads AS (
    SELECT e.employee_no, b.branch_code, COUNT(a.assignment_id) AS open_assignments
    FROM dbo.SalesConsultant AS c
    INNER JOIN dbo.Employee AS e ON e.employee_id = c.employee_id
    INNER JOIN dbo.Branch AS b ON b.branch_id = e.branch_id
    LEFT JOIN dbo.ConsultantAssignment AS a
        ON a.consultant_id = c.employee_id AND a.ended_at IS NULL
    WHERE e.is_active = 1
    GROUP BY e.employee_no, b.branch_code
),
Compared AS (
    SELECT *, AVG(CAST(open_assignments AS decimal(10,2)))
                  OVER (PARTITION BY branch_code) AS branch_average
    FROM ConsultantLoads
)
SELECT branch_code, employee_no, open_assignments,
       CAST(branch_average AS decimal(10,2)) AS average_open_assignments
FROM Compared
WHERE open_assignments > branch_average
ORDER BY branch_code, open_assignments DESC, employee_no;
GO

-- Q04. Which customers made several inquiries, and when was their latest one?
WITH RepeatCustomers AS (
    SELECT customer_id, COUNT(*) AS inquiry_count
    FROM dbo.Inquiry
    GROUP BY customer_id
    HAVING COUNT(*) > 1
),
RecentInquiries AS (
    SELECT inquiry_id, customer_id, inquiry_at, status,
           ROW_NUMBER() OVER (
               PARTITION BY customer_id ORDER BY inquiry_at DESC, inquiry_id DESC
           ) AS newest_first
    FROM dbo.Inquiry
)
SELECT r.customer_id, r.inquiry_count, i.inquiry_id AS latest_inquiry_id,
       i.inquiry_at AS latest_inquiry_at, i.status AS latest_status
FROM RepeatCustomers AS r
INNER JOIN RecentInquiries AS i ON i.customer_id = r.customer_id AND i.newest_first = 1
ORDER BY r.inquiry_count DESC, r.customer_id;
GO

-- Q05. How many sales leads were in each status at the end of each month?
DECLARE @current_month date = CAST(DATETRUNC(month, DATEADD(hour, 5, SYSUTCDATETIME())) AS date);

WITH Calendar AS (
    SELECT CAST(DATETRUNC(month, DATEADD(hour, 5, MIN(inquiry_at))) AS date) AS month_start
    FROM dbo.Inquiry
    WHERE inquiry_type <> 'Service'
    UNION ALL
    SELECT DATEADD(month, 1, month_start)
    FROM Calendar
    WHERE DATEADD(month, 1, month_start) < @current_month
),
MonthlyChanges AS (
    SELECT CAST(DATETRUNC(month, DATEADD(hour, 5, h.changed_at)) AS date) AS month_start,
           movement.lead_status, SUM(movement.delta) AS net_leads
    FROM dbo.InquiryStatusHistory AS h
    INNER JOIN dbo.Inquiry AS i ON i.inquiry_id = h.inquiry_id
    CROSS APPLY (VALUES (h.to_status, 1), (h.from_status, -1)) AS movement(lead_status, delta)
    WHERE i.inquiry_type <> 'Service' AND movement.lead_status IS NOT NULL
      AND h.changed_at < DATEADD(hour, -5, CAST(@current_month AS datetime2))
    GROUP BY CAST(DATETRUNC(month, DATEADD(hour, 5, h.changed_at)) AS date), movement.lead_status
),
ChangesWithEmptyMonths AS (
    SELECT month_start, lead_status, net_leads
    FROM MonthlyChanges
    UNION ALL
    SELECT c.month_start, s.to_status, 0
    FROM Calendar AS c
    CROSS JOIN (SELECT DISTINCT to_status FROM dbo.StatusTransition WHERE entity_name = 'Inquiry') AS s
    WHERE c.month_start < @current_month
),
MonthlyTotals AS (
    SELECT month_start, lead_status, SUM(net_leads) AS net_leads
    FROM ChangesWithEmptyMonths
    GROUP BY month_start, lead_status
)
SELECT month_start, lead_status,
       SUM(net_leads) OVER (
           PARTITION BY lead_status ORDER BY month_start ROWS UNBOUNDED PRECEDING
       ) AS month_end_leads
FROM MonthlyTotals
ORDER BY month_start, lead_status
OPTION (MAXRECURSION 0);
GO

-- Q06. Which open sales inquiries have neither a completed test drive nor any booking?
WITH LeadsWithActivity AS (
    SELECT inquiry_id FROM dbo.TestDrive WHERE status = 'Completed'
    UNION
    SELECT inquiry_id FROM dbo.Booking
)
SELECT i.inquiry_id, b.branch_code, i.inquiry_type, i.inquiry_at, i.status, i.priority
FROM dbo.Inquiry AS i
INNER JOIN dbo.Branch AS b ON b.branch_id = i.preferred_branch_id
WHERE i.inquiry_type <> 'Service' AND i.status IN ('New', 'Contacted', 'TestDrive', 'Negotiation')
  AND NOT EXISTS (SELECT 1 FROM LeadsWithActivity AS a WHERE a.inquiry_id = i.inquiry_id)
ORDER BY i.inquiry_at, i.inquiry_id;
GO

-- Q07. How did each inquiry progress, and how long elapsed between status changes?
WITH History AS (
    SELECT history_id, inquiry_id, from_status, to_status, changed_at,
           LAG(changed_at) OVER (
               PARTITION BY inquiry_id ORDER BY changed_at, history_id
           ) AS previous_change_at
    FROM dbo.InquiryStatusHistory
)
SELECT inquiry_id, history_id, from_status, to_status, previous_change_at, changed_at,
       CAST(DATEDIFF_BIG(millisecond, previous_change_at, changed_at) / 60000.0
            AS decimal(16,2)) AS minutes_since_previous_change
FROM History
ORDER BY inquiry_id, changed_at, history_id;
GO

-- B. Bookings and Sales

-- Q08. How much did each branch invoice for delivered sales by vehicle model?
SELECT br.branch_code, mk.name AS make_name, m.model_name,
       COUNT(*) AS delivered_sales, SUM(i.total_amount) AS invoiced_sales_pkr
FROM dbo.Delivery AS d
INNER JOIN dbo.Booking AS b ON b.booking_id = d.booking_id
INNER JOIN dbo.Invoice AS i ON i.booking_id = b.booking_id AND i.status = 'Paid'
INNER JOIN dbo.Branch AS br ON br.branch_id = b.branch_id
INNER JOIN dbo.Vehicle AS v ON v.vehicle_id = b.vehicle_id
INNER JOIN dbo.Variant AS a ON a.variant_id = v.variant_id
INNER JOIN dbo.VehicleModel AS m ON m.model_id = a.model_id
INNER JOIN dbo.Make AS mk ON mk.make_id = m.make_id
WHERE b.status = 'Delivered' AND b.fully_paid_at IS NOT NULL AND v.status = 'Delivered'
GROUP BY br.branch_code, mk.name, m.model_name
ORDER BY br.branch_code, invoiced_sales_pkr DESC, mk.name, m.model_name
;
GO

-- Q09. Which variants rank in the top three for delivered units within each make?
WITH VariantSales AS (
    SELECT mk.name AS make_name, m.model_name, a.variant_name, a.variant_id,
           COUNT(*) AS delivered_units
    FROM dbo.Booking AS b
    INNER JOIN dbo.Vehicle AS v ON v.vehicle_id = b.vehicle_id
    INNER JOIN dbo.Variant AS a ON a.variant_id = v.variant_id
    INNER JOIN dbo.VehicleModel AS m ON m.model_id = a.model_id
    INNER JOIN dbo.Make AS mk ON mk.make_id = m.make_id
    WHERE b.status = 'Delivered' AND b.fully_paid_at IS NOT NULL AND v.status = 'Delivered'
      AND EXISTS (SELECT 1 FROM dbo.Delivery AS d WHERE d.booking_id = b.booking_id)
    GROUP BY mk.name, m.model_name, a.variant_name, a.variant_id
),
Ranked AS (
    SELECT *, RANK() OVER (PARTITION BY make_name ORDER BY delivered_units DESC) AS make_rank
    FROM VariantSales
)
SELECT make_name, make_rank, model_name, variant_name, delivered_units
FROM Ranked
WHERE make_rank <= 3
ORDER BY make_name, make_rank, variant_id;
GO

-- Q10. How many vehicle deliveries did each branch complete in each month of 2026?
DECLARE @sales_year int = 2026;
DECLARE @year_start_utc datetime2 =
    DATEADD(hour, -5, CAST(DATEFROMPARTS(@sales_year, 1, 1) AS datetime2));

WITH Delivered AS (
    SELECT b.branch_id, MONTH(DATEADD(hour, 5, d.delivered_at)) AS month_no
    FROM dbo.Delivery AS d
    INNER JOIN dbo.Booking AS b ON b.booking_id = d.booking_id
    INNER JOIN dbo.Vehicle AS v ON v.vehicle_id = b.vehicle_id
    WHERE d.delivered_at >= @year_start_utc
      AND d.delivered_at < DATEADD(year, 1, @year_start_utc)
      AND b.status = 'Delivered' AND b.fully_paid_at IS NOT NULL AND v.status = 'Delivered'
),
MonthlyUnits AS (
    SELECT branch_id, [1], [2], [3], [4], [5], [6], [7], [8], [9], [10], [11], [12]
    FROM Delivered
    PIVOT (COUNT(month_no) FOR month_no IN ([1], [2], [3], [4], [5], [6], [7], [8], [9], [10], [11], [12])) AS p
)
SELECT br.branch_code, @sales_year AS sales_year,
       COALESCE(p.[1], 0) AS Jan, COALESCE(p.[2], 0) AS Feb, COALESCE(p.[3], 0) AS Mar,
       COALESCE(p.[4], 0) AS Apr, COALESCE(p.[5], 0) AS May, COALESCE(p.[6], 0) AS Jun,
       COALESCE(p.[7], 0) AS Jul, COALESCE(p.[8], 0) AS Aug, COALESCE(p.[9], 0) AS Sep,
       COALESCE(p.[10], 0) AS Oct, COALESCE(p.[11], 0) AS Nov, COALESCE(p.[12], 0) AS Dec
FROM dbo.Branch AS br
LEFT JOIN MonthlyUnits AS p ON p.branch_id = br.branch_id
ORDER BY br.branch_code;
GO

-- Q11. Which customers placed a successful new booking after an earlier cancellation?
WITH FirstCancellation AS (
    SELECT i.customer_id, MIN(b.cancelled_at) AS first_cancelled_at
    FROM dbo.Booking AS b
    INNER JOIN dbo.Inquiry AS i ON i.inquiry_id = b.inquiry_id
    WHERE b.status = 'Cancelled'
    GROUP BY i.customer_id
),
LaterSales AS (
    SELECT i.customer_id, c.first_cancelled_at, b.booking_no, b.booked_at, d.delivered_at,
           ROW_NUMBER() OVER (
               PARTITION BY i.customer_id ORDER BY d.delivered_at, d.delivery_id
           ) AS earliest_delivery
    FROM dbo.Booking AS b
    INNER JOIN dbo.Inquiry AS i ON i.inquiry_id = b.inquiry_id
    INNER JOIN FirstCancellation AS c ON c.customer_id = i.customer_id
    INNER JOIN dbo.Delivery AS d ON d.booking_id = b.booking_id
    INNER JOIN dbo.Vehicle AS v ON v.vehicle_id = b.vehicle_id
    WHERE b.booked_at > c.first_cancelled_at
      AND b.status = 'Delivered' AND b.fully_paid_at IS NOT NULL AND v.status = 'Delivered'
)
SELECT customer_id, first_cancelled_at, booking_no, booked_at, delivered_at
FROM LaterSales
WHERE earliest_delivery = 1
ORDER BY delivered_at, customer_id;
GO

-- Q12. Which active bookings still have money outstanding?
WITH PaymentTotals AS (
    SELECT invoice_id,
           CAST(SUM(CASE WHEN payment_type = 'Refund' THEN -amount ELSE amount END)
                AS decimal(19,2)) AS net_paid_pkr
    FROM dbo.Payment
    GROUP BY invoice_id
)
SELECT b.booking_no, br.branch_code, b.status AS booking_status, i.invoice_no,
       price.net_payable_pkr, COALESCE(p.net_paid_pkr, 0) AS net_paid_pkr,
       price.net_payable_pkr - COALESCE(p.net_paid_pkr, 0) AS balance_due_pkr
FROM dbo.Booking AS b
INNER JOIN dbo.Branch AS br ON br.branch_id = b.branch_id
LEFT JOIN dbo.Invoice AS i ON i.booking_id = b.booking_id AND i.status <> 'Void'
LEFT JOIN PaymentTotals AS p ON p.invoice_id = i.invoice_id
CROSS APPLY (VALUES (b.agreed_price - b.discount_amount - b.trade_in_credit)) AS price(net_payable_pkr)
WHERE b.status IN ('Pending', 'Confirmed')
  AND price.net_payable_pkr > COALESCE(p.net_paid_pkr, 0)
ORDER BY balance_due_pkr DESC, b.booking_no;
GO

-- Q13. What share of sales inquiries led to a booking and what share led to a completed sale?
WITH BookingOutcome AS (
    SELECT b.inquiry_id,
           MAX(CASE WHEN d.delivery_id IS NOT NULL AND b.status = 'Delivered'
                         AND b.fully_paid_at IS NOT NULL AND v.status = 'Delivered'
                    THEN 1 ELSE 0 END) AS completed_sale
    FROM dbo.Booking AS b
    INNER JOIN dbo.Vehicle AS v ON v.vehicle_id = b.vehicle_id
    LEFT JOIN dbo.Delivery AS d ON d.booking_id = b.booking_id
    GROUP BY b.inquiry_id
),
BranchConversions AS (
    SELECT br.branch_code, COUNT(*) AS sales_inquiries, COUNT(o.inquiry_id) AS booked_inquiries,
           SUM(COALESCE(o.completed_sale, 0)) AS completed_sale_inquiries
    FROM dbo.Inquiry AS i
    INNER JOIN dbo.Branch AS br ON br.branch_id = i.preferred_branch_id
    LEFT JOIN BookingOutcome AS o ON o.inquiry_id = i.inquiry_id
    WHERE i.inquiry_type <> 'Service'
    GROUP BY GROUPING SETS ((br.branch_code), ())
)
SELECT COALESCE(branch_code, 'Chain total') AS branch,
       sales_inquiries, booked_inquiries, completed_sale_inquiries,
       CAST(100.0 * booked_inquiries / NULLIF(sales_inquiries, 0) AS decimal(6,2)) AS booking_conversion_pct,
       CAST(100.0 * completed_sale_inquiries / NULLIF(sales_inquiries, 0) AS decimal(6,2)) AS sale_conversion_pct
FROM BranchConversions
ORDER BY CASE WHEN branch_code IS NULL THEN 0 ELSE 1 END, branch_code;
GO

-- Q14. Which customers completed a test drive of every SUV variant available at ISB-01?
WITH AvailableSuvs AS (
    SELECT DISTINCT v.variant_id
    FROM dbo.Vehicle AS v
    INNER JOIN dbo.Branch AS b ON b.branch_id = v.current_branch_id
    INNER JOIN dbo.Variant AS a ON a.variant_id = v.variant_id
    INNER JOIN dbo.VehicleModel AS m ON m.model_id = a.model_id
    WHERE b.branch_code = 'ISB-01' AND v.status = 'Available' AND m.body_type = 'SUV'
),
CompletedDrives AS (
    SELECT DISTINCT i.customer_id, v.variant_id
    FROM dbo.TestDrive AS t
    INNER JOIN dbo.Inquiry AS i ON i.inquiry_id = t.inquiry_id
    INNER JOIN dbo.Vehicle AS v ON v.vehicle_id = t.vehicle_id
    WHERE t.status = 'Completed'
),
Candidates AS (
    SELECT DISTINCT d.customer_id
    FROM CompletedDrives AS d
    INNER JOIN AvailableSuvs AS s ON s.variant_id = d.variant_id
    UNION ALL
    SELECT customer_id
    FROM dbo.Customer
    WHERE NOT EXISTS (SELECT 1 FROM AvailableSuvs)
)
SELECT c.customer_id, (SELECT COUNT(*) FROM AvailableSuvs) AS required_suv_variants
FROM Candidates AS c
WHERE NOT EXISTS (
    SELECT 1
    FROM AvailableSuvs AS s
    WHERE NOT EXISTS (
        SELECT 1 FROM CompletedDrives AS d
        WHERE d.customer_id = c.customer_id AND d.variant_id = s.variant_id
    )
)
ORDER BY c.customer_id;
GO

-- C. Inventory

-- Q15. How many vehicles are available at each branch, by make and model?
SELECT b.branch_code, mk.name AS make_name, m.model_name, COUNT(*) AS available_vehicles
FROM dbo.Vehicle AS v
INNER JOIN dbo.Branch AS b ON b.branch_id = v.current_branch_id
INNER JOIN dbo.Variant AS a ON a.variant_id = v.variant_id
INNER JOIN dbo.VehicleModel AS m ON m.model_id = a.model_id
INNER JOIN dbo.Make AS mk ON mk.make_id = m.make_id
WHERE v.status = 'Available'
GROUP BY b.branch_code, mk.name, m.model_name
ORDER BY b.branch_code, mk.name, m.model_name;
GO

-- Q16. How old is the current available stock at each branch?
DECLARE @today_pkt date = CAST(DATEADD(hour, 5, SYSUTCDATETIME()) AS date);

SELECT b.branch_code, COUNT(v.vehicle_id) AS available_vehicles,
       COUNT(CASE WHEN age.days_in_stock BETWEEN 0 AND 30 THEN 1 END) AS days_0_to_30,
       COUNT(CASE WHEN age.days_in_stock BETWEEN 31 AND 60 THEN 1 END) AS days_31_to_60,
       COUNT(CASE WHEN age.days_in_stock BETWEEN 61 AND 90 THEN 1 END) AS days_61_to_90,
       COUNT(CASE WHEN age.days_in_stock > 90 THEN 1 END) AS over_90_days,
       COUNT(CASE WHEN age.days_in_stock < 0 OR (v.vehicle_id IS NOT NULL AND age.days_in_stock IS NULL)
                  THEN 1 END) AS unknown_or_future_receipt
FROM dbo.Branch AS b
LEFT JOIN dbo.Vehicle AS v ON v.current_branch_id = b.branch_id AND v.status = 'Available'
CROSS APPLY (VALUES (DATEDIFF(day, v.received_at, @today_pkt))) AS age(days_in_stock)
GROUP BY b.branch_code
ORDER BY b.branch_code;
GO

-- Q17. Which 50 available vehicles have been in stock the longest beyond 90 days?
DECLARE @today_pkt date = CAST(DATEADD(hour, 5, SYSUTCDATETIME()) AS date);

SELECT TOP (50) v.vehicle_id, b.branch_code, m.model_name, a.variant_name, v.received_at,
       DATEDIFF(day, v.received_at, @today_pkt) AS days_in_stock,
       CASE WHEN v.received_at < DATEADD(day, -180, @today_pkt) THEN 'Over 180 days'
            ELSE '91 to 180 days' END AS review_band
FROM dbo.Vehicle AS v
INNER JOIN dbo.Branch AS b ON b.branch_id = v.current_branch_id
INNER JOIN dbo.Variant AS a ON a.variant_id = v.variant_id
INNER JOIN dbo.VehicleModel AS m ON m.model_id = a.model_id
WHERE v.status = 'Available' AND v.received_at < DATEADD(day, -90, @today_pkt)
ORDER BY v.received_at, v.vehicle_id;
GO

-- Q18. Which active showroom branches are missing an active variant from available stock?
SELECT b.branch_code, m.model_name, a.variant_name, a.variant_id,
       a.is_popular, a.min_branch_stock
FROM dbo.Branch AS b
CROSS JOIN dbo.Variant AS a
INNER JOIN dbo.VehicleModel AS m ON m.model_id = a.model_id
WHERE b.is_active = 1 AND b.branch_type = 'Showroom' AND a.is_active = 1
  AND NOT EXISTS (
      SELECT 1 FROM dbo.Vehicle AS v
      WHERE v.current_branch_id = b.branch_id AND v.variant_id = a.variant_id
        AND v.status = 'Available'
  )
ORDER BY b.branch_code, a.is_popular DESC, m.model_name, a.variant_id;
GO

-- Q19. Which stocked parts or accessories have reached their branch reorder level?
SELECT b.branch_code, i.sku, i.name AS item_name, i.item_type,
       s.qty_on_hand, s.qty_reserved, s.qty_on_hand - s.qty_reserved AS available_qty,
       s.reorder_level,
       CASE WHEN i.is_popular = 1 OR s.qty_on_hand = s.qty_reserved THEN 'Critical'
            ELSE 'Warning' END AS alert_severity
FROM dbo.BranchStock AS s
INNER JOIN dbo.Branch AS b ON b.branch_id = s.branch_id
INNER JOIN dbo.InventoryItem AS i ON i.item_id = s.item_id
WHERE i.is_active = 1 AND s.qty_on_hand - s.qty_reserved <= s.reorder_level
ORDER BY b.branch_code, available_qty, i.sku;
GO

-- Q20. How much vehicle transfer activity is recorded for each route, and what is still open?
SELECT src.branch_code AS sending_branch, dst.branch_code AS receiving_branch,
       COUNT(*) AS transfer_count,
       COUNT(CASE WHEN t.status = 'Requested' THEN 1 END) AS awaiting_approval,
       COUNT(CASE WHEN t.status = 'Approved' THEN 1 END) AS awaiting_dispatch,
       COUNT(CASE WHEN t.status = 'Dispatched' THEN 1 END) AS awaiting_receipt,
       COUNT(CASE WHEN t.status = 'Received' THEN 1 END) AS received_count,
       COUNT(CASE WHEN t.status IN ('Rejected', 'Cancelled') THEN 1 END) AS rejected_or_cancelled,
       MIN(CASE WHEN t.status IN ('Requested', 'Approved', 'Dispatched') THEN t.requested_at END)
           AS oldest_open_request_at
FROM dbo.VehicleTransfer AS t
INNER JOIN dbo.Branch AS src ON src.branch_id = t.from_branch_id
INNER JOIN dbo.Branch AS dst ON dst.branch_id = t.to_branch_id
GROUP BY src.branch_code, dst.branch_code
ORDER BY src.branch_code, dst.branch_code;
GO

-- Q21. Which available variants do ISB-01 and LHR-01 share, and which are unique to each?
WITH Islamabad AS (
    SELECT v.variant_id
    FROM dbo.Vehicle AS v
    INNER JOIN dbo.Branch AS b ON b.branch_id = v.current_branch_id
    WHERE b.branch_code = 'ISB-01' AND v.status = 'Available'
),
Lahore AS (
    SELECT v.variant_id
    FROM dbo.Vehicle AS v
    INNER JOIN dbo.Branch AS b ON b.branch_id = v.current_branch_id
    WHERE b.branch_code = 'LHR-01' AND v.status = 'Available'
),
Shared AS (
    SELECT variant_id FROM Islamabad
    INTERSECT
    SELECT variant_id FROM Lahore
),
IslamabadOnly AS (
    SELECT variant_id FROM Islamabad
    EXCEPT
    SELECT variant_id FROM Lahore
),
LahoreOnly AS (
    SELECT variant_id FROM Lahore
    EXCEPT
    SELECT variant_id FROM Islamabad
),
Compared AS (
    SELECT variant_id, 'Both branches' AS available_at FROM Shared
    UNION ALL
    SELECT variant_id, 'ISB-01 only' FROM IslamabadOnly
    UNION ALL
    SELECT variant_id, 'LHR-01 only' FROM LahoreOnly
)
SELECT c.available_at, m.model_name, a.variant_name, a.variant_id
FROM Compared AS c
INNER JOIN dbo.Variant AS a ON a.variant_id = c.variant_id
INNER JOIN dbo.VehicleModel AS m ON m.model_id = a.model_id
ORDER BY c.available_at, m.model_name, a.variant_id;
GO

-- D. Workshops

-- Q22. How many active and overdue workshop jobs does each branch have by priority?
DECLARE @as_of_utc datetime2(3) = SYSUTCDATETIME();

SELECT b.branch_code, j.priority, COUNT(*) AS active_jobs,
       COUNT(CASE WHEN j.promised_at < @as_of_utc THEN 1 END) AS overdue_jobs,
       COUNT(CASE WHEN j.promised_at IS NULL THEN 1 END) AS no_promised_time,
       MIN(CASE WHEN j.promised_at < @as_of_utc THEN j.promised_at END) AS oldest_overdue_promise
FROM dbo.ServiceJob AS j
INNER JOIN dbo.Workshop AS w ON w.workshop_id = j.workshop_id
INNER JOIN dbo.Branch AS b ON b.branch_id = w.branch_id
WHERE j.status IN ('Queued', 'InProgress', 'WaitingParts')
GROUP BY b.branch_code, j.priority
ORDER BY overdue_jobs DESC, b.branch_code, j.priority;
GO

-- Q23. Which service bays are occupied by active jobs, and which are free or out of service?
SELECT b.branch_code, w.name AS workshop_name, s.bay_no, s.bay_type,
       s.bay_status, j.job_no AS active_job_no, j.status AS active_job_status,
       SUM(CASE WHEN j.service_job_id IS NOT NULL THEN 1 ELSE 0 END)
           OVER (PARTITION BY s.workshop_id) AS occupied_bays,
       SUM(CASE WHEN s.bay_status <> 'OutOfService' THEN 1 ELSE 0 END)
           OVER (PARTITION BY s.workshop_id) AS usable_bays
FROM dbo.ServiceBay AS s
INNER JOIN dbo.Workshop AS w ON w.workshop_id = s.workshop_id
INNER JOIN dbo.Branch AS b ON b.branch_id = w.branch_id
LEFT JOIN dbo.ServiceJob AS j ON j.workshop_id = s.workshop_id AND j.bay_no = s.bay_no
    AND j.status IN ('InProgress', 'WaitingParts')
ORDER BY b.branch_code, s.bay_no;
GO

-- Q24. How many completed repairs did each branch handle under warranty and outside warranty?
SELECT b.branch_code,
       COUNT(CASE WHEN j.job_type = 'Warranty' THEN 1 END) AS warranty_repairs,
       COUNT(CASE WHEN j.job_type IN ('Repair', 'Accident') THEN 1 END) AS non_warranty_repairs
FROM dbo.ServiceJob AS j
INNER JOIN dbo.Workshop AS w ON w.workshop_id = j.workshop_id
INNER JOIN dbo.Branch AS b ON b.branch_id = w.branch_id
WHERE j.job_type IN ('Warranty', 'Repair', 'Accident') AND j.status IN ('Completed', 'Closed')
GROUP BY b.branch_code
ORDER BY b.branch_code;
GO

-- Q25. What stock is available for parts recorded against jobs that are waiting for parts?
SELECT b.branch_code, j.job_no, j.promised_at, i.sku, i.name AS part_name,
       p.qty_issued, p.qty_consumed, p.qty_returned,
       s.qty_on_hand - s.qty_reserved AS branch_available_qty,
       CASE WHEN p.item_id IS NULL THEN 'No part recorded'
            WHEN s.item_id IS NULL THEN 'No branch stock row'
            WHEN s.qty_on_hand = s.qty_reserved THEN 'No available units'
            ELSE 'Units available' END AS stock_status
FROM dbo.ServiceJob AS j
INNER JOIN dbo.Workshop AS w ON w.workshop_id = j.workshop_id
INNER JOIN dbo.Branch AS b ON b.branch_id = w.branch_id
LEFT JOIN dbo.ServiceJobPart AS p ON p.service_job_id = j.service_job_id
LEFT JOIN dbo.InventoryItem AS i ON i.item_id = p.item_id
LEFT JOIN dbo.BranchStock AS s ON s.branch_id = w.branch_id AND s.item_id = p.item_id
WHERE j.status = 'WaitingParts'
ORDER BY b.branch_code, j.job_no, i.sku;
GO

-- Q26. Which parts account for the most units consumed on workshop jobs?
SELECT TOP (10) i.sku, i.name AS part_name, COUNT(*) AS jobs_using_part,
       SUM(CAST(p.qty_consumed AS bigint)) AS consumed_units,
       SUM(CASE WHEN p.is_warranty_claim = 1 THEN CAST(p.qty_consumed AS bigint) ELSE 0 END)
           AS warranty_units
FROM dbo.ServiceJobPart AS p
INNER JOIN dbo.InventoryItem AS i ON i.item_id = p.item_id
WHERE i.item_type = 'Part' AND p.qty_consumed > 0
GROUP BY i.sku, i.name
ORDER BY consumed_units DESC, i.sku;
GO

-- Q27. Which completed jobs took more than twice the average turnaround for their workshop and type?
WITH Turnaround AS (
    SELECT j.job_no, j.workshop_id, j.job_type,
           DATEDIFF_BIG(millisecond, j.opened_at, j.completed_at) / 3600000.0 AS turnaround_hours
    FROM dbo.ServiceJob AS j
    WHERE j.status IN ('Completed', 'Closed') AND j.completed_at IS NOT NULL
),
Compared AS (
    SELECT *, AVG(turnaround_hours) OVER (PARTITION BY workshop_id, job_type) AS peer_average
    FROM Turnaround
)
SELECT TOP (50) b.branch_code, j.job_no, j.job_type,
       CAST(j.turnaround_hours AS decimal(14,2)) AS turnaround_hours,
       CAST(j.peer_average AS decimal(14,2)) AS average_hours
FROM Compared AS j
INNER JOIN dbo.Workshop AS w ON w.workshop_id = j.workshop_id
INNER JOIN dbo.Branch AS b ON b.branch_id = w.branch_id
WHERE j.turnaround_hours > 2 * j.peer_average
ORDER BY j.turnaround_hours DESC, j.job_no;
GO

-- Q28. How are workshops and service bays organized under their branches?
WITH Nodes AS (
    SELECT CONCAT('B', branch_id) AS node_key, CAST(NULL AS varchar(30)) AS parent_key,
           branch_code, CAST('Branch' AS varchar(8)) AS node_type, name AS node_name,
           manager_employee_id
    FROM dbo.Branch
    UNION ALL
    SELECT CONCAT('W', w.workshop_id), CONCAT('B', w.branch_id), b.branch_code,
           'Workshop', w.name, w.manager_employee_id
    FROM dbo.Workshop AS w
    INNER JOIN dbo.Branch AS b ON b.branch_id = w.branch_id
    UNION ALL
    SELECT CONCAT('S', s.workshop_id, ':', s.bay_no), CONCAT('W', w.workshop_id), b.branch_code,
           'Bay', CONCAT('Bay ', s.bay_no, ' (', s.bay_type, ')'), NULL
    FROM dbo.ServiceBay AS s
    INNER JOIN dbo.Workshop AS w ON w.workshop_id = s.workshop_id
    INNER JOIN dbo.Branch AS b ON b.branch_id = w.branch_id
),
Hierarchy AS (
    SELECT node_key, parent_key, branch_code, node_type, node_name, manager_employee_id,
           0 AS depth, CAST(CONCAT('/', node_key, '/') AS varchar(400)) AS node_path
    FROM Nodes
    WHERE parent_key IS NULL
    UNION ALL
    SELECT n.node_key, n.parent_key, n.branch_code, n.node_type, n.node_name, n.manager_employee_id,
           h.depth + 1, CAST(CONCAT(h.node_path, n.node_key, '/') AS varchar(400))
    FROM Hierarchy AS h
    INNER JOIN Nodes AS n ON n.parent_key = h.node_key
    WHERE CHARINDEX(CONCAT('/', n.node_key, '/'), h.node_path) = 0
)
SELECT h.branch_code, h.depth, h.node_type, h.node_name,
       e.employee_no AS manager_employee_no, h.node_path
FROM Hierarchy AS h
LEFT JOIN dbo.Employee AS e ON e.employee_id = h.manager_employee_id
ORDER BY h.branch_code, h.node_path
OPTION (MAXRECURSION 10);
GO

-- E. Finance

-- Q29. What were the monthly cash inflows, outflows and net amounts by branch and category?
SELECT b.branch_code, CAST(DATETRUNC(month, DATEADD(hour, 5, t.txn_at)) AS date) AS month_start,
       t.category, COUNT(*) AS ledger_postings,
       SUM(CASE WHEN t.direction = 'In' THEN t.amount ELSE 0 END) AS inflow_pkr,
       SUM(CASE WHEN t.direction = 'Out' THEN t.amount ELSE 0 END) AS outflow_pkr,
       SUM(CASE WHEN t.direction = 'In' THEN t.amount ELSE -t.amount END) AS net_cash_pkr
FROM dbo.FinancialTransaction AS t
INNER JOIN dbo.Branch AS b ON b.branch_id = t.branch_id
GROUP BY b.branch_code, CAST(DATETRUNC(month, DATEADD(hour, 5, t.txn_at)) AS date), t.category
ORDER BY month_start DESC, b.branch_code, t.category;
GO

-- Q30. How does monthly spending compare with the budget for each branch and category?
WITH Spending AS (
    SELECT branch_id, CAST(DATETRUNC(month, DATEADD(hour, 5, txn_at)) AS date) AS budget_month,
           CASE WHEN category = 'Procurement' THEN 'Procurement' ELSE sub_category END AS budget_category,
           CAST(SUM(CASE WHEN direction = 'Out' THEN amount ELSE -amount END)
                AS decimal(19,2)) AS spent_pkr
    FROM dbo.FinancialTransaction
    WHERE category IN ('Expense', 'Procurement')
    GROUP BY branch_id, CAST(DATETRUNC(month, DATEADD(hour, 5, txn_at)) AS date),
             CASE WHEN category = 'Procurement' THEN 'Procurement' ELSE sub_category END
)
SELECT b.branch_code, COALESCE(p.budget_month, s.budget_month) AS budget_month,
       COALESCE(p.budget_category, s.budget_category) AS budget_category,
       p.amount AS budget_pkr, COALESCE(s.spent_pkr, 0) AS actual_spend_pkr,
       p.amount - COALESCE(s.spent_pkr, 0) AS remaining_pkr,
       CASE WHEN p.budget_id IS NULL THEN 'No budget'
            WHEN s.spent_pkr > p.amount THEN 'Over budget'
            WHEN s.spent_pkr > 0 AND s.spent_pkr >= 0.9 * p.amount THEN 'At least 90%'
            ELSE 'Below 90%' END AS budget_status
FROM dbo.BranchBudget AS p
FULL OUTER JOIN Spending AS s ON s.branch_id = p.branch_id AND s.budget_month = p.budget_month
    AND s.budget_category = p.budget_category
INNER JOIN dbo.Branch AS b ON b.branch_id = COALESCE(p.branch_id, s.branch_id)
ORDER BY budget_month DESC, b.branch_code, budget_category;
GO

-- Q31. Which booking invoices disagree with the booking price or recorded payment settlement?
WITH PaymentTotals AS (
    SELECT invoice_id,
           CAST(SUM(CASE WHEN payment_type = 'Refund' THEN -amount ELSE amount END)
                AS decimal(19,2)) AS net_paid_pkr
    FROM dbo.Payment
    GROUP BY invoice_id
),
Balances AS (
    SELECT b.booking_no, br.branch_code, b.status AS booking_status, b.fully_paid_at,
           i.invoice_id, i.invoice_no, i.status AS invoice_status, i.total_amount AS invoice_total_pkr,
           b.agreed_price - b.discount_amount - b.trade_in_credit AS booking_net_pkr,
           COALESCE(p.net_paid_pkr, 0) AS net_paid_pkr
    FROM dbo.Booking AS b
    INNER JOIN dbo.Branch AS br ON br.branch_id = b.branch_id
    LEFT JOIN dbo.Invoice AS i ON i.booking_id = b.booking_id
    LEFT JOIN PaymentTotals AS p ON p.invoice_id = i.invoice_id
),
Checked AS (
    SELECT *, CASE WHEN invoice_id IS NULL THEN NULL WHEN invoice_status = 'Void' THEN 0
                   ELSE invoice_total_pkr END AS collectible_pkr,
           CASE
               WHEN invoice_id IS NULL AND (booking_status IN ('Confirmed', 'Delivered') OR fully_paid_at IS NOT NULL)
                   THEN 'Missing invoice'
               WHEN invoice_status = 'Void' AND net_paid_pkr <> 0 THEN 'Void invoice has net payments'
               WHEN invoice_status = 'Void' AND booking_status IN ('Confirmed', 'Delivered') THEN 'Void invoice on confirmed sale'
               WHEN invoice_status <> 'Void' AND invoice_total_pkr <> booking_net_pkr THEN 'Invoice differs from booking price'
               WHEN invoice_status <> 'Void' AND net_paid_pkr < 0 THEN 'Refund exceeds receipts'
               WHEN invoice_status <> 'Void' AND net_paid_pkr > invoice_total_pkr THEN 'Overpayment'
               WHEN (invoice_status = 'Paid' OR fully_paid_at IS NOT NULL OR booking_status = 'Delivered')
                    AND net_paid_pkr <> invoice_total_pkr THEN 'Settled status has a balance'
               WHEN invoice_status = 'Unpaid' AND net_paid_pkr <> 0 THEN 'Unpaid invoice has receipts'
               WHEN invoice_status = 'PartPaid' AND (net_paid_pkr <= 0 OR net_paid_pkr >= invoice_total_pkr)
                   THEN 'PartPaid status disagrees with receipts'
           END AS reconciliation_issue
    FROM Balances
)
SELECT booking_no, branch_code, booking_status, invoice_no, invoice_status, booking_net_pkr,
       invoice_total_pkr, net_paid_pkr, collectible_pkr - net_paid_pkr AS invoice_balance_pkr,
       reconciliation_issue
FROM Checked
WHERE reconciliation_issue IS NOT NULL
ORDER BY branch_code, booking_no;
GO

-- Q32. Which ledger entries are refunds or reversals, and what earlier transactions relate to them?
WITH Refunds AS (
    SELECT t.txn_id, t.branch_id, t.txn_at, t.direction, t.amount, p.invoice_id,
           p.approval_request_id
    FROM dbo.FinancialTransaction AS t
    LEFT JOIN dbo.Payment AS p ON p.payment_id = t.payment_id
    WHERE t.category = 'Refund' AND t.reverses_txn_id IS NULL
),
Related AS (
    SELECT r.txn_id, r.branch_id, r.txn_at, 'Refund' AS entry_type, r.direction, r.amount,
           r.invoice_id, r.approval_request_id,
           CASE WHEN COUNT(t.txn_id) = 1 THEN MIN(t.txn_id) END AS original_txn_id,
           COUNT(t.txn_id) AS related_receipts, SUM(t.amount) AS related_amount_pkr
    FROM Refunds AS r
    LEFT JOIN dbo.Payment AS p ON p.invoice_id = r.invoice_id AND p.payment_type <> 'Refund'
        AND p.paid_at <= r.txn_at
    LEFT JOIN dbo.FinancialTransaction AS t ON t.payment_id = p.payment_id
        AND t.direction = 'In' AND t.reverses_txn_id IS NULL AND t.txn_at <= r.txn_at
    GROUP BY r.txn_id, r.branch_id, r.txn_at, r.direction, r.amount, r.invoice_id, r.approval_request_id
    UNION ALL
    SELECT r.txn_id, r.branch_id, r.txn_at, 'Reversal', r.direction, r.amount, p.invoice_id,
           p.approval_request_id, original.txn_id, NULL, original.amount
    FROM dbo.FinancialTransaction AS r
    INNER JOIN dbo.FinancialTransaction AS original ON original.txn_id = r.reverses_txn_id
    LEFT JOIN dbo.Payment AS p ON p.payment_id = original.payment_id
)
SELECT r.txn_id, b.branch_code, r.txn_at, r.entry_type,
       CASE WHEN r.direction = 'In' THEN r.amount ELSE -r.amount END AS signed_entry_pkr,
       i.invoice_no, r.approval_request_id, r.original_txn_id, r.related_receipts, r.related_amount_pkr
FROM Related AS r
INNER JOIN dbo.Branch AS b ON b.branch_id = r.branch_id
LEFT JOIN dbo.Invoice AS i ON i.invoice_id = r.invoice_id
ORDER BY r.txn_at DESC, r.txn_id DESC;
GO

-- Q33. How does each branch's net cash movement accumulate across ledger days?
WITH DailyMovements AS (
    SELECT branch_id, CAST(DATEADD(hour, 5, txn_at) AS date) AS posting_day,
           COUNT(*) AS posting_count,
           SUM(CASE WHEN direction = 'In' THEN amount ELSE -amount END) AS net_movement_pkr
    FROM dbo.FinancialTransaction
    GROUP BY branch_id, CAST(DATEADD(hour, 5, txn_at) AS date)
),
RunningTotals AS (
    SELECT branch_id, posting_day, posting_count, net_movement_pkr,
           SUM(net_movement_pkr) OVER (
               PARTITION BY branch_id ORDER BY posting_day ROWS UNBOUNDED PRECEDING
           ) AS cumulative_net_pkr
    FROM DailyMovements
)
SELECT b.branch_code, r.posting_day, r.posting_count, r.net_movement_pkr, r.cumulative_net_pkr
FROM RunningTotals AS r
INNER JOIN dbo.Branch AS b ON b.branch_id = r.branch_id
ORDER BY b.branch_code, r.posting_day;
GO

-- Q34. Which above-average ledger postings are largest, and how do they compare with monthly averages?
WITH BranchAverages AS (
    SELECT branch_id, AVG(amount) AS branch_average
    FROM dbo.FinancialTransaction
    WHERE reverses_txn_id IS NULL
    GROUP BY branch_id
),
MonthlyAverages AS (
    SELECT branch_id, AVG(amount) AS monthly_average
    FROM dbo.FinancialTransaction
    WHERE reverses_txn_id IS NULL
    GROUP BY branch_id, DATETRUNC(month, DATEADD(hour, 5, txn_at))
),
Largest AS (
    SELECT TOP (50) t.txn_id, t.branch_id, t.txn_at, t.category, t.direction, t.amount, a.branch_average
    FROM dbo.FinancialTransaction AS t
    INNER JOIN BranchAverages AS a ON a.branch_id = t.branch_id
    WHERE t.reverses_txn_id IS NULL AND t.amount > a.branch_average
    ORDER BY t.amount DESC, t.txn_id
)
SELECT t.txn_id, b.branch_code, t.txn_at, t.category, t.direction, t.amount AS posting_amount_pkr,
       CAST(t.branch_average AS decimal(19,2)) AS branch_average_pkr,
       CASE WHEN t.amount > ALL (
                    SELECT m.monthly_average FROM MonthlyAverages AS m WHERE m.branch_id = t.branch_id
                ) THEN 'Above every monthly average'
            WHEN t.amount > ANY (
                    SELECT m.monthly_average FROM MonthlyAverages AS m WHERE m.branch_id = t.branch_id
                ) THEN 'Above some monthly averages'
            ELSE 'At or below every monthly average' END AS monthly_comparison
FROM Largest AS t
INNER JOIN dbo.Branch AS b ON b.branch_id = t.branch_id
ORDER BY t.amount DESC, t.txn_id;
GO

-- Q35. How often did each role approve or reject each request type, and how long did it take?
SELECT r.role_name, q.request_type, a.action AS decision, COUNT(*) AS decision_count,
       CAST(AVG(DATEDIFF_BIG(millisecond, q.requested_at, a.acted_at) / 3600000.0)
            AS decimal(14,2)) AS average_decision_hours
FROM dbo.ApprovalAction AS a
INNER JOIN dbo.ApprovalRequest AS q ON q.approval_request_id = a.approval_request_id
INNER JOIN dbo.AppUser AS u ON u.app_user_id = a.acted_by_user_id
INNER JOIN dbo.Role AS r ON r.role_id = u.role_id
WHERE a.action IN ('Approved', 'Rejected')
GROUP BY r.role_name, q.request_type, a.action
ORDER BY r.role_name, q.request_type, a.action;
GO
