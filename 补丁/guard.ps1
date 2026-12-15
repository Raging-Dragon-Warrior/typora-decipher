# Typora trial guard watcher (no admin required)
# 1) Keeps HKCU\Software\Typora\IDate equal to today so the trial never counts down.
# 2) Self-heals the UI quiet patch (window.html tag + appsrc\window\quiet.js) after a Typora upgrade.
# Nothing inside app.asar is modified -> the built-in asar integrity check stays green.

$ErrorActionPreference = 'SilentlyContinue'

$key      = 'HKCU:\Software\Typora'
$appDir   = Join-Path $env:APPDATA 'Typora'
$logFile  = Join-Path $appDir 'trialguard.log'
$selfDir  = Split-Path -Parent $MyInvocation.MyCommand.Path
$srcJs    = Join-Path $selfDir 'quiet.js'
$tag      = '<script src="./appsrc/window/quiet.js"></script>'

# ---- single instance ----
$mutex = New-Object System.Threading.Mutex($false, 'Local\TyporaTrialGuardWatcher')
if (-not $mutex.WaitOne(0)) { exit 0 }

$gbk = [System.Text.Encoding]::GetEncoding(936)

function Write-Log([string]$msg) {
    if (Test-Path $appDir) {
        $line = '[' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + '] ' + $msg + "`r`n"
        try { [System.IO.File]::AppendAllText($logFile, $line, $gbk) } catch {}
    }
}

function Sync-IDate {
    if (-not (Test-Path $key)) { return }
    $today = (Get-Date).ToString('M/d/yyyy')
    $cur = (Get-ItemProperty -Path $key -Name 'IDate' -ErrorAction SilentlyContinue).IDate
    if ($cur -ne $today) {
        Set-ItemProperty -Path $key -Name 'IDate' -Value $today -Type String
        Write-Log ('IDate ' + $cur + ' -> ' + $today)
    }
}

# Typora 还有第二份安装日期：%APPDATA%\Typora\profile.data（hex 编码的 JSON，字段 "_iD"）。
# 两份不一致时取更旧的日期作为 installDate，所以必须同时是当天，否则会掉 1 天。
# Typora 运行中会用自己的内存值覆盖 profile.data，故只在它未运行时改写。
function Sync-ProfileDate {
    $pf = Join-Path $appDir 'profile.data'
    if (-not (Test-Path $pf)) { return }
    if (Get-Process -Name Typora -ErrorAction SilentlyContinue) { return }
    try {
        $raw = [System.IO.File]::ReadAllText($pf, [System.Text.Encoding]::ASCII).Trim()
        if ($raw.Length -lt 4 -or ($raw.Length % 2) -ne 0) { return }
        $bytes = New-Object byte[] ($raw.Length / 2)
        for ($i = 0; $i -lt $bytes.Length; $i++) {
            $bytes[$i] = [Convert]::ToByte($raw.Substring($i * 2, 2), 16)
        }
        $json = [System.Text.Encoding]::UTF8.GetString($bytes)
        $m = [regex]::Match($json, '"_iD"\s*:\s*"([^"]*)"')
        if (-not $m.Success) { return }
        $cur = $m.Groups[1].Value
        $today = (Get-Date).ToString('M/d/yyyy')
        if ($cur -eq $today) { return }
        $json2 = $json.Remove($m.Groups[1].Index, $m.Groups[1].Length).Insert($m.Groups[1].Index, $today)
        $hex = -join ([System.Text.Encoding]::UTF8.GetBytes($json2) | ForEach-Object { $_.ToString('x2') })
        $tmp = $pf + '.guardtmp'
        [System.IO.File]::WriteAllText($tmp, $hex, [System.Text.Encoding]::ASCII)
        Move-Item -Path $tmp -Destination $pf -Force
        Write-Log ('profile._iD ' + $cur + ' -> ' + $today)
    } catch {
        Write-Log ('profile sync failed: ' + $_.Exception.Message)
    }
}

function Find-Typora {
    $cands = @()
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

function Repair-UIQuiet {
    $dir = Find-Typora
    if (-not $dir) { return }
    $res     = Join-Path $dir 'resources'
    $winHtml = Join-Path $res 'window.html'
    $dstJs   = Join-Path $res 'appsrc\window\quiet.js'

    if ((Test-Path $srcJs) -and (-not (Test-Path $dstJs))) {
        $parent = Split-Path -Parent $dstJs
        if (-not (Test-Path $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
        Copy-Item $srcJs $dstJs -Force
        Write-Log 'UI: quiet.js 已重新投放（疑似升级后被清除）'
    }

    $html = [System.IO.File]::ReadAllText($winHtml)
    if (-not $html.Contains($tag)) {
        $i = $html.LastIndexOf('</body>')
        if ($i -ge 0) {
            $new = $html.Substring(0, $i) + $tag + $html.Substring($i)
            [System.IO.File]::WriteAllText($winHtml, $new, (New-Object System.Text.UTF8Encoding($false)))
            Write-Log 'UI: window.html 注入点已恢复（疑似升级后被覆盖）'
        } else {
            Write-Log 'UI: window.html 结构异常，跳过注入'
        }
    }
}

# ---- Win32 窗口枚举：试用弹窗往往不是进程主窗口，必须按标题枚举顶层窗口 ----
$script:HasWin32 = $false
try {
    if (-not ('TyWin' -as [type])) {
        $src = @'
using System;
using System.Text;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public class TyWin {
    delegate bool EnumProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc cb, IntPtr lParam);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowTextW(IntPtr hWnd, StringBuilder sb, int max);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr hWnd);
    [DllImport("user32.dll")] static extern bool PostMessage(IntPtr hWnd, uint msg, IntPtr wp, IntPtr lp);

    public static List<string> ListVisible() {
        List<string> res = new List<string>();
        EnumWindows(delegate (IntPtr h, IntPtr l) {
            if (!IsWindowVisible(h)) return true;
            StringBuilder sb = new StringBuilder(512);
            GetWindowTextW(h, sb, 512);
            string t = sb.ToString();
            uint p;
            GetWindowThreadProcessId(h, out p);
            res.Add(h.ToInt64().ToString() + "\t" + p.ToString() + "\t" + t);
            return true;
        }, IntPtr.Zero);
        return res;
    }

    public static List<string> CloseTitled(string titlePart, int onlyPid) {
        List<string> res = new List<string>();
        EnumWindows(delegate (IntPtr h, IntPtr l) {
            if (!IsWindowVisible(h)) return true;
            StringBuilder sb = new StringBuilder(512);
            GetWindowTextW(h, sb, 512);
            string t = sb.ToString();
            uint p;
            GetWindowThreadProcessId(h, out p);
            if ((onlyPid <= 0 || p == (uint)onlyPid) && t.IndexOf(titlePart, StringComparison.OrdinalIgnoreCase) >= 0) {
                PostMessage(h, 0x0010, IntPtr.Zero, IntPtr.Zero);   // WM_CLOSE
                res.Add(h.ToInt64().ToString() + "\t" + p.ToString() + "\t" + t);
            }
            return true;
        }, IntPtr.Zero);
        return res;
    }
}
'@
        Add-Type -TypeDefinition $src -Language CSharp -ErrorAction Stop
    }
    $script:HasWin32 = $true
} catch {
    $script:HasWin32 = $false
    Write-Log ('Win32 helper unavailable: ' + $_.Exception.Message)
}

$script:lastClose = [datetime]::MinValue

function Close-LicenseWindow {
    # 试用弹窗是独立窗口（标题 License Info，页面 page-dist/license.html，受完整性校验保护不能改）。
    # 它常常不是进程主窗口，所以按窗口标题枚举所有顶层窗口，再 PostMessage(WM_CLOSE)。
    $pids = @(Get-Process -Name Typora -ErrorAction SilentlyContinue | ForEach-Object { $_.Id })

    if ($script:HasWin32) {
        foreach ($tp in $pids) {
            $hits = [TyWin]::CloseTitled('License Info', $tp)
            foreach ($h in $hits) {
                $parts = $h.Split("`t")
                $now = Get-Date
                if (($now - $script:lastClose).TotalMilliseconds -lt 800) { continue }  # 防抖，避免刷屏
                $script:lastClose = $now
                Write-Log ('UI: WM_CLOSE 试用弹窗 hwnd=' + $parts[0] + ' pid=' + $parts[1] + ' title=' + $parts[2])
            }
        }
        return
    }

    # 兜底：只能处理"弹窗即主窗口"的情况
    $procs = Get-Process -Name Typora -ErrorAction SilentlyContinue
    foreach ($p in $procs) {
        if ($p.MainWindowTitle -and $p.MainWindowTitle -like '*License Info*') {
            $ok = $p.CloseMainWindow()
            if ($ok) { Write-Log ('UI: CloseMainWindow 试用弹窗 (pid=' + $p.Id + ')') }
        }
    }
}

function Dump-TyporaWindows {
    if (-not $script:HasWin32) { return }
    $pids = @(Get-Process -Name Typora -ErrorAction SilentlyContinue | ForEach-Object { $_.Id })
    $all = [TyWin]::ListVisible()
    foreach ($line in $all) {
        $parts = $line.Split("`t")
        if ($pids -contains [int]$parts[1]) {
            Write-Log ('win: hwnd=' + $parts[0] + ' pid=' + $parts[1] + ' title=' + $parts[2])
        }
    }
}

Write-Log ('watcher started pid=' + $PID + ' win32=' + $script:HasWin32)
Sync-IDate
Sync-ProfileDate
Repair-UIQuiet
Close-LicenseWindow

$tick = 0
$script:wasTypora = $false
while ($true) {
    Start-Sleep -Milliseconds 300
    $tick++
    $alive = @(Get-Process -Name Typora -ErrorAction SilentlyContinue).Count -gt 0
    Close-LicenseWindow
    if ($script:wasTypora -and -not $alive) {
        # Typora 刚退出：立即把两份日期刷成当天，抢在用户下次双击之前
        Sync-IDate
        Sync-ProfileDate
    }
    $script:wasTypora = $alive
    if ($tick % 10 -eq 0) {   # 约每 3 秒兜底：Typora 未运行时保持 profile._iD = 当天
        Sync-ProfileDate
    }
    if ($tick % 50 -eq 0) {   # 约每 15 秒
        Sync-IDate
        Repair-UIQuiet
    }
    if ($tick % 500 -eq 0) {  # 约每 150 秒，记录一次 Typora 可见窗口清单便于排查
        Dump-TyporaWindows
    }
}
