USE master;
GO

DECLARE @recreate bit = 0;

IF @recreate = 1 AND DB_ID(N'ScmsDB') IS NOT NULL
BEGIN
    ALTER DATABASE ScmsDB SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE ScmsDB;
    PRINT 'ScmsDB dropped.';
END;

IF DB_ID(N'ScmsDB') IS NULL
BEGIN
    CREATE DATABASE ScmsDB;
    PRINT 'ScmsDB created.';
END
ELSE
    PRINT 'ScmsDB already exists. Set @recreate = 1 to drop and recreate it.';
GO

-- The isolation choice is discussed and demonstrated in the transactions phase (05_Transactions).
IF EXISTS (SELECT 1 FROM sys.databases WHERE name = N'ScmsDB' AND snapshot_isolation_state = 0)
    ALTER DATABASE ScmsDB SET ALLOW_SNAPSHOT_ISOLATION ON;

-- Only altered when needed, because this change needs exclusive access to the database.
IF EXISTS (SELECT 1 FROM sys.databases WHERE name = N'ScmsDB' AND is_read_committed_snapshot_on = 1)
    ALTER DATABASE ScmsDB SET READ_COMMITTED_SNAPSHOT OFF WITH ROLLBACK IMMEDIATE;
GO

SELECT name, snapshot_isolation_state_desc, is_read_committed_snapshot_on
FROM sys.databases
WHERE name = N'ScmsDB';
GO
