USE ScmsDB;
GO
SET NOCOUNT ON;
SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
DECLARE @read int;
BEGIN TRAN;
SELECT @read=counter FROM dbo.Phase6LostUpdateEvidence WHERE id=1;
SELECT @@SPID AS spid,@read AS starting_counter,20 AS intended_increment;
WAITFOR DELAY '00:00:01';
UPDATE dbo.Phase6LostUpdateEvidence SET counter=@read+20 WHERE id=1;
SELECT counter AS committed_value FROM dbo.Phase6LostUpdateEvidence WHERE id=1;
COMMIT;
