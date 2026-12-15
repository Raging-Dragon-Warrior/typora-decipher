# 重新应用“界面静默”补丁（Typora 升级后需重跑一次）
# 只改 window.html 与 appsrc\window\quiet.js 两个松散文件，不触碰 app.asar，因此不会触发完整性校验。

$ErrorActionPreference = 'Stop'

function Find-Typora {
    param([string]$Given)
    $cands = @()
    if ($Given) { $cands += $Given }
    foreach ($r in @('HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall','HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall','HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall')) {
        if (Test-Path $r) {
            Get-ChildItem $r -ErrorAction SilentlyContinue | ForEach-Object {
                $p = Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue
                if ($p.DisplayName -like '*Typora*' -and $p.'Inno Setup: App Path') { $cands += $p.'Inno Setup: App Path' }
            }
        }
    }
    $cands += @(
        'C:\application\Typora',
        (Join-Path $env:LOCALAPPDATA 'Programs\Typora'),
        (Join-Path $env:ProgramFiles 'Typora'),
        (Join-Path ${env:ProgramFiles(x86)} 'Typora')
    )
    foreach ($c in $cands) {
        if ($c -and (Test-Path (Join-Path $c 'resources\window.html'))) { return $c }
    }
    return $null
}

$dir = Find-Typora $args[0]
if (-not $dir) { Write-Host '[错误] 未找到 Typora 安装目录' -ForegroundColor Red; exit 1 }

$res     = Join-Path $dir 'resources'
$winHtml = Join-Path $res 'window.html'
$srcJs   = Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'quiet.js'
$dstJs   = Join-Path $res 'appsrc\window\quiet.js'
$backup  = Join-Path $res 'window.html.orig-quiet'
$tag     = '<script src="./appsrc/window/quiet.js"></script>'

Write-Host "Typora 目录: $dir" -ForegroundColor Cyan

Copy-Item $srcJs $dstJs -Force
Write-Host "[1/3] quiet.js 已投放: $dstJs" -ForegroundColor Green

$html = [System.IO.File]::ReadAllText($winHtml)
if ($html.Contains($tag)) {
    Write-Host '[2/3] window.html 已含注入点，跳过' -ForegroundColor Yellow
} else {
    if (-not (Test-Path $backup)) { Copy-Item $winHtml $backup -Force; Write-Host "      已备份原版: $backup" }
    $i = $html.LastIndexOf('</body>')
    if ($i -lt 0) { Write-Host '[错误] window.html 结构异常，未找到 </body>' -ForegroundColor Red; exit 1 }
    $html = $html.Substring(0, $i) + $tag + $html.Substring($i)
    [System.IO.File]::WriteAllText($winHtml, $html, (New-Object System.Text.UTF8Encoding($false)))
    Write-Host '[2/3] window.html 已注入 quiet.js' -ForegroundColor Green
}

$html2 = [System.IO.File]::ReadAllText($winHtml)
$ok = $html2.Contains($tag) -and (Test-Path $dstJs)
Write-Host ("[3/3] 校验: " + $(if ($ok) { '通过' } else { '失败' })) -ForegroundColor $(if ($ok) { 'Green' } else { 'Red' })
Write-Host ''
Write-Host '重启 Typora 后生效：左下角“未激活”消失，许可面板不再弹出。'
Write-Host '日志: %APPDATA%\Typora\quiet.log'
