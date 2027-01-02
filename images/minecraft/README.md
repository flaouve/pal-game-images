# Minecraft (Multi-Engine) — Pal Game Panel Image

Container image for **Pal Game Panel (`ovh-game-panel`)** running Minecraft Java Edition dedicated servers and proxies with built-in plugin management and Modrinth integration.

- **Image**: `ghcr.io/flaouve/pal-game-images-minecraft:latest` (and `:<version>` from `VERSION`)
- **Runtime**: Eclipse Temurin Java 25 JRE (`ubuntu:noble`) — supports Minecraft `26.x` as well as `1.20.5+` / `1.21.x`
- **User**: `gameserver` (`10001:10001`, non-root)
- **Stop signal**: `SIGTERM` (sends `stop`, or `end` for Velocity)

## Supported Server Engines (`SERVER_TYPE`)

| `SERVER_TYPE` | Source | Description |
| --- | --- | --- |
| `purpur` | PurpurMC API v2 | Default. High-performance Paper fork with extra gameplay/config options. |
| `leaf` | Winds-Studio/Leaf GitHub Releases | Performance-focused fork of Paper/Purpur with async optimizations. |
| `leaves` | LeavesMC API v2 | Paper fork focused on fixing vanilla bugs and technical Minecraft parity. |
| `paper` | PaperMC Fill API v3 | Industry-standard high-performance plugin server. |
| `folia` | PaperMC Fill API v3 | Multi-threaded regionized server fork of Paper for large networks. |
| `velocity` | PaperMC Fill API v3 | Modern, high-performance Minecraft proxy server. |
| `vanilla` | Mojang Piston Meta API | Official unmodified Mojang dedicated server. |
| `custom` | `CUSTOM_JAR_URL` | Download and run any custom server `.jar` from an HTTP(S) URL. |

Server JARs are **never** baked into the image at build time; `entrypoint.sh` downloads and updates `/data/server.jar` on container startup.

## Environment Variables

| Variable | Default | Description |
| --- | --- | --- |
| `SERVER_TYPE` | `purpur` | Engine to install/run: `purpur`, `leaf`, `leaves`, `paper`, `folia`, `velocity`, `vanilla`, `custom`. |
| `MINECRAFT_VERSION` | `latest` | Target Minecraft version (e.g. `1.21.4`, `1.21.11`, `26.3`) or `latest`. |
| `SERVER_BUILD` | `latest` | Specific build number or `latest`. |
| `CUSTOM_JAR_URL` | `""` | Direct HTTP(S) JAR URL (required when `SERVER_TYPE=custom`). |
| `SERVER_PORT` | `25565` | Server listening port (`1-65535`). |
| `SERVER_MEMORY` | `2G` | JVM heap size (`-Xms` and `-Xmx`, e.g. `1024M`, `4G`). |
| `EULA` | `TRUE` | Must be `TRUE` for non-proxy servers to accept the Minecraft EULA. |
| `AUTO_UPDATE` | `true` | Automatically checks/updates `/data/server.jar` on startup when enabled. |
| `USE_AIKAR_FLAGS` | `true` | Enables Aikar's recommended G1GC JVM flags (skipped for `velocity`). |
| `SYNC_SERVER_PROPERTIES` | `true` | Syncs `server-port` in `/data/server.properties` from `SERVER_PORT`. |
| `JVM_EXTRA_ARGS` | `""` | Extra JVM arguments appended before `-jar`. |
| `SERVER_EXTRA_ARGS` | `""` | Extra arguments appended after the server jar. |
| `MODRINTH_API_URL` | `https://api.modrinth.com/v2` | Modrinth REST API base URL. |
| `CONSOLE_FIFO` | `/tmp/minecraft-console.in` | Named pipe path for console commands. |

## Ports

| Port | Protocol | Description |
| --- | --- | --- |
| `25565` | `tcp` / `udp` | Default Minecraft game / proxy port (configurable via `SERVER_PORT`). |

## Volumes / Mounts

| Container Path | Purpose |
| --- | --- |
| `/data` | Persistent server JAR, world saves, configs, and `/data/plugins`. |
| `/backups` | Timestamped `.tar.gz` backup archives. |

## Management Scripts (`/app`)

### Panel Contract Scripts

| Script | Usage | Description |
| --- | --- | --- |
| `/app/send-command.sh` | `/app/send-command.sh "list"` | Sends a single-line command to the running server console FIFO. |
| `/app/backup.sh` | `/app/backup.sh` | Creates an atomic `.tar.gz` backup of `/data` in `/backups` (live or offline). |
| `/app/restore.sh` | `/app/restore.sh /backups/<archive>.tar.gz` | Safely restores a backup into `/data` with path-traversal and symlink checks. |

### Plugin & Modrinth Scripts

| Script | Usage | Description |
| --- | --- | --- |
| `/app/plugins-list.sh` | `/app/plugins-list.sh [--json]` | Lists enabled (`.jar`) and disabled (`.jar.disabled`) plugins in `/data/plugins`. |
| `/app/plugin-enable.sh` | `/app/plugin-enable.sh <name-or-file>` | Enables a disabled plugin (`.jar.disabled` -> `.jar`). |
| `/app/plugin-disable.sh` | `/app/plugin-disable.sh <name-or-file>` | Disables an enabled plugin (`.jar` -> `.jar.disabled`). |
| `/app/modrinth-search.sh` | `/app/modrinth-search.sh "<query>" [limit]` | Searches Modrinth for plugins. |
| `/app/modrinth-install.sh` | `/app/modrinth-install.sh <slug> [mc-version] [loader]` | Downloads a compatible plugin from Modrinth into `/data/plugins` with SHA-512 verification. |

Example workflow:

```bash
docker exec -u gameserver -w /app <container> /app/modrinth-search.sh "luckperms" 5
docker exec -u gameserver -w /app <container> /app/modrinth-install.sh luckperms
docker exec -u gameserver -w /app <container> /app/plugins-list.sh
docker exec -u gameserver -w /app <container> /app/plugin-disable.sh LuckPerms
docker exec -u gameserver -w /app <container> /app/plugin-enable.sh LuckPerms
```
