#!/usr/bin/env bash
set -Eeuo pipefail

THEME_NAME="Eldenstead Premium Theme"
THEME_VERSION="1.0.1"
REPO_URL="https://github.com/therynzo/PteroTheme.git"
PANEL_DIR="${PTERODACTYL_DIR:-/var/www/pterodactyl}"
BACKUP_ROOT="${ELDENSTEAD_BACKUP_DIR:-/var/backups/eldenstead-theme}"
MARKER="ELDENSTEAD_THEME_v1"
STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP_DIR="$BACKUP_ROOT/$STAMP"
SOURCE_DIR=""
WORK_DIR=""
MAINTENANCE_WAS_ON=0
INSTALL_COMPLETE=0

log(){ printf '\033[1;33m[Eldenstead]\033[0m %s\n' "$*"; }
ok(){ printf '\033[1;32m[OK]\033[0m %s\n' "$*"; }
warn(){ printf '\033[1;33m[WARN]\033[0m %s\n' "$*" >&2; }
fail(){ printf '\033[1;31m[ERROR]\033[0m %s\n' "$*" >&2; exit 1; }

cleanup(){
  if [[ -n "${WORK_DIR:-}" && -d "$WORK_DIR" ]]; then rm -rf "$WORK_DIR"; fi
}

on_exit(){
  local code=$?
  trap - EXIT
  if [[ "$code" -ne 0 && "$INSTALL_COMPLETE" -ne 1 ]]; then rollback || true; fi
  cleanup
  exit "$code"
}
trap on_exit EXIT

restore_path(){
  local rel="$1" src="$BACKUP_DIR/$1" dst="$PANEL_DIR/$1"
  if [[ -f "$src" ]]; then
    mkdir -p "$(dirname "$dst")"
    cp -a "$src" "$dst"
  else
    rm -f "$dst"
  fi
}

rollback(){
  set +e
  warn "Installation failed. Restoring every file changed by Eldenstead..."
  if [[ -d "$BACKUP_DIR" ]]; then
    restore_path "resources/scripts/index.tsx"
    restore_path "resources/scripts/eldenstead.css"
    restore_path "routes/admin.php"
    restore_path "resources/views/layouts/admin.blade.php"
    restore_path "resources/views/eldenstead/theme-settings.blade.php"
    restore_path "app/Http/Controllers/EldensteadThemeController.php"
    restore_path "config/eldenstead/default.json"
    restore_path "storage/app/eldenstead-theme.json"
    restore_path "public/theme-config.json"
    restore_path "public/eldenstead/eldenstead.css"
    restore_path "public/eldenstead/eldenstead.js"
    restore_path "public/eldenstead/eldenstead-admin.css"
    restore_path "public/eldenstead/assets-login-reference.webp"
    rm -rf "$PANEL_DIR/public/eldenstead/assets"
    # Restore login asset directory only if it existed in the backup.
    if [[ -d "$BACKUP_DIR/public/eldenstead/assets" ]]; then
      mkdir -p "$PANEL_DIR/public/eldenstead/assets"
      cp -a "$BACKUP_DIR/public/eldenstead/assets/." "$PANEL_DIR/public/eldenstead/assets/"
    fi
    cd "$PANEL_DIR" 2>/dev/null || true
    php artisan optimize:clear >/dev/null 2>&1 || true
  fi
  if [[ "$MAINTENANCE_WAS_ON" == "0" && -f "$PANEL_DIR/storage/framework/down" ]]; then
    php artisan up >/dev/null 2>&1 || true
  fi
  warn "Rollback finished. Backup: $BACKUP_DIR"
}
require_cmd(){ command -v "$1" >/dev/null 2>&1 || fail "Required command not found: $1"; }

[[ $EUID -eq 0 ]] || fail "Run this installer as root."
require_cmd python3
require_cmd unzip
require_cmd find
require_cmd awk

# Determine the source payload. When launched from GitHub as a raw script, the
# script itself is not backed by a real directory, so clone the repository and
# automatically extract the newest Eldenstead theme ZIP found inside it.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd -P || true)"
if [[ -n "${ELDENSTEAD_SOURCE_DIR:-}" && -d "$ELDENSTEAD_SOURCE_DIR" ]]; then
  SOURCE_DIR="$(cd "$ELDENSTEAD_SOURCE_DIR" && pwd -P)"
elif [[ -f "${SCRIPT_DIR:-}/config/default.json" && -f "${SCRIPT_DIR:-}/theme/eldenstead.css" ]]; then
  SOURCE_DIR="$SCRIPT_DIR"
elif [[ -n "${SCRIPT_DIR:-}" && -d "$SCRIPT_DIR" ]]; then
  # GitHub repository checkout mode: use a ZIP already present in this checkout
  # before cloning again. This makes the repository itself directly runnable.
  LOCAL_ZIP="${ELDENSTEAD_THEME_ZIP:-}"
  if [[ -n "$LOCAL_ZIP" && ! -f "$LOCAL_ZIP" && -f "$SCRIPT_DIR/$LOCAL_ZIP" ]]; then
    LOCAL_ZIP="$SCRIPT_DIR/$LOCAL_ZIP"
  fi
  if [[ -z "$LOCAL_ZIP" ]]; then
    LOCAL_ZIP="$(find "$SCRIPT_DIR" -maxdepth 3 -type f -iname 'Eldenstead*.zip' -print0 | xargs -0r ls -1t 2>/dev/null | head -n1 || true)"
  fi
  if [[ -z "$LOCAL_ZIP" ]]; then
    LOCAL_ZIP="$(find "$SCRIPT_DIR" -maxdepth 3 -type f -iname '*.zip' -print0 | xargs -0r ls -1t 2>/dev/null | head -n1 || true)"
  fi
  if [[ -n "$LOCAL_ZIP" && -f "$LOCAL_ZIP" ]]; then
    require_cmd unzip
    WORK_DIR="$(mktemp -d /tmp/eldenstead-installer.XXXXXX)"
    mkdir -p "$WORK_DIR/extracted"
    unzip -q "$LOCAL_ZIP" -d "$WORK_DIR/extracted"
    SOURCE_DIR="$WORK_DIR/extracted"
    while [[ ! -f "$SOURCE_DIR/config/default.json" && ! -f "$SOURCE_DIR/theme/eldenstead.css" ]]; do
      mapfile -t dirs < <(find "$SOURCE_DIR" -mindepth 1 -maxdepth 1 -type d -print)
      [[ ${#dirs[@]} -eq 1 ]] || break
      SOURCE_DIR="${dirs[0]}"
    done
    log "Using theme ZIP from local repository checkout: $(basename "$LOCAL_ZIP")"
  else
    require_cmd git
  WORK_DIR="$(mktemp -d /tmp/eldenstead-installer.XXXXXX)"
  log "Downloading Eldenstead theme repository..."
  git clone --depth 1 --quiet "$REPO_URL" "$WORK_DIR/repo"
  REPO_DIR="$WORK_DIR/repo"

  ZIP_PATH="${ELDENSTEAD_THEME_ZIP:-}"
  if [[ -n "$ZIP_PATH" && ! -f "$REPO_DIR/$ZIP_PATH" && -f "$ZIP_PATH" ]]; then
    ZIP_PATH="$REPO_DIR/$ZIP_PATH"
  elif [[ -n "$ZIP_PATH" && -f "$REPO_DIR/$ZIP_PATH" ]]; then
    ZIP_PATH="$REPO_DIR/$ZIP_PATH"
  fi

  if [[ -z "$ZIP_PATH" ]]; then
    ZIP_PATH="$(find "$REPO_DIR" -type f -iname 'Eldenstead*.zip' -print0 | xargs -0r ls -1t 2>/dev/null | head -n1 || true)"
  fi
  if [[ -z "$ZIP_PATH" ]]; then
    ZIP_PATH="$(find "$REPO_DIR" -type f -iname '*.zip' -print0 | xargs -0r ls -1t 2>/dev/null | head -n1 || true)"
  fi

  [[ -n "$ZIP_PATH" && -f "$ZIP_PATH" ]] || fail "No theme ZIP was found in $REPO_URL. Upload the theme ZIP to the repository first."

  EXTRACT_DIR="$WORK_DIR/extracted"
  mkdir -p "$EXTRACT_DIR"
  log "Extracting theme package: $(basename "$ZIP_PATH")"
  unzip -q "$ZIP_PATH" -d "$EXTRACT_DIR"
  SOURCE_DIR="$EXTRACT_DIR"
  # Handle ZIPs that contain one top-level folder.
  while [[ ! -f "$SOURCE_DIR/config/default.json" && ! -f "$SOURCE_DIR/theme/eldenstead.css" ]]; do
    mapfile -t dirs < <(find "$SOURCE_DIR" -mindepth 1 -maxdepth 1 -type d -print)
    [[ ${#dirs[@]} -eq 1 ]] || break
    SOURCE_DIR="${dirs[0]}"
  done
  fi
fi

[[ -f "$SOURCE_DIR/config/default.json" ]] || fail "Theme package is missing config/default.json."
[[ -f "$SOURCE_DIR/theme/eldenstead.css" ]] || fail "Theme package is missing theme/eldenstead.css."
[[ -f "$SOURCE_DIR/theme/eldenstead.js" ]] || fail "Theme package is missing theme/eldenstead.js."
[[ -f "$SOURCE_DIR/theme/eldenstead-admin.css" ]] || fail "Theme package is missing theme/eldenstead-admin.css."
[[ -f "$SOURCE_DIR/app/Http/Controllers/EldensteadThemeController.php" ]] || fail "Theme package is missing its controller."
[[ -f "$SOURCE_DIR/resources/views/eldenstead/theme-settings.blade.php" ]] || fail "Theme package is missing its Theme Settings view."

[[ -d "$PANEL_DIR" ]] || fail "Pterodactyl directory not found: $PANEL_DIR. Set PTERODACTYL_DIR=/path/to/pterodactyl."
[[ -f "$PANEL_DIR/composer.json" ]] || fail "$PANEL_DIR does not look like a Pterodactyl source tree."
[[ -f "$PANEL_DIR/resources/scripts/index.tsx" ]] || fail "Cannot find resources/scripts/index.tsx. This package expects Pterodactyl's source-based frontend."
[[ -f "$PANEL_DIR/routes/admin.php" ]] || fail "Cannot find routes/admin.php."
[[ -f "$PANEL_DIR/resources/views/layouts/admin.blade.php" ]] || fail "Cannot find resources/views/layouts/admin.blade.php."
[[ -f "$PANEL_DIR/package.json" ]] || fail "Cannot find package.json."

# Only install on supported Pterodactyl 1.x source layouts unless explicitly overridden.
PANEL_VERSION="unknown"
if [[ -f "$PANEL_DIR/composer.json" ]]; then
  PANEL_VERSION="$(python3 - "$PANEL_DIR/composer.json" <<'PY'
import json,sys
try:
    d=json.load(open(sys.argv[1], encoding='utf-8'))
    print(d.get('version','unknown'))
except Exception:
    print('unknown')
PY
)"
fi
if [[ "$PANEL_VERSION" == "unknown" && -d "$PANEL_DIR/.git" ]] && command -v git >/dev/null 2>&1; then
  PANEL_VERSION="$(git -C "$PANEL_DIR" describe --tags --always 2>/dev/null || echo unknown)"
fi

if [[ "${ELDENSTEAD_ALLOW_UNSUPPORTED:-0}" != "1" ]]; then
  case "$PANEL_VERSION" in
    v1.11.*|v1.12.*|1.11.*|1.12.*|unknown) ;;
    *) fail "Unsupported Pterodactyl version detected: $PANEL_VERSION. This release is validated for the Pterodactyl 1.11/1.12 source layout. Set ELDENSTEAD_ALLOW_UNSUPPORTED=1 only after testing your panel version." ;;
  esac
fi

# Check Node before touching the panel. Pterodactyl v1.12 requires Node 22+ for builds.
if command -v node >/dev/null 2>&1; then
  NODE_MAJOR="$(node -p 'process.versions.node.split(".")[0]')"
  if [[ "$NODE_MAJOR" =~ ^[0-9]+$ ]] && (( NODE_MAJOR < 22 )); then
    fail "Node.js $NODE_MAJOR detected. Pterodactyl v1.12.x requires Node.js 22+ to build the frontend. Upgrade Node.js first."
  fi
else
  fail "Node.js is required to build the Pterodactyl frontend."
fi

# Preflight validation of the patch targets before writing anything.
python3 - "$PANEL_DIR/resources/scripts/index.tsx" "$PANEL_DIR/routes/admin.php" "$PANEL_DIR/resources/views/layouts/admin.blade.php" <<'PY'
from pathlib import Path
import sys
index, routes, admin = map(Path, sys.argv[1:])
si=index.read_text(errors='replace')
sr=routes.read_text(errors='replace')
sa=admin.read_text(errors='replace')
assert "import './i18n';" in si, 'Pterodactyl React entrypoint changed: i18n import not found.'
assert "Route::get('/new'" in sr or "Route::get('/new'" in sr or 'Route::get' in sr, 'Admin routes file does not look like Pterodactyl routes.'
assert "route('admin.nests')" in sa, 'Admin layout navigation anchor not found; refusing unsafe layout patch.'
PY
ok "Preflight checks passed for panel source layout ($PANEL_VERSION)."

mkdir -p "$BACKUP_DIR"
backup_path(){
  local f="$1" rel="${1#$PANEL_DIR/}"
  if [[ -f "$f" ]]; then
    mkdir -p "$BACKUP_DIR/$(dirname "$rel")"
    cp -a "$f" "$BACKUP_DIR/$rel"
  fi
}
backup_path "$PANEL_DIR/resources/scripts/index.tsx"
backup_path "$PANEL_DIR/resources/scripts/eldenstead.css"
backup_path "$PANEL_DIR/routes/admin.php"
backup_path "$PANEL_DIR/resources/views/layouts/admin.blade.php"
backup_path "$PANEL_DIR/resources/views/eldenstead/theme-settings.blade.php"
backup_path "$PANEL_DIR/app/Http/Controllers/EldensteadThemeController.php"
backup_path "$PANEL_DIR/config/eldenstead/default.json"
backup_path "$PANEL_DIR/storage/app/eldenstead-theme.json"
backup_path "$PANEL_DIR/public/theme-config.json"
backup_path "$PANEL_DIR/public/eldenstead/eldenstead.css"
backup_path "$PANEL_DIR/public/eldenstead/eldenstead.js"
backup_path "$PANEL_DIR/public/eldenstead/eldenstead-admin.css"
backup_path "$PANEL_DIR/public/eldenstead/assets-login-reference.webp"
backup_path "$PANEL_DIR/public/eldenstead/assets/login-background.webp"

mkdir -p "$PANEL_DIR/public/eldenstead/assets" "$PANEL_DIR/config/eldenstead" "$PANEL_DIR/storage/app"
install -m 0644 "$SOURCE_DIR/theme/eldenstead.css" "$PANEL_DIR/resources/scripts/eldenstead.css"
install -m 0644 "$SOURCE_DIR/theme/eldenstead.css" "$PANEL_DIR/public/eldenstead/eldenstead.css"
install -m 0644 "$SOURCE_DIR/theme/eldenstead.js" "$PANEL_DIR/public/eldenstead/eldenstead.js"
install -m 0644 "$SOURCE_DIR/theme/eldenstead-admin.css" "$PANEL_DIR/public/eldenstead/eldenstead-admin.css"
mkdir -p "$PANEL_DIR/resources/views/eldenstead"
install -m 0644 "$SOURCE_DIR/resources/views/eldenstead/theme-settings.blade.php" "$PANEL_DIR/resources/views/eldenstead/theme-settings.blade.php"
install -m 0644 "$SOURCE_DIR/assets/login-background.webp" "$PANEL_DIR/public/eldenstead/assets/login-background.webp"
install -m 0644 "$SOURCE_DIR/config/default.json" "$PANEL_DIR/config/eldenstead/default.json"

if [[ ! -f "$PANEL_DIR/storage/app/eldenstead-theme.json" ]]; then
  install -m 0640 "$SOURCE_DIR/config/default.json" "$PANEL_DIR/storage/app/eldenstead-theme.json"
fi
if [[ ! -f "$PANEL_DIR/public/theme-config.json" ]]; then
  install -m 0644 "$PANEL_DIR/storage/app/eldenstead-theme.json" "$PANEL_DIR/public/theme-config.json"
fi

# Copy the controller as a new class, without overwriting unrelated code.
CTRL="$PANEL_DIR/app/Http/Controllers/EldensteadThemeController.php"
if [[ ! -f "$CTRL" || $(grep -c 'class EldensteadThemeController' "$CTRL" 2>/dev/null || true) -gt 0 ]]; then
  install -m 0644 "$SOURCE_DIR/app/Http/Controllers/EldensteadThemeController.php" "$CTRL"
else
  fail "An unrelated EldensteadThemeController.php already exists at $CTRL. Refusing to overwrite it."
fi

# Patch React entrypoint with a single import. Runtime JS is loaded from public assets.
INDEX="$PANEL_DIR/resources/scripts/index.tsx"
if ! grep -q "$MARKER" "$INDEX"; then
  python3 - "$INDEX" <<'PY'
from pathlib import Path
import sys
p=Path(sys.argv[1]); s=p.read_text()
needle="import './i18n';"
insert="\n\n// ELDENSTEAD_THEME_v1\nimport './eldenstead.css';"
if needle not in s:
    raise SystemExit("React entrypoint anchor missing; no changes made to entrypoint.")
s=s.replace(needle, needle+insert, 1)
loader="""

// Eldenstead runtime configuration and UI behavior.
if (typeof document !== 'undefined' && !document.querySelector('script[data-eldenstead-runtime]')) {
    const eldensteadScript = document.createElement('script');
    eldensteadScript.src = '/eldenstead/eldenstead.js';
    eldensteadScript.async = true;
    eldensteadScript.dataset.eldensteadRuntime = '1';
    document.head.appendChild(eldensteadScript);
}
"""
needle2="ReactDOM.render(<App />, document.getElementById('app'));"
if needle2 not in s:
    raise SystemExit("ReactDOM render anchor missing; no runtime loader added.")
s=s.replace(needle2, loader+"\n"+needle2, 1)
p.write_text(s)
PY
fi

# Patch admin layout only at the known Pterodactyl 1.x navigation anchor.
ADMIN_LAYOUT="$PANEL_DIR/resources/views/layouts/admin.blade.php"
if ! grep -q "$MARKER" "$ADMIN_LAYOUT"; then
  python3 - "$ADMIN_LAYOUT" <<'PY'
from pathlib import Path
import re,sys
p=Path(sys.argv[1]); s=p.read_text()
marker='ELDENSTEAD_THEME_v1'
css='<link rel="stylesheet" href="/eldenstead/eldenstead-admin.css?v=1.0.1">'
if marker not in s:
    anchor='<meta name="theme-color" content="#0e4688">'
    if anchor not in s:
        raise SystemExit('Admin layout theme-color anchor missing; refusing unsafe patch.')
    s=s.replace(anchor, anchor+f'\n        <!-- {marker} -->\n        {css}',1)

needle="""                        <li class=\"{{{ ! starts_with(Route::currentRouteName(), 'admin.nests') ?: 'active' }}}">"""
# Actual Blade formatting varies, so find the nests <li> by route and insert after its closing </li>.
pos=s.find("route('admin.nests')")
if pos < 0:
    raise SystemExit('admin.nests navigation route not found; refusing unsafe nav patch.')
li_start=s.rfind('<li',0,pos)
li_end=s.find('</li>',pos)
if li_start < 0 or li_end < 0:
    raise SystemExit('Could not determine admin.nests navigation item boundaries.')
li_end += len('</li>')
new='''\n                        <li class="es-admin-theme-link {{ ! starts_with(Route::currentRouteName(), 'admin.eldenstead.theme') ?: 'active' }}">\n                            <a href="{{ route('admin.eldenstead.theme') }}">\n                                <i class="fa fa-paint-brush"></i> <span>Theme Settings</span>\n                            </a>\n                        </li>'''
s=s[:li_end]+new+s[li_end:]
p.write_text(s)
PY
fi

# Add/import controller routes without relying on a fragile exact import anchor.
ADMIN_ROUTES="$PANEL_DIR/routes/admin.php"
if ! grep -q "$MARKER" "$ADMIN_ROUTES"; then
  python3 - "$ADMIN_ROUTES" <<'PY'
from pathlib import Path
import sys,re
p=Path(sys.argv[1]); s=p.read_text()
marker='ELDENSTEAD_THEME_v1'
if marker not in s:
    m=re.search(r"(^use [^;]+;\s*$)", s, re.M)
    imports=list(re.finditer(r"^use [^;]+;\s*$",s,re.M))
    if not imports:
        raise SystemExit('No PHP use statements found in routes/admin.php; refusing unsafe patch.')
    end=imports[-1].end()
    s=s[:end]+"\nuse Pterodactyl\\Http\\Controllers\\EldensteadThemeController;\n"+s[end:]
    s += '''\n\n/* Eldenstead Theme Settings - ELDENSTEAD_THEME_v1 */\nRoute::group(['prefix' => 'theme-settings'], function () {\n    Route::get('/', [EldensteadThemeController::class, 'index'])->name('admin.eldenstead.theme');\n    Route::post('/save', [EldensteadThemeController::class, 'save'])->name('admin.eldenstead.theme.save');\n    Route::post('/reset', [EldensteadThemeController::class, 'reset'])->name('admin.eldenstead.theme.reset');\n    Route::post('/import', [EldensteadThemeController::class, 'import'])->name('admin.eldenstead.theme.import');\n    Route::get('/export', [EldensteadThemeController::class, 'export'])->name('admin.eldenstead.theme.export');\n});\n'''
p.write_text(s)
PY
fi

# Validate modified source before any rebuild.
php -l "$CTRL"
php -l "$ADMIN_ROUTES"
# Blade is PHP-with-template syntax, so ensure the view's embedded PHP expressions aren't obviously broken.
python3 - "$PANEL_DIR/resources/views/eldenstead/theme-settings.blade.php" <<'PY'
from pathlib import Path
p=Path(__import__('sys').argv[1])
s=p.read_text()
for token in ["@extends('layouts.admin')", "@section('content')", "@stop"]:
    if token not in s:
        raise SystemExit(f'Missing Blade token: {token}')
print('Blade structural check passed')
PY

# Static syntax checks for bundled assets.
if command -v node >/dev/null 2>&1; then
  node --check "$SOURCE_DIR/theme/eldenstead.js"
fi
python3 -m json.tool "$SOURCE_DIR/config/default.json" >/dev/null

# Test the admin route list now, if vendor/autoload is available.
cd "$PANEL_DIR"
MAINTENANCE_WAS_ON=0
if [[ -f storage/framework/down ]]; then MAINTENANCE_WAS_ON=1; fi
if [[ "$MAINTENANCE_WAS_ON" == "0" ]]; then
  php artisan down --render='errors::503' >/dev/null 2>&1 || true
fi
php artisan optimize:clear >/dev/null

# Install dependencies only when the build toolchain is missing.
if [[ -f yarn.lock ]]; then
  if ! command -v yarn >/dev/null 2>&1; then
    require_cmd corepack
    corepack enable >/dev/null 2>&1
  fi
  if [[ ! -x node_modules/.bin/webpack ]]; then
    log "Frontend dependencies are missing; installing from yarn.lock..."
    yarn install --frozen-lockfile --non-interactive
  fi
  yarn run build:production
elif [[ -f package-lock.json ]]; then
  if [[ ! -d node_modules ]]; then npm ci --no-audit --no-fund; fi
  npm run build:production
else
  fail "No supported frontend lockfile found (yarn.lock or package-lock.json)."
fi

# Permissions. Preserve the panel directory owner/group; only fix the theme paths.
OWNER="$(stat -c '%U:%G' "$PANEL_DIR")"
chown -R "$OWNER" "$PANEL_DIR/public/eldenstead" "$PANEL_DIR/resources/scripts/eldenstead.css" "$PANEL_DIR/config/eldenstead" "$PANEL_DIR/storage/app/eldenstead-theme.json" "$PANEL_DIR/public/theme-config.json" 2>/dev/null || true

php artisan view:clear >/dev/null
php artisan route:clear >/dev/null
php artisan config:clear >/dev/null
php artisan route:list --path=admin/theme-settings >/tmp/eldenstead-route-check.txt 2>/dev/null || {
  cat /tmp/eldenstead-route-check.txt >&2 || true
  fail "Laravel route validation failed for admin/theme-settings. Backup remains at $BACKUP_DIR."
}
grep -q 'admin.eldenstead.theme' /tmp/eldenstead-route-check.txt || fail "Theme Settings route was not registered."

if [[ "$MAINTENANCE_WAS_ON" == "0" ]]; then
  php artisan up >/dev/null 2>&1 || fail "Theme installed but panel could not leave maintenance mode. Run: cd $PANEL_DIR && php artisan up"
fi
MAINTENANCE_WAS_ON=1

UNINSTALL_PATH="$SOURCE_DIR/uninstall.sh"
cat > "$BACKUP_DIR/manifest.txt" <<EOF
Eldenstead Premium Theme $THEME_VERSION backup
Timestamp: $STAMP
Panel: $PANEL_DIR
Detected release: $PANEL_VERSION
Repository: $REPO_URL
Restore: $UNINSTALL_PATH --backup $BACKUP_DIR
EOF

INSTALL_COMPLETE=1
ok "$THEME_NAME $THEME_VERSION installed and validated."
log "Theme Settings: /admin/theme-settings"
log "Backup: $BACKUP_DIR"
log "Rollback: $SCRIPT_DIR/uninstall.sh --backup $BACKUP_DIR"
