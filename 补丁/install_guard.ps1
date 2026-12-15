# Typora trial guard installer (no admin, no scheduled task)
# Installs a hidden background watcher that keeps IDate == today, plus Startup + Run entries.

$ErrorActionPreference = 'Stop'

$src      = Split-Path -Parent $MyInvocation.MyCommand.Path
$guard    = Join-Path $env:LOCALAPPDATA 'TyporaTrialGuard'
$startup  = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup'
$vbs      = Join-Path $startup 'TyporaTrialGuard.vbs'
$guardPs  = Join-Path $guard  'guard.ps1'
$refresh  = Join-Path $guard  'refresh.ps1'
$runVbs   = Join-Path $guard  'run.vbs'

Write-Host ''
Write-Host '=== Typora 永久试用 - 安装守护（免管理员）===' -ForegroundColor Cyan
Write-Host ''

# 1. 复制脚本（guard/refresh/quiet.js 三件都要，quiet.js 用于守护自愈界面静默）
if (-not (Test-Path $guard)) { New-Item -ItemType Directory -Path $guard -Force | Out-Null }
foreach ($f in @('guard.ps1','refresh.ps1','quiet.js')) {
    $s = Join-Path $src $f
    if (-not (Test-Path $s)) { throw "缺少文件: $s" }
    Copy-Item $s (Join-Path $guard $f) -Force
}
Write-Host "[1/5] 守护脚本已就位: $guard" -ForegroundColor Green

# 2. 写入启动文件夹入口（.vbs 静默拉起，不弹黑窗）
$vbsBody = @"
' Typora trial guard - silent launcher
Set ws = CreateObject("WScript.Shell")
ws.Run "powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File ""$guardPs""", 0, False
"@
Set-Content -Path $vbs -Value $vbsBody -Encoding ASCII -Force
if (-not (Test-Path $vbs)) { throw '启动项写入失败' }
Write-Host "[2/5] 开机自启已注册: $vbs" -ForegroundColor Green

# 3. 写入注册表 Run 入口（兜底，双入口互不影响，单实例互斥锁保证只有一个守护）
$runBody = @"
' Typora trial guard - silent launcher (no console window)
Set fso = CreateObject("Scripting.FileSystemObject")
base = fso.GetParentFolderName(WScript.ScriptFullName)
Set sh = CreateObject("WScript.Shell")
sh.Run "powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File """ & base & "\guard.ps1""", 0, False
"@
Set-Content -Path $runVbs -Value $runBody -Encoding ASCII -Force
New-Item -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Force | Out-Null
Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name 'TyporaTrialGuard' -Value ('"' + $runVbs + '"') -Type String
Write-Host "[3/5] 注册表自启已注册: HKCU Run\TyporaTrialGuard" -ForegroundColor Green

# 4. 结束已有 watcher（避免重复），再启动新的
$me = $PID
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like '*TyporaTrialGuard*guard.ps1*' -and $_.ProcessId -ne $me } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Start-Sleep -Milliseconds 400

# 用 WMI 创建，父进程是 WmiPrvSE，脚本窗口关掉后守护仍存活
$cmd = 'powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $guardPs + '"'
$created = ([wmiclass]'Win32_Process').Create($cmd)
Start-Sleep -Seconds 3
$running = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
             Where-Object { $_.CommandLine -like '*TyporaTrialGuard*guard.ps1*' })
Write-Host ("[4/5] 后台守护已启动 (WMI ReturnValue=" + $created.ReturnValue + ")，存活进程数: " + $running.Count) -ForegroundColor Green

# 5. 立即刷新一次并核验
& powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File $refresh
$idate = ''
if (Test-Path 'HKCU:\Software\Typora') {
    $idate = (Get-ItemProperty -Path 'HKCU:\Software\Typora' -Name 'IDate' -ErrorAction SilentlyContinue).IDate
}
Write-Host "[5/5] 当前 IDate = $idate" -ForegroundColor Green

Write-Host ''
if ($idate -eq (Get-Date).ToString('M/d/yyyy')) {
    Write-Host '[成功] 守护已生效，以后直接双击 Typora 图标即可。' -ForegroundColor Green
} else {
    Write-Host '[提示] 注册表尚无 IDate（Typora 还没启动过）。' -ForegroundColor Yellow
    Write-Host '       启动一次 Typora 后，守护会在 20 秒内自动写入今天日期。' -ForegroundColor Yellow
}
Write-Host ''
Write-Host '日志: %APPDATA%\Typora\trialguard.log'
Write-Host ''
