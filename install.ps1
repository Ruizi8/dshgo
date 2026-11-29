#Requires -Version 5.1
<#
.SYNOPSIS
    DSH Go ipa 安装器（Windows 全自动）。

.DESCRIPTION
    依次尝试三条安装通道，谁可用就用谁：
      1) pymobiledevice3  (pip 安装，纯 Python)
      2) ideviceinstaller (libimobiledevice 的 CLI)
      3) Sideloadly CLI   (可用 Apple ID 签未签名 ipa)

    前置条件（脚本会检查并给出安装命令）：
      * Apple Mobile Device Support（装 Apple Devices 或 iTunes 即带）
      * 手机已 USB 连接并在手机上点过「信任此电脑」
      * ipa 已签名；未签名请走 Sideloadly 通道

.PARAMETER Ipa
    ipa 文件路径。不给则自动在 build/、下载、桌面里找最新的 .ipa。

.PARAMETER AppleId
    可选。给了就走 Sideloadly 签名安装（用于未签名 ipa）。

.EXAMPLE
    .\install.ps1 -CheckOnly
    .\install.ps1 -Ipa .\build\DSHGo-signed.ipa
    .\install.ps1 -Ipa .\build\DSHGo-unsigned.ipa -AppleId me@example.com
#>
param(
    [string]$Ipa = "",
    [string]$AppleId = "",
    [switch]$CheckOnly
)

$ErrorActionPreference = "Continue"

function Say  { param($t) Write-Host $t }
function Ok   { param($t) Write-Host ("  [OK]   " + $t) -ForegroundColor Green }
function Warn { param($t) Write-Host ("  [!!]   " + $t) -ForegroundColor Yellow }
function Bad  { param($t) Write-Host ("  [XX]   " + $t) -ForegroundColor Red }

Say "=============================================="
Say " DSH Go ipa 安装器 (Windows)"
Say "=============================================="

# ---------- 1. 找 ipa ----------
Say ""
Say "[1/5] 定位 ipa"
if (-not $Ipa) {
    $dirs = @(
        (Join-Path $PSScriptRoot "build"),
        $PSScriptRoot,
        (Join-Path $env:USERPROFILE "Downloads"),
        (Join-Path $env:USERPROFILE "Desktop")
    )
    $found = @()
    foreach ($d in $dirs) {
        if (Test-Path -LiteralPath $d) {
            $found += Get-ChildItem -LiteralPath $d -Filter *.ipa -File -ErrorAction SilentlyContinue
        }
    }
    $found = $found | Sort-Object LastWriteTime -Descending
    if ($found.Count -gt 0) { $Ipa = $found[0].FullName }
}

if (-not $Ipa -or -not (Test-Path -LiteralPath $Ipa)) {
    Bad "没找到 ipa，用 -Ipa 指定文件路径。"
    Say "     先出一个 ipa："
    Say "       * 没有 Mac 用仓库里的 .github/workflows/build-ipa.yml（Actions 出包）"
    Say "       * 有 Mac 就 ./build.sh"
    exit 2
}

$ipaItem = Get-Item -LiteralPath $Ipa
Ok (("{0}  ({1:N1} MB)" -f $ipaItem.Name, ($ipaItem.Length / 1MB)))

# 粗判签名：看 Payload 里有没有 _CodeSignature/CodeResources
$isSigned = $false
try {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [System.IO.Compression.ZipFile]::OpenRead($Ipa)
    foreach ($e in $zip.Entries) {
        if ($e.FullName -like "*_CodeSignature/CodeResources") { $isSigned = $true; break }
    }
    $zip.Dispose()
} catch {
    Warn "读 ipa 失败（不是 zip？）：$($_.Exception.Message)"
}
if ($isSigned) { Ok "检测到 _CodeSignature，视为已签名" }
else { Warn "未检测到签名，需要 Sideloadly 通道（-AppleId）" }

# ---------- 2. 驱动 ----------
Say ""
Say "[2/5] 检查 Apple 设备驱动"
$svc = Get-Service -Name "Apple Mobile Device Service" -ErrorAction SilentlyContinue
if ($svc) {
    Ok ("Apple Mobile Device Service: " + $svc.Status)
} else {
    Bad "没装 Apple Mobile Device Support"
    Say "     装一个（任选）："
    Say "       winget install --id Apple.AppleDevices"
    Say "       winget install --id Apple.iTunes"
    Say "     装完插线，手机上点「信任」。"
    if ($CheckOnly) { exit 3 }
}

# ---------- 3. 设备 ----------
Say ""
Say "[3/5] 检测设备"
$py = $null
foreach ($cand in @("python", "py")) {
    $c = Get-Command $cand -ErrorAction SilentlyContinue
    if ($c) { $py = $c.Source; break }
}

$sawDevice = $false
if ($py) {
    $out = & $py -m pymobiledevice3 usbmux list 2>&1 | Out-String
    if ($out -match "UniqueDeviceID" -or $out -match "SerialNumber") {
        $sawDevice = $true
        Ok "pymobiledevice3 看到设备"
    } else {
        Warn "pymobiledevice3 没看到设备（没插线 / 没信任 / 缺驱动）"
    }
} else {
    Warn "没有 python，跳过 pymobiledevice3 探测"
}

if (-not $sawDevice) {
    $usb = @(Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue |
             Where-Object { $_.InstanceId -match "VID_05AC" })
    if ($usb.Count -gt 0) { Ok ("USB 上发现 Apple 设备: " + $usb.Count + " 个") }
    else { Bad "USB 上没有 Apple 设备：插线并在手机上点「信任」" }
}

if ($CheckOnly) { Say ""; Say "(-CheckOnly 到此为止)"; exit 0 }

# ---------- 4. 安装 ----------
Say ""
Say "[4/5] 安装"
$done = $false

if ((-not $done) -and $isSigned -and $py) {
    Say "  尝试 pymobiledevice3 ..."
    $r = & $py -m pymobiledevice3 apps install $Ipa 2>&1 | Out-String
    if ($LASTEXITCODE -eq 0) {
        Ok "pymobiledevice3 安装成功"
        $done = $true
    } else {
        $first = ($r -split "`n" | Where-Object { $_.Trim() } | Select-Object -First 2) -join " / "
        Warn ("pymobiledevice3 失败: " + $first)
    }
}

if (-not $done) {
    $ii = Get-Command ideviceinstaller -ErrorAction SilentlyContinue
    if ($ii) {
        Say "  尝试 ideviceinstaller ..."
        $r = & $ii.Source -i $Ipa 2>&1 | Out-String
        if ($LASTEXITCODE -eq 0) { Ok "ideviceinstaller 安装成功"; $done = $true }
        else { Warn ("ideviceinstaller 失败: " + (($r -split "`n" | Select-Object -First 2) -join " / ")) }
    }
}

if (-not $done) {
    $slCandidates = @(
        (Join-Path $env:ProgramFiles "Sideloadly\sideloadly.exe"),
        (Join-Path ${env:ProgramFiles(x86)} "Sideloadly\sideloadly.exe"),
        (Join-Path $env:LOCALAPPDATA "Programs\Sideloadly\sideloadly.exe")
    )
    $sl = $null
    foreach ($p in $slCandidates) {
        if ($p -and (Test-Path -LiteralPath $p)) { $sl = $p; break }
    }
    if ($sl) {
        if (-not $AppleId) {
            Warn "找到 Sideloadly，但没给 -AppleId，无法自动签名"
            Say "     手动：把 ipa 拖进 Sideloadly，填 Apple ID，点 Start"
        } else {
            Say "  尝试 Sideloadly CLI ..."
            $slArgs = @("-i", $Ipa, "--appleid", $AppleId, "--autostart")
            Start-Process -FilePath $sl -ArgumentList $slArgs -Wait
            $done = $true
            Ok "Sideloadly 已执行（手机上出现图标即成功）"
        }
    } else {
        Warn "没找到 Sideloadly"
    }
}

# ---------- 5. 结论 ----------
Say ""
Say "[5/5] 结果"
if ($done) {
    Ok "安装流程完成"
    Say "     手机提示「不受信任的开发者」时："
    Say "       设置 - 通用 - VPN与设备管理 - 点你的 Apple ID - 信任"
} else {
    Bad "三条通道都没成功"
    Say "     最稳：装 Sideloadly (https://sideloadly.io/)，拖入 ipa，填 Apple ID，点 Start。"
    Say "     免费账号 7 天过期；长期用装 AltStore 自动续签，或 TrollStore 永久。"
    exit 4
}
