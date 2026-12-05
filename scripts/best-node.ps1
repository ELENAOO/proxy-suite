<#
.SYNOPSIS
  Clash Verge Rev 当前网络环境「真速实测 & 最优节点推荐/自动切换」工具 (Windows)

.DESCRIPTION
  连接本机正在运行的 Clash Verge Rev (Mihomo 内核 Named Pipe)，针对当前所在网络环境（家庭宽带/公司/热点/5G）：
  1. 先对策略组内所有真实节点并发/依次测延迟 (ms)，自动过滤超时不可用节点；
  2. 再对存活节点进行轻量真实下载测速（默认 8MB / 单节点限时 5 秒），算出真实单线程速度 (Mbps & MB/s)；
  3. 打印当前网络实测排行榜，明确告诉你哪个节点最好用，并支持一键（或 -AutoSwitch 自动）切换过去。

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\scripts\best-node.ps1
  powershell -ExecutionPolicy Bypass -File .\scripts\best-node.ps1 -AutoSwitch
  powershell -ExecutionPolicy Bypass -File .\scripts\best-node.ps1 -Bytes 12000000 -MaxSeconds 6 -AutoSwitch
#>
param(
  [string]$GroupName = "🚀 节点选择",
  [string]$AiGroupName = "🤖 AI 专用",
  [int]$Bytes = 10000000,
  [int]$MaxSeconds = 6,
  [switch]$AutoSwitch,
  [switch]$NoPrompt
)

$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

function Find-MihomoPipe {
  $pipes = [System.IO.Directory]::GetFiles("\\.\pipe\") | Where-Object { $_ -like "*verge-mihomo*" }
  if (-not $pipes -or $pipes.Count -eq 0) {
    throw "未检测到运行中的 Clash Verge Rev (Mihomo) 管道，请先启动 Clash Verge Rev。"
  }
  $prod = $pipes | Where-Object { $_ -like "*verge-mihomo-production-*" } | Select-Object -First 1
  if ($prod) { return ($prod -replace '^\\\\\.\\pipe\\', '') }
  return (($pipes | Select-Object -First 1) -replace '^\\\\\.\\pipe\\', '')
}

function Invoke-MihomoPipe {
  param(
    [string]$PipeName,
    [string]$Method = "GET",
    [string]$Path = "/proxies",
    [string]$Body = ""
  )
  $client = New-Object System.IO.Pipes.NamedPipeClientStream(".", $PipeName, [System.IO.Pipes.PipeDirection]::InOut)
  try {
    $client.Connect(3000)
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    $bodyBytes = if ($Body) { $utf8.GetBytes($Body) } else { @() }
    $req = "${Method} ${Path} HTTP/1.0`r`nHost: localhost`r`n"
    if ($bodyBytes.Length -gt 0) {
      $req += "Content-Type: application/json; charset=utf-8`r`nContent-Length: $($bodyBytes.Length)`r`n"
    }
    $req += "Connection: close`r`n`r`n"
    $headerBytes = $utf8.GetBytes($req)
    $client.Write($headerBytes, 0, $headerBytes.Length)
    if ($bodyBytes.Length -gt 0) {
      $client.Write($bodyBytes, 0, $bodyBytes.Length)
    }
    $client.Flush()

    $ms = New-Object System.IO.MemoryStream
    $buf = New-Object byte[] 8192
    while (($read = $client.Read($buf, 0, $buf.Length)) -gt 0) {
      $ms.Write($buf, 0, $read)
    }
    $raw = $utf8.GetString($ms.ToArray())
    $sepIdx = $raw.IndexOf("`r`n`r`n")
    if ($sepIdx -lt 0) { return @{ Status = 0; Body = $raw } }
    $headerText = $raw.Substring(0, $sepIdx)
    $respBody = $raw.Substring($sepIdx + 4)
    $statusLine = ($headerText -split "`r`n")[0]
    $statusCode = 0
    if ($statusLine -match 'HTTP/\S+\s+(\d+)') { $statusCode = [int]$Matches[1] }
    return @{ Status = $statusCode; Body = $respBody }
  } finally {
    $client.Dispose()
  }
}

function Select-ProxyNode {
  param([string]$PipeName, [string]$Group, [string]$Node)
  $encGroup = [System.Uri]::EscapeDataString($Group)
  $jsonBody = (@{ name = $Node } | ConvertTo-Json -Compress)
  $res = Invoke-MihomoPipe -PipeName $PipeName -Method "PUT" -Path "/proxies/$encGroup" -Body $jsonBody
  return ($res.Status -ge 200 -and $res.Status -lt 300)
}

Write-Host ""
Write-Host "================ 当前网络环境 · 节点真实速度体检 ================" -ForegroundColor Cyan

$pipeName = Find-MihomoPipe
$cfgResp = Invoke-MihomoPipe -PipeName $pipeName -Method "GET" -Path "/configs"
$cfg = $cfgResp.Body | ConvertFrom-Json
$mixedPort = if ($cfg.'mixed-port' -and $cfg.'mixed-port' -gt 0) { [int]$cfg.'mixed-port' } else { 7897 }

$proxiesResp = Invoke-MihomoPipe -PipeName $pipeName -Method "GET" -Path "/proxies"
$proxiesObj = ($proxiesResp.Body | ConvertFrom-Json).proxies

# 定位策略组
$targetGroup = $null
if ($proxiesObj.PSObject.Properties.Name -contains $GroupName) {
  $targetGroup = $GroupName
} else {
  foreach ($prop in $proxiesObj.PSObject.Properties) {
    if ($prop.Value.type -eq "Selector" -and $prop.Name -ne "GLOBAL") {
      $targetGroup = $prop.Name
      break
    }
  }
}
if (-not $targetGroup) {
  throw "未找到可用的 Selector 策略组。"
}

$groupObj = $proxiesObj.$targetGroup
$originalNode = $groupObj.now
$skipTypes = @("Direct", "Reject", "RejectDrop", "Compatible", "Pass", "Selector", "URLTest", "Fallback", "LoadBalance", "Relay")

$realNodes = @()
foreach ($n in $groupObj.all) {
  if ($proxiesObj.PSObject.Properties.Name -contains $n) {
    $pType = $proxiesObj.$n.type
    if ($skipTypes -notcontains $pType) {
      $realNodes += [PSCustomObject]@{ Name = $n; Type = $pType }
    }
  }
}

if ($realNodes.Count -eq 0) {
  throw "策略组 [$targetGroup] 中未找到可测速的物理节点。"
}

Write-Host ("检测策略组 : {0} (当前使用: {1})" -f $targetGroup, $originalNode) -ForegroundColor Gray
Write-Host ("本地代理口 : 127.0.0.1:{0} | 待测节点数: {1}" -f $mixedPort, $realNodes.Count) -ForegroundColor Gray
Write-Host ""

# 第 1 阶段：测所有真实节点延迟
Write-Host "[1/2] 正在检测当前网络对各节点的真实连通延迟..." -ForegroundColor Yellow
$results = @()
foreach ($item in $realNodes) {
  $enc = [System.Uri]::EscapeDataString($item.Name)
  $delayResp = Invoke-MihomoPipe -PipeName $pipeName -Method "GET" -Path "/proxies/$enc/delay?timeout=4000&url=http://www.gstatic.com/generate_204"
  $delayMs = -1
  if ($delayResp.Status -eq 200) {
    try {
      $dObj = $delayResp.Body | ConvertFrom-Json
      if ($dObj.delay -and [int]$dObj.delay -gt 0) { $delayMs = [int]$dObj.delay }
    } catch {}
  }
  $statusStr = if ($delayMs -gt 0) { "${delayMs} ms" } else { "超时/不可用" }
  Write-Host ("  • {0,-26} [{1,-10}] 延迟: {2}" -f $item.Name, $item.Type, $statusStr)
  $results += [PSCustomObject]@{
    Name     = $item.Name
    Type     = $item.Type
    DelayMs  = $delayMs
    Mbps     = 0.0
    MBPerSec = 0.0
    Alive    = ($delayMs -gt 0)
  }
}

$aliveNodes = $results | Where-Object { $_.Alive }
if (-not $aliveNodes -or $aliveNodes.Count -eq 0) {
  Write-Host "`n[ERR] 当前网络下所有节点延迟测试均超时，请检查本地网络或 VPS 状态。" -ForegroundColor Red
  exit 1
}

# 第 2 阶段：逐个实测真实下载吞吐（全程 try/finally 保证必切回）
Write-Host ""
Write-Host ("[2/2] 正在通过各存活节点实测真实下载速率 (单节点 {0}MB / 限时 {1}s)..." -f [math]::Round($Bytes / 1000000, 1), $MaxSeconds) -ForegroundColor Yellow
$switchedFinal = $false
try {
  foreach ($r in $aliveNodes) {
    $ok = Select-ProxyNode -PipeName $pipeName -Group $targetGroup -Node $r.Name
    if (-not $ok) { continue }
    Start-Sleep -Milliseconds 250
    $url = "https://speed.cloudflare.com/__down?bytes=$Bytes"
    $curlOut = & curl.exe --ssl-no-revoke -x "http://127.0.0.1:$mixedPort" --connect-timeout 4 --max-time $MaxSeconds -s -o NUL -w "%{speed_download}|%{size_download}|%{time_total}" $url 2>$null
    $speedBps = 0.0
    if ($curlOut -and $curlOut.Contains("|")) {
      $parts = $curlOut.Split("|")
      [double]::TryParse($parts[0], [ref]$speedBps) | Out-Null
    }
    $r.Mbps = [math]::Round(($speedBps * 8.0 / 1000000.0), 1)
    $r.MBPerSec = [math]::Round(($speedBps / 1048576.0), 2)
    Write-Host ("  • {0,-26} 实测下载: {1,6} Mbps ({2,5} MB/s) | 延迟: {3} ms" -f $r.Name, $r.Mbps, $r.MBPerSec, $r.DelayMs)
  }

  # 综合排序：速度优先，速度相近（差距 <= 10%）或均为 0 时延迟更低优先
  $ranked = $results | Sort-Object -Property @(
    @{ Expression = { $_.Alive }; Descending = $true },
    @{ Expression = { $_.Mbps }; Descending = $true },
    @{ Expression = { if ($_.DelayMs -gt 0) { $_.DelayMs } else { 99999 } }; Descending = $false }
  )

  Write-Host ""
  Write-Host "=================== 当前网络最优节点排行榜 ===================" -ForegroundColor Cyan
  $rank = 1
  foreach ($r in $ranked) {
    if (-not $r.Alive) {
      Write-Host ("  #{0}  {1,-26}  [超时不可用]" -f $rank, $r.Name) -ForegroundColor DarkGray
    } elseif ($rank -eq 1) {
      Write-Host ("  #{0}  {1,-26}  {2,6} Mbps ({3,5} MB/s)  |  延迟 {4,4} ms  << 当前网络最优" -f $rank, $r.Name, $r.Mbps, $r.MBPerSec, $r.DelayMs) -ForegroundColor Green
    } else {
      Write-Host ("  #{0}  {1,-26}  {2,6} Mbps ({3,5} MB/s)  |  延迟 {4,4} ms" -f $rank, $r.Name, $r.Mbps, $r.MBPerSec, $r.DelayMs)
    }
    $rank++
  }

  $best = $ranked | Select-Object -First 1
  Write-Host ""
  Write-Host ("★ 推荐节点: {0}（实测 {1} Mbps / {2} ms）" -f $best.Name, $best.Mbps, $best.DelayMs) -ForegroundColor Green

  $doSwitch = $false
  if ($AutoSwitch) {
    $doSwitch = $true
  } elseif (-not $NoPrompt) {
    $ans = Read-Host "是否立即将 [$targetGroup] 切换为 [$($best.Name)]？[Y/n，直接回车切换]"
    if ([string]::IsNullOrWhiteSpace($ans) -or $ans -match '^[yY]') {
      $doSwitch = $true
    }
  }

  if ($doSwitch) {
    Select-ProxyNode -PipeName $pipeName -Group $targetGroup -Node $best.Name | Out-Null
    if ($proxiesObj.PSObject.Properties.Name -contains $AiGroupName) {
      $aiAll = $proxiesObj.$AiGroupName.all
      if ($aiAll -contains $best.Name) {
        Select-ProxyNode -PipeName $pipeName -Group $AiGroupName -Node $best.Name | Out-Null
      }
    }
    $switchedFinal = $true
    Write-Host ("[OK] 已将 [{0}] 切换为当前网络最优节点: {1}" -f $targetGroup, $best.Name) -ForegroundColor Green
  }
} finally {
  if (-not $switchedFinal -and $originalNode) {
    Select-ProxyNode -PipeName $pipeName -Group $targetGroup -Node $originalNode | Out-Null
    Write-Host ("[INFO] 已恢复原节点: {0}" -f $originalNode) -ForegroundColor Gray
  }
}
