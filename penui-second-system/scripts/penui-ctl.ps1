param(
    [string]$Adb = 'C:\Users\lenovo\adbpt\adb.exe',
    [string]$Serial = '',
    [switch]$Open,
    [switch]$Close,
    [switch]$Kb,
    [switch]$Cal,
    [string]$Tap = '',
    [string]$Swipe = '',
    [string]$Search = '',
    [string]$Sh = '',
    [string]$ShFile = '',
    [int]$Log = 0,
    [switch]$Status,
    [int]$Wait = 2,
    [switch]$DryRun
)
# 远程控制 / 注入 / 查日志。动作按固定顺序执行：Open/Close/Kb/Cal → Tap → Swipe → Search → Sh/ShFile → Log → Status
# 触发文件都在 chroot 的 /tmp（设备 /userdisk/alpine/tmp）：
#   penui_open penui_close penui_kb penui_cal  存在即触发（touch）
#   penui_tap 内容 "x y"；penui_swipe 内容 "x1 y1 x2 y2"；penui_search 内容 "src 关键词"（1 B站 2 笔趣阁 3 晋江 4 百度 5 起点）
$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $Adb)) { Write-Host "找不到 adb: $Adb"; exit 1 }
if (-not $Serial) {
    $ids = @((& $Adb devices 2>$null) -split "`r?`n" | Where-Object { $_ -match "`tdevice$" } | ForEach-Object { ($_ -split "`t")[0] })
    if ($ids.Count -eq 0) { Write-Host "没有在线设备"; exit 1 }
    elseif ($ids.Count -eq 1) { $Serial = $ids[0] }
    elseif ($ids -contains '7E81800008706732') { $Serial = '7E81800008706732' }
    else { Write-Host ("多台设备在线，请用 -Serial 指定: " + ($ids -join ', ')); exit 1 }
}
$pre = @('-s', $Serial)

function Do-Adb {
    param([string[]]$A)
    if ($DryRun) { Write-Host ("[dry] adb " + ($A -join ' ')); return }
    & $Adb @pre @A
}

$did = $false
if ($Open)  { Do-Adb @('shell', 'touch /userdisk/alpine/tmp/penui_open')  | Out-Null; $did = $true; Write-Host "已触发 penui_open" }
if ($Close) { Do-Adb @('shell', 'touch /userdisk/alpine/tmp/penui_close') | Out-Null; $did = $true; Write-Host "已触发 penui_close" }
if ($Kb)    { Do-Adb @('shell', 'touch /userdisk/alpine/tmp/penui_kb')    | Out-Null; $did = $true; Write-Host "已触发 penui_kb" }
if ($Cal)   { Do-Adb @('shell', 'touch /userdisk/alpine/tmp/penui_cal')   | Out-Null; $did = $true; Write-Host "已触发 penui_cal" }
if ($Tap) {
    $tp = @($Tap -split '[,\s]+' | Where-Object { $_ -ne '' })
    if ($tp.Count -lt 2) { Write-Host '-Tap 需要用引号包住两个坐标: -Tap "80 55"'; exit 1 }
    $cmd = "echo '$($tp[0]) $($tp[1])' > /userdisk/alpine/tmp/penui_tap"
    Do-Adb @('shell', $cmd) | Out-Null; $did = $true; Write-Host "已注入点击 $($tp[0]),$($tp[1])"
}
if ($Swipe) {
    $sp = @($Swipe -split '[,\s]+' | Where-Object { $_ -ne '' })
    if ($sp.Count -lt 4) { Write-Host '-Swipe 需要四个坐标: -Swipe "x1 y1 x2 y2"'; exit 1 }
    $cmd = "echo '$($sp[0]) $($sp[1]) $($sp[2]) $($sp[3])' > /userdisk/alpine/tmp/penui_swipe"
    Do-Adb @('shell', $cmd) | Out-Null; $did = $true; Write-Host "已注入滑动 $($sp[0..3] -join ' ')"
}
if ($Search) {
    $kwAll = $Search.Trim()
    if ($kwAll -notmatch '^([12345])\s+(.+)$') { Write-Host '-Search 格式: -Search "4 合肥"（首项编号 1=B站 2=笔趣阁 3=晋江 4=百度 5=起点，后面是关键词）'; exit 1 }
    $src = $Matches[1]; $kw = $Matches[2].Trim()
    $cmd = "echo '$src $kw' > /userdisk/alpine/tmp/penui_search"
    Do-Adb @('shell', $cmd) | Out-Null; $did = $true; Write-Host "已触发书源搜索 src=$src kw=$kw"
}
if ($did -and $Wait -gt 0) { if (-not $DryRun) { Start-Sleep -Seconds $Wait } }

if ($ShFile) {
    if (-not (Test-Path -LiteralPath $ShFile)) { Write-Host "找不到脚本: $ShFile"; exit 1 }
    $txt = [IO.File]::ReadAllText($ShFile) -replace "`r`n", "`n"
    $tmpDir = Join-Path ([IO.Path]::GetTempPath()) 'penui_skill'
    New-Item -ItemType Directory -Force -Path $tmpDir | Out-Null
    $local = Join-Path $tmpDir 'penui_task.sh'
    [IO.File]::WriteAllText($local, $txt, [Text.UTF8Encoding]::new($false))
    Do-Adb @('push', $local, '/userdisk/alpine/tmp/penui_task.sh') | Out-Null
    Do-Adb @('shell', 'chroot /userdisk/alpine /bin/sh /tmp/penui_task.sh') | ForEach-Object { $_ }
}
if ($Sh) { Do-Adb @('shell', $Sh) | ForEach-Object { $_ } }
if ($Log -gt 0) {
    Write-Host "---- penui.log 末尾 $Log 行 ----"
    Do-Adb @('shell', "tail -n $Log /userdisk/alpine/tmp/penui.log") | ForEach-Object { $_ }
}
if ($Status) {
    Write-Host "---- 进程 ----"
    Do-Adb @('shell', "ps | grep -E 'penui|enter.sh' | grep -v grep") | ForEach-Object { $_ }
    Write-Host "---- 日志末尾 5 行 ----"
    Do-Adb @('shell', 'tail -n 5 /userdisk/alpine/tmp/penui.log') | ForEach-Object { $_ }
}