USE ScmsDB;
GO
SET NOCOUNT ON;
SET TRANSACTION ISOLATION LEVEL REPEATABLE READ;
SELECT @@SPID AS reader_spid, transaction_isolation_level
FROM sys.dm_exec_sessions WHERE session_id=@@SPID;
DECLARE @first int,@second int,@last int;
BEGIN TRAN;
SELECT @first=counter FROM dbo.Phase6IsolationEvidence WHERE id=310;
SELECT 'first read' AS stage,@first AS observed;
WAITFOR DELAY '00:00:05';
SELECT @second=counter FROM dbo.Phase6IsolationEvidence WHERE id=310;
SELECT 'second read' AS stage,@second AS observed;
COMMIT;
SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
WAITFOR DELAY '00:00:05';
SELECT @last=counter FROM dbo.Phase6IsolationEvidence WHERE id=310;
SELECT 'after both transactions' AS stage,@last AS observed;
IF @first<>30 OR @second<>30 OR @last<>31
    THROW 50024,'Unexpected isolation result.',1;
