param(
    [string]$Out = 'C:\Users\lenovo\adbpt\fw\shot.png',
    [string]$Adb = 'C:\Users\lenovo\adbpt\adb.exe',
    [string]$Serial = '',
    [switch]$Rotate,
    [switch]$KeepRaw
)
# 截取设备帧缓冲为 PNG。
# 原理：读 /sys/class/graphics/fb0/pan 得到页偏移 yoff，cat /dev/fb0 后按 yoff*172*4 取 172x560 32bpp。
# -Rotate 把竖屏原图逆时针转 270° 得到 560x172 横屏图（输入法/斗地主/麻将视角）。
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

$pan = (& $Adb @pre shell 'cat /sys/class/graphics/fb0/pan' | Out-String).Trim()
$parts = $pan -split ','
$yoff = 0
if ($parts.Length -ge 2) { $yoff = [int]$parts[1] }

& $Adb @pre shell 'cat /dev/fb0 > /userdisk/alpine/tmp/x.raw' | Out-Null
$tmpDir = Join-Path ([IO.Path]::GetTempPath()) 'penui_skill'
New-Item -ItemType Directory -Force -Path $tmpDir | Out-Null
$raw = Join-Path $tmpDir 'fb.raw'
& $Adb @pre pull /userdisk/alpine/tmp/x.raw $raw | Out-Null
if (-not (Test-Path -LiteralPath $raw)) { Write-Host "拉取帧缓冲失败"; exit 1 }

$bytes = [IO.File]::ReadAllBytes($raw)
$w = 172; $h = 560
$off = $yoff * $w * 4
if ($bytes.Length -lt ($off + $w * $h * 4)) {
    Write-Host "帧缓冲大小不足: $($bytes.Length) 字节, 需要偏移 $off + $($w*$h*4)"
    exit 2
}
$outDir = Split-Path -Parent $Out
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Force -Path $outDir | Out-Null }

Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap $w, $h, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$rect = New-Object System.Drawing.Rectangle 0, 0, $w, $h
$bd = $bmp.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::WriteOnly, $bmp.PixelFormat)
[Runtime.InteropServices.Marshal]::Copy($bytes, $off, $bd.Scan0, $w * $h * 4)
$bmp.UnlockBits($bd)
if ($Rotate) { $bmp.RotateFlip([System.Drawing.RotateFlipType]::Rotate270FlipNone) }
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
if (-not $KeepRaw) { Remove-Item -LiteralPath $raw -Force -ErrorAction SilentlyContinue; & $Adb @pre shell 'rm -f /userdisk/alpine/tmp/x.raw' | Out-Null }
$dims = if ($Rotate) { "560x172(横屏)" } else { "172x560(竖屏)" }
Write-Host "saved $Out  pan=$pan  size=$dims"