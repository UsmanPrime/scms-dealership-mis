# Restricted verification setup

We need two independently authenticated Windows accounts to verify the revised SQL Server boundary. We reuse the provisioned accounts and `ScmsDB_WebVerify`. The account creation, restore and cleanup procedures below record earlier setup and separately approved recovery options. Step 1 ends at review. Use the [console guide](README.md) for the ordered checks after approval.

## Approval scope

The Windows administrator approves two standard local accounts. A SQL administrator approves the restore, two Windows logins and their mappings in the restored database. The commands add no permissions or objects to live `ScmsDB`. They make no changes to the SQL authentication mode, service or server configuration.

| Windows account and SQL login | User in `ScmsDB_WebVerify` | Initial access | Intended later access |
| --- | --- | --- | --- |
| `DEMO-HOST\scms_web_runner_test` | `scms_web_runner_test` | Connect to the clone. Default public permissions only. | Execute fixed read and workflow procedures. No capability issuance, role impersonation or direct protected-table access. |
| `DEMO-HOST\scms_web_issuer_test` | `scms_web_issuer_test` | Connect to the clone. Default public permissions only. | Execute identity lookup and capability issuance. No ordinary dealership workflow, role impersonation or direct protected-table access. |

Neither account joins Windows Administrators or any elevated SQL role. We check inherited permissions using each account's actual Windows token and SQL connection. We stop if either account can open live `ScmsDB`. We leave that database untouched even if this check fails.

## Create the local accounts after approval

In a 64-bit PowerShell window opened by the Windows administrator on DEMO-HOST, run the following. The operator enters a different password for each account at the masked prompt. Account passwords stay with the operator.

```powershell
$ErrorActionPreference = 'Stop'
if ($env:COMPUTERNAME -ne 'DEMO-HOST') { throw 'Expected DEMO-HOST.' }
$names = @('scms_web_runner_test', 'scms_web_issuer_test')
if (Get-LocalUser | Where-Object { $_.Name -in $names }) {
    throw 'A proposed account already exists. Review before proceeding.'
}
foreach ($name in $names) {
    $secret = Read-Host "Enter a unique Windows password for $name" -AsSecureString
    try {
        New-LocalUser -Name $name -Password $secret -Description 'Disposable SCMS SQL verification' | Out-Null
        $account = Get-LocalUser -Name $name
        $usersGroup = Get-LocalGroup -SID 'S-1-5-32-545'
        if (-not (Get-LocalGroupMember -Group $usersGroup | Where-Object { $_.SID -eq $account.SID })) {
            Add-LocalGroupMember -Group $usersGroup -Member $account
        }
    } finally { $secret.Dispose() }
}
Get-LocalUser -Name $names | Select-Object Name, SID, Enabled
```

Record both Windows SIDs with the approval record for cleanup.

## Restore and map accounts after SQL administrator approval

Immediately before the restore, run this read-only check on DEMO-HOST. The verified backup reports about 0.83 GiB in restored files. The 2 GiB check leaves space for the restore and bounded test writes.

```powershell
$ErrorActionPreference = 'Stop'
if ($env:COMPUTERNAME -ne 'DEMO-HOST') { throw 'Expected DEMO-HOST.' }
$backup = 'D:\SCMS_Local\sql\backups\ScmsDB-copy-only-20261118T155118423Z.bak'
Get-Item -LiteralPath $backup | Select-Object FullName, Length
$targets = @(
    'D:\SCMS_Local\sql\data\ScmsDB_WebVerify.mdf',
    'D:\SCMS_Local\sql\logs\ScmsDB_WebVerify.ldf'
)
foreach ($target in $targets) {
    if (-not (Test-Path -LiteralPath (Split-Path -Parent $target) -PathType Container)) {
        throw "Missing restore directory for $target."
    }
    if (Test-Path -LiteralPath $target) { throw "Restore target already exists: $target" }
    Write-Output "Restore target absent: $target"
}
$free = [IO.DriveInfo]::new('D').AvailableFreeSpace
if ($free -lt 2GB) { throw 'Less than 2 GiB free on D:.' }
Write-Output ('D: free GiB {0:N2}' -f ($free / 1GB))
```

Connect to `localhost\SCMS2022` in SSMS as the SQL administrator. The restore requires permission to create a database, and the principal setup requires permission to create logins and users. Execute this as one batch. A failed or partial setup needs administrator review before any retry.

```sql
USE master;
SET NOCOUNT ON;
SET XACT_ABORT ON;

IF ISNULL(CONVERT(sysname, SERVERPROPERTY('InstanceName')), N'') <> N'SCMS2022'
   OR ISNULL(CONVERT(sysname, SERVERPROPERTY('MachineName')), N'') <> N'DEMO-HOST'
   OR ISNULL(CONVERT(int, SERVERPROPERTY('IsIntegratedSecurityOnly')), 0) <> 1
   OR NOT EXISTS (SELECT 1 FROM sys.configurations WHERE name = N'cross db ownership chaining'
       AND CONVERT(int, value_in_use) = 0)
   OR NOT EXISTS (SELECT 1 FROM sys.databases WHERE name = N'ScmsDB' AND state_desc = N'ONLINE')
   OR DB_ID(N'ScmsDB_WebVerify') IS NOT NULL
   OR EXISTS (SELECT 1 FROM sys.server_principals WHERE name IN
       (N'DEMO-HOST\scms_web_runner_test', N'DEMO-HOST\scms_web_issuer_test'))
   OR EXISTS (SELECT 1 FROM sys.master_files WHERE physical_name IN
       (N'D:\SCMS_Local\sql\data\ScmsDB_WebVerify.mdf', N'D:\SCMS_Local\sql\logs\ScmsDB_WebVerify.ldf'))
BEGIN
    RAISERROR('Stop. The expected instance, live database or unused verification targets did not match.', 16, 1);
    RETURN;
END;

BEGIN TRY
    RESTORE VERIFYONLY
    FROM DISK = N'D:\SCMS_Local\sql\backups\ScmsDB-copy-only-20261118T155118423Z.bak'
    WITH FILE = 1, CHECKSUM;

    RESTORE DATABASE [ScmsDB_WebVerify]
    FROM DISK = N'D:\SCMS_Local\sql\backups\ScmsDB-copy-only-20261118T155118423Z.bak'
    WITH FILE = 1, CHECKSUM, RECOVERY,
         MOVE N'ScmsDB' TO N'D:\SCMS_Local\sql\data\ScmsDB_WebVerify.mdf',
         MOVE N'ScmsDB_log' TO N'D:\SCMS_Local\sql\logs\ScmsDB_WebVerify.ldf';

    IF NOT EXISTS (
        SELECT 1 FROM sys.databases
        WHERE name = N'ScmsDB_WebVerify' AND state_desc = N'ONLINE'
          AND is_trustworthy_on = 0 AND is_db_chaining_on = 0
    ) RAISERROR('Stop. The restored database state or security options differ from the approved setup.', 16, 1);

    BEGIN TRANSACTION;
    CREATE LOGIN [DEMO-HOST\scms_web_runner_test] FROM WINDOWS WITH DEFAULT_DATABASE = [ScmsDB_WebVerify];
    CREATE LOGIN [DEMO-HOST\scms_web_issuer_test] FROM WINDOWS WITH DEFAULT_DATABASE = [ScmsDB_WebVerify];
    EXEC [ScmsDB_WebVerify].sys.sp_executesql N'
        CREATE USER [scms_web_runner_test] FOR LOGIN [DEMO-HOST\scms_web_runner_test];
        CREATE USER [scms_web_issuer_test] FOR LOGIN [DEMO-HOST\scms_web_issuer_test];
        GRANT CONNECT TO [scms_web_runner_test], [scms_web_issuer_test];';
    COMMIT TRANSACTION;

    SELECT d.name, d.state_desc, r.database_guid
    FROM sys.databases AS d
    JOIN sys.database_recovery_status AS r ON r.database_id = d.database_id
    WHERE d.name = N'ScmsDB_WebVerify';
    SELECT name, sid, default_database_name
    FROM sys.server_principals
    WHERE name IN (N'DEMO-HOST\scms_web_runner_test', N'DEMO-HOST\scms_web_issuer_test');
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
```

Expect an online `ScmsDB_WebVerify` and exactly two Windows logins with that default database. Record the database GUID and both SQL login SIDs with the approval record for cleanup.

## Verify the real identities before installing the corrected bridge

Launch two separate Windows sessions. Each `runas` command prompts its operator for that account's password.

```powershell
runas.exe /user:DEMO-HOST\scms_web_runner_test "powershell.exe -NoProfile -NoExit"
runas.exe /user:DEMO-HOST\scms_web_issuer_test "powershell.exe -NoProfile -NoExit"
```

In each new window, run these read-only checks. The `-C` exception is for the established local development instance.

```powershell
$ErrorActionPreference = 'Stop'
whoami
whoami /groups
$sqlcmd = 'C:\Program Files\Microsoft SQL Server\Client SDK\ODBC\180\Tools\Binn\SQLCMD.EXE'
& $sqlcmd -S 'lpc:localhost\SCMS2022' -E -C -b -d ScmsDB_WebVerify -Q @'
SET NOCOUNT ON;
SELECT ORIGINAL_LOGIN() AS original_login, USER_NAME() AS database_user, DB_NAME() AS database_name,
    IS_SRVROLEMEMBER(N'sysadmin') AS sysadmin, IS_MEMBER(N'db_owner') AS db_owner,
    IS_MEMBER(N'db_securityadmin') AS db_securityadmin, HAS_DBACCESS(N'ScmsDB') AS live_db_access,
    HAS_PERMS_BY_NAME(NULL, NULL, N'CONTROL SERVER') AS control_server,
    HAS_PERMS_BY_NAME(DB_NAME(), N'DATABASE', N'CONTROL') AS control_database;
SELECT name, type, usage FROM sys.login_token ORDER BY name;
SELECT name, type, usage FROM sys.user_token ORDER BY name;
SELECT permission_name FROM sys.fn_my_permissions(NULL, N'SERVER') ORDER BY permission_name;
SELECT permission_name FROM sys.fn_my_permissions(NULL, N'DATABASE') ORDER BY permission_name;
'@
if ($LASTEXITCODE -ne 0) { throw 'The restricted clone connection failed.' }
```

Require distinct expected `ORIGINAL_LOGIN()` values, the corresponding database users, and zero for live database access, elevated roles and CONTROL permissions. Stop on any unexpected Windows group or effective SQL permission. A NULL live-access result requires review. These probes run on the clone connection.

## Corrected bridge and acceptance

After the two connections pass, follow the approved clone verification order in the [console guide](README.md). The bridge sends one self-guarded batch on a clone-pinned connection. The Node verifiers require real independent Windows logins. See the [verification evidence](../10_Design_Rationale/Browser_Acceptance.md) for observed identity, capability and interruption results.

Run `verify-runner.sql` from the actual runner session and retain its tabular output. The verifier reports the login, clone, database user, five effective execution grants, expected and actual error numbers, and a summary. A zero error number on the grant or live-access assertions means the specified condition held. The evidence must come from the restricted connection.

We keep the existing bcrypt login and split SQL access by Windows process identity. The HTTP authentication process runs under the issuer account. A data worker runs under the runner account. They communicate over a local channel restricted to those accounts. Neither process logs passwords or capabilities. Both pin their expected Windows and SQL identities at startup. Two integrated SQL pools in one process would use the same Windows token.

The issuer registers a short-lived, single-use capability for an authenticated actor and a fixed operation with its relevant arguments. SQL stores only the digest. The runner may present a capability to an allowed entry point. The entry point rejects ambient transactions that could undo consumption, consumes the matching capability before starting the business workflow, and rechecks the active user, role and credential version. The role context is scoped to the SQL module. The workflow uses the authenticated actor for branch checks and audit attribution. A raw runner connection cannot mint capabilities or request arbitrary SQL. A compromised HTTP authentication process could exercise issuer authority, so the design does not cover full application compromise.

Genuine runner and issuer connections must prove direct SQL denials before HTTP regression testing. Cover forged, expired, modified and replayed capabilities, role and branch restrictions, sensitive tables and unapproved procedures. Verify sequential users, SQL errors, timeouts, cancellation and disconnects. Discard any physical connection whose security state is uncertain and verify the expected identity after reconnect. Reuse the existing workflow tests on the clone and check payment and stock effects. Live deployment needs a separate approval after this evidence exists.

## Remove the verification environment after separate approval

Close both verification windows and any verification app processes. Keep any approved test evidence. A SQL administrator runs the following as one batch on `localhost\SCMS2022`. Replace the three `NULL` placeholders with the recorded GUID and SQL login SIDs. Use a quoted GUID and hexadecimal SIDs. If setup was partial or any identifier is missing or differs, stop for the administrator to inspect the remaining objects. This cleanup discards the clone and its test data.

```sql
USE master;
SET NOCOUNT ON;
DECLARE @ExpectedGuid uniqueidentifier = NULL;
DECLARE @RunnerSid varbinary(85) = NULL, @IssuerSid varbinary(85) = NULL;
DECLARE @CloneId int = DB_ID(N'ScmsDB_WebVerify');

IF ISNULL(CONVERT(sysname, SERVERPROPERTY('MachineName')), N'') <> N'DEMO-HOST'
   OR ISNULL(CONVERT(sysname, SERVERPROPERTY('InstanceName')), N'') <> N'SCMS2022'
   OR @ExpectedGuid IS NULL OR @RunnerSid IS NULL OR @IssuerSid IS NULL OR @RunnerSid = @IssuerSid
   OR @CloneId IS NULL
   OR NOT EXISTS (SELECT 1 FROM sys.database_recovery_status AS r
       JOIN sys.databases AS d ON d.database_id = r.database_id
       WHERE r.database_id = @CloneId AND r.database_guid = @ExpectedGuid AND d.state_desc = N'ONLINE')
   OR (SELECT COUNT(*) FROM sys.master_files WHERE database_id = @CloneId) <> 2
   OR NOT EXISTS (SELECT 1 FROM sys.master_files WHERE database_id = @CloneId AND type = 0
       AND physical_name = N'D:\SCMS_Local\sql\data\ScmsDB_WebVerify.mdf')
   OR NOT EXISTS (SELECT 1 FROM sys.master_files WHERE database_id = @CloneId AND type = 1
       AND physical_name = N'D:\SCMS_Local\sql\logs\ScmsDB_WebVerify.ldf')
   OR NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE type = 'U'
       AND name = N'DEMO-HOST\scms_web_runner_test' AND sid = @RunnerSid AND default_database_name = N'ScmsDB_WebVerify')
   OR NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE type = 'U'
       AND name = N'DEMO-HOST\scms_web_issuer_test' AND sid = @IssuerSid AND default_database_name = N'ScmsDB_WebVerify')
   OR EXISTS (SELECT 1 FROM sys.dm_exec_sessions WHERE is_user_process = 1
       AND (database_id = @CloneId OR original_security_id IN (@RunnerSid, @IssuerSid)))
BEGIN
    RAISERROR('Stop. The verification database, files, logins or active sessions require review.', 16, 1);
    RETURN;
END;

BEGIN TRY
    DROP DATABASE [ScmsDB_WebVerify];
    DROP LOGIN [DEMO-HOST\scms_web_runner_test];
    DROP LOGIN [DEMO-HOST\scms_web_issuer_test];
END TRY
BEGIN CATCH
    THROW;
END CATCH;

SELECT DB_ID(N'ScmsDB_WebVerify') AS remaining_clone_id,
    (SELECT COUNT(*) FROM sys.server_principals WHERE sid IN (@RunnerSid, @IssuerSid)) AS remaining_logins;
```

Expect `NULL` for the clone ID and zero remaining logins. Then a Windows administrator replaces the two empty values below with the recorded Windows SIDs and runs the block. It checks both accounts before deleting either.

```powershell
$ErrorActionPreference = 'Stop'
if ($env:COMPUTERNAME -ne 'DEMO-HOST') { throw 'Expected DEMO-HOST.' }
$expected = @{
    scms_web_runner_test = ''
    scms_web_issuer_test = ''
}
$accounts = foreach ($name in $expected.Keys) {
    $account = Get-LocalUser -Name $name
    if (-not $expected[$name] -or $account.SID.Value -ne $expected[$name] -or
        $account.Description -ne 'Disposable SCMS SQL verification') {
        throw "Stop. The recorded verification account does not match $name."
    }
    $account
}
foreach ($account in $accounts) { Remove-LocalUser -SID $account.SID }
if (Get-LocalUser | Where-Object { $_.Name -in $expected.Keys }) {
    throw 'Stop. A verification account still exists.'
}
Write-Output 'Both verification accounts removed.'
```

SQL Server removes the clone's attached files when it drops the online database. Check that the two clone file paths are now absent. We leave the source backup and all live database files in place. An unexpected leftover file or partially applied cleanup requires separate review.
