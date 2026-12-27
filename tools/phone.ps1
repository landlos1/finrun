param([Parameter(Mandatory = $true)][string]$Actions)
$ErrorActionPreference = 'Continue'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$adb = 'D:\Android\sdk\platform-tools\adb.exe'
$dev = '192.168.1.113:5555'

function Get-Ui {
  for ($try = 0; $try -lt 4; $try++) {
    $r = & $adb -s $dev shell uiautomator dump /sdcard/ui.xml 2>&1
    if (($r -join ' ') -match 'dumped to') {
      $raw = & $adb -s $dev shell cat /sdcard/ui.xml
      $xml = ($raw -join "`n")
      if ($xml -match '<hierarchy') { return $xml }
    }
    Start-Sleep -Milliseconds 800
  }
  return ''
}

function Find-Nodes([string]$xml) {
  $out = @()
  foreach ($m in [regex]::Matches($xml, '<node [^>]*>')) {
    $n = $m.Value
    $desc = if ($n -match 'content-desc="([^"]*)"') { $Matches[1] } else { '' }
    $text = if ($n -match 'text="([^"]*)"') { $Matches[1] } else { '' }
    $label = (($desc + ' ' + $text) -replace '&#10;', ' | ' -replace '\s+', ' ').Trim()
    if ($n -match 'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"') {
      $out += [pscustomobject]@{ Label = $label; X1 = [int]$Matches[1]; Y1 = [int]$Matches[2]; X2 = [int]$Matches[3]; Y2 = [int]$Matches[4] }
    }
  }
  return $out
}

foreach ($rawAction in $Actions.Split(';')) {
  $action = $rawAction.Trim()
  if (-not $action) { continue }
  if ($action -eq 'dump') {
    $xml = Get-Ui
    if (-not $xml) { Write-Output 'DUMP FAILED'; continue }
    Find-Nodes $xml | Where-Object { $_.Label -and ($_.X2 - $_.X1) -gt 2 } | ForEach-Object {
      "$($_.Label.Substring(0, [Math]::Min(64, $_.Label.Length)))  [$($_.X1),$($_.Y1)][$($_.X2),$($_.Y2)]"
    }
    continue
  }
  if ($action.StartsWith('tap:')) {
    $pattern = $action.Substring(4)
    $xml = Get-Ui
    $nodes = Find-Nodes $xml | Where-Object { $_.Label -like "*$pattern*" -and $_.Label -ne '' }
    if (-not $nodes) { Write-Output "NOT FOUND: $pattern"; continue }
    $n = $nodes | Select-Object -First 1
    $x = [int](($n.X1 + $n.X2) / 2); $y = [int](($n.Y1 + $n.Y2) / 2)
    Write-Output "TAP '$pattern' -> ($x,$y) [$($n.Label.Substring(0, [Math]::Min(48, $n.Label.Length)))]"
    & $adb -s $dev shell input touchscreen tap $x $y
    Start-Sleep -Milliseconds 800
    continue
  }
  if ($action.StartsWith('tapxy:')) {
    $parts = $action.Substring(6).Split(',')
    & $adb -s $dev shell input touchscreen tap $parts[0].Trim() $parts[1].Trim()
    Write-Output "TAPXY $($parts[0]),$($parts[1])"
    Start-Sleep -Milliseconds 700
    continue
  }
  if ($action.StartsWith('sleep:')) { Start-Sleep -Milliseconds ([int]$action.Substring(6)); continue }
  if ($action.StartsWith('shot:')) {
    $name = $action.Substring(5)
    & $adb -s $dev shell screencap -p /sdcard/_shot.png
    & $adb -s $dev pull /sdcard/_shot.png $name 2>&1 | Out-Null
    Write-Output "SHOT $name"
    continue
  }
  if ($action.StartsWith('scroll:')) {
    $parts = $action.Substring(7).Split(':')
    $dir = $parts[0]; $count = if ($parts.Length -gt 1) { [int]$parts[1] } else { 1 }
    for ($i = 0; $i -lt $count; $i++) {
      if ($dir -eq 'down') { & $adb -s $dev shell input touchscreen swipe 540 1750 540 850 300 }
      else { & $adb -s $dev shell input touchscreen swipe 540 850 540 1750 300 }
      Start-Sleep -Milliseconds 600
    }
    Write-Output "SCROLL $dir x$count"
    continue
  }
  Write-Output "UNKNOWN: $action"
}
