USE ScmsDB;
GO
SET NOCOUNT ON;
SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;
SELECT @@SPID AS reader_spid, transaction_isolation_level
FROM sys.dm_exec_sessions WHERE session_id=@@SPID;
DECLARE @first int,@second int,@last int;
BEGIN TRAN;
SELECT @first=counter FROM dbo.Phase6IsolationEvidence WHERE id=110;
SELECT 'first read' AS stage,@first AS observed;
WAITFOR DELAY '00:00:04';
SELECT @second=counter FROM dbo.Phase6IsolationEvidence WHERE id=110;
SELECT 'dirty read' AS stage,@second AS observed;
COMMIT;
SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
WAITFOR DELAY '00:00:05';
SELECT @last=counter FROM dbo.Phase6IsolationEvidence WHERE id=110;
SELECT 'after both transactions' AS stage,@last AS observed;
IF @first<>10 OR @second<>11 OR @last<>10
    THROW 50024,'Unexpected isolation result.',1;
