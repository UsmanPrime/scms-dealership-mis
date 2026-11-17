USE ScmsDB;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
-- Callers validate the identifier domain before hashing. We remove common separators.
CREATE OR ALTER FUNCTION dbo.fn_HashText(@text nvarchar(100)) RETURNS char(64)
AS BEGIN RETURN CONVERT(char(64),HASHBYTES('SHA2_256',UPPER(REPLACE(REPLACE(LTRIM(RTRIM(@text)),N'-',N''),N' ',N''))),2); END;
GO
CREATE OR ALTER FUNCTION dbo.fn_MaskCnic(@text nvarchar(100)) RETURNS nvarchar(100)
AS BEGIN RETURN CASE WHEN @text IS NULL THEN NULL WHEN LEN(@text)=15 AND @text LIKE N'[0-9][0-9][0-9][0-9][0-9]-[0-9][0-9][0-9][0-9][0-9][0-9][0-9]-[0-9]' THEN N'*****-*******-'+RIGHT(@text,1) ELSE N'[masked]' END; END;
GO
CREATE OR ALTER FUNCTION dbo.fn_MaskPhone(@text nvarchar(100)) RETURNS nvarchar(100)
AS BEGIN
    DECLARE @digits nvarchar(100)=REPLACE(REPLACE(LTRIM(RTRIM(@text)),N'-',N''),N' ',N'');
    RETURN CASE WHEN @text IS NULL THEN NULL WHEN LEN(@digits)=11 AND @digits LIKE N'03%' AND @digits NOT LIKE N'%[^0-9]%' THEN N'*******'+RIGHT(@digits,4) ELSE N'[masked]' END;
END;
GO
-- The caller opens SymKeyScms on this connection. UDFs cannot open or close keys.
CREATE OR ALTER FUNCTION dbo.fn_EncryptText(@text nvarchar(100)) RETURNS varbinary(256)
AS BEGIN RETURN EncryptByKey(Key_GUID('SymKeyScms'),@text); END;
GO
CREATE OR ALTER FUNCTION dbo.fn_DecryptText(@cipher varbinary(256)) RETURNS nvarchar(100)
AS BEGIN RETURN CONVERT(nvarchar(100),DecryptByKey(@cipher)); END;
GO
-- Invalid inputs return NULL. Explicit UTC evaluation time makes boundary tests repeatable.
CREATE OR ALTER FUNCTION dbo.fn_LeadScore(
 @inquiry_type varchar(10), @channel varchar(10), @payment_preference varchar(11),
 @lease_preapproved bit, @budget_pkr decimal(14,2), @list_price decimal(14,2),
 @inquiry_at datetime2(3), @as_of datetime2(3)) RETURNS tinyint
AS BEGIN
 IF @inquiry_type IS NULL OR @inquiry_type NOT IN ('Purchase','TestDrive','TradeIn','Service')
 OR @channel IS NULL OR @channel NOT IN ('WalkIn','CallCentre','Website','MobileApp')
 OR @payment_preference IS NULL OR @payment_preference NOT IN ('Cash','BankLease','Installment','Undecided')
 OR @lease_preapproved IS NULL OR (@lease_preapproved=1 AND @payment_preference<>'BankLease')
 OR @budget_pkr<0 OR @list_price<=0 OR @inquiry_at IS NULL OR @as_of IS NULL OR @inquiry_at>@as_of RETURN NULL;
 RETURN CASE @inquiry_type WHEN 'Purchase' THEN 30 WHEN 'TestDrive' THEN 25 WHEN 'TradeIn' THEN 20 ELSE 5 END
 + CASE @channel WHEN 'WalkIn' THEN 20 WHEN 'CallCentre' THEN 15 ELSE 10 END
 + CASE WHEN @payment_preference='Cash' OR (@payment_preference='BankLease' AND @lease_preapproved=1) THEN 15 WHEN @payment_preference IN ('BankLease','Installment') THEN 10 ELSE 0 END
 + CASE WHEN @budget_pkr>=@list_price THEN 20 WHEN @budget_pkr>=@list_price*0.9 THEN 10 ELSE 0 END
 + CASE WHEN @inquiry_at>DATEADD(hour,-24,@as_of) THEN 15 WHEN @inquiry_at>DATEADD(hour,-72,@as_of) THEN 8 WHEN @inquiry_at>DATEADD(day,-7,@as_of) THEN 3 ELSE 0 END;
END;
GO
