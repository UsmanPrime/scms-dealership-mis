# Historical verification clone maintenance. Use Install-Classroom.ps1 for a new classroom database.
param([switch]$Bridge)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$target = 'ScmsDB_WebVerify'
$files = if ($Bridge) { @('24_web.sql') } else {
    @('20_procedures.sql', '21_triggers.sql', '22_views.sql', '23_indexes.sql')
}
$sources = foreach ($file in $files) {
    $source = [IO.File]::ReadAllText((Join-Path $repo "db\$file"))
    if ($Bridge) {
        # The bridge is one self-guarded T-SQL batch. Send it unchanged.
        [pscustomobject]@{ File = $file; Batches = @($source) }
        continue
    }
    if ($source -notmatch '\AUSE ScmsDB;\r?\nGO[ \t]*\r?\n') {
        throw "Unexpected leading database directive in $file."
    }
    $body = $source.Substring($Matches[0].Length)
    if ($body -match '(?im)^\s*(USE\b|:|!!)|\b(?:ScmsDB|master|msdb|model|tempdb)\s*\]?\s*\.|\b(?:OPENQUERY|OPENDATASOURCE|OPENROWSET)\b') {
        throw "Review the database boundary in $file."
    }
    [pscustomobject]@{ File = $file; Batches = ($body -split '(?im)^GO[ \t]*\r?$') }
}

$db = [System.Data.SqlClient.SqlConnection]::new(
    "Server=lpc:localhost\SCMS2022;Database=$target;Integrated Security=true;Encrypt=true;TrustServerCertificate=true"
)
function Invoke-Clone([string]$Sql) {
    $command = $db.CreateCommand()
    try {
        $command.CommandTimeout = 120
        $command.CommandText = $Sql
        return $command.ExecuteScalar()
    } finally { $command.Dispose() }
}

$snapshot = @'
SET NOCOUNT ON;
SELECT (SELECT t.name,SUM(p.rows) AS row_count
        FROM sys.tables t JOIN sys.partitions p ON p.object_id=t.object_id AND p.index_id<=1
        WHERE t.name<>N'WebCapability'
        GROUP BY t.name ORDER BY t.name FOR JSON PATH)
    + CONVERT(varchar(64),HASHBYTES('SHA2_256',
      (SELECT * FROM dbo.AppUser ORDER BY app_user_id FOR JSON PATH,INCLUDE_NULL_VALUES)),2);
'@
try {
    $db.Open()
    if ((Invoke-Clone 'SELECT DB_NAME();') -cne $target) { throw 'Unexpected database.' }
    $before = Invoke-Clone $snapshot
    foreach ($item in $sources) {
        foreach ($batch in $item.Batches) {
            if (-not $batch.Trim()) { continue }
            if ((Invoke-Clone 'SELECT DB_NAME();') -cne $target) { throw 'Unexpected database before batch.' }
            Invoke-Clone $batch | Out-Null
        }
        Write-Output "$target applied $($item.File)"
    }
    if ((Invoke-Clone 'SELECT DB_NAME();') -cne $target) { throw 'Unexpected database after deployment.' }
    if ($before -cne (Invoke-Clone $snapshot)) { throw 'Clone business table counts or application accounts changed.' }
    Invoke-Clone @'
SELECT CONCAT('Enabled triggers=',(SELECT COUNT(*) FROM sys.triggers WHERE is_disabled=0),
    '; views=',(SELECT COUNT(*) FROM sys.views WHERE schema_id=SCHEMA_ID(N'dbo')),
    '; Performance indexes=',(SELECT COUNT(*) FROM sys.indexes WHERE
        (object_id=OBJECT_ID(N'dbo.Vehicle') AND name=N'IX_Vehicle_current_branch_id_status_variant_id')
        OR (object_id=OBJECT_ID(N'dbo.FinancialTransaction') AND name=N'IX_FinancialTransaction_txn_at')),
    '; procedures=',(SELECT COUNT(*) FROM sys.procedures WHERE schema_id=SCHEMA_ID(N'dbo')),
    '; demo accounts=',(SELECT COUNT(*) FROM dbo.AppUser WHERE username LIKE 'demo.%'));
'@
} finally { $db.Dispose() }
