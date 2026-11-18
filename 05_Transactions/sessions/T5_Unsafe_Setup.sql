USE ScmsDB;
GO
SET NOCOUNT ON;
IF OBJECT_ID(N'dbo.Phase6LostUpdateEvidence',N'U') IS NOT NULL
    THROW 50024,'Clean up the previous T5 scratch fixture before setup.',1;
CREATE TABLE dbo.Phase6LostUpdateEvidence(id int PRIMARY KEY,counter int NOT NULL);
INSERT dbo.Phase6LostUpdateEvidence VALUES (1,100);
