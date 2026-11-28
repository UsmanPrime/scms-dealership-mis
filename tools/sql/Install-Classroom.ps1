[CmdletBinding()]
param(
    [ValidatePattern('(?i)\Alpc:localhost(?:\\[a-z][a-z0-9_]{0,15})?\z')]
    [string]$Server = 'lpc:localhost\SCMS2022',
    [Parameter(Mandatory)]
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'
if (!$Apply) { throw 'Pass -Apply to create a new ScmsDB_Classroom database and its two Windows login mappings.' }

$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$target = 'ScmsDB_Classroom'
$issuer = "$env:COMPUTERNAME\scms_class_issuer"
$runner = "$env:COMPUTERNAME\scms_class_runner"
if ($env:COMPUTERNAME -notmatch '\A[A-Za-z0-9-]{1,15}\z') { throw 'Expected a local Windows computer name.' }
foreach ($name in 'scms_class_issuer', 'scms_class_runner') {
    if (!(Get-LocalUser -Name $name -ErrorAction Stop).Enabled) {
        throw "The required local Windows account $name is disabled."
    }
}

$files = @('01_security_setup.sql', '02_tables.sql', '03_lookup_data.sql', '04_functions.sql',
    '05_db_roles.sql', '10_sample_data.sql', '21_triggers.sql', '20_procedures.sql',
    '22_views.sql', '23_indexes.sql', '24_web.sql', '25_mis.sql')
$sources = [ordered]@{}
foreach ($file in $files) {
    $body = [IO.File]::ReadAllText((Join-Path $root "db\$file"))
    if ($file -notin '24_web.sql', '25_mis.sql') {
        if ($body -notmatch '\AUSE ScmsDB;\r?\nGO[ \t]*\r?\n') {
            throw "Unexpected leading database selector in $file."
        }
        $body = $body.Substring($Matches[0].Length)
    }
    if ($body -match '(?im)^\s*(USE\b|:|!!)|\b(?:ScmsDB|master|msdb|model|tempdb)\s*\]?\s*\.|\b(?:OPENQUERY|OPENDATASOURCE|OPENROWSET)\b') {
        throw "Unexpected database boundary in $file."
    }
    $sources[$file] = @($body -split '(?im)^GO[ \t]*\r?$' | Where-Object { $_.Trim() })
}

function Invoke-ClassroomSql(
    [System.Data.SqlClient.SqlConnection]$Connection,
    [string]$Sql,
    [hashtable]$Parameters = @{}
) {
    $command = $Connection.CreateCommand()
    try {
        $command.CommandTimeout = 120
        $command.CommandText = $Sql
        foreach ($key in $Parameters.Keys) {
            $parameter = $command.Parameters.Add($key, [System.Data.SqlDbType]::NVarChar, 128)
            $parameter.Value = $Parameters[$key]
        }
        $command.ExecuteScalar()
    } finally {
        $command.Dispose()
    }
}

$options = [System.Data.SqlClient.SqlConnectionStringBuilder]::new()
$options.DataSource = $Server
$options.InitialCatalog = 'master'
$options.IntegratedSecurity = $true
$options.Encrypt = $true
$options.TrustServerCertificate = $true
$options.Pooling = $false
$connection = [System.Data.SqlClient.SqlConnection]::new($options.ConnectionString)
try {
    $connection.Open()
    $ready = Invoke-ClassroomSql $connection @'
SELECT CASE WHEN DB_NAME()=N'master' AND IS_SRVROLEMEMBER(N'sysadmin')=1
  AND CONVERT(int,SERVERPROPERTY('ProductMajorVersion'))=16
  AND DB_ID(N'ScmsDB_Classroom') IS NULL
  AND SUSER_ID(@issuer) IS NULL AND SUSER_ID(@runner) IS NULL
  THEN 1 ELSE 0 END;
'@ @{ '@issuer' = $issuer; '@runner' = $runner }
    if ($ready -ne 1) { throw 'Use a local SQL Server 2022 administrator connection with no existing ScmsDB_Classroom or classroom SQL logins.' }

    $secret = Read-Host 'New classroom database master-key password (16 to 128 characters)' -AsSecureString
    try {
        if ($secret.Length -lt 16 -or $secret.Length -gt 128) { throw 'Use a 16 to 128 character master-key password.' }
        $null = Invoke-ClassroomSql $connection 'CREATE DATABASE [ScmsDB_Classroom] COLLATE SQL_Latin1_General_CP1_CI_AS;'
        $null = Invoke-ClassroomSql $connection 'ALTER DATABASE [ScmsDB_Classroom] SET ALLOW_SNAPSHOT_ISOLATION ON;'
        $null = Invoke-ClassroomSql $connection 'ALTER DATABASE [ScmsDB_Classroom] SET READ_COMMITTED_SNAPSHOT OFF;'
        $connection.ChangeDatabase($target)
        if ((Invoke-ClassroomSql $connection 'SELECT DB_NAME();') -cne $target) { throw 'Unexpected classroom database.' }
        $ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secret)
        try {
            $null = Invoke-ClassroomSql $connection "EXEC sys.sp_set_session_context N'scms_dev_key_password', @secret;" @{
                '@secret' = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr)
            }
        } finally {
            [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr)
        }
        try {
            foreach ($batch in $sources['01_security_setup.sql']) {
                $null = Invoke-ClassroomSql $connection $batch
            }
        } finally {
            $null = Invoke-ClassroomSql $connection "EXEC sys.sp_set_session_context N'scms_dev_key_password', NULL;"
        }
    } finally {
        $secret.Dispose()
    }

    foreach ($file in $files | Where-Object { $_ -ne '01_security_setup.sql' }) {
        if ($file -eq '24_web.sql') {
            # Server logins map two standard Windows users. The SQL users only receive the bridge grants.
            $null = Invoke-ClassroomSql $connection @"
IF DB_NAME()<>N'ScmsDB_Classroom' THROW 50012,'Unexpected classroom database.',1;
SET XACT_ABORT ON;
BEGIN TRAN;
CREATE LOGIN [$issuer] FROM WINDOWS WITH DEFAULT_DATABASE=[ScmsDB_Classroom];
CREATE LOGIN [$runner] FROM WINDOWS WITH DEFAULT_DATABASE=[ScmsDB_Classroom];
CREATE USER [scms_web_issuer_test] FOR LOGIN [$issuer];
CREATE USER [scms_web_runner_test] FOR LOGIN [$runner];
COMMIT;
"@
        }
        if ((Invoke-ClassroomSql $connection 'SELECT DB_NAME();') -cne $target) { throw 'Unexpected classroom database.' }
        foreach ($batch in $sources[$file]) {
            $null = Invoke-ClassroomSql $connection $batch
        }
    }

    $installed = Invoke-ClassroomSql $connection @'
SELECT CASE WHEN (SELECT COUNT(*) FROM dbo.AppUser WHERE is_active=1 AND username LIKE 'demo.%')=9
  AND OBJECT_ID(N'dbo.usp_MisReport',N'P') IS NOT NULL
  AND OBJECT_ID(N'dbo.usp_DssReplenishment',N'P') IS NOT NULL
  AND OBJECT_ID(N'dbo.usp_DssReconciliation',N'P') IS NOT NULL
  AND (SELECT COUNT(*) FROM sys.database_permissions
       WHERE grantee_principal_id IN (USER_ID(N'scms_web_issuer_test'), USER_ID(N'scms_web_runner_test'))
       AND class=1 AND permission_name=N'EXECUTE' AND state=N'G')=8
  THEN 1 ELSE 0 END;
'@
    if ($installed -ne 1) { throw 'Classroom catalog or demo seeds did not match the installation contract.' }
    Write-Output 'Installed ScmsDB_Classroom with nine synthetic accounts and eight restricted EXECUTE grants.'
} finally {
    $connection.Dispose()
}
