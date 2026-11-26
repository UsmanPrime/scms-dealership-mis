
param(
    [Parameter(Mandatory)][string]$Instance,
    [Parameter(Mandatory)][ValidateRange(1,2147483647)][int]$OrderId
)
$ErrorActionPreference = 'Stop'
$db = 'ScmsDB_ReceiptTest'
$connectionString = [System.Data.SqlClient.SqlConnectionStringBuilder]::new()
$connectionString['Data Source'] = $Instance
$connectionString['Initial Catalog'] = $db
$connectionString['Integrated Security'] = $true
$connectionString['Encrypt'] = $true
$connectionString['Pooling'] = $false
if ($Instance -eq 'lpc:localhost\SCMS2022') { $connectionString['TrustServerCertificate'] = $true }
$connections = @(
    [System.Data.SqlClient.SqlConnection]::new($connectionString.ConnectionString)
    [System.Data.SqlClient.SqlConnection]::new($connectionString.ConnectionString)
)
$commands = @()
try {
    foreach ($connection in $connections) {
        $connection.Open()
        if ($connection.Database -cne $db) { throw 'Unexpected test database.' }
        $commands += $connection.CreateCommand()
    }
    foreach ($command in $commands) {
        $null = $command.Parameters.Add('@order', [System.Data.SqlDbType]::Int)
        $command.Parameters['@order'].Value = $OrderId
    }
    $preflight = @"
IF DB_NAME()<>N'ScmsDB_ReceiptTest' THROW 50012,'Unexpected database.',1;
IF NOT EXISTS (SELECT 1 FROM dbo.ProcurementOrder o JOIN dbo.ProcurementOrderLine l
  ON l.procurement_order_id=o.procurement_order_id
  WHERE o.procurement_order_id=@order AND o.po_no LIKE 'PO-Q-%' AND o.status='Ordered'
    AND l.line_no=1 AND l.quantity=5 AND l.qty_received=0)
    THROW 50024,'Choose an unused race fixture from the SQL test.',1;
SELECT COALESCE(s.qty_on_hand,0)
FROM dbo.ProcurementOrder o JOIN dbo.ProcurementOrderLine l ON l.procurement_order_id=o.procurement_order_id
LEFT JOIN dbo.BranchStock s ON s.branch_id=o.branch_id AND s.item_id=l.item_id
WHERE o.procurement_order_id=@order AND l.line_no=1;
"@
    $commands[0].CommandText = $preflight
    $before = [int]$commands[0].ExecuteScalar()
    $mutation = @"
IF DB_NAME()<>N'ScmsDB_ReceiptTest' THROW 50012,'Unexpected database.',1;
DECLARE @actor int=(SELECT app_user_id FROM dbo.AppUser WHERE username='demo.admin' AND is_active=1);
EXEC sys.sp_set_session_context N'app_user_id',@actor;
WAITFOR DELAY '00:00:01';
EXEC dbo.usp_ReceiveProcurement @order,1,4,0;
"@
    foreach ($command in $commands) { $command.CommandText = $mutation }
    $calls = @($commands[0].ExecuteNonQueryAsync(), $commands[1].ExecuteNonQueryAsync())
    $outcomes = foreach ($call in $calls) {
        try { $null = $call.GetAwaiter().GetResult(); 0 }
        catch {
            $failure = $_.Exception
            while ($failure -and $failure -isnot [System.Data.SqlClient.SqlException]) { $failure = $failure.InnerException }
            if (-not $failure) { throw }
            $failure.Number
        }
    }
    if ((($outcomes | Sort-Object) -join ',') -ne '0,50037') { throw "Unexpected outcomes: $outcomes" }

    $commands[0].CommandText = @"
IF DB_NAME()<>N'ScmsDB_ReceiptTest' THROW 50012,'Unexpected database.',1;
SELECT s.qty_on_hand,l.qty_received,o.status,
       (SELECT COUNT(*) FROM dbo.StockMovement WHERE procurement_order_id=@order) AS movements,
       (SELECT COUNT(*) FROM dbo.FinancialTransaction WHERE procurement_order_id=@order) AS postings
FROM dbo.ProcurementOrder o JOIN dbo.ProcurementOrderLine l ON l.procurement_order_id=o.procurement_order_id
JOIN dbo.BranchStock s ON s.branch_id=o.branch_id AND s.item_id=l.item_id
WHERE o.procurement_order_id=@order AND l.line_no=1;
"@
    $reader = $commands[0].ExecuteReader()
    try {
        if (-not $reader.Read() -or $reader['qty_on_hand'] -ne ($before+4) -or $reader['qty_received'] -ne 4 -or
            $reader['status'] -ne 'Ordered' -or $reader['movements'] -ne 1 -or $reader['postings'] -ne 0) {
            throw 'Concurrent receipt totals do not reconcile.'
        }
        [pscustomobject]@{ Order=$OrderId; Outcomes=$outcomes; StockBefore=$before; StockAfter=$reader['qty_on_hand'];
            Received=$reader['qty_received']; Movements=$reader['movements']; Postings=$reader['postings'] }
    } finally { $reader.Dispose() }
} finally {
    foreach ($command in $commands) { $command.Dispose() }
    foreach ($connection in $connections) { $connection.Dispose() }
}
