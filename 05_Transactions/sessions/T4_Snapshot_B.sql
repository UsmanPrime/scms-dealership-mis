USE ScmsDB;
GO
SET NOCOUNT ON;
SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
SELECT @@SPID AS writer_spid,transaction_isolation_level FROM sys.dm_exec_sessions WHERE session_id=@@SPID;
WAITFOR DELAY '00:00:02';
DECLARE @began datetime2(3)=SYSUTCDATETIME(),@ms int;
BEGIN TRAN;
UPDATE dbo.Phase6IsolationEvidence SET counter=51 WHERE id=510;
SET @ms=DATEDIFF(millisecond,@began,SYSUTCDATETIME());
COMMIT;
SELECT @ms AS writer_statement_ms,'committed' AS writer_outcome;

