USE ScmsDB;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
GO
IF NOT EXISTS (SELECT 1 FROM sys.symmetric_keys WHERE name='##MS_DatabaseMasterKey##')
BEGIN
    DECLARE @password nvarchar(128)=CONVERT(nvarchar(128),SESSION_CONTEXT(N'scms_dev_key_password'));
    IF @password IS NULL THROW 50001, 'Initialize the development key password on this connection.', 1;
    DECLARE @sql nvarchar(max)=N'CREATE MASTER KEY ENCRYPTION BY PASSWORD = '+QUOTENAME(@password,CHAR(39))+N';';
    EXEC sys.sp_executesql @sql;
END;
IF NOT EXISTS (SELECT 1 FROM sys.certificates WHERE name='CertScms')
    CREATE CERTIFICATE CertScms WITH SUBJECT='SCMS development data protection';
IF NOT EXISTS (SELECT 1 FROM sys.symmetric_keys WHERE name='SymKeyScms')
    CREATE SYMMETRIC KEY SymKeyScms WITH ALGORITHM=AES_256 ENCRYPTION BY CERTIFICATE CertScms;
GO
