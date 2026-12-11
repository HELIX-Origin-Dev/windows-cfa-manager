import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const IS_WIN = process.platform === 'win32';
const ROOT_DIR = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const log = { ok: (msg) => console.log('[ok] ' + msg), step: (msg) => console.log('.. ' + msg) };
const isDirectRun = (url) => Boolean(process.argv[1]) && path.resolve(process.argv[1]) === fileURLToPath(url);
const runScript = (title, fn) => {
  console.log('\n== ' + title + ' ==');
  try {
    fn();
  } catch (err) {
    console.error(err && err.message ? err.message : err);
    process.exit(1);
  }
};

const MASTER_PNG = path.join(ROOT_DIR, '.github', 'branding', 'logo', 'windows-cfa-manager-master.png');
const LOGO_SVG = path.join(ROOT_DIR, '.github', 'branding', 'logo', 'windows-cfa-manager-logo.svg');
// Pixels of pre-existing border baked into the old master (0 = borderless).
const EXISTING_BORDER_PX = 0;

// Org standard frame (matches the R34V Player vector logo):
// 1024 canvas, rounded rect inset 40, radius 220, gradient stroke 28px,
// diagonal cyan #38BDF8 -> indigo #818CF8 (52%) -> crimson #F43F5E.
export function standardizeMasterBorder() {
  if (!IS_WIN) throw new Error('Master border standardizer requires Windows (.NET System.Drawing).');
  if (!fs.existsSync(MASTER_PNG)) throw new Error('Missing master logo at ' + MASTER_PNG);

  const psScript = `
Add-Type -AssemblyName System.Drawing
$ErrorActionPreference = 'Stop'

function New-RoundedRectPath([float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
  $p = New-Object System.Drawing.Drawing2D.GraphicsPath
  $d = $r * 2
  $p.AddArc($x, $y, $d, $d, 180, 90)
  $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
  $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
  $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
  $p.CloseFigure()
  return $p
}

$src = [System.Drawing.Image]::FromFile('${MASTER_PNG}')
$inset = 0
$cropSize = $src.Width - (2 * $inset)
$crop = New-Object System.Drawing.Bitmap($cropSize, $cropSize, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$cg = [System.Drawing.Graphics]::FromImage($crop)
$cg.DrawImage($src, (New-Object System.Drawing.Rectangle(0, 0, $cropSize, $cropSize)), (New-Object System.Drawing.Rectangle($inset, $inset, $cropSize, $cropSize)), [System.Drawing.GraphicsUnit]::Pixel)
$cg.Dispose()
$src.Dispose()

$W = 1024
$canvas = New-Object System.Drawing.Bitmap($W, $W, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($canvas)
try {
  $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
  $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
  $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality

  $outer = New-RoundedRectPath 40 40 944 944 220
  $bgBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
    (New-Object System.Drawing.Rectangle(40, 40, 944, 944)),
    [System.Drawing.Color]::FromArgb(19, 22, 39),
    [System.Drawing.Color]::FromArgb(9, 11, 18),
    45
  )
  $g.FillPath($bgBrush, $outer)
  $bgBrush.Dispose()

  $inner = New-RoundedRectPath 68 68 888 888 192
  $state = $g.Save()
  $g.SetClip($inner)
  $g.DrawImage($crop, 68, 68, 888, 888)
  $g.Restore($state)
  $inner.Dispose()

  $accent = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
    (New-Object System.Drawing.Rectangle(40, 40, 944, 944)),
    [System.Drawing.Color]::FromArgb(56, 189, 248),
    [System.Drawing.Color]::FromArgb(244, 63, 94),
    45
  )
  $blend = New-Object System.Drawing.Drawing2D.ColorBlend(3)
  $blend.Colors = @(
    [System.Drawing.Color]::FromArgb(56, 189, 248),
    [System.Drawing.Color]::FromArgb(129, 140, 248),
    [System.Drawing.Color]::FromArgb(244, 63, 94)
  )
  $blend.Positions = @(0.0, 0.52, 1.0)
  $accent.InterpolationColors = $blend
  $pen = New-Object System.Drawing.Pen($accent, 28)
  $g.DrawPath($pen, $outer)
  $pen.Dispose(); $accent.Dispose(); $outer.Dispose()

  $tmp = '${MASTER_PNG}.tmp.png'
  $canvas.Save($tmp, [System.Drawing.Imaging.ImageFormat]::Png)
  Move-Item -Force $tmp '${MASTER_PNG}'

  # Refresh the embedded-PNG SVG wrapper at 512px
  $small = New-Object System.Drawing.Bitmap(512, 512, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $sg = [System.Drawing.Graphics]::FromImage($small)
  $sg.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
  $sg.DrawImage($canvas, 0, 0, 512, 512)
  $sg.Dispose()
  $ms = New-Object System.IO.MemoryStream
  $small.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
  $small.Dispose()
  $b64 = [Convert]::ToBase64String($ms.ToArray())
  $ms.Dispose()

  $svgPath = '${LOGO_SVG}'
  if (Test-Path $svgPath) {
    $svg = [System.IO.File]::ReadAllText($svgPath)
    $svg = $svg -replace 'data:image/png;base64,[^"]+', ('data:image/png;base64,' + $b64)
    [System.IO.File]::WriteAllText($svgPath, $svg, (New-Object System.Text.UTF8Encoding($false)))
  }
} finally {
  $g.Dispose()
  $canvas.Dispose()
  $crop.Dispose()
}
`;

  execFileSync('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', psScript], { stdio: 'inherit' });
  log.ok('Standardized master border (inset 40, stroke 28, radius 220 @1024) and refreshed SVG wrapper');
}

if (isDirectRun(import.meta.url)) {
  runScript('Assets :: Windows CFA Manager Master Border Standardization', standardizeMasterBorder);
}
