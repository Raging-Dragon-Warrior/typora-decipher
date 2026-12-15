# 还原“界面静默”补丁：去掉 window.html 的注入标签并删除 quiet.js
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
$dstJs   = Join-Path $res 'appsrc\window\quiet.js'
$backup  = Join-Path $res 'window.html.orig-quiet'
$tag     = '<script src="./appsrc/window/quiet.js"></script>'

Write-Host "Typora 目录: $dir" -ForegroundColor Cyan

Get-Process -Name Typora -ErrorAction SilentlyContinue | Stop-Process -Force -Confirm:$false
Start-Sleep -Milliseconds 800

if (Test-Path $backup) {
    Copy-Item $backup $winHtml -Force
    Write-Host '[1/2] window.html 已用原版备份覆盖' -ForegroundColor Green
} else {
    $html = [System.IO.File]::ReadAllText($winHtml)
    if ($html.Contains($tag)) {
        $html = $html.Replace($tag, '')
        [System.IO.File]::WriteAllText($winHtml, $html, (New-Object System.Text.UTF8Encoding($false)))
        Write-Host '[1/2] window.html 已移除注入标签' -ForegroundColor Green
    } else {
        Write-Host '[1/2] window.html 本来就干净，跳过' -ForegroundColor Yellow
    }
}

if (Test-Path $dstJs) {
    Remove-Item $dstJs -Force
    Write-Host '[2/2] quiet.js 已删除' -ForegroundColor Green
} else {
    Write-Host '[2/2] quiet.js 不存在，跳过' -ForegroundColor Yellow
}

$clean = -not ([System.IO.File]::ReadAllText($winHtml).Contains($tag)) -and -not (Test-Path $dstJs)
Write-Host ('校验: ' + $(if ($clean) { '已还原为原版界面（未激活角标与许可弹窗会重新出现）' } else { '还原失败' })) -ForegroundColor $(if ($clean) { 'Green' } else { 'Red' })
