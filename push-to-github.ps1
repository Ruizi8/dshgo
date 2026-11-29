#Requires -Version 5.1
<#
.SYNOPSIS
    一条命令出 ipa：建仓库 → 推送 → 等 Actions → 下载 ipa。

.DESCRIPTION
    只做三件事，全部走 GitHub 官方 API：
      1. 用 token 创建（或复用）仓库
      2. git push 触发 build-ipa 流水线
      3. 轮询跑完，把 Artifacts 里的 ipa 下载到 build\

    需要 token 权限：repo + workflow（classic PAT 勾这两项即可）。
    用完可以立刻在 GitHub 上撤销。

.PARAMETER Token
    GitHub Personal Access Token。

.PARAMETER Repo
    仓库名，默认 dshgo。

.PARAMETER Private
    建成私有仓库（默认 public）。

.EXAMPLE
    .\push-to-github.ps1 -Token ghp_xxxxxxxx
    .\push-to-github.ps1 -Token ghp_xxxxxxxx -Repo mydshgo -Private
#>
param(
    [Parameter(Mandatory = $true)][string]$Token,
    [string]$Repo = "dshgo",
    [switch]$Private
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

function Say  { param($t) Write-Host $t }
function Ok   { param($t) Write-Host ("  [OK]   " + $t) -ForegroundColor Green }
function Warn { param($t) Write-Host ("  [!!]   " + $t) -ForegroundColor Yellow }
function Bad  { param($t) Write-Host ("  [XX]   " + $t) -ForegroundColor Red; exit 1 }

$headers = @{
    Authorization = "token $Token"
    "User-Agent"  = "dshgo-build"
    Accept        = "application/vnd.github+json"
}

$root = $PSScriptRoot
if (-not $root) { $root = (Get-Location).Path }
Say "工作目录: $root"
if (-not (Test-Path (Join-Path $root "Package.swift"))) {
    Bad "这里不是 dshgo 仓库根目录（找不到 Package.swift）"
}

# ---------- 1. 验证 token ----------
Say ""
Say "[1/5] 验证 token"
try {
    $me = Invoke-RestMethod -Uri "https://api.github.com/user" -Headers $headers
} catch {
    Bad "token 无效或没网: $($_.Exception.Message)"
}
$login = $me.login
Ok "已登录: $login"

# ---------- 2. 创建或复用仓库 ----------
Say ""
Say "[2/5] 准备仓库 $login/$Repo"
$repoFull = "$login/$Repo"
$exists = $false
try {
    $r = Invoke-RestMethod -Uri "https://api.github.com/repos/$repoFull" -Headers $headers
    $exists = $true
    Ok "仓库已存在"
} catch {
    $exists = $false
}

if (-not $exists) {
    $body = @{
        name        = $Repo
        private     = [bool]$Private
        description = "DSH Go - on-device iOS agent"
        auto_init   = $false
    } | ConvertTo-Json
    try {
        $r = Invoke-RestMethod -Uri "https://api.github.com/user/repos" -Headers $headers `
                               -Method Post -Body $body -ContentType "application/json"
        Ok "已创建: $($r.html_url)"
    } catch {
        Bad "创建仓库失败: $($_.Exception.Message)"
    }
} else {
    Ok "复用已有仓库: $($r.html_url)"
}

# ---------- 3. 推送 ----------
Say ""
Say "[3/5] 推送代码"
Push-Location $root
try {
    if (-not (Test-Path ".git")) {
        git init -q | Out-Null
        Ok "git init"
    }
    git -c user.name="dshgo" -c user.email="dshgo@local" add -A | Out-Null
    $dirty = (git status --porcelain)
    if ($dirty) {
        git -c user.name="dshgo" -c user.email="dshgo@local" commit -q -m "update" | Out-Null
        Ok "已提交改动"
    }
    git branch -M main 2>&1 | Out-Null

    $remote = "https://x-access-token:$Token@github.com/$repoFull.git"
    $cur = (git remote 2>$null)
    if ($cur -match "origin") { git remote set-url origin $remote | Out-Null }
    else { git remote add origin $remote | Out-Null }

    $out = git push -u origin main --force 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) {
        Bad "push 失败: $out"
    }
    $sha = (git rev-parse HEAD).Trim()
    Ok "已推送 commit $($sha.Substring(0,7))"
} finally {
    Pop-Location
}

# ---------- 4. 等 Actions ----------
Say ""
Say "[4/5] 等 GitHub Actions 跑完（通常 4-6 分钟）"
$runId = $null
$deadline = (Get-Date).AddMinutes(20)
while ((Get-Date) -lt $deadline) {
    Start-Sleep -Seconds 12
    try {
        $runs = Invoke-RestMethod -Uri "https://api.github.com/repos/$repoFull/actions/runs?per_page=5" -Headers $headers
    } catch {
        Warn "查询失败，重试: $($_.Exception.Message)"
        continue
    }
    $run = $runs.workflow_runs | Where-Object { $_.head_sha -eq $sha } | Select-Object -First 1
    if (-not $run) {
        Say "  ... 还没出现运行记录"
        continue
    }
    $runId = $run.id
    Say ("  ... 状态: {0} / {1}" -f $run.status, $run.conclusion)
    if ($run.status -eq "completed") {
        if ($run.conclusion -eq "success") { Ok "流水线成功"; break }
        Bad "流水线失败（$($run.conclusion)），日志: $($run.html_url)"
    }
}
if (-not $runId) { Bad "20 分钟内没等到运行记录" }

# ---------- 5. 下载产物 ----------
Say ""
Say "[5/5] 下载 ipa"
$arts = Invoke-RestMethod -Uri "https://api.github.com/repos/$repoFull/actions/runs/$runId/artifacts" -Headers $headers
if (-not $arts.artifacts -or $arts.artifacts.Count -eq 0) {
    Bad "没有产物，可能流水线里没有上传步骤"
}

$outDir = Join-Path $root "build"
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
$found = @()

foreach ($a in $arts.artifacts) {
    $zipPath = Join-Path $outDir ($a.name + ".zip")
    Say ("  下载 " + $a.name + " (" + [math]::Round($a.size_in_bytes / 1KB) + " KB)")
    try {
        Invoke-WebRequest -Uri $a.archive_download_url -Headers $headers -OutFile $zipPath
    } catch {
        Warn "下载失败: $($_.Exception.Message)"
        continue
    }
    $exDir = Join-Path $outDir $a.name
    if (Test-Path $exDir) { Remove-Item $exDir -Recurse -Force }
    Expand-Archive -LiteralPath $zipPath -DestinationPath $exDir -Force
    Get-ChildItem $exDir -Filter *.ipa -Recurse | ForEach-Object {
        $dst = Join-Path $outDir $_.Name
        Copy-Item $_.FullName $dst -Force
        $found += $dst
        Ok ("ipa: " + $dst)
    }
}

Say ""
if ($found.Count -eq 0) {
    Bad "没找到 ipa"
}
Say "=============================================="
Say " 完成，共 $($found.Count) 个 ipa"
Say "=============================================="
foreach ($f in $found) {
    Say ("  " + $f + "   " + [math]::Round((Get-Item $f).Length / 1MB, 2) + " MB")
}
Say ""
Say "下一步："
Say "  TrollStore 用户  → 把 DSHGo-trollstore.ipa 传到手机，共享给 TrollStore"
Say "  自签用户        → .\install.ps1 -Ipa .\build\DSHGo-unsigned.ipa -AppleId 你@邮箱"
