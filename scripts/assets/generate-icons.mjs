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

const LOGO_DIR = path.join(ROOT_DIR, '.github', 'branding', 'logo');
const MASTER_PNG = path.join(LOGO_DIR, 'windows-cfa-manager-master.png');
const PNG_OUT_DIR = path.join(LOGO_DIR, 'png');
const ALL_SIZES = [16, 24, 32, 48, 64, 128, 180, 192, 256, 512, 1024];
const ICO_SIZES = [16, 24, 32, 48, 64, 128, 256];

function resizePngBatch(srcPath, outDir, sizes) {
  fs.mkdirSync(outDir, { recursive: true });
  const sizeList = sizes.join(',');
  const psScript = `
Add-Type -AssemblyName System.Drawing
$ErrorActionPreference = 'Stop'
$src = [System.Drawing.Image]::FromFile('${srcPath}')
try {
  foreach ($s in @(${sizeList})) {
    $bmp = New-Object System.Drawing.Bitmap($s, $s, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.Clear([System.Drawing.Color]::Transparent)
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
    $g.DrawImage($src, 0, 0, $s, $s)
    $outFile = Join-Path '${outDir}' ("windows-cfa-manager-{0}x{0}.png" -f $s)
    $bmp.Save($outFile, [System.Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose()
    $bmp.Dispose()
  }
} finally {
  $src.Dispose()
}
`;
  execFileSync('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', psScript], { stdio: 'inherit' });
}

function buildIcoBuffer(pngEntries) {
  const header = Buffer.alloc(6);
  header.writeUInt16LE(0, 0);
  header.writeUInt16LE(1, 2);
  header.writeUInt16LE(pngEntries.length, 4);
  let offset = 6 + pngEntries.length * 16;
  const dirs = [];
  const datas = [];
  for (const { size, data } of pngEntries) {
    const entry = Buffer.alloc(16);
    entry.writeUInt8(size >= 256 ? 0 : size, 0);
    entry.writeUInt8(size >= 256 ? 0 : size, 1);
    entry.writeUInt32LE(data.length, 8);
    entry.writeUInt32LE(offset, 12);
    offset += data.length;
    dirs.push(entry);
    datas.push(data);
  }
  return Buffer.concat([header, ...dirs, ...datas]);
}

export function generateIcons() {
  if (!IS_WIN) throw new Error('Icon generator requires Windows (.NET System.Drawing).');
  if (!fs.existsSync(MASTER_PNG)) throw new Error('Missing master logo at ' + MASTER_PNG);
  resizePngBatch(MASTER_PNG, PNG_OUT_DIR, ALL_SIZES);
  log.ok('Generated PNG set in .github/branding/logo/png/');
  const frames = ICO_SIZES.map((size) => ({ size, data: fs.readFileSync(path.join(PNG_OUT_DIR, 'windows-cfa-manager-' + size + 'x' + size + '.png')) }));
  const ico = buildIcoBuffer(frames);
  fs.writeFileSync(path.join(LOGO_DIR, 'windows-cfa-manager.ico'), ico);
  fs.writeFileSync(path.join(LOGO_DIR, 'favicon.ico'), ico);
  log.ok('Wrote ' + 'windows-cfa-manager.ico' + ' & favicon.ico');
}

if (isDirectRun(import.meta.url)) {
  runScript('Assets :: Windows CFA Manager Icons', generateIcons);
}
