USE ScmsDB;
GO
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;

DECLARE @workshop_user int, @branch int;
SELECT TOP (1) @workshop_user = u.app_user_id, @branch = e.branch_id
FROM dbo.AppUser AS u
JOIN dbo.Employee AS e ON e.employee_id = u.employee_id
JOIN dbo.Role AS r ON r.role_id = u.role_id
JOIN dbo.Workshop AS w ON w.branch_id = e.branch_id
JOIN dbo.ServiceJob AS j ON j.workshop_id = w.workshop_id
WHERE r.role_name = 'WorkshopManager' AND u.is_active = 1 AND e.is_active = 1
  AND (u.locked_until IS NULL OR u.locked_until <= SYSUTCDATETIME())
  AND j.status IN ('Queued', 'InProgress', 'WaitingParts')
ORDER BY u.app_user_id;
IF @workshop_user IS NULL THROW 50036, 'No active workshop user with open branch jobs was found.', 1;

DECLARE @access TABLE (user_name sysname, view_name sysname);
INSERT @access VALUES
    ('test_consultant', 'vw_Consultant_VehicleStock'),
    ('test_finance', 'vw_Finance_LedgerSummary'),
    ('test_admin', 'vw_Report_SalesByBranchModel'),
    ('test_finance', 'vw_Report_SalesByBranchModel'),
    ('test_inventory', 'vw_Inventory_BranchStock'),
    ('test_workshop', 'vw_Workshop_JobBoard');

DECLARE @user sysname, @view sysname, @allowed bit, @query nvarchar(1000);
DECLARE access_checks CURSOR LOCAL FAST_FORWARD FOR
    SELECT u.name, v.view_name, CASE WHEN a.user_name IS NULL THEN 0 ELSE 1 END
    FROM sys.database_principals AS u
    CROSS JOIN (SELECT DISTINCT view_name FROM @access) AS v
    LEFT JOIN @access AS a ON a.user_name = u.name AND a.view_name = v.view_name
    WHERE u.name IN ('test_admin', 'test_consultant', 'test_finance', 'test_inventory', 'test_workshop');

OPEN access_checks;
FETCH NEXT FROM access_checks INTO @user, @view, @allowed;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @query = N'DECLARE @id int; SELECT TOP (1) @id = branch_id FROM dbo.' + QUOTENAME(@view);
    EXECUTE AS USER = @user;
    BEGIN TRY
        BEGIN TRY
            EXEC sys.sp_executesql @query;
            IF @allowed = 0 THROW 50036, 'Unexpected view access.', 1;
        END TRY
        BEGIN CATCH
            IF @allowed = 1 OR ERROR_NUMBER() <> 229 THROW;
        END CATCH;
        REVERT;
    END TRY
    BEGIN CATCH
        REVERT;
        THROW;
    END CATCH;
    FETCH NEXT FROM access_checks INTO @user, @view, @allowed;
END;
CLOSE access_checks;
DEALLOCATE access_checks;
SELECT 'PASS: 25 actual SELECT attempts matched the five-role matrix' AS result;

DECLARE sensitive_checks CURSOR LOCAL FAST_FORWARD FOR
    SELECT u.user_name, q.query, q.expected_error
    FROM (SELECT DISTINCT user_name FROM @access) AS u
    CROSS JOIN (VALUES
       (N'SELECT TOP (0) purchase_cost FROM dbo.Vehicle', 229),
       (N'SELECT TOP (0) unit_cost FROM dbo.InventoryItem', 229),
       (N'SELECT TOP (0) amount FROM dbo.FinancialTransaction', 229),
       (N'SELECT TOP (0) cnic_enc FROM dbo.Customer', 229),
       (N'SELECT TOP (0) phone_enc FROM dbo.CustomerPhone', 229)
    ) AS q(query, expected_error)
    UNION ALL
    SELECT 'test_consultant', N'SELECT TOP (0) purchase_cost FROM dbo.vw_Consultant_VehicleStock', 207;
DECLARE @error int;
OPEN sensitive_checks;
FETCH NEXT FROM sensitive_checks INTO @user, @query, @error;
WHILE @@FETCH_STATUS = 0
BEGIN
    EXECUTE AS USER = @user;
    BEGIN TRY
        BEGIN TRY
            EXEC sys.sp_executesql @query;
            THROW 50036, 'A confidential read unexpectedly succeeded.', 1;
        END TRY
        BEGIN CATCH
            IF ERROR_NUMBER() <> @error THROW;
        END CATCH;
        REVERT;
    END TRY
    BEGIN CATCH
        REVERT;
        THROW;
    END CATCH;
    FETCH NEXT FROM sensitive_checks INTO @user, @query, @error;
END;
CLOSE sensitive_checks;
DEALLOCATE sensitive_checks;
SELECT 'PASS: 25 sensitive base reads denied and purchase cost absent from consultant view' AS result;

DECLARE @expected_jobs int = (
    SELECT COUNT(*) FROM dbo.ServiceJob AS j
    JOIN dbo.Workshop AS w ON w.workshop_id = j.workshop_id
    WHERE w.branch_id = @branch AND j.status IN ('Queued', 'InProgress', 'WaitingParts')
);
EXEC sys.sp_set_session_context N'app_user_id', NULL;
EXECUTE AS USER = 'test_workshop';
BEGIN TRY
    IF EXISTS (SELECT 1 FROM dbo.vw_Workshop_JobBoard)
        THROW 50036, 'An unset workshop context exposed job rows.', 1;
    EXEC sys.sp_set_session_context N'app_user_id', @workshop_user;
    IF @expected_jobs = 0
        OR (SELECT COUNT(*) FROM dbo.vw_Workshop_JobBoard) <> @expected_jobs
        OR EXISTS (SELECT 1 FROM dbo.vw_Workshop_JobBoard WHERE branch_id <> @branch)
        THROW 50036, 'The workshop view did not match the open jobs at its branch.', 1;
    REVERT;
END TRY
BEGIN CATCH
    REVERT;
    THROW;
END CATCH;
EXEC sys.sp_set_session_context N'app_user_id', NULL;
SELECT 'PASS: workshop job rows require context and match the selected workshop branch' AS result;

IF (SELECT SUM(delivered_sales) FROM dbo.vw_Report_SalesByBranchModel) <>
   (SELECT COUNT(*) FROM dbo.Delivery)
   OR (SELECT SUM(invoiced_sales_pkr) FROM dbo.vw_Report_SalesByBranchModel) <>
   (SELECT SUM(i.total_amount) FROM dbo.Invoice AS i
    WHERE i.status = 'Paid' AND EXISTS (SELECT 1 FROM dbo.Delivery AS d WHERE d.booking_id = i.booking_id))
    THROW 50036, 'Delivered-sales totals did not reconcile.', 1;

IF (SELECT SUM(ledger_postings) FROM dbo.vw_Finance_LedgerSummary) <>
   (SELECT COUNT(*) FROM dbo.FinancialTransaction)
   OR (SELECT SUM(net_cash_pkr) FROM dbo.vw_Finance_LedgerSummary) <>
   ((SELECT SUM(amount) FROM dbo.FinancialTransaction WHERE direction = 'In') -
    (SELECT SUM(amount) FROM dbo.FinancialTransaction WHERE direction = 'Out'))
    THROW 50036, 'Finance totals did not reconcile.', 1;

IF EXISTS (SELECT 1 FROM dbo.vw_Inventory_BranchStock WHERE available_qty < 0)
    THROW 50036, 'Available item quantity was negative.', 1;

SELECT 'PASS: loaded sales and finance totals reconcile and available item stock is nonnegative' AS result;

SET XACT_ABORT ON;
DECLARE @actor int, @customer int, @variant int, @vehicle int, @consultant int,
        @inquiry bigint, @booking int, @payment int, @price decimal(14,2), @item int,
        @stock_before int, @after_reserve int, @tag varchar(8) = LEFT(CONVERT(varchar(36), NEWID()), 8),
        @booking_no varchar(20), @receipt_no varchar(25);
SELECT @actor = app_user_id FROM dbo.AppUser WHERE username = 'demo.admin';
SELECT TOP (1) @customer = customer_id FROM dbo.Customer WHERE cnic_hash IS NOT NULL ORDER BY customer_id;
SELECT TOP (1) @vehicle = v.vehicle_id, @branch = b.branch_id, @variant = v.variant_id,
       @consultant = e.employee_id, @price = COALESCE(v.asking_price, a.list_price),
       @item = s.item_id, @stock_before = s.qty_on_hand - s.qty_reserved
FROM dbo.Vehicle AS v
JOIN dbo.Variant AS a ON a.variant_id = v.variant_id
JOIN dbo.Branch AS b ON b.branch_id = v.current_branch_id
JOIN dbo.Employee AS e ON e.branch_id = b.branch_id
JOIN dbo.SalesConsultant AS c ON c.employee_id = e.employee_id
JOIN dbo.BranchStock AS s ON s.branch_id = b.branch_id
JOIN dbo.InventoryItem AS i ON i.item_id = s.item_id AND i.is_active = 1
WHERE v.status = 'Available' AND b.branch_type = 'Showroom' AND b.is_active = 1
  AND e.is_active = 1 AND s.qty_on_hand > s.qty_reserved
  AND NOT EXISTS (SELECT 1 FROM dbo.VehicleTransfer AS t WHERE t.vehicle_id = v.vehicle_id
                  AND t.status IN ('Requested', 'Approved', 'Dispatched'))
ORDER BY v.vehicle_id, e.employee_id, s.item_id;
IF @actor IS NULL OR @customer IS NULL OR @vehicle IS NULL
    THROW 50036, 'Live workflow smoke-test prerequisites are missing.', 1;

SET @booking_no = CONCAT('BK-2026-P8', @tag);
SET @receipt_no = CONCAT('RCP-P8-', @tag);
EXEC sys.sp_set_session_context N'app_user_id', @actor;
BEGIN TRY
    BEGIN TRAN;
    EXEC dbo.usp_CreateInquiry @customer, @branch, @variant, 'Purchase', 'WalkIn', @inquiry_id = @inquiry OUTPUT;
    UPDATE dbo.Inquiry SET status = 'Contacted' WHERE inquiry_id = @inquiry;
    INSERT dbo.ConsultantAssignment (inquiry_id, consultant_id) VALUES (@inquiry, @consultant);

    EXEC dbo.usp_BookVehicle @inquiry, @vehicle, @branch, @booking_no, @price, @booking_id = @booking OUTPUT;
    IF NOT EXISTS (SELECT 1 FROM dbo.Vehicle WHERE vehicle_id = @vehicle AND status = 'Reserved')
        OR EXISTS (SELECT 1 FROM dbo.vw_Consultant_VehicleStock WHERE vehicle_id = @vehicle)
        THROW 50036, 'Booking did not reserve the vehicle and remove it from available stock.', 1;

    EXEC dbo.usp_RecordPayment @receipt_no, 'Full', 'Cash', @price, @booking_id = @booking, @payment_id = @payment OUTPUT;
    IF NOT EXISTS (
        SELECT 1 FROM dbo.Invoice AS i
        JOIN dbo.Payment AS p ON p.invoice_id = i.invoice_id
        JOIN dbo.FinancialTransaction AS t ON t.payment_id = p.payment_id
        WHERE i.booking_id = @booking AND i.status = 'Paid' AND p.payment_id = @payment AND t.amount = @price
    )
        THROW 50036, 'Full payment did not produce the paid invoice and ledger posting.', 1;

    INSERT dbo.StockMovement (item_id, branch_id, movement_type, quantity)
    VALUES (@item, @branch, 'Reserve', 1);
    SELECT @after_reserve = available_qty FROM dbo.vw_Inventory_BranchStock
    WHERE branch_id = @branch AND item_id = @item;
    IF @after_reserve IS NULL OR @after_reserve <> @stock_before - 1
        THROW 50036, 'The inventory view did not reflect the stock movement.', 1;
    ROLLBACK;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK;
    EXEC sys.sp_set_session_context N'app_user_id', NULL;
    THROW;
END CATCH;
EXEC sys.sp_set_session_context N'app_user_id', NULL;
IF EXISTS (SELECT 1 FROM dbo.Inquiry WHERE inquiry_id = @inquiry)
   OR EXISTS (SELECT 1 FROM dbo.Booking WHERE booking_id = @booking)
   OR EXISTS (SELECT 1 FROM dbo.Invoice WHERE booking_id = @booking)
   OR EXISTS (SELECT 1 FROM dbo.Payment WHERE payment_id = @payment)
   OR EXISTS (SELECT 1 FROM dbo.FinancialTransaction WHERE payment_id = @payment)
   OR NOT EXISTS (SELECT 1 FROM dbo.vw_Consultant_VehicleStock WHERE vehicle_id = @vehicle)
   OR NOT EXISTS (SELECT 1 FROM dbo.vw_Inventory_BranchStock
                  WHERE branch_id = @branch AND item_id = @item AND available_qty = @stock_before)
    THROW 50036, 'Rollback did not restore the original workflow rows.', 1;
SELECT 'PASS: booking, payment, stock movement and rollback smoke test' AS result;
