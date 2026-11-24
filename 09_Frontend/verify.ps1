$ErrorActionPreference = 'Stop'
$runtime = 'D:\SCMS-WebVerifyRuntime'
Push-Location -LiteralPath $runtime
try {
    & (Join-Path $runtime 'host\node.exe') --no-global-search-paths (Join-Path $runtime '09_Frontend\verify.js')
    if ($LASTEXITCODE -ne 0) { throw 'Clone workflow verification failed.' }
} finally {
    Pop-Location
}
