USE ScmsDB;
GO
SET NOCOUNT ON;
SET TRANSACTION ISOLATION LEVEL SERIALIZABLE;
SELECT @@SPID AS reader_spid, transaction_isolation_level
FROM sys.dm_exec_sessions WHERE session_id=@@SPID;
DECLARE @first int,@second int,@last int;
BEGIN TRAN;
SELECT @first=COUNT(*) FROM dbo.Phase6IsolationEvidence WITH (INDEX(PK_Phase6IsolationEvidence)) WHERE id BETWEEN 400 AND 499;
SELECT 'first read' AS stage,@first AS observed;
WAITFOR DELAY '00:00:05';
SELECT resource_type, request_mode, request_status
FROM sys.dm_tran_locks WHERE request_session_id=@@SPID AND request_mode LIKE 'Range%';
SELECT @second=COUNT(*) FROM dbo.Phase6IsolationEvidence WITH (INDEX(PK_Phase6IsolationEvidence)) WHERE id BETWEEN 400 AND 499;
SELECT 'second read' AS stage,@second AS observed;
COMMIT;
SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
WAITFOR DELAY '00:00:05';
SELECT @last=COUNT(*) FROM dbo.Phase6IsolationEvidence WITH (INDEX(PK_Phase6IsolationEvidence)) WHERE id BETWEEN 400 AND 499;
SELECT 'after both transactions' AS stage,@last AS observed;
IF @first<>1 OR @second<>1 OR @last<>2
    THROW 50024,'Unexpected isolation result.',1;
