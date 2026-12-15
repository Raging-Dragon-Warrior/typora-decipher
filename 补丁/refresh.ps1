# Typora trial guard: rewrite IDate to today so the trial stays at 15 days.
# No file inside Typora is modified, so the built-in integrity check stays green.
$ErrorActionPreference = 'SilentlyContinue'

$key = 'HKCU:\Software\Typora'

# If the key does not exist yet, Typora has never run: let it write today itself.
if (-not (Test-Path $key)) { exit 0 }

$today = (Get-Date).ToString('M/d/yyyy')
Set-ItemProperty -Path $key -Name 'IDate' -Value $today -Type String

$logDir = Join-Path $env:APPDATA 'Typora'
if (Test-Path $logDir) {
    $gbk = [System.Text.Encoding]::GetEncoding(936)
    $line = '[' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + '] IDate -> ' + $today + "`r`n"
    try { [System.IO.File]::AppendAllText((Join-Path $logDir 'trialguard.log'), $line, $gbk) } catch {}
}
