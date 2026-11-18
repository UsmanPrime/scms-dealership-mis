USE ScmsDB;
GO
SET NOCOUNT ON;
IF OBJECT_ID(N'dbo.Phase6IsolationEvidence',N'U') IS NOT NULL
    THROW 50024,'Clean up the previous T4 fixture before setup.',1;
CREATE TABLE dbo.Phase6IsolationEvidence
(
    id int NOT NULL CONSTRAINT PK_Phase6IsolationEvidence PRIMARY KEY,
    counter int NOT NULL
);
INSERT dbo.Phase6IsolationEvidence VALUES (110,10),(210,20),(310,30),(410,40),(510,50);
SELECT * FROM dbo.Phase6IsolationEvidence ORDER BY id;
