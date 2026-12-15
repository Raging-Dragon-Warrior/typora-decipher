# Typora 永久试用补丁 - 一键安装
# 流程：定位/安装 Typora -> 写入界面静默补丁 -> 安装后台守护 -> 启动 Typora
param([switch]$NoLaunch)

$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Split-Path -Parent $here
$setupExe = Join-Path $root 'typora-setup-x64.exe'
$tag = '<script src="./appsrc/window/quiet.js"></script>'

function Find-Typora {
    param([string]$Given)
    $cands = @()
    if ($Given) { $cands += $Given }
    foreach ($r in @('HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall',
                     'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall',
                     'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall')) {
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

Write-Host ''
Write-Host '=======================================================' -ForegroundColor Cyan
Write-Host '   Typora 永久试用补丁 - 一键安装' -ForegroundColor Cyan
Write-Host '=======================================================' -ForegroundColor Cyan
Write-Host ''

# ---------- 1. 定位 Typora；没装就先跑安装包 ----------
$dir = Find-Typora
if (-not $dir) {
    Write-Host '[1/4] 未检测到 Typora，准备运行安装包...' -ForegroundColor Yellow
    if (-not (Test-Path $setupExe)) {
        Write-Host "[错误] 找不到安装包: $setupExe" -ForegroundColor Red
        Write-Host '       请把 typora-setup-x64.exe 放在“补丁”文件夹的上一级目录。' -ForegroundColor Red
        exit 1
    }
    Write-Host '       安装窗口弹出后请按提示完成安装（默认路径即可）。' -ForegroundColor Yellow
    Start-Process -FilePath $setupExe -Wait
    $dir = Find-Typora
    if (-not $dir) {
        Write-Host '[错误] 安装结束后仍未找到 Typora。请先手动打开一次 Typora，确认能正常启动，再重新双击本脚本。' -ForegroundColor Red
        exit 1
    }
}
Write-Host "[1/4] Typora 目录: $dir" -ForegroundColor Green

# 关闭正在运行的 Typora，避免文件被占用
Get-Process -Name Typora -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Milliseconds 600

# ---------- 2. 写入界面静默补丁（只改松散文件，不碰 app.asar） ----------
Write-Host ''
& (Join-Path $here 'apply_quiet.ps1') $dir
if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) {
    Write-Host '[错误] 界面静默补丁写入失败。' -ForegroundColor Red
    exit 1
}
$winHtml = Join-Path $dir 'resources\window.html'
$dstJs   = Join-Path $dir 'resources\appsrc\window\quiet.js'
$ok = (Test-Path $dstJs) -and ([System.IO.File]::ReadAllText($winHtml).Contains($tag))
if (-not $ok) {
    Write-Host '[错误] 界面静默补丁校验失败（window.html 注入点或 quiet.js 缺失）。' -ForegroundColor Red
    exit 1
}
Write-Host '[2/4] 界面静默补丁校验通过' -ForegroundColor Green

# ---------- 3. 安装后台守护（开机自启 + 自愈） ----------
Write-Host ''
& (Join-Path $here 'install_guard.ps1')
$guardPs = Join-Path $env:LOCALAPPDATA 'TyporaTrialGuard\guard.ps1'
if (-not (Test-Path $guardPs)) {
    Write-Host '[错误] 守护安装失败。' -ForegroundColor Red
    exit 1
}
$running = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
             Where-Object { $_.CommandLine -like '*TyporaTrialGuard*guard.ps1*' })
if ($running.Count -lt 1) {
    Write-Host '[错误] 守护进程未存活，请重新运行本脚本。' -ForegroundColor Red
    exit 1
}
Write-Host '[3/4] 后台守护运行中' -ForegroundColor Green

# ---------- 4. 启动 Typora ----------
if ($NoLaunch) {
    Write-Host '[4/4] 已跳过启动 Typora（-NoLaunch）' -ForegroundColor Yellow
} else {
    $exe = Join-Path $dir 'Typora.exe'
    if (Test-Path $exe) {
        # WMI 拉起，脱离当前控制台进程，关闭本窗口不影响 Typora
        ([wmiclass]'Win32_Process').Create('"' + $exe + '"') | Out-Null
        Write-Host '[4/4] 已启动 Typora' -ForegroundColor Green
        Write-Host '      首次启动若闪出试用弹窗，守护会在 1 秒内自动关闭；左下角“未激活”也不会显示。' -ForegroundColor Yellow
    } else {
        Write-Host "[提示] 未找到 $exe，请手动双击桌面图标启动 Typora。" -ForegroundColor Yellow
    }
}

Write-Host ''
Write-Host '=======================================================' -ForegroundColor Cyan
Write-Host ' [完成] 以后直接双击 Typora 图标使用即可，无需再运行本脚本。' -ForegroundColor Green
Write-Host ' 日志: %APPDATA%\Typora\trialguard.log / quiet.log' -ForegroundColor Gray
Write-Host '=======================================================' -ForegroundColor Cyan
Write-Host ''
