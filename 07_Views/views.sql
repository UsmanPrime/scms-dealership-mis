USE ScmsDB;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER VIEW dbo.vw_Consultant_VehicleStock
AS
SELECT v.vehicle_id, v.current_branch_id AS branch_id, b.branch_code,
       mk.name AS make_name, m.model_name, a.variant_name, v.colour,
       v.model_year, v.condition, COALESCE(v.asking_price, a.list_price) AS offer_price_pkr
FROM dbo.Vehicle AS v
INNER JOIN dbo.Branch AS b ON b.branch_id = v.current_branch_id
INNER JOIN dbo.Variant AS a ON a.variant_id = v.variant_id
INNER JOIN dbo.VehicleModel AS m ON m.model_id = a.model_id
INNER JOIN dbo.Make AS mk ON mk.make_id = m.make_id
WHERE v.status = 'Available';
GO
CREATE OR ALTER VIEW dbo.vw_Finance_LedgerSummary
AS
SELECT t.branch_id, b.branch_code,
       CAST(DATETRUNC(month, DATEADD(hour, 5, t.txn_at)) AS date) AS month_start,
       t.category, COUNT(*) AS ledger_postings,
       SUM(CASE WHEN t.direction = 'In' THEN t.amount ELSE 0 END) AS inflow_pkr,
       SUM(CASE WHEN t.direction = 'Out' THEN t.amount ELSE 0 END) AS outflow_pkr,
       SUM(CASE WHEN t.direction = 'In' THEN t.amount ELSE -t.amount END) AS net_cash_pkr
FROM dbo.FinancialTransaction AS t
INNER JOIN dbo.Branch AS b ON b.branch_id = t.branch_id
GROUP BY t.branch_id, b.branch_code,
         CAST(DATETRUNC(month, DATEADD(hour, 5, t.txn_at)) AS date), t.category;
GO
CREATE OR ALTER VIEW dbo.vw_Report_SalesByBranchModel
AS
SELECT b.branch_id, br.branch_code, m.model_id, mk.name AS make_name, m.model_name,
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
GROUP BY b.branch_id, br.branch_code, m.model_id, mk.name, m.model_name;
GO
CREATE OR ALTER VIEW dbo.vw_Inventory_BranchStock
AS
SELECT s.branch_id, b.branch_code, s.item_id, i.sku, i.name AS item_name,
       i.item_type, s.qty_on_hand, s.qty_reserved,
       s.qty_on_hand - s.qty_reserved AS available_qty, s.reorder_level
FROM dbo.BranchStock AS s
INNER JOIN dbo.Branch AS b ON b.branch_id = s.branch_id
INNER JOIN dbo.InventoryItem AS i ON i.item_id = s.item_id
WHERE i.is_active = 1;
GO
CREATE OR ALTER VIEW dbo.vw_Workshop_JobBoard
AS
SELECT w.branch_id, w.workshop_id, j.service_job_id, j.job_no, j.bay_no,
       j.job_type, j.priority, j.status, j.opened_at, j.promised_at
FROM dbo.ServiceJob AS j
INNER JOIN dbo.Workshop AS w ON w.workshop_id = j.workshop_id
WHERE j.status IN ('Queued', 'InProgress', 'WaitingParts')
  AND EXISTS (
      SELECT 1
      FROM dbo.AppUser AS u
      INNER JOIN dbo.Employee AS e ON e.employee_id = u.employee_id
      INNER JOIN dbo.Role AS r ON r.role_id = u.role_id
      INNER JOIN dbo.RolePermission AS rp ON rp.role_id = r.role_id
      INNER JOIN dbo.Permission AS p ON p.permission_id = rp.permission_id
      WHERE u.app_user_id = TRY_CONVERT(int, SESSION_CONTEXT(N'app_user_id'))
        AND u.is_active = 1 AND e.is_active = 1
        AND (u.locked_until IS NULL OR u.locked_until <= SYSUTCDATETIME())
        AND r.role_name = 'WorkshopManager' AND p.code = 'servicejob.read'
        AND e.branch_id = w.branch_id
  );
GO
GRANT SELECT ON OBJECT::dbo.vw_Consultant_VehicleStock TO db_role_consultant;
GRANT SELECT ON OBJECT::dbo.vw_Finance_LedgerSummary TO db_role_finance;
GRANT SELECT ON OBJECT::dbo.vw_Report_SalesByBranchModel TO db_role_admin, db_role_finance;
GRANT SELECT ON OBJECT::dbo.vw_Inventory_BranchStock TO db_role_inventory;
GRANT SELECT ON OBJECT::dbo.vw_Workshop_JobBoard TO db_role_workshop;
GO
