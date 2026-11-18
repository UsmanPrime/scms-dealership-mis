USE ScmsDB;
GO
SET NOCOUNT ON;
SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
DECLARE @read int;
BEGIN TRAN;
SELECT @read=counter FROM dbo.Phase6LostUpdateEvidence WHERE id=1;
SELECT @@SPID AS spid,@read AS starting_counter,10 AS intended_increment;
WAITFOR DELAY '00:00:05';
UPDATE dbo.Phase6LostUpdateEvidence SET counter=@read+10 WHERE id=1;
COMMIT;
SELECT counter AS final_counter,130 AS expected_without_lost_update FROM dbo.Phase6LostUpdateEvidence WHERE id=1;
IF NOT EXISTS(SELECT 1 FROM dbo.Phase6LostUpdateEvidence WHERE id=1 AND counter=110)
    THROW 50024,'Expected the second write to overwrite the first increment.',1;
