# Pal Game Images

An independent monorepo producing **Pal Game Panel (`ovh-game-panel`)** compatible Docker images for game servers and publishing them to GitHub Container Registry (`ghcr.io`) via GitHub Actions.

## Supported Games

| Game | Directory | Image Address | Default Port |
| --- | --- | --- | --- |
| SCP: Secret Laboratory (Vanilla) | [`images/scp-sl`](images/scp-sl/README.md) | `ghcr.io/flaouve/pal-game-images-scp-sl:latest` | `7777/udp` |
| SCP: Secret Laboratory (EXILED) | [`images/scp-sl-exiled`](images/scp-sl-exiled/README.md) | `ghcr.io/flaouve/pal-game-images-scp-sl-exiled:latest` | `7777/udp` |
| Minecraft (Multi-Engine) | [`images/minecraft`](images/minecraft/README.md) | `ghcr.io/flaouve/pal-game-images-minecraft:latest` | `25565/tcp`, `25565/udp` |

## Container Contract Summary

All images adhere to the following shared contract (see [`GEMINI.md`](GEMINI.md) for full rules):

- User: `gameserver` (`10001:10001`, non-root)
- Directories:
  - `/app` — Panel management scripts (`send-command.sh`, `backup.sh`, `restore.sh`)
  - `/data` — Persistent game files and configuration (volume mount)
  - `/backups` — Backup archives (`.tar.gz`, volume mount)
- Game files are never baked into the image at build time; they are downloaded to `/data` on first startup.
- Graceful shutdown is handled on `SIGTERM` / `SIGINT` (`stopTimeoutSeconds: 70`).

## Building & Publishing

- Each game tracks its Semantic Version (`major.minor.patch`) in `images/<game>/VERSION`.
- Push to `main`: Changed game images are published to `ghcr.io` with `:<version>` (e.g. `:1.0.0`) and `:latest` (no `:sha-...` tags).
- Tag push `v*` (e.g. `v1.0.0`): Published with `:1.0.0` and `:latest`.
- `pull_request`: Build verification only (no push).
- Manual trigger: GitHub Actions -> **Build and Publish Game Images** -> **Run workflow** to select a specific game or `all`.
