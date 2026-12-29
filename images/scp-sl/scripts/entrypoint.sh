#!/usr/bin/env bash
set -euo pipefail

# SCP: Secret Laboratory (Vanilla) - Steam App ID 996560
readonly STEAM_APP_ID="996560"
readonly STEAMCMD_BIN="/opt/steamcmd/steamcmd.sh"
readonly DATA_DIR="/data"
readonly BACKUPS_DIR="/backups"
readonly CONSOLE_FIFO="${CONSOLE_FIFO:-/tmp/scpsl-console.in}"

SERVER_PORT="${SERVER_PORT:-7777}"
AUTO_UPDATE="${AUTO_UPDATE:-true}"
VALIDATE_ON_UPDATE="${VALIDATE_ON_UPDATE:-false}"
STEAM_BETA="${STEAM_BETA:-}"
STEAM_BETA_PASSWORD="${STEAM_BETA_PASSWORD:-}"
SERVER_CONFIG_DIR="${SERVER_CONFIG_DIR:-/data/config}"
SCP_SL_EXTRA_ARGS="${SCP_SL_EXTRA_ARGS:-}"
export ACCEPT_SCPSL_EULA="${ACCEPT_SCPSL_EULA:-TRUE}"

SERVER_PID=""
SHUTTING_DOWN=0

log() {
    printf '[scp-sl] %s %s\n' "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" "$*"
}

if ! [[ "${SERVER_PORT}" =~ ^[0-9]+$ ]] || (( SERVER_PORT < 1 || SERVER_PORT > 65535 )); then
    log "ERROR: Invalid SERVER_PORT value: ${SERVER_PORT}" >&2
    exit 1
fi

mkdir -p "${DATA_DIR}" "${SERVER_CONFIG_DIR}/SCP Secret Laboratory" "${HOME}/.config"
if [[ -w "${BACKUPS_DIR}" ]]; then
    mkdir -p "${BACKUPS_DIR}"
fi

# Point SCP:SL Linux config storage to the persistent SERVER_CONFIG_DIR (/data/config)
export XDG_CONFIG_HOME="${SERVER_CONFIG_DIR}"
CONFIG_LINK="${HOME}/.config/SCP Secret Laboratory"
TARGET_CONFIG="${SERVER_CONFIG_DIR}/SCP Secret Laboratory"
if [[ -L "${CONFIG_LINK}" ]]; then
    rm -f "${CONFIG_LINK}"
elif [[ -d "${CONFIG_LINK}" ]]; then
    rm -rf "${CONFIG_LINK}"
fi
ln -s "${TARGET_CONFIG}" "${CONFIG_LINK}"

update_server() {
    local app_update_args=("${STEAM_APP_ID}")
    if [[ -n "${STEAM_BETA}" ]]; then
        app_update_args+=("-beta" "${STEAM_BETA}")
        if [[ -n "${STEAM_BETA_PASSWORD}" ]]; then
            app_update_args+=("-betapassword" "${STEAM_BETA_PASSWORD}")
        fi
        log "Steam beta branch selected: ${STEAM_BETA}"
    else
        log "Steam branch: public (default)"
    fi

    if [[ "${VALIDATE_ON_UPDATE,,}" == "true" ]]; then
        app_update_args+=("validate")
        log "SteamCMD file validation (validate) is enabled."
    fi

    log "Downloading/updating SCP:SL Dedicated Server (${STEAM_APP_ID}) via SteamCMD..."
    "${STEAMCMD_BIN}" \
        +force_install_dir "${DATA_DIR}" \
        +login anonymous \
        +app_info_update 1 \
        +app_update "${app_update_args[@]}" \
        +quit
    log "SteamCMD completed."
}

if [[ "${AUTO_UPDATE,,}" == "true" ]] || [[ ! -f "${DATA_DIR}/LocalAdmin" ]]; then
    update_server
else
    log "AUTO_UPDATE=false and LocalAdmin exists; skipping update."
fi

if [[ ! -f "${DATA_DIR}/LocalAdmin" ]]; then
    log "ERROR: ${DATA_DIR}/LocalAdmin not found." >&2
    exit 1
fi
chmod +x "${DATA_DIR}/LocalAdmin"

# Create and hold open a FIFO (named pipe) so /app/send-command.sh can send commands
rm -f "${CONSOLE_FIFO}"
mkfifo -m 0600 "${CONSOLE_FIFO}"
exec 3<>"${CONSOLE_FIFO}"

shutdown() {
    if (( SHUTTING_DOWN == 1 )); then
        return 0
    fi
    SHUTTING_DOWN=1
    log "Shutdown signal received; stopping SCP:SL server gracefully..."

    if [[ -n "${SERVER_PID}" ]] && kill -0 "${SERVER_PID}" 2>/dev/null; then
        # Send graceful shutdown command to the LocalAdmin console
        printf 'quit\n' > "${CONSOLE_FIFO}" 2>/dev/null || true

        local waited=0
        local max_wait=55
        while kill -0 "${SERVER_PID}" 2>/dev/null && (( waited < max_wait )); do
            sleep 1
            waited=$(( waited + 1 ))
        done

        if kill -0 "${SERVER_PID}" 2>/dev/null; then
            log "Server did not stop within ${max_wait}s; sending SIGTERM..."
            kill -TERM "${SERVER_PID}" 2>/dev/null || true
            sleep 5
        fi

        if kill -0 "${SERVER_PID}" 2>/dev/null; then
            log "Server is still running; sending SIGKILL..."
            kill -KILL "${SERVER_PID}" 2>/dev/null || true
        fi

        wait "${SERVER_PID}" 2>/dev/null || true
    fi

    exec 3>&- || true
    rm -f "${CONSOLE_FIFO}"
    log "SCP:SL server stopped."
    exit 0
}

trap shutdown SIGTERM SIGINT

LA_ARGS=(
    "--acceptEULA"
    "--useDefault"
    "--printStd"
)

if [[ -n "${SCP_SL_EXTRA_ARGS}" ]]; then
    read -r -a EXTRA_ARR <<< "${SCP_SL_EXTRA_ARGS}"
    LA_ARGS+=("${EXTRA_ARR[@]}")
fi

log "Starting LocalAdmin (port=${SERVER_PORT}, config=${TARGET_CONFIG})..."
cd "${DATA_DIR}"
./LocalAdmin "${SERVER_PORT}" "${LA_ARGS[@]}" <&3 &
SERVER_PID=$!

# wait is interrupted when a signal arrives; the trap handles graceful shutdown
EXIT_CODE=0
while kill -0 "${SERVER_PID}" 2>/dev/null; do
    wait "${SERVER_PID}" || EXIT_CODE=$?
    if (( SHUTTING_DOWN == 1 )); then
        exit 0
    fi
done

exec 3>&- || true
rm -f "${CONSOLE_FIFO}"
log "LocalAdmin exited (exit code: ${EXIT_CODE})."
exit "${EXIT_CODE}"
