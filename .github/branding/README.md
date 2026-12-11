# Windows CFA Manager — Brand Kit

Official branding assets for **Windows CFA Manager** by **HELIX Origin**.

![Windows CFA Manager Banner](banners/readme-banner-1280x320.png)

## Color Palette

| Role | Hex | Usage |
| --- | --- | --- |
| Deep Obsidian | `#0A0E1A` | Primary dark backdrop |
| Slate Navy | `#0F1526` | Secondary gradient & card surface |
| Emerald Accent | `#10B981` | Safe / shield primary highlight |
| Cyan Accent | `#38BDF8` | Secondary accent & links |
| Light Ink | `#F8FAFC` | Primary headings & foreground text |

## Asset Inventory

### 1. Logos & Icons (`logo/`)

| File | Format / Sizes | Best Used For |
| --- | --- | --- |
| `logo/windows-cfa-manager-logo.svg` | Scalable SVG (`512x512` viewBox) | Docs favicons, web headers, embeds |
| `logo/windows-cfa-manager-master.png` | Lossless PNG (`1024x1024`) | Print, high-DPI press assets |
| `logo/windows-cfa-manager.ico` & `logo/favicon.ico` | Multi-frame ICO (`16`–`256` px) | Windows shortcuts, browser favicons |
| `logo/png/windows-cfa-manager-{N}x{N}.png` | `16`, `24`, `32`, `48`, `64`, `128`, `180`, `192`, `256`, `512`, `1024` px | App icons, Apple touch icon, web manifests |

### 2. Platform Banners (`banners/`)

| File | Dimensions | Aspect | Platform |
| --- | --- | --- | --- |
| `banners/readme-banner-1280x320.png` | `1280 x 320` | `4:1` | GitHub README hero header |
| `banners/twitter-x-header-1500x500.png` | `1500 x 500` | `3:1` | X / Twitter header |
| `banners/linkedin-banner-1584x396.png` | `1584 x 396` | `4:1` | LinkedIn cover banner |
| `banners/discord-banner-960x540.png` | `960 x 540` | `16:9` | Discord community banner |
| `banners/youtube-banner-2560x1440.png` | `2560 x 1440` | `16:9` | YouTube channel / showcase art |

### 3. Social Previews & Avatars (`social/`)

| File | Dimensions | Aspect | Platform |
| --- | --- | --- | --- |
| `social/github-social-preview-1280x640.png` | `1280 x 640` | `2:1` | GitHub repository social preview *(also copied to `.github/social-preview.png`)* |
| `social/og-card-1200x630.png` | `1200 x 630` | `1.91:1` | OpenGraph (`og:image`), Discord embeds, LinkedIn |
| `social/twitter-card-1200x675.png` | `1200 x 675` | `16:9` | X / Twitter `summary_large_image` share card |
| `social/avatar-512x512.png` & `social/avatar-1024x1024.png` | `512 x 512`, `1024 x 1024` | `1:1` | Circular-safe social & press avatars |

## Regeneration (brand-only)

Social cards and banners contain no UI screenshots, version numbers, or account claims, so they never go stale. Regenerate from the repo root:

```powershell
node scripts/assets/generate-social-preview.mjs
node scripts/assets/generate-banners.mjs
```

Both require Windows (.NET System.Drawing).
