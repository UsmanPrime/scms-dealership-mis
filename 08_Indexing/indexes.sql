USE ScmsDB;
GO

SET XACT_ABORT ON;
BEGIN TRAN;

-- Consultant stock lookup, Q15 and the low vehicle stock trigger.
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'dbo.Vehicle')
      AND name = N'IX_Vehicle_current_branch_id_status_variant_id'
)
    CREATE NONCLUSTERED INDEX IX_Vehicle_current_branch_id_status_variant_id
        ON dbo.Vehicle (current_branch_id, status, variant_id)
        INCLUDE (colour, model_year, condition, asking_price);

-- Date-range version of the daily cash movement report in Q33.
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'dbo.FinancialTransaction')
      AND name = N'IX_FinancialTransaction_txn_at'
)
    CREATE NONCLUSTERED INDEX IX_FinancialTransaction_txn_at
        ON dbo.FinancialTransaction (txn_at)
        INCLUDE (branch_id, category, direction, amount);

COMMIT;
GO
