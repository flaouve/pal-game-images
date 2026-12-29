#!/usr/bin/env bash
set -euo pipefail

# Always enforce ANSI color output
export TERM="${TERM:-xterm-256color}"
export COLORTERM="${COLORTERM:-truecolor}"
export FORCE_COLOR="${FORCE_COLOR:-1}"
export CLICOLOR_FORCE="${CLICOLOR_FORCE:-1}"
unset NO_COLOR

readonly C_RESET=$'\033[0m'
readonly C_INFO=$'\033[36m'
readonly C_OK=$'\033[32m'
readonly C_WARN=$'\033[33m'
readonly C_ERR=$'\033[31m'

# SCP: Secret Laboratory (EXILED) - Steam App ID 996560
readonly STEAM_APP_ID="996560"
readonly STEAMCMD_BIN="/opt/steamcmd/steamcmd.sh"
readonly EXILED_INSTALLER_URL="https://github.com/ExMod-Team/EXILED/releases/latest/download/Exiled.Installer-Linux"
readonly DATA_DIR="/data"
readonly BACKUPS_DIR="/backups"
readonly CONSOLE_FIFO="${CONSOLE_FIFO:-/tmp/scpsl-console.in}"

SERVER_PORT="${SERVER_PORT:-7777}"
AUTO_UPDATE="${AUTO_UPDATE:-true}"
VALIDATE_ON_UPDATE="${VALIDATE_ON_UPDATE:-false}"
STEAM_BETA="${STEAM_BETA:-}"
STEAM_BETA_PASSWORD="${STEAM_BETA_PASSWORD:-}"
EXILED_AUTO_UPDATE="${EXILED_AUTO_UPDATE:-true}"
EXILED_VERSION="${EXILED_VERSION:-}"
EXILED_PRE_RELEASE="${EXILED_PRE_RELEASE:-false}"
SERVER_CONFIG_DIR="${SERVER_CONFIG_DIR:-/data/config}"
SCP_SL_EXTRA_ARGS="${SCP_SL_EXTRA_ARGS:-}"
export ACCEPT_SCPSL_EULA="${ACCEPT_SCPSL_EULA:-TRUE}"

SERVER_PID=""
SHUTTING_DOWN=0

log() {
    printf '%s[scp-sl-exiled] %s%s %s\n' "${C_INFO}" "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" "${C_RESET}" "$*"
}

log_ok() {
    printf '%s[scp-sl-exiled] %s%s %s%s%s\n' "${C_OK}" "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" "${C_RESET}" "${C_OK}" "$*" "${C_RESET}"
}

log_warn() {
    printf '%s[scp-sl-exiled] %s%s %s%s%s\n' "${C_WARN}" "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" "${C_RESET}" "${C_WARN}" "$*" "${C_RESET}"
}

log_err() {
    printf '%s[scp-sl-exiled] %s%s %s%s%s\n' "${C_ERR}" "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" "${C_RESET}" "${C_ERR}" "$*" "${C_RESET}" >&2
}

if ! [[ "${SERVER_PORT}" =~ ^[0-9]+$ ]] || (( SERVER_PORT < 1 || SERVER_PORT > 65535 )); then
    log_err "ERROR: Invalid SERVER_PORT value: ${SERVER_PORT}"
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
    log_ok "SteamCMD completed."
}

install_exiled() {
    local installer_bin="/tmp/Exiled.Installer-Linux"
    local installer_args=(
        "--path" "${DATA_DIR}"
        "--appdata" "${SERVER_CONFIG_DIR}"
        "--exiled" "${SERVER_CONFIG_DIR}"
        "--skip-version-select"
        "--exit"
    )

    if [[ "${EXILED_PRE_RELEASE,,}" == "true" ]]; then
        installer_args+=("--pre-releases")
        log "EXILED pre-releases enabled."
    fi

    if [[ -n "${EXILED_VERSION}" && "${EXILED_VERSION}" != "latest" ]]; then
        installer_args+=("--target-version" "${EXILED_VERSION}")
        log "EXILED target version: ${EXILED_VERSION}"
    else
        log "Installing/updating latest EXILED release..."
    fi

    rm -f "${installer_bin}"
    curl -fsSL -o "${installer_bin}" "${EXILED_INSTALLER_URL}"
    chmod 0755 "${installer_bin}"

    # Run Exiled.Installer-Linux and remove temporary binary afterwards
    "${installer_bin}" "${installer_args[@]}"
    rm -f "${installer_bin}"
    log_ok "EXILED install/update completed."
}

if [[ "${AUTO_UPDATE,,}" == "true" ]] || [[ ! -f "${DATA_DIR}/LocalAdmin" ]]; then
    update_server
else
    log_warn "AUTO_UPDATE=false and LocalAdmin exists; skipping SteamCMD update."
fi

if [[ ! -f "${DATA_DIR}/LocalAdmin" ]]; then
    log_err "ERROR: ${DATA_DIR}/LocalAdmin not found."
    exit 1
fi
chmod +x "${DATA_DIR}/LocalAdmin"

EXILED_MARKER="${SERVER_CONFIG_DIR}/EXILED"
if [[ "${EXILED_AUTO_UPDATE,,}" == "true" ]] || [[ ! -d "${EXILED_MARKER}" ]]; then
    install_exiled
else
    log_warn "EXILED_AUTO_UPDATE=false and EXILED directory exists; skipping EXILED update."
fi

# Create and hold open a FIFO (named pipe) so /app/send-command.sh can send commands
rm -f "${CONSOLE_FIFO}"
mkfifo -m 0600 "${CONSOLE_FIFO}"
exec 3<>"${CONSOLE_FIFO}"

shutdown() {
    if (( SHUTTING_DOWN == 1 )); then
        return 0
    fi
    SHUTTING_DOWN=1
    log_warn "Shutdown signal received; stopping SCP:SL (EXILED) server gracefully..."

    if [[ -n "${SERVER_PID}" ]] && kill -0 "${SERVER_PID}" 2>/dev/null; then
        printf 'quit\n' > "${CONSOLE_FIFO}" 2>/dev/null || true

        local waited=0
        local max_wait=55
        while kill -0 "${SERVER_PID}" 2>/dev/null && (( waited < max_wait )); do
            sleep 1
            waited=$(( waited + 1 ))
        done

        if kill -0 "${SERVER_PID}" 2>/dev/null; then
            log_warn "Server did not stop within ${max_wait}s; sending SIGTERM..."
            kill -TERM "${SERVER_PID}" 2>/dev/null || true
            sleep 5
        fi

        if kill -0 "${SERVER_PID}" 2>/dev/null; then
            log_err "Server is still running; sending SIGKILL..."
            kill -KILL "${SERVER_PID}" 2>/dev/null || true
        fi

        wait "${SERVER_PID}" 2>/dev/null || true
    fi

    exec 3>&- || true
    rm -f "${CONSOLE_FIFO}"
    log_ok "SCP:SL (EXILED) server stopped."
    exit 0
}

trap shutdown SIGTERM SIGINT

LA_ARGS=(
    "./LocalAdmin"
    "${SERVER_PORT}"
    "--acceptEULA"
    "--useDefault"
    "--printStd"
)

if [[ -n "${SCP_SL_EXTRA_ARGS}" ]]; then
    read -r -a EXTRA_ARR <<< "${SCP_SL_EXTRA_ARGS}"
    LA_ARGS+=("${EXTRA_ARR[@]}")
fi

log "Starting LocalAdmin with ANSI PTY (port=${SERVER_PORT}, config=${TARGET_CONFIG})..."
cd "${DATA_DIR}"

if command -v script >/dev/null 2>&1; then
    LA_CMD="$(printf '%q ' "${LA_ARGS[@]}")"
    script -qefc "${LA_CMD}" /dev/null <&3 &
else
    "${LA_ARGS[@]}" <&3 &
fi
SERVER_PID=$!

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
