[CmdletBinding()]
param(
    [ValidatePattern('(?i)\Alpc:localhost(?:\\[a-z][a-z0-9_]{0,15})?\z')]
    [string]$Server = 'lpc:localhost\SCMS2022',
    [ValidateSet('ScmsDB_Classroom','ScmsDB_WebVerify')]
    [string]$Database = 'ScmsDB_Classroom',
    [switch]$CheckOnly
)

$ErrorActionPreference = 'Stop'
$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$mis = Get-Content -Raw -LiteralPath (Join-Path $root 'db/25_mis.sql')
$bridge = Get-Content -Raw -LiteralPath (Join-Path $root 'db/24_web.sql')
$report = [regex]::Match($mis, "(?ms)^EXEC sys\.sp_executesql N'CREATE OR ALTER PROCEDURE dbo\.usp_MisReport\b.*?^END;';")
$read = [regex]::Match($bridge, "(?ms)^    EXEC sys\.sp_executesql N'CREATE OR ALTER PROCEDURE dbo\.usp_WebRead\b.*?^END;';")
if (!$report.Success -or !$read.Success) { throw 'Could not locate the two reviewed report definitions.' }
$finish = if ($CheckOnly) { 'ROLLBACK;' } else { 'COMMIT;' }
$batch = @"
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
IF DB_NAME()<>N'$Database' OR OBJECT_ID(N'dbo.usp_WebRead',N'P') IS NULL
   OR DATABASE_PRINCIPAL_ID(N'scms_web_issuer_test') IS NULL
   OR DATABASE_PRINCIPAL_ID(N'scms_web_runner_test') IS NULL
   THROW 50012,'The corrected web bridge must already be installed in the verification clone.',1;
BEGIN TRY
    BEGIN TRAN;
$($report.Value)
$($read.Value)
    $finish
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK;
    THROW;
END CATCH;
GO
"@
$batch | & sqlcmd -S $Server -E -C -d $Database -b -I -r 1 -f 65001
if ($LASTEXITCODE -ne 0) { throw "MIS deployment exited with code $LASTEXITCODE." }
