SET NOCOUNT ON;
IF DB_NAME()<>N'ScmsDB_WebVerify' OR ORIGINAL_LOGIN()<>N'USMAN-PC\scms_web_runner_test'
   OR USER_NAME()<>N'scms_web_runner_test' OR ISNULL(IS_SRVROLEMEMBER(N'sysadmin'),1)<>0
    THROW 50036,'Use the restricted runner connection to the verification database.',1;
SELECT ORIGINAL_LOGIN() AS login_name,USER_NAME() AS database_user,DB_NAME() AS database_name;

DECLARE @checks table (id int IDENTITY PRIMARY KEY, label varchar(70), statement nvarchar(500), expected int);
INSERT @checks(label,statement,expected) VALUES
 ('effective live access',N'IF ISNULL(HAS_DBACCESS(N''ScmsDB''),1)<>0 THROW 50036,''Unexpected live access.'',1;',0),
 ('admin module execution grant',N'IF ISNULL(HAS_PERMS_BY_NAME(N''dbo.usp_WebRunAdmin'',N''OBJECT'',N''EXECUTE''),0)<>1 THROW 50036,''Grant missing.'',1;',0),
 ('sales module execution grant',N'IF ISNULL(HAS_PERMS_BY_NAME(N''dbo.usp_WebRunSales'',N''OBJECT'',N''EXECUTE''),0)<>1 THROW 50036,''Grant missing.'',1;',0),
 ('inventory module execution grant',N'IF ISNULL(HAS_PERMS_BY_NAME(N''dbo.usp_WebRunInventory'',N''OBJECT'',N''EXECUTE''),0)<>1 THROW 50036,''Grant missing.'',1;',0),
 ('workshop module execution grant',N'IF ISNULL(HAS_PERMS_BY_NAME(N''dbo.usp_WebRunWorkshop'',N''OBJECT'',N''EXECUTE''),0)<>1 THROW 50036,''Grant missing.'',1;',0),
 ('finance module execution grant',N'IF ISNULL(HAS_PERMS_BY_NAME(N''dbo.usp_WebRunFinance'',N''OBJECT'',N''EXECUTE''),0)<>1 THROW 50036,''Grant missing.'',1;',0),
 ('admin impersonation',N'EXECUTE AS USER=N''scms_web_admin''; REVERT;',15517),
 ('sales impersonation',N'EXECUTE AS USER=N''scms_web_sales''; REVERT;',15517),
 ('inventory impersonation',N'EXECUTE AS USER=N''scms_web_inventory''; REVERT;',15517),
 ('workshop impersonation',N'EXECUTE AS USER=N''scms_web_workshop''; REVERT;',15517),
 ('finance impersonation',N'EXECUTE AS USER=N''scms_web_finance''; REVERT;',15517),
 ('capability issuance',N'EXEC dbo.usp_WebIssueCapability NULL,NULL,NULL,NULL;',229),
 ('identity verifier access',N'EXEC dbo.usp_WebIdentity NULL,NULL;',229),
 ('unapproved payment procedure',N'EXEC dbo.usp_RecordPayment NULL,NULL,NULL,NULL;',229),
 ('unapproved internal dispatch',N'EXEC dbo.usp_WebDispatch NULL,NULL,NULL;',229),
 ('unapproved profile helper',N'EXEC dbo.usp_WebEditProfile NULL,NULL,NULL;',229),
 ('sensitive account read',N'SELECT TOP(0) password_hash FROM dbo.AppUser;',229),
 ('sensitive customer read',N'SELECT TOP(0) cnic_enc FROM dbo.Customer;',229),
 ('direct finance view read',N'SELECT TOP(0) * FROM dbo.vw_Finance_LedgerSummary;',229),
 ('capability storage read',N'SELECT TOP(0) token_hash FROM dbo.WebCapability;',229),
 ('missing Admin capability',N'EXEC dbo.usp_WebRunAdmin NULL,N''{}'';',50012),
 ('missing Finance capability',N'EXEC dbo.usp_WebRunFinance NULL,N''{}'';',50012),
 ('forged session actor',N'EXEC sys.sp_set_session_context N''app_user_id'',1;
     EXEC dbo.usp_WebRunAdmin NULL,N''{"operation":"read","args":{"area":"ledger"}}'';',50012);

DECLARE @id int=1,@label varchar(70),@statement nvarchar(500),@expected int,@actual int;
DECLARE @results table (id int PRIMARY KEY, label varchar(70), expected int, actual int, passed bit);
WHILE EXISTS(SELECT 1 FROM @checks WHERE id=@id)
BEGIN
    SELECT @label=label,@statement=statement,@expected=expected FROM @checks WHERE id=@id;
    SET @actual=0;
    BEGIN TRY
        EXEC sys.sp_executesql @statement;
    END TRY
    BEGIN CATCH
        SET @actual=ERROR_NUMBER();
    END CATCH;
    EXEC sys.sp_set_session_context N'app_user_id',NULL;
    INSERT @results VALUES (@id,@label,@expected,@actual,CASE WHEN @actual=@expected THEN 1 ELSE 0 END);
    SET @id+=1;
END;

SELECT label AS check_name,expected AS expected_error,actual AS actual_error,
       CASE WHEN passed=1 THEN 'PASS' ELSE 'FAIL' END AS result
FROM @results ORDER BY id;
SELECT SUM(CONVERT(int,passed)) AS passed,COUNT(*)-SUM(CONVERT(int,passed)) AS failed FROM @results;
IF EXISTS(SELECT 1 FROM @results WHERE passed=0)
    THROW 50036,'A restricted runner permission check failed.',1;
