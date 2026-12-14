# Gera o "EJC Optimizer.exe" na pasta dist\ usando o compilador C# que já vem no Windows.
# Uso: powershell -ExecutionPolicy Bypass -File .\build\build.ps1
$ErrorActionPreference = 'Stop'
$aqui = Split-Path -Parent $MyInvocation.MyCommand.Path
$raiz = Split-Path -Parent $aqui
$dist = Join-Path $raiz 'dist'
New-Item -ItemType Directory -Path $dist -Force | Out-Null

# ---------- Ícone (quadrado azul com "EJC") ----------
$ico = Join-Path $aqui 'ejc.ico'
if (-not (Test-Path $ico)) {
    Add-Type -AssemblyName System.Drawing
    function New-IconePng([int]$t) {
        $bmp = New-Object Drawing.Bitmap $t, $t
        $g = [Drawing.Graphics]::FromImage($bmp)
        $g.SmoothingMode = 'AntiAlias'
        $g.TextRenderingHint = 'AntiAliasGridFit'
        $r = [math]::Max(2, [int]($t * 0.22)); $d = $r * 2; $m = $t - 1
        $p = New-Object Drawing.Drawing2D.GraphicsPath
        $p.AddArc(0, 0, $d, $d, 180, 90); $p.AddArc($m - $d, 0, $d, $d, 270, 90)
        $p.AddArc($m - $d, $m - $d, $d, $d, 0, 90); $p.AddArc(0, $m - $d, $d, $d, 90, 90); $p.CloseFigure()
        $g.FillPath((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(255, 59, 130, 246))), $p)
        $fonte = New-Object Drawing.Font('Segoe UI', [single]($t * 0.36), [Drawing.FontStyle]::Bold, [Drawing.GraphicsUnit]::Pixel)
        $sf = New-Object Drawing.StringFormat; $sf.Alignment = 'Center'; $sf.LineAlignment = 'Center'
        $g.DrawString('EJC', $fonte, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF 0, ([single]($t * 0.03)), $t, $t), $sf)
        $g.Dispose()
        $ms = New-Object IO.MemoryStream
        $bmp.Save($ms, [Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
        , $ms.ToArray()
    }
    $tamanhos = 16, 24, 32, 48, 64, 128, 256
    $pngs = foreach ($t in $tamanhos) { , (New-IconePng $t) }
    $fs = [IO.File]::Create($ico); $w = New-Object IO.BinaryWriter $fs
    $w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$tamanhos.Count)
    $offset = 6 + 16 * $tamanhos.Count
    for ($i = 0; $i -lt $tamanhos.Count; $i++) {
        $t = $tamanhos[$i]; $b = if ($t -ge 256) { 0 } else { $t }
        $w.Write([byte]$b); $w.Write([byte]$b); $w.Write([byte]0); $w.Write([byte]0)
        $w.Write([uint16]1); $w.Write([uint16]32); $w.Write([uint32]$pngs[$i].Length); $w.Write([uint32]$offset)
        $offset += $pngs[$i].Length
    }
    foreach ($png in $pngs) { $w.Write($png) }
    $w.Close()
}

# ---------- Compilação ----------
$csc = Join-Path $env:SystemRoot 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) { $csc = Join-Path $env:SystemRoot 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
$exe = Join-Path $dist 'EJC Optimizer.exe'
& $csc /nologo /target:winexe /platform:anycpu /optimize+ /codepage:65001 `
    "/out:$exe" "/win32icon:$ico" "/win32manifest:$(Join-Path $aqui 'app.manifest')" `
    "/resource:$(Join-Path $raiz 'EJC-Optimizer.ps1'),EJC-Optimizer.ps1" `
    /reference:System.Windows.Forms.dll (Join-Path $aqui 'Launcher.cs')
if ($LASTEXITCODE -ne 0) { throw 'Falha ao compilar.' }
Write-Host "Gerado: $exe" -ForegroundColor Green
