[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$scmsBackupDir = 'D:\SCMS_Local\sql\backups'
if (-not (Test-Path -LiteralPath $scmsBackupDir -PathType Container)) {
    throw 'Create the SCMS backup directory and grant access to the SCMS2022 service identity first.'
}

$scmsTimestamp = [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffZ')
$scmsBackupPath = Join-Path $scmsBackupDir "ScmsDB-copy-only-$scmsTimestamp.bak"
$scmsBackupSql = @"
IF ISNULL(CONVERT(nvarchar(128),SERVERPROPERTY('InstanceName')),N'')<>N'SCMS2022'
    THROW 50000, 'This backup command requires SCMS2022.', 1;
IF DATABASEPROPERTYEX(N'ScmsDB',N'Status')<>N'ONLINE' OR DB_ID(N'ScmsDB') IS NULL
    THROW 50000, 'ScmsDB must be online.', 1;
BACKUP DATABASE ScmsDB TO DISK=N'$scmsBackupPath' WITH COPY_ONLY, CHECKSUM, COMPRESSION;
RESTORE VERIFYONLY FROM DISK=N'$scmsBackupPath' WITH CHECKSUM;
"@

& sqlcmd -S 'localhost\SCMS2022' -E -C -b -d master -l 15 -Q $scmsBackupSql
if ($LASTEXITCODE -ne 0) {
    throw "Backup or verification failed (sqlcmd exit $LASTEXITCODE)."
}
Write-Output "Verified backup: $scmsBackupPath"
