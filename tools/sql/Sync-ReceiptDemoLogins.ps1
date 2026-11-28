# Historical receipt-test maintenance. The classroom sample seed already sets the nine sign-ins.
param([switch]$Apply)
$ErrorActionPreference='Stop'
if(-not $Apply){throw 'Pass -Apply to set the synthetic accounts in ScmsDB_ReceiptTest.'}
$repo=Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$seed=[IO.File]::ReadAllText((Join-Path $repo 'db/10_sample_data.sql'))
$fixture=[IO.File]::ReadAllText((Join-Path $repo 'docs/credentials.md'))
$accounts=[regex]::Matches($seed,"'(demo[.\w]+)'\s*,\s*'(\x242[aby]\x2412\x24[./A-Za-z0-9]{53})'")
$documented=[regex]::Matches($fixture,'(?m)^\| \x60(demo[.\w]+)\x60 \|')
$names=@($documented | ForEach-Object {$_.Groups[1].Value})
if($accounts.Count -ne 9 -or $documented.Count -ne 9 -or
   @($accounts | Where-Object {$_.Groups[1].Value -notin $names}).Count){throw 'Expected the nine classroom fixture accounts.'}

$connection=[System.Data.SqlClient.SqlConnection]::new(
    'Server=lpc:localhost\SCMS2022;Database=ScmsDB_ReceiptTest;Integrated Security=true;Encrypt=true;TrustServerCertificate=true'
)
try{
    $connection.Open()
    $tx=$connection.BeginTransaction()
    try{
        foreach($account in $accounts){
            $cmd=$connection.CreateCommand()
            try{
                $cmd.Transaction=$tx
                $cmd.CommandText=@"
IF DB_NAME()<>N'ScmsDB_ReceiptTest' OR CONVERT(nvarchar(128),SERVERPROPERTY('InstanceName'))<>N'SCMS2022'
    THROW 50012,'Wrong database target.',1;
IF NOT EXISTS (SELECT 1 FROM dbo.AppUser WHERE username=@name AND is_active=1)
    THROW 50024,'An expected active classroom account is missing.',1;
UPDATE dbo.AppUser
SET password_hash=@hash,password_changed_at=SYSUTCDATETIME(),locked_until=NULL
WHERE username=@name AND (password_hash<>@hash OR locked_until IS NOT NULL);
"@
                $null=$cmd.Parameters.Add('@name',[System.Data.SqlDbType]::VarChar,40)
                $null=$cmd.Parameters.Add('@hash',[System.Data.SqlDbType]::Char,60)
                $cmd.Parameters['@name'].Value=$account.Groups[1].Value
                $cmd.Parameters['@hash'].Value=$account.Groups[2].Value
                $null=$cmd.ExecuteNonQuery()
            }finally{$cmd.Dispose()}
        }
        $tx.Commit()
    }catch{$tx.Rollback();throw}
    Write-Output 'Classroom credentials synchronized for nine synthetic accounts in ScmsDB_ReceiptTest.'
}finally{$connection.Dispose()}
