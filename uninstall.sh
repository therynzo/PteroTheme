#!/usr/bin/env bash
set -Eeuo pipefail
PANEL_DIR="${PTERODACTYL_DIR:-/var/www/pterodactyl}"
MARKER="ELDENSTEAD_THEME_v1"

log(){ printf '\033[1;33m[Eldenstead]\033[0m %s\n' "$*"; }
ok(){ printf '\033[1;32m[OK]\033[0m %s\n' "$*"; }
fail(){ printf '\033[1;31m[ERROR]\033[0m %s\n' "$*" >&2; exit 1; }

[[ $EUID -eq 0 ]] || fail "Run as root."
BACKUP=""
if [[ "${1:-}" == "--backup" ]]; then BACKUP="${2:-}"; fi
[[ -d "$PANEL_DIR" ]] || fail "Panel directory not found: $PANEL_DIR"

if [[ -n "$BACKUP" ]]; then
  [[ -d "$BACKUP" ]] || fail "Backup directory not found: $BACKUP"
  restore(){ local rel="$1" src="$BACKUP/$1" dst="$PANEL_DIR/$1"; if [[ -f "$src" ]]; then mkdir -p "$(dirname "$dst")"; cp -a "$src" "$dst"; else rm -f "$dst"; fi; }
  restore resources/scripts/index.tsx
  restore resources/scripts/eldenstead.css
  restore routes/admin.php
  restore resources/views/layouts/admin.blade.php
  restore resources/views/eldenstead/theme-settings.blade.php
  restore app/Http/Controllers/EldensteadThemeController.php
  restore config/eldenstead/default.json
  restore storage/app/eldenstead-theme.json
  restore public/theme-config.json
  restore public/eldenstead/eldenstead.css
  restore public/eldenstead/eldenstead.js
  restore public/eldenstead/eldenstead-admin.css
  restore public/eldenstead/assets-login-reference.webp
  rm -rf "$PANEL_DIR/public/eldenstead/assets"
  if [[ -d "$BACKUP/public/eldenstead/assets" ]]; then mkdir -p "$PANEL_DIR/public/eldenstead/assets"; cp -a "$BACKUP/public/eldenstead/assets/." "$PANEL_DIR/public/eldenstead/assets/"; fi
else
  python3 - "$PANEL_DIR" <<'PY'
from pathlib import Path
import sys,re
root=Path(sys.argv[1])
index=root/'resources/scripts/index.tsx'
if index.exists():
    s=index.read_text()
    s=re.sub(r"\n\s*// ELDENSTEAD_THEME_v1\nimport './eldenstead\.css';",'',s, count=1)
    s=re.sub(r"\n\s*// Eldenstead runtime configuration and UI behavior\.\nif \(typeof document !== 'undefined'[^\n]*?\n\s*\}\n(?=\nReactDOM\.render)",'',s, count=1, flags=re.S)
    index.write_text(s)
admin=root/'resources/views/layouts/admin.blade.php'
if admin.exists():
    s=admin.read_text()
    s=re.sub(r"\n\s*<!-- ELDENSTEAD_THEME_v1 -->\n\s*<link rel=\"stylesheet\" href=\"/eldenstead/eldenstead-admin\.css\?v=[^\"]+\">",'',s,count=1)
    s=re.sub(r"\n\s*<li class=\"es-admin-theme-link[^>]*>\s*<a href=\"\{\{ route\('admin\.eldenstead\.theme'\) \}\}\">.*?</li>",'',s,count=1,flags=re.S)
    admin.write_text(s)
routes=root/'routes/admin.php'
if routes.exists():
    s=routes.read_text()
    s=re.sub(r"\nuse Pterodactyl\\Http\\Controllers\\EldensteadThemeController;",'',s,count=1)
    s=re.sub(r"\n/\* Eldenstead Theme Settings - ELDENSTEAD_THEME_v1 \*/\nRoute::group\(\['prefix' => 'theme-settings'\], function \(\) \{.*?\n\}\);\n?",'',s,count=1,flags=re.S)
    routes.write_text(s)
PY
fi

rm -f "$PANEL_DIR/public/theme-config.json" "$PANEL_DIR/public/eldenstead/eldenstead.css" "$PANEL_DIR/resources/views/eldenstead/theme-settings.blade.php" "$PANEL_DIR/public/eldenstead/eldenstead.js" "$PANEL_DIR/public/eldenstead/eldenstead-admin.css" "$PANEL_DIR/public/eldenstead/assets-login-reference.webp" "$PANEL_DIR/resources/scripts/eldenstead.css" "$PANEL_DIR/app/Http/Controllers/EldensteadThemeController.php" "$PANEL_DIR/storage/app/eldenstead-theme.json"
rm -rf "$PANEL_DIR/public/eldenstead" "$PANEL_DIR/config/eldenstead"
cd "$PANEL_DIR"
php artisan optimize:clear >/dev/null 2>&1 || true
php artisan up >/dev/null 2>&1 || true
ok "Eldenstead files removed."
