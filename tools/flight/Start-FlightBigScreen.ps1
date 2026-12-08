# ============================================================================
# Flight 大屏联调启动器（地面站 + 固件 Host SIL）
# ============================================================================
#
# 一条命令完成「固件 SIL → UDP → Flight 大屏控制台」的联调：
#   1. 在固件仓库的 build/validation/sim/*/ 与 work/*/ 下挑选最新的 sil_flight.exe（或 -SilPath 指定）；
#   2. 以 Ground 场景在指定 UDP 端口启动 SIL（默认 14550，与 QGroundControl 默认 UDP 监听一致）；
#   3. 启动本仓库 Windows x64 Release 的地面站，并直接打开 Flight 大屏控制台。
#
# 退出：在大屏内按 Esc 回到飞行视图；关闭地面站窗口即结束。SIL 在脚本退出后仍保持运行，
#      可用 -StopSil / Get-Process sil_flight | Stop-Process 结束。
#
# 用法：
#   pwsh tools/flight/Start-FlightBigScreen.ps1
#   pwsh tools/flight/Start-FlightBigScreen.ps1 -UdpPort 14676 -Hover 0.62 -Scenario Ground
#   pwsh tools/flight/Start-FlightBigScreen.ps1 -SilPath D:\STM32Project\Flight\work\ground-sil-20261205\sil_flight.exe
#   pwsh tools/flight/Start-FlightBigScreen.ps1 -NoBigScreen        # 只连 SIL，回到普通飞行视图
#
[CmdletBinding()]
param(
    [string]$FlightRepo = 'D:\STM32Project\Flight',
    [string]$SilPath = '',
    [ValidateRange(0, 65535)][int]$UdpPort = 0,     # 0 = 自动取地面站已配置的 UDP 端口
    [ValidateRange(0.1, 0.95)][double]$Hover = 0.62,
    [ValidateSet('Ground', 'Land', 'Return', 'Mission')][string]$Scenario = 'Ground',
    [ValidateRange(350, 1000)][int]$StateTimeoutMs = 350,
    [switch]$NoBigScreen,
    [switch]$StopSil
)

$ErrorActionPreference = 'Stop'

$repo = $PSScriptRoot
while (-not (Test-Path -LiteralPath (Join-Path $repo 'CMakeLists.txt'))) {
    $parent = Split-Path $repo -Parent
    if (-not $parent) { throw 'Flight_GroundControl 仓库根目录未找到' }
    $repo = $parent
}

if ($StopSil) {
    Get-Process sil_flight -ErrorAction SilentlyContinue | Stop-Process -Force
    Write-Host '已停止 sil_flight'
    return
}

# ----------------------------------------------------------------- SIL 定位
if (-not $SilPath) {
    if (-not (Test-Path -LiteralPath $FlightRepo)) {
        throw "固件仓库不存在: $FlightRepo（可用 -FlightRepo 指定）"
    }
    # 固件仓库的 Host SIL 产物位置：旧构建脚本输出到 build/validation/sim/<name>/，
    # 当前工作区的联调构建输出到 work/<name>/。只按修改时间取最新，不递归更深的发布候选目录。
    $searchRoots = @('build/validation/sim', 'work')
    $candidates = $searchRoots |
        ForEach-Object { Get-ChildItem -Path (Join-Path $FlightRepo $_) -Directory -ErrorAction SilentlyContinue } |
        ForEach-Object { Join-Path $_.FullName 'sil_flight.exe' } |
        Where-Object { Test-Path -LiteralPath $_ } |
        ForEach-Object { Get-Item -LiteralPath $_ } |
        Sort-Object LastWriteTime -Descending
    if (-not $candidates) {
        throw "未找到 sil_flight.exe，请用 -SilPath 指定固件 Host SIL 可执行文件（固件仓库 build/validation/sim/<name>/ 或 work/<name>/ 下）"
    }
    $SilPath = $candidates[0].FullName
}
if (-not (Test-Path -LiteralPath $SilPath)) { throw "SIL 不存在: $SilPath" }

$qgcExe = Join-Path $repo 'build-win-release/Release/QGroundControl.exe'
if (-not (Test-Path -LiteralPath $qgcExe)) {
    throw "地面站未构建: $qgcExe（先执行 Windows x64 Release 构建）"
}

$qtRoot = Join-Path $repo '.qt/Qt/6.11.1/msvc2022_64'
$gstRoot = 'C:\gstreamer\1.0\msvc_x86_64'
if (-not (Test-Path -LiteralPath (Join-Path $qtRoot 'bin'))) { throw "Qt 运行库不存在: $qtRoot" }

# --------------------------------------------------- 解析地面站配置的 UDP 端口
function Resolve-QgcUdpPort {
    param([int]$Preferred = 0)
    if ($Preferred -gt 0) { return $Preferred }
    $settingsDir = Join-Path $env:APPDATA 'QGroundControl'
    $iniFiles = @()
    if (Test-Path -LiteralPath $settingsDir) {
        $iniFiles = Get-ChildItem -Path $settingsDir -Filter '*.ini' -File |
            Where-Object { $_.Name -notmatch 'unittest' } |
            Sort-Object LastWriteTime -Descending
    }
    foreach ($ini in $iniFiles) {
        $text = Get-Content -LiteralPath $ini.FullName -Raw -ErrorAction SilentlyContinue
        if (-not $text) { continue }
        $listen = [regex]::Match($text, '(?m)^udpListenPort\s*=\s*(\d+)')
        if ($listen.Success -and [int]$listen.Groups[1].Value -gt 0) {
            return [int]$listen.Groups[1].Value
        }
        $link = [regex]::Match($text, '(?m)^Link\d+\\port\s*=\s*(\d+)')
        if ($link.Success -and [int]$link.Groups[1].Value -gt 0) {
            return [int]$link.Groups[1].Value
        }
    }
    return 14550
}

$UdpPort = Resolve-QgcUdpPort -Preferred $UdpPort

$runDir = Join-Path $repo 'work/validation/current/bigscreen-live'
New-Item -ItemType Directory -Force -Path $runDir | Out-Null

# --------------------------------------------------------------- 启动 SIL
Get-Process sil_flight -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Milliseconds 400

Write-Host "SIL : $SilPath $Hover $Scenario $StateTimeoutMs :$UdpPort"
$sil = Start-Process -FilePath $SilPath `
    -ArgumentList @('0', "$Hover", $Scenario, "$StateTimeoutMs", "$UdpPort") `
    -WorkingDirectory $runDir -WindowStyle Hidden -PassThru `
    -RedirectStandardOutput (Join-Path $runDir 'sil.out.log') `
    -RedirectStandardError (Join-Path $runDir 'sil.err.log')
Start-Sleep -Seconds 2
if ($sil.HasExited) { throw "SIL 启动失败，见 $runDir\sil.err.log" }

# --------------------------------------------------------------- 启动地面站
$env:QT_ROOT_DIR = $qtRoot
$env:GSTREAMER_1_0_ROOT_MSVC_X86_64 = $gstRoot
$env:GSTREAMER_1_0_ROOT_X86_64 = $gstRoot
$env:PATH = (Join-Path $qtRoot 'bin') + ';' + (Join-Path $gstRoot 'bin') + ';' + $env:PATH

$arguments = @('--allow-multiple')
if (-not $NoBigScreen) { $arguments += '--bigscreen-show' }

Write-Host "QGC : $qgcExe $($arguments -join ' ')"
$qgc = Start-Process -FilePath $qgcExe -ArgumentList $arguments `
    -WorkingDirectory (Split-Path $qgcExe) -PassThru `
    -Environment @{ FLIGHT_SIL_UDP_PORT = [string]$UdpPort } `
    -RedirectStandardOutput (Join-Path $runDir 'qgc.out.log') `
    -RedirectStandardError (Join-Path $runDir 'qgc.err.log')

$deadline = (Get-Date).AddSeconds(60)
do {
    Start-Sleep -Milliseconds 500
    $qgc.Refresh()
} while ($qgc.MainWindowHandle -eq [IntPtr]::Zero -and (Get-Date) -lt $deadline -and -not $qgc.HasExited)
if ($qgc.HasExited) { throw "地面站启动失败，见 $runDir\qgc.err.log" }

Add-Type @'
using System;
using System.Runtime.InteropServices;
public class FlightBigScreenWindow {
  [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr v);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
}
'@
[void][FlightBigScreenWindow]::SetProcessDpiAwarenessContext([IntPtr](-4))
[void][FlightBigScreenWindow]::ShowWindow($qgc.MainWindowHandle, 3)
Start-Sleep -Milliseconds 700
[void][FlightBigScreenWindow]::SetForegroundWindow($qgc.MainWindowHandle)

Write-Host ""
Write-Host "已启动：SIL=$($sil.Id)  QGC=$($qgc.Id)  UDP=$UdpPort"
Write-Host "大屏内按 Esc 返回飞行视图；日志目录: $runDir"
