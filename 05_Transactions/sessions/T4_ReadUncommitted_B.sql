USE ScmsDB;
GO
SET NOCOUNT ON;
SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
SELECT @@SPID AS writer_spid,transaction_isolation_level FROM sys.dm_exec_sessions WHERE session_id=@@SPID;
WAITFOR DELAY '00:00:02';
DECLARE @began datetime2(3)=SYSUTCDATETIME(),@ms int;
BEGIN TRAN;
UPDATE dbo.Phase6IsolationEvidence SET counter=11 WHERE id=110;
SET @ms=DATEDIFF(millisecond,@began,SYSUTCDATETIME());
WAITFOR DELAY '00:00:04';
ROLLBACK;
SELECT @ms AS writer_statement_ms,'rolled back' AS writer_outcome;

