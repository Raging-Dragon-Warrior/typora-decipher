# Typora 永久试用补丁 - 一键卸载（停止守护、删除自启、还原界面）
$ErrorActionPreference = 'SilentlyContinue'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$guard = Join-Path $env:LOCALAPPDATA 'TyporaTrialGuard'

Write-Host ''
Write-Host '=== 卸载 Typora 永久试用补丁 ===' -ForegroundColor Cyan
Write-Host ''

# 1. 停守护
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
    Where-Object { $_.CommandLine -like '*TyporaTrialGuard*guard.ps1*' -and $_.ProcessId -ne $PID } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Write-Host '[1/4] 后台守护已停止' -ForegroundColor Green

# 2. 删自启（启动文件夹 + 注册表 Run）
$vbs = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup\TyporaTrialGuard.vbs'
if (Test-Path $vbs) { Remove-Item $vbs -Force }
Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name 'TyporaTrialGuard' -ErrorAction SilentlyContinue
Write-Host '[2/4] 开机自启已删除' -ForegroundColor Green

# 3. 删守护目录
foreach ($f in @('guard.ps1','refresh.ps1','quiet.js','run.vbs')) {
    $p = Join-Path $guard $f
    if (Test-Path $p) { Remove-Item $p -Force }
}
if (Test-Path $guard) { Remove-Item $guard -Force }
Write-Host '[3/4] 守护文件已删除' -ForegroundColor Green

# 4. 还原界面（去掉 window.html 注入标签、删除 quiet.js）
& (Join-Path $here 'revert_quiet.ps1')

Write-Host ''
Write-Host '[完成] 已还原为原版界面；Typora 按安装日期正常倒计时。' -ForegroundColor Green
Write-Host '（如需清零试用，可手动删除注册表 HKCU\Software\Typora\IDate）' -ForegroundColor Gray
Write-Host ''
