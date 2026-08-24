# Eldenstead Premium Pterodactyl Theme — Install Guide

## Supported panel source layout

This release is validated against the Pterodactyl 1.11.x and 1.12.x source layout, including the current v1.12.4 release. Pterodactyl v1.12 requires Node.js 22+ for frontend builds.

## Recommended GitHub installation

The repository is:

`https://github.com/therynzo/PteroTheme.git`

Once `install.sh` and the theme ZIP are uploaded to that repository, run as root:

```bash
curl -fsSL https://raw.githubusercontent.com/therynzo/PteroTheme/main/install.sh | sudo bash
```

The installer automatically:

1. Clones the repository.
2. Finds the newest `Eldenstead*.zip` (or another ZIP when no Eldenstead ZIP exists).
3. Extracts the ZIP to a temporary directory.
4. Locates the theme payload even when the ZIP has one top-level folder.
5. Verifies the Pterodactyl source layout before touching any panel files.
6. Creates a timestamped backup.
7. Enters maintenance mode while changing/building frontend files.
8. Applies the theme and Theme Settings controller/routes/view.
9. Builds the Pterodactyl frontend.
10. Clears caches and verifies `/admin/theme-settings` is registered.
11. Leaves maintenance mode when it was not enabled before installation.
12. Automatically rolls back changed files if a build or route validation fails.

## Local ZIP installation

Extract the theme ZIP and run:

```bash
cd Eldenstead-Pterodactyl-Theme
chmod +x install.sh
sudo ./install.sh
```

Or use a custom panel path:

```bash
sudo PTERODACTYL_DIR=/var/www/pterodactyl ./install.sh
```

## Selecting a specific ZIP from the GitHub repository

```bash
sudo ELDENSTEAD_THEME_ZIP="releases/Eldenstead-Pterodactyl-Theme.zip" bash install.sh
```

## Theme Settings

After installation, sign in with a root administrator and open:

`/admin/theme-settings`

## Rollback

The installer prints the backup path. Restore it with:

```bash
sudo ./uninstall.sh --backup /var/backups/eldenstead-theme/YYYYMMDD-HHMMSS
```

## Important safety behavior

The installer refuses to patch the panel when required source anchors are missing. It does not blindly replace unrelated controller files. A failed frontend build or Laravel route validation triggers an automatic restore from the current installation backup.

Never run a theme installer against a production panel without keeping a recent panel/database backup.
