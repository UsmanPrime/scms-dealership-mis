USE ScmsDB;
GO
SET NOCOUNT ON;
SET TRANSACTION ISOLATION LEVEL SNAPSHOT;
SELECT @@SPID AS reader_spid, transaction_isolation_level
FROM sys.dm_exec_sessions WHERE session_id=@@SPID;
DECLARE @first int,@second int,@last int;
BEGIN TRAN;
SELECT @first=counter FROM dbo.Phase6IsolationEvidence WHERE id=510;
SELECT 'first read' AS stage,@first AS observed;
WAITFOR DELAY '00:00:05';
SELECT @second=counter FROM dbo.Phase6IsolationEvidence WHERE id=510;
SELECT 'second read' AS stage,@second AS observed;
BEGIN TRY
    UPDATE dbo.Phase6IsolationEvidence SET counter=999 WHERE id=510;
    THROW 50024,'Expected snapshot write conflict.',1;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK;
    IF ERROR_NUMBER()<>3960 THROW;
    SELECT ERROR_NUMBER() AS snapshot_write_conflict;
END CATCH;
SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
WAITFOR DELAY '00:00:05';
SELECT @last=counter FROM dbo.Phase6IsolationEvidence WHERE id=510;
SELECT 'after both transactions' AS stage,@last AS observed;
IF @first<>50 OR @second<>50 OR @last<>51
    THROW 50024,'Unexpected isolation result.',1;
