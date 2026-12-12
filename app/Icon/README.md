# App icon

Original artwork (no game assets): a palace silhouette in front of a full moon, navy and silver with a gold accent.

- `AppIcon.svg` → `AppIcon.png` (1024 px, Big Sur grid: 824 px rounded square with shadow). `build-app.sh` turns it into `AppIcon.icns` for macOS 14 and 15.
- `AppIcon-full.svg` → `AppIcon.icon/Assets/AppIcon.png` (1024 px, full bleed, no corners). `AppIcon.icon` is the Icon Composer format; `build-app.sh` compiles it into `Assets.car` with Xcode's `actool` for macOS 26 and later, where the system cuts the shape itself.

Render an SVG to PNG at 1024 × 1024 with any SVG renderer (e.g. a headless browser) after editing.
