param(
    [string]$Source = 'C:\Users\lenovo\adbpt\src\penui.c',
    [string]$Adb = 'C:\Users\lenovo\adbpt\adb.exe',
    [string]$Serial = '',
    [switch]$Deploy,
    [int]$OpenWait = 9,
    [int]$PostWait = 3
)
# 编译（可选部署重启）第二系统 penui.c
# 规则：所有设备内操作都先落成本地 sh 脚本 push 到 chroot 的 /tmp 再执行，避免 PowerShell 多层引号。
$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $Adb)) { Write-Host "找不到 adb: $Adb"; exit 1 }
if (-not (Test-Path -LiteralPath $Source)) { Write-Host "找不到源码: $Source"; exit 1 }
if (-not $Serial) {
    $ids = @((& $Adb devices 2>$null) -split "`r?`n" | Where-Object { $_ -match "`tdevice$" } | ForEach-Object { ($_ -split "`t")[0] })
    if ($ids.Count -eq 0) { Write-Host "没有在线设备"; exit 1 }
    elseif ($ids.Count -eq 1) { $Serial = $ids[0] }
    elseif ($ids -contains '7E81800008706732') { $Serial = '7E81800008706732' }
    else { Write-Host ("多台设备在线，请用 -Serial 指定: " + ($ids -join ', ')); exit 1 }
}
$pre = @('-s', $Serial)
$state = (& $Adb @pre get-state 2>&1 | Out-String).Trim()
if ($state -ne 'device') { Write-Host "设备不在线或未授权: $state"; exit 1 }

# 1) push 源码
& $Adb @pre push $Source /userdisk/alpine/tmp/penui.c | Out-Null
if ($LASTEXITCODE -ne 0) { Write-Host "push 源码失败"; exit 1 }

# 2) 编译脚本（LF 结尾）push 后 chroot 执行
$cc = @'
#!/bin/sh
gcc -O2 -Wall -Wno-unused-function -o /tmp/penui_test /tmp/penui.c -I/usr/include/freetype2 -lfreetype > /tmp/cc.log 2>&1
echo "gcc_exit=$?" >> /tmp/cc.log
'@
$tmpDir = Join-Path ([IO.Path]::GetTempPath()) 'penui_skill'
New-Item -ItemType Directory -Force -Path $tmpDir | Out-Null
$ccLocal = Join-Path $tmpDir 'penui_cc.sh'
[IO.File]::WriteAllText($ccLocal, ($cc -replace "`r`n", "`n") + "`n", [Text.UTF8Encoding]::new($false))
& $Adb @pre push $ccLocal /userdisk/alpine/tmp/penui_cc.sh | Out-Null
& $Adb @pre shell "chroot /userdisk/alpine /bin/sh /tmp/penui_cc.sh" | Out-Null

# 3) 读编译日志
$logText = (& $Adb @pre shell "cat /userdisk/alpine/tmp/cc.log" | Out-String)
$lines = $logText -split "`r?`n" | Where-Object { $_.Trim() -ne '' }
$errs = @($lines | Where-Object { $_ -match 'error:|undefined reference|fatal error|No such file' -and $_ -notmatch '^gcc_exit=' })
$exitLine = ($lines | Where-Object { $_ -match '^gcc_exit=' } | Select-Object -Last 1)
$warns = @($lines | Where-Object { $_ -match 'warning:' }).Count
if ($errs.Count -gt 0 -or $exitLine -ne 'gcc_exit=0') {
    Write-Host "编译失败:"
    $errs | Select-Object -First 12 | ForEach-Object { Write-Host "  $_" }
    if ($errs.Count -eq 0) { $lines | Select-Object -Last 10 | ForEach-Object { Write-Host "  $_" } }
    exit 2
}
Write-Host "编译通过（warning $warns 条），产物 /tmp/penui_test"

if (-not $Deploy) {
    Write-Host "未加 -Deploy，仅编译，未部署。"
    exit 0
}

# 4) 部署脚本（chroot 内路径）
$dp = @'
#!/bin/sh
cp /tmp/penui_test /usr/local/bin/penui || exit 1
chmod 755 /usr/local/bin/penui || exit 1
'@
$dpLocal = Join-Path $tmpDir 'penui_deploy.sh'
[IO.File]::WriteAllText($dpLocal, ($dp -replace "`r`n", "`n") + "`n", [Text.UTF8Encoding]::new($false))
& $Adb @pre push $dpLocal /userdisk/alpine/tmp/penui_deploy.sh | Out-Null
& $Adb @pre shell "chroot /userdisk/alpine /bin/sh /tmp/penui_deploy.sh" | Out-Null
if ($LASTEXITCODE -ne 0) { Write-Host "部署失败（cp /usr/local/bin/penui）"; exit 3 }
Write-Host "已部署到 /usr/local/bin/penui"

# 5) 杀旧进程，隐藏窗口启动 enter.sh，再触发打开
$pids = & $Adb @pre shell "ps | grep -E 'penui --watch|enter.sh' | grep -v grep"
$killed = @()
foreach ($line in @($pids)) {
    if ("$line" -match '^\s*(\d+)') { $killed += $Matches[1]; & $Adb @pre shell "kill -9 $($Matches[1])" | Out-Null }
}
Write-Host ("已结束旧进程: " + ($killed -join ', '))
Start-Sleep -Seconds 2
$argList = @($pre) + @('shell', 'sh /userdisk/enter.sh')
Start-Process -FilePath $Adb -ArgumentList $argList -WindowStyle Hidden
Start-Sleep -Seconds $OpenWait
& $Adb @pre shell "touch /userdisk/alpine/tmp/penui_open" | Out-Null
Start-Sleep -Seconds $PostWait
Write-Host "重启完成，日志末尾:"
& $Adb @pre shell "tail -n 8 /userdisk/alpine/tmp/penui.log"