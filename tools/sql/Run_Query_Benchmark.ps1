param([string]$Server = 'localhost\SCMS2022')

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$submission = Join-Path $root '04_SQL/queries.sql'
$source = Join-Path $root 'db/12_queries.sql'
if ((Get-FileHash $source).Hash -ne (Get-FileHash $submission).Hash) {
    throw 'The submission SQL must match db/12_queries.sql.'
}

$sql = [IO.File]::ReadAllText($submission)
$queries = @($sql -split '(?m)^GO[ \t]*\r?$' | ForEach-Object {
    $label = [regex]::Match($_, '(?m)^-- (Q\d{2})\. (.+?)\r?$')
    if ($label.Success) {
        [pscustomobject]@{ Number = $label.Groups[1].Value; Question = $label.Groups[2].Value; Sql = $_ }
    }
})
$expected = @(1..35 | ForEach-Object { 'Q{0:00}' -f $_ })
if (($queries.Number -join ',') -ne ($expected -join ',') -or
    [regex]::Matches($sql, '(?m)^-- Q\d{2}\.').Count -ne 35) {
    throw 'Expected one batch per query in order from Q01 through Q35.'
}

$culture = [Globalization.CultureInfo]::InvariantCulture
$connection = New-Object System.Data.SqlClient.SqlConnection(
    "Server=$Server;Database=ScmsDB;Integrated Security=True;Encrypt=True;TrustServerCertificate=True;Connect Timeout=10"
)
$command = $connection.CreateCommand()
$command.CommandTimeout = 180
$observations = @{
    Q01 = 'The report uses the two-hour target and open sales leads that still need first contact.'
    Q05 = 'Counts are month-end snapshots in Pakistan time and include leads carried forward.'
    Q07 = 'The initial status record has no previous change. Its elapsed time is NULL.'
    Q08 = 'Paid invoice totals already include the effect of discounts and trade-in credits.'
    Q10 = 'Months with no completed deliveries show zero.'
    Q12 = 'Pending bookings without invoices can still have a contractual balance.'
    Q13 = 'Cancelled bookings count toward booking conversion. Completed sales require payment completion and delivery.'
    Q14 = 'The catalog records the independent coverage check for the full ISB-01 SUV set. Zero rows means no customer covered every required variant.'
    Q16 = 'Age uses the original receipt date and the current Pakistan calendar date.'
    Q23 = 'Historical jobs are excluded from bay occupancy.'
    Q25 = 'The report can only show part lines already recorded against the job.'
    Q27 = 'Zero rows means no completed job took more than twice its workshop and job type average.'
    Q28 = 'The tree follows Branch, Workshop and ServiceBay. Manager IDs appear where assigned.'
    Q30 = 'An In posting in an expense or procurement category offsets spending.'
    Q31 = 'Zero rows means these booking invoice and net payment checks found no exceptions. Valid open balances are excluded.'
    Q32 = 'A reversal has an explicit original transaction ID. A refund identifies an invoice and its earlier receipts.'
    Q33 = 'Each ledger entry contributes once. Out entries reduce the running total.'
    Q35 = 'Role comes from the deciding user account. Only Approved and Rejected actions count.'
}

$writer = $null
try {
    $connection.Open()
    $command.CommandText = @'
SELECT CONVERT(varchar(40), SERVERPROPERTY('Edition')),
       CONVERT(varchar(30), SERVERPROPERTY('ProductVersion')),
       CONVERT(int, SERVERPROPERTY('ProductMajorVersion')),
       CONVERT(varchar(40), CONNECTIONPROPERTY('auth_scheme')),
       DB_NAME();
'@
    $reader = $command.ExecuteReader()
    try {
        if (-not $reader.Read() -or $reader.GetInt32(2) -ne 16 -or $reader.GetString(4) -ne 'ScmsDB') {
            throw 'Operational query evaluation requires SQL Server 2022 and ScmsDB.'
        }
        $engine = "$($reader.GetString(0)) $($reader.GetString(1)) | $($reader.GetString(3))"
    } finally {
        $reader.Dispose()
    }

    $writer = New-Object IO.StreamWriter((Join-Path $root '04_SQL/query_results.txt'), $false)
    $writer.WriteLine("SCMS operational query evaluation | $Server | ScmsDB | $engine")
    $writer.WriteLine("Started UTC $([datetime]::UtcNow.ToString('yyyy-MM-dd HH:mm:ss', $culture))")
    $writer.WriteLine('Each batch was executed individually. Times include reading all result rows from SQL Server.')
    $writer.WriteLine('The first ten rows are shown in query order. NULL marks a database null.')
    $writer.WriteLine("SQL SHA256 $((Get-FileHash $submission).Hash)")
    $runs = foreach ($query in $queries) {
        $writer.WriteLine()
        $writer.WriteLine("$($query.Number). $($query.Question)")
        $count = 0L
        $sample = @()
        $problem = $null
        $stopwatch = [Diagnostics.Stopwatch]::StartNew()
        try {
            $command.CommandText = "SET NOCOUNT ON; SET QUOTED_IDENTIFIER ON; " + $query.Sql
            $reader = $command.ExecuteReader()
            try {
                $sample += (0..($reader.FieldCount - 1) | ForEach-Object { $reader.GetName($_) }) -join ' | '
                while ($reader.Read()) {
                    $count++
                    if ($count -le 10) {
                        $sample += (0..($reader.FieldCount - 1) | ForEach-Object {
                            $value = $reader.GetValue($_)
                            if ($value -is [DBNull]) { 'NULL' }
                            elseif ($value -is [datetime]) {
                                if ($reader.GetDataTypeName($_) -eq 'date') { $value.ToString('yyyy-MM-dd', $culture) }
                                else { $value.ToString('yyyy-MM-dd HH:mm:ss.fff', $culture) }
                            } else { [Convert]::ToString($value, $culture) }
                        }) -join ' | '
                    }
                }
                if ($reader.NextResult()) { throw 'Expected one result set.' }
            } finally {
                $reader.Dispose()
            }
        } catch {
            $problem = $_.Exception.Message
        }
        $ms = $stopwatch.ElapsedMilliseconds
        if ($problem) {
            $writer.WriteLine("FAILED | $ms ms | $problem")
            Write-Host "$($query.Number) failed: $problem"
        } else {
            $writer.WriteLine("SUCCESS | $count rows | $ms ms")
            $sample | ForEach-Object { $writer.WriteLine($_) }
            if ($observations.ContainsKey($query.Number)) {
                $writer.WriteLine("Observation. $($observations[$query.Number])")
            }
            Write-Host "$($query.Number) | $count rows | $ms ms"
        }
        [pscustomobject]@{ Query = $query; Rows = $count; Milliseconds = $ms; Success = !$problem }
    }

    $successful = @($runs | Where-Object Success)
    $nonempty = @($successful | Where-Object Rows -gt 0).Count
    $empty = @($successful | Where-Object Rows -eq 0).Count
    $writer.WriteLine()
    $writer.WriteLine("Summary | $($queries.Count) numbered batches | $($successful.Count) successful | $nonempty nonempty | $empty empty")

    $ranked = @($successful | Sort-Object Milliseconds -Descending)
    $review = @($ranked | Select-Object -First 3) + @(
        $ranked | Select-Object -Skip 3 | Where-Object { $_.Milliseconds -ge 1000 -or $_.Query.Number -eq 'Q05' }
    )
    $writer.WriteLine()
    $writer.WriteLine('Actual SQL Server plans from separate runs of Q05, the three slowest queries and any others at or above one second')
    foreach ($run in $review) {
        $command.CommandText = "SET STATISTICS XML ON; " + $run.Query.Sql + [Environment]::NewLine + "SET STATISTICS XML OFF;"
        $reader = $command.ExecuteReader()
        try {
            $plans = @()
            do {
                $isPlan = $reader.FieldCount -eq 1 -and $reader.GetName(0) -like '*XML Showplan*'
                while ($reader.Read()) {
                    if ($isPlan) { $plans += [xml]$reader.GetString(0) }
                }
            } while ($reader.NextResult())
        } finally {
            $reader.Dispose()
        }
        if (!$plans) { throw "Expected actual plan XML for $($run.Query.Number)." }
        $operators = $plans | ForEach-Object { $_.SelectNodes("//*[local-name()='RelOp']") }
        $operatorCounts = $operators |
            ForEach-Object { $_.PhysicalOp } | Group-Object | Sort-Object Name |
            ForEach-Object { "$($_.Name) x$($_.Count)" }
        $timings = @($plans | ForEach-Object { $_.SelectNodes("//*[local-name()='QueryTimeStats']") } |
            ForEach-Object { "elapsed $($_.ElapsedTime) ms, CPU $($_.CpuTime) ms" })
        $spills = @($plans | ForEach-Object { $_.SelectNodes("//*[local-name()='SpillToTempDb']") }).Count
        $writer.WriteLine("$($run.Query.Number) | $($timings -join ' / ') | spill warnings $spills")
        $writer.WriteLine($operatorCounts -join ', ')
    }
    if ($successful.Count -ne $queries.Count) { throw 'One or more operational queries failed.' }
} finally {
    if ($writer) { $writer.Dispose() }
    $command.Dispose()
    $connection.Dispose()
}
