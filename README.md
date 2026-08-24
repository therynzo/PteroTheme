# Eldenstead Premium Pterodactyl Theme

A premium dark fantasy / hosting-oriented visual system for Pterodactyl, inspired by the supplied reference screenshots.

## Included

- Dark charcoal + gold visual system
- Login background and premium login treatment
- Dashboard/server-card styling
- Admin Theme Settings page
- Branding, colors, backgrounds, typography and layout controls
- Theme presets
- JSON import/export
- Responsive/mobile styling
- Reduced-motion support
- Backup/rollback-aware installer
- GitHub repository bootstrap with automatic ZIP extraction

## GitHub repository

`https://github.com/therynzo/PteroTheme.git`

The recommended installer command is:

```bash
curl -fsSL https://raw.githubusercontent.com/therynzo/PteroTheme/main/install.sh | sudo bash
```

See `INSTALL.md` for the full installation and recovery procedure.

## Compatibility

Validated against the Pterodactyl 1.11.x / 1.12.x source layout. Current Pterodactyl v1.12.4 still uses the React `resources/scripts/index.tsx` entrypoint, the legacy `resources/views/layouts/admin.blade.php`, and `routes/admin.php` layout used by this theme. Pterodactyl v1.12 requires Node.js 22+ to build the frontend.
