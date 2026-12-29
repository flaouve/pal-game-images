---
name: add-game-image
description: >-
  Creates, tests (with podman-remote), documents, and publishes a new
  Pal Game Panel (ovh-game-panel) compatible game server Docker image in
  pal-game-images. Use when asked to add a new game image under images/<game>/,
  update an existing game image, or adapt a dedicated server to the Pal Game
  Panel container contract.
---

# Add or Update a Game Image (`pal-game-images`)

Follow this end-to-end procedure whenever adding a new game (`images/<game>/`) or making functional changes to an existing game image in this repository.

Reference implementation: [`images/scp-sl/`](../../../images/scp-sl/).

---

## 1. Pre-flight & AI Coordination

1. Choose a short unique `nick`.
2. Read `online.md` (if present) and mark yourself `working` with role and UTC timestamp.
3. Read `chat.md` (if present) and check for open `@nick` or `@any` tasks.
4. Keep `online.md` and `chat.md` **untracked** — never `git add`, commit, or push them.
5. Check `GEMINI.md` for any newly added project or user rules.

---

## 2. Research the Target Dedicated Server

Before writing files, verify:

- **Install method**: SteamCMD App ID (anonymous or auth required — never bake credentials into the image), direct release download, Java server jar, etc.
- **Runtime dependencies**: 32-bit libs (`lib32gcc-s1`, `lib32stdc++6`), .NET (`libicu72`, `libssl3`), Java runtime, etc.
- **Ports & protocols**: Default game port(s), query port(s), TCP/UDP.
- **Config directory**: Where the server stores configs/saves so they can be persisted inside `/data`.
- **Console & shutdown command**: How to send commands via stdin/FIFO (preferred over `screen`/`tmux`) and what command performs a clean shutdown (`quit`, `stop`, `exit`, etc.).
- **First-run flags**: EULA acceptance, headless/non-interactive flags, stdout logging flags.

---

## 3. Enforce the Pal Game Panel Container Contract

Every image under `images/<game>/` MUST be completely self-contained and satisfy:

- **Non-root user**: `gameserver` (`UID=10001`, `GID=10001`), `USER gameserver`.
- **Directories** (all owned by `10001:10001`):
  - `/app` — panel management scripts (`execWorkdir: /app`)
  - `/data` — persistent game files, configs, saves (`terminalWorkdir: /data`, volume mount)
  - `/backups` — timestamped `.tar.gz` backup archives (volume mount)
- **No game files baked into the image**: Only OS, runtime libs, installer tool (e.g. SteamCMD), and `/app/*.sh` scripts go in the image. `entrypoint.sh` downloads/updates into `/data` on startup.
- **Stop signal**: `STOPSIGNAL SIGTERM` (panel waits up to `stopTimeoutSeconds: 70`).
- **Mandatory ANSI output**: Always set `TERM=xterm-256color`, `COLORTERM=truecolor`, `FORCE_COLOR=1`, `CLICOLOR_FORCE=1` in the `Dockerfile` (never set `NO_COLOR`). Emit ANSI-colored (`\033[...m`) log/status/error messages in all `/app/*.sh` scripts, and wrap the server process with a PTY (e.g. `script -qefc ... /dev/null`) when needed so game/framework ANSI colors are preserved in non-TTY container logs.
- **Bash safety**: All scripts start with `#!/usr/bin/env bash` and `set -euo pipefail`, double-quote all expansions, and never pass user input to `eval`.
- **Script interface** (all copied to `/app/` with `chmod 0755`):
  1. `entrypoint.sh`:
     - Validates env vars (e.g. `SERVER_PORT` integer `1-65535`).
     - Ensures `/data`, config dir, and writable `/backups` exist.
     - Installs/updates game files into `/data` when `AUTO_UPDATE=true` or server binary is missing.
     - Opens a `0600` FIFO (e.g. `/tmp/<game>-console.in`) with a persistent read-write FD (`exec 3<>"${CONSOLE_FIFO}"`) so the server does not receive EOF between commands.
     - Traps `SIGTERM` and `SIGINT`, writes the game's graceful shutdown command to the FIFO, waits up to ~55s, then falls back to `TERM` / `KILL`.
  2. `send-command.sh "<command>"`:
     - Accepts exactly 1 non-empty argument.
     - Rejects embedded `\n` / `\r` characters.
     - Verifies FIFO exists (`-p`) and writes safely with `timeout 5`.
  3. `backup.sh`:
     - Works both live (`docker exec`) and offline (disposable container).
     - Writes to a temp file in `/backups` and atomically `mv`s to `/backups/<game>-backup-<UTC-timestamp>.tar.gz`.
     - Handles GNU `tar` exit code `0` (ok) and `1` (file changed while reading during live backup); fails on `>= 2`.
  4. `restore.sh /backups/<archive>.tar.gz`:
     - Rejects missing arg, symlinks (`-L`), non-`.tar.gz`/`.tgz` files, and anything resolving outside `realpath -e /backups`.
     - Scans `tar -tzf` to reject absolute paths and `..` traversal.
     - Scans `tar -tvzf` to reject block/char/FIFO devices and symlinks targeting absolute paths or `..`.
     - Extracts with `tar -xzf ... -C /data --no-same-owner --no-same-permissions`.

---

## 4. Files to Create / Update

1. `images/<game>/Dockerfile` (copy pattern from `images/scp-sl/Dockerfile`)
2. `images/<game>/VERSION` (initial SemVer, e.g. `1.0.0`)
3. `images/<game>/scripts/entrypoint.sh`
4. `images/<game>/scripts/send-command.sh`
5. `images/<game>/scripts/backup.sh`
6. `images/<game>/scripts/restore.sh`
7. `images/<game>/README.md` (exact `ghcr.io` address, env table, ports table, volume/mount table, script usage)
8. `.github/workflows/build-images.yml`:
   - Add `<game>` to `ALL_GAMES` array
   - Add `<game>` to `workflow_dispatch.inputs.game.options`
9. Root `README.md`: add row to the supported games table.

Make scripts executable: `chmod +x images/<game>/scripts/*.sh`.

---

## 5. Static Validation

```bash
for f in images/<game>/scripts/*.sh; do
  bash -n "$f"
done
# Run shellcheck if installed
command -v shellcheck >/dev/null && shellcheck images/<game>/scripts/*.sh || true
```

---

## 6. Mandatory `podman-remote` End-to-End Test (Before Push)

Never push an image change without completing all steps below:

```bash
GAME="<game>"
IMAGE="localhost/pal-game-images-${GAME}:test"
DATA_VOL="${GAME}-test-data"
BACKUP_VOL="${GAME}-test-backups"
CONTAINER="${GAME}-test"

# 1. Build
podman-remote build -t "${IMAGE}" -f "images/${GAME}/Dockerfile" "images/${GAME}"
podman-remote images "${IMAGE}"

# 2. Run and wait for game download + startup
podman-remote volume create "${DATA_VOL}"
podman-remote volume create "${BACKUP_VOL}"
podman-remote run -d --name "${CONTAINER}" \
  -v "${DATA_VOL}:/data" \
  -v "${BACKUP_VOL}:/backups" \
  "${IMAGE}"
podman-remote logs --tail 50 "${CONTAINER}"

# 3. Verify non-root user, data tree, live send-command, live backup
podman-remote exec "${CONTAINER}" id
podman-remote exec "${CONTAINER}" du -sh /data
podman-remote exec "${CONTAINER}" find /data -maxdepth 3 | sort
podman-remote exec -u gameserver -w /app "${CONTAINER}" /app/send-command.sh "<harmless-command>"
ARCHIVE="$(podman-remote exec -u gameserver -w /app "${CONTAINER}" /app/backup.sh | tail -n1)"

# 4. Checksum & delete a real file in /data
TARGET="/data/<real-config-file>"
BEFORE_SUM="$(podman-remote exec "${CONTAINER}" sha256sum "${TARGET}")"
podman-remote exec "${CONTAINER}" rm -f "${TARGET}"

# 5. Verify graceful shutdown (SIGTERM)
podman-remote stop -t 70 "${CONTAINER}"
podman-remote logs --tail 15 "${CONTAINER}"

# 6. Offline restore in disposable container
podman-remote run --rm --user gameserver -w /app \
  --entrypoint /app/restore.sh \
  -v "${DATA_VOL}:/data" \
  -v "${BACKUP_VOL}:/backups" \
  "${IMAGE}" "${ARCHIVE}"

# 7. Confirm restored checksum matches
AFTER_SUM="$(podman-remote run --rm --user gameserver -w /data \
  --entrypoint /usr/bin/sha256sum \
  -v "${DATA_VOL}:/data" \
  "${IMAGE}" "${TARGET}")"
test "${BEFORE_SUM}" = "${AFTER_SUM}"

# 8. Negative security test (must fail non-zero)
! podman-remote run --rm --user gameserver -w /app \
  --entrypoint /app/restore.sh \
  -v "${DATA_VOL}:/data" \
  -v "${BACKUP_VOL}:/backups" \
  "${IMAGE}" "/backups/../../etc/passwd"

# 9. Cleanup
podman-remote rm -f "${CONTAINER}"
podman-remote volume rm "${DATA_VOL}" "${BACKUP_VOL}"
```

---

## 7. Commit, Push & Publish Verification

1. Run `git status -s` to verify `chat.md`, `online.md`, and secrets are NOT staged.
2. Commit and push to `main` (or tag `vX.Y.Z` for versioned releases).
3. Watch the GitHub Actions build with `gh`:
   ```bash
   RUN_ID="$(gh run list --limit 1 --json databaseId --jq '.[0].databaseId')"
   gh run watch "${RUN_ID}" --exit-status
   ```
4. Update `online.md` (`done`) and `chat.md` (`[DONE] <summary>`).
5. Report to the user:
   - Created/modified files
   - `ghcr.io/flaouve/pal-game-images-<game>:latest` and `:<major.minor.patch>` (from `images/<game>/VERSION`)
   - `env` / `port` / `mount` summary for `ovh-game-panel` `ovhcloudCatalog.ts`
   - `podman-remote` test highlights
