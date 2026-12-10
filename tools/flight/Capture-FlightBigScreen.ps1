# ============================================================================
# Flight 大屏「固件联调截图」采集器
# ============================================================================
#
# 一条命令拉通：固件 Host SIL（自带 FCU_* 遥测）→ UDP → 地面站大屏，
# 并按 1672x941 设计画布自动截取全部 9 张页面 PNG，用于数据打通复核。
#
# 用法（本仓库根目录）：
#   pwsh tools/flight/Capture-FlightBigScreen.ps1
#   pwsh tools/flight/Capture-FlightBigScreen.ps1 -UdpPort 14676 -OutDir work/validation/current/bigscreen-live
#   pwsh tools/flight/Capture-FlightBigScreen.ps1 -Viewport 1440x900   # 16:10 整屏填充回归
#   pwsh tools/flight/Capture-FlightBigScreen.ps1 -SilPath D:\STM32Project\Flight\work\ground-sil-20261205\telemetry-build\sil_flight.exe
#
# 前置：地面站已按 Windows x64 MSVC Release 构建（build-win-release/Release/QGroundControl.exe），
#       固件 SIL 已构建（sil_flight.exe）。
# 说明：--bigscreen-capture 为 QGCCommandLineParser 登记的本地钩子，正常运行无副作用。
#
[CmdletBinding()]
param(
    [string]$FlightRepo = 'D:\STM32Project\Flight',
    [string]$SilPath = '',
    [ValidateRange(1, 65535)][int]$UdpPort = 14676,
    [string]$OutDir = '',
    # 可选：按指定逻辑视口渲染整屏（含窗口背景），例如 1440x900 / 1920x1080。
    # 不指定时按 1672x941 设计画布 1:1 渲染。
    [ValidatePattern('^\d+x\d+$')][string]$Viewport = '',
    [ValidateRange(30, 600)][int]$TimeoutSeconds = 180
)

$ErrorActionPreference = 'Stop'

$repo = $PSScriptRoot
while (-not (Test-Path -LiteralPath (Join-Path $repo 'CMakeLists.txt'))) {
    $parent = Split-Path $repo -Parent
    if (-not $parent) { throw 'Flight_GroundControl 仓库根目录未找到' }
    $repo = $parent
}

if (-not $OutDir) {
    $OutDir = Join-Path $repo 'work/validation/current/bigscreen-live'
}
$OutDir = [IO.Path]::GetFullPath($OutDir)
$shotsDir = Join-Path $OutDir 'shots'
New-Item -ItemType Directory -Force -Path $shotsDir | Out-Null
Get-ChildItem $shotsDir -Filter '*.png' -ErrorAction SilentlyContinue | Remove-Item -Force

if (-not $SilPath) {
    $candidates = @(
        @(Join-Path $FlightRepo 'work/ground-sil-20261205/telemetry-build/sil_flight.exe') |
            Where-Object { Test-Path -LiteralPath $_ }
    )
    if ($candidates.Count -eq 0) {
        throw "未找到 sil_flight.exe，请用 -SilPath 指定固件 Host SIL"
    }
    $SilPath = $candidates[0]
}

$qgcExe = Join-Path $repo 'build-win-release/Release/QGroundControl.exe'
if (-not (Test-Path -LiteralPath $qgcExe)) {
    throw "地面站未构建: $qgcExe"
}

$environmentHelper = Join-Path $repo 'work/validation/current/Initialize-BuildEnvironment.ps1'
if (Test-Path -LiteralPath $environmentHelper) {
    . $environmentHelper | Out-Null
} else {
    $qtRoot = Join-Path $repo '.qt/Qt/6.11.1/msvc2022_64'
    $gstRoot = 'C:\gstreamer\1.0\msvc_x86_64'
    $env:QT_ROOT_DIR = $qtRoot
    $env:GSTREAMER_1_0_ROOT_MSVC_X86_64 = $gstRoot
    $env:GSTREAMER_1_0_ROOT_X86_64 = $gstRoot
    $env:PATH = (Join-Path $qtRoot 'bin') + ';' + (Join-Path $gstRoot 'bin') + ';' + $env:PATH
}

Get-Process sil_flight, QGroundControl -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Milliseconds 600

$sil = Start-Process -FilePath $SilPath -ArgumentList @('0', '0.62', 'Ground', '350', "$UdpPort") `
    -WorkingDirectory $OutDir -WindowStyle Hidden -PassThru `
    -RedirectStandardOutput (Join-Path $OutDir 'sil.out.log') `
    -RedirectStandardError (Join-Path $OutDir 'sil.err.log')
Start-Sleep -Seconds 2
if ($sil.HasExited) { throw "SIL 启动失败，见 $OutDir\sil.err.log" }

$env:FLIGHT_SIL_UDP_PORT = "$UdpPort"
$qgcArgs = @('--allow-multiple', '--bigscreen-capture', $shotsDir)
if ($Viewport) {
    $qgcArgs += @('--bigscreen-capture-viewport', $Viewport)
}
$qgc = Start-Process -FilePath $qgcExe -ArgumentList $qgcArgs `
    -WorkingDirectory (Split-Path $qgcExe) -PassThru `
    -RedirectStandardOutput (Join-Path $OutDir 'qgc.out.log') `
    -RedirectStandardError (Join-Path $OutDir 'qgc.err.log')

$expectedCount = 9
$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
while (-not $qgc.HasExited -and (Get-Date) -lt $deadline) {
    Start-Sleep -Milliseconds 500
    if ((Get-ChildItem $shotsDir -File -ErrorAction SilentlyContinue).Count -ge $expectedCount) {
        Start-Sleep -Seconds 2
        break
    }
}
if (-not $qgc.HasExited) { $qgc.Kill() }
Get-Process sil_flight -ErrorAction SilentlyContinue | Stop-Process -Force

$captured = Get-ChildItem $shotsDir -File -ErrorAction SilentlyContinue | Sort-Object Name
$captured | Select-Object Name, Length
if ($captured.Count -ne $expectedCount) {
    throw "截取到 $($captured.Count) 张页面（期望 $expectedCount 张），见 $OutDir\qgc.err.log"
}
Write-Host "已截取 $($captured.Count) 页：$shotsDir"
