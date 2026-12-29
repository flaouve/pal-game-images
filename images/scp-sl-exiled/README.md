# SCP: Secret Laboratory (EXILED)

Pal Game Panel (`ovh-game-panel`) compatible Docker image for **SCP: Secret Laboratory Dedicated Server** (Steam App ID `996560`) with the **EXILED framework**.

> Game files and the EXILED framework are not baked into the image at build time; they are downloaded/updated into `/data` on container startup.

## Image Address

```text
ghcr.io/flaouve/pal-game-images-scp-sl-exiled:latest
```

## Environment Variables

| Variable | Default | Description |
| --- | --- | --- |
| `SERVER_PORT` | `7777` | UDP port the game server listens on (`1-65535`). |
| `AUTO_UPDATE` | `true` | Updates `/data` via SteamCMD on startup (always downloads if `LocalAdmin` is missing). |
| `VALIDATE_ON_UPDATE` | `false` | Passes `validate` to SteamCMD when `true`. |
| `STEAM_BETA` | `""` | Optional Steam beta branch name (e.g. `public-beta`). Uses `public` when empty. |
| `STEAM_BETA_PASSWORD` | `""` | Optional password for private Steam beta branches (never logged). |
| `EXILED_AUTO_UPDATE` | `true` | Installs/updates EXILED via official `Exiled.Installer-Linux` on startup (always installs if `/data/config/EXILED` is missing). |
| `EXILED_VERSION` | `""` | Optional EXILED target version (e.g. `9.15.3`). Installs the latest release when empty or `latest`. |
| `EXILED_PRE_RELEASE` | `false` | Includes EXILED pre-release/beta builds when `true` (`--pre-releases`). |
| `SERVER_CONFIG_DIR` | `/data/config` | Persistent SCP:SL and EXILED config root directory (`XDG_CONFIG_HOME`, `--appdata`, and `--exiled` point here). |
| `SCP_SL_EXTRA_ARGS` | `""` | Additional startup arguments passed to `LocalAdmin`. |
| `ACCEPT_SCPSL_EULA` | `TRUE` | `LocalAdmin` EULA acceptance environment variable. |

## Ports

| Port | Protocol | Description |
| --- | --- | --- |
| `7777` | `UDP` | Default SCP:SL game port (configurable via `SERVER_PORT`). |

## Volumes / Mounts

| Container Path | Description |
| --- | --- |
| `/data` | Persistent game files, `LocalAdmin`, and configuration (`config/`). |
| `/backups` | `.tar.gz` backup archives used by `backup.sh` and `restore.sh`. |

## Management Scripts (`/app`)

| Script | Usage | Description |
| --- | --- | --- |
| `/app/send-command.sh` | `docker exec -u gameserver -w /app <container> /app/send-command.sh "<command>"` | Sends a single-line command to the running `LocalAdmin` console via FIFO. |
| `/app/backup.sh` | `docker exec -u gameserver -w /app <container> /app/backup.sh` | Backs up `/data` to `/backups/scp-sl-exiled-backup-<timestamp>.tar.gz` (supports live and offline backups). |
| `/app/restore.sh` | `/app/restore.sh /backups/<archive>.tar.gz` | Restores an archive into `/data` with path traversal and symlink validation. |
