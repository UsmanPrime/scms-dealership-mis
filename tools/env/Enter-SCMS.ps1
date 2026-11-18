# Run in the PowerShell session that will launch SCMS tools.
[CmdletBinding()]
param()

$scmsRoot = 'D:\SCMS_Local'
if (-not (Test-Path -LiteralPath 'D:\' -PathType Container)) {
    throw 'D: is not accessible. Connect the drive before starting SCMS work.'
}

$scmsPaths = [ordered]@{
    SCMS_LOCAL_ROOT = $scmsRoot
    TEMP = Join-Path $scmsRoot 'temp'
    TMP = Join-Path $scmsRoot 'temp'
    TMPDIR = Join-Path $scmsRoot 'temp'
    PIP_CACHE_DIR = Join-Path $scmsRoot 'cache\pip'
    npm_config_cache = Join-Path $scmsRoot 'cache\npm'
    XDG_CACHE_HOME = Join-Path $scmsRoot 'cache'
    PYTHONPYCACHEPREFIX = Join-Path $scmsRoot 'cache\python'
    PLAYWRIGHT_BROWSERS_PATH = Join-Path $scmsRoot 'cache\playwright'
}

foreach ($scmsPath in $scmsPaths.Values | Select-Object -Unique) {
    [IO.Directory]::CreateDirectory($scmsPath) | Out-Null
}

$scmsProbe = Join-Path $scmsPaths.TEMP ([IO.Path]::GetRandomFileName())
try {
    [IO.File]::WriteAllText($scmsProbe, 'SCMS working directory check')
} finally {
    if (Test-Path -LiteralPath $scmsProbe) {
        Remove-Item -LiteralPath $scmsProbe -ErrorAction Stop
    }
}

foreach ($scmsSetting in $scmsPaths.GetEnumerator()) {
    [Environment]::SetEnvironmentVariable($scmsSetting.Key, $scmsSetting.Value, 'Process')
    Write-Host ("{0} = {1}" -f $scmsSetting.Key, $scmsSetting.Value)
}
