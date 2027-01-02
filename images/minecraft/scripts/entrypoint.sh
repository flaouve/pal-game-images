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

readonly USER_AGENT="pal-game-images/1.0 (https://github.com/flaouve/pal-game-images)"
readonly DATA_DIR="/data"
readonly BACKUPS_DIR="/backups"
readonly PLUGINS_DIR="${DATA_DIR}/plugins"
readonly SERVER_JAR="${DATA_DIR}/server.jar"
readonly META_FILE="${DATA_DIR}/.server-meta"
readonly MC_VERSION_FILE="${DATA_DIR}/.mc-version"
readonly CONSOLE_FIFO="${CONSOLE_FIFO:-/tmp/minecraft-console.in}"

SERVER_TYPE="${SERVER_TYPE:-purpur}"
SERVER_TYPE="${SERVER_TYPE,,}"
MINECRAFT_VERSION="${MINECRAFT_VERSION:-latest}"
SERVER_BUILD="${SERVER_BUILD:-latest}"
CUSTOM_JAR_URL="${CUSTOM_JAR_URL:-}"
SERVER_PORT="${SERVER_PORT:-25565}"
SERVER_MEMORY="${SERVER_MEMORY:-2G}"
EULA="${EULA:-TRUE}"
AUTO_UPDATE="${AUTO_UPDATE:-true}"
USE_AIKAR_FLAGS="${USE_AIKAR_FLAGS:-true}"
SYNC_SERVER_PROPERTIES="${SYNC_SERVER_PROPERTIES:-true}"
JVM_EXTRA_ARGS="${JVM_EXTRA_ARGS:-}"
SERVER_EXTRA_ARGS="${SERVER_EXTRA_ARGS:-}"

SERVER_PID=""
SHUTTING_DOWN=0

log() {
    printf '%s[minecraft] %s%s %s\n' "${C_INFO}" "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" "${C_RESET}" "$*"
}

log_ok() {
    printf '%s[minecraft] %s%s %s%s%s\n' "${C_OK}" "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" "${C_RESET}" "${C_OK}" "$*" "${C_RESET}"
}

log_warn() {
    printf '%s[minecraft] %s%s %s%s%s\n' "${C_WARN}" "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" "${C_RESET}" "${C_WARN}" "$*" "${C_RESET}"
}

log_err() {
    printf '%s[minecraft] %s%s %s%s%s\n' "${C_ERR}" "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" "${C_RESET}" "${C_ERR}" "$*" "${C_RESET}" >&2
}

api_get() {
    curl -fsSL --retry 3 --retry-delay 2 -H "User-Agent: ${USER_AGENT}" -H "Accept: application/json" "$1"
}

validate_inputs() {
    case "${SERVER_TYPE}" in
        purpur|leaf|leaves|paper|folia|velocity|vanilla|custom) ;;
        *)
            log_err "ERROR: Unsupported SERVER_TYPE '${SERVER_TYPE}'. Supported: purpur, leaf, leaves, paper, folia, velocity, vanilla, custom."
            exit 1
            ;;
    esac

    if ! [[ "${SERVER_PORT}" =~ ^[0-9]+$ ]] || (( SERVER_PORT < 1 || SERVER_PORT > 65535 )); then
        log_err "ERROR: Invalid SERVER_PORT value: ${SERVER_PORT}"
        exit 1
    fi

    if ! [[ "${SERVER_MEMORY}" =~ ^[0-9]+[mMgG]$ ]]; then
        log_err "ERROR: Invalid SERVER_MEMORY value '${SERVER_MEMORY}' (expected e.g. 2G or 1024M)."
        exit 1
    fi

    if [[ "${SERVER_TYPE}" == "custom" ]]; then
        if [[ -z "${CUSTOM_JAR_URL}" ]] || ! [[ "${CUSTOM_JAR_URL}" =~ ^https?:// ]]; then
            log_err "ERROR: SERVER_TYPE=custom requires a valid http(s) CUSTOM_JAR_URL."
            exit 1
        fi
    fi

    if [[ "${MINECRAFT_VERSION}" != "latest" ]] && ! [[ "${MINECRAFT_VERSION}" =~ ^[a-zA-Z0-9._-]+$ ]]; then
        log_err "ERROR: Invalid MINECRAFT_VERSION '${MINECRAFT_VERSION}'."
        exit 1
    fi

    if [[ "${SERVER_BUILD}" != "latest" ]] && ! [[ "${SERVER_BUILD}" =~ ^[a-zA-Z0-9._-]+$ ]]; then
        log_err "ERROR: Invalid SERVER_BUILD '${SERVER_BUILD}'."
        exit 1
    fi
}

RESOLVED_VERSION=""
RESOLVED_BUILD=""
DOWNLOAD_URL=""

resolve_purpur() {
    local ver="${MINECRAFT_VERSION}"
    local build="${SERVER_BUILD}"

    if [[ "${ver}" == "latest" ]]; then
        ver="$(api_get "https://api.purpurmc.org/v2/purpur/" | jq -r '.metadata.current // .versions[-1]')"
    fi
    if [[ -z "${ver}" || "${ver}" == "null" ]]; then
        log_err "ERROR: Failed to resolve Purpur version."
        exit 1
    fi

    if [[ "${build}" == "latest" ]]; then
        build="$(api_get "https://api.purpurmc.org/v2/purpur/${ver}" | jq -r '.builds.latest')"
    fi
    if [[ -z "${build}" || "${build}" == "null" ]]; then
        log_err "ERROR: Failed to resolve Purpur build for version ${ver}."
        exit 1
    fi

    RESOLVED_VERSION="${ver}"
    RESOLVED_BUILD="${build}"
    DOWNLOAD_URL="https://api.purpurmc.org/v2/purpur/${ver}/${build}/download"
}

resolve_papermc_v3() {
    local project="$1"
    local ver="${MINECRAFT_VERSION}"
    local build="${SERVER_BUILD}"
    local api_base="https://fill.papermc.io/v3/projects/${project}"

    if [[ "${ver}" == "latest" ]]; then
        ver="$(api_get "${api_base}" | jq -r '
            [.versions | to_entries[] | .value[]] as $all
            | ($all | map(select(test("-(rc|pre|snapshot)"; "i") | not)) | .[0])
            // $all[0]
        ')"
    fi
    if [[ -z "${ver}" || "${ver}" == "null" ]]; then
        log_err "ERROR: Failed to resolve ${project} version from PaperMC Fill v3 API."
        exit 1
    fi

    local builds_json
    builds_json="$(api_get "${api_base}/versions/${ver}/builds")"

    local selected
    if [[ "${build}" == "latest" ]]; then
        selected="$(jq -c '(map(select(.channel == "STABLE")) | .[0]) // .[0]' <<< "${builds_json}")"
    else
        selected="$(jq -c --arg b "${build}" 'map(select((.id | tostring) == $b)) | .[0]' <<< "${builds_json}")"
    fi

    if [[ -z "${selected}" || "${selected}" == "null" ]]; then
        log_err "ERROR: Failed to resolve ${project} build '${build}' for version ${ver}."
        exit 1
    fi

    RESOLVED_VERSION="${ver}"
    RESOLVED_BUILD="$(jq -r '.id' <<< "${selected}")"
    DOWNLOAD_URL="$(jq -r '.downloads."server:default".url // empty' <<< "${selected}")"
    if [[ -z "${DOWNLOAD_URL}" ]]; then
        log_err "ERROR: PaperMC Fill v3 API did not return a server download URL for ${project} ${ver} build ${RESOLVED_BUILD}."
        exit 1
    fi
}

resolve_leaf() {
    local ver="${MINECRAFT_VERSION}"
    local release_json

    if [[ "${ver}" == "latest" ]]; then
        release_json="$(api_get "https://api.github.com/repos/Winds-Studio/Leaf/releases?per_page=10" \
            | jq -c '[.[] | select(.draft == false and .prerelease == false and ([.assets[].name | endswith(".jar")] | any))] | .[0]')"
    else
        release_json="$(api_get "https://api.github.com/repos/Winds-Studio/Leaf/releases/tags/ver-${ver}")"
    fi

    if [[ -z "${release_json}" || "${release_json}" == "null" ]]; then
        log_err "ERROR: Failed to resolve Leaf release for version '${ver}'."
        exit 1
    fi

    local tag asset_name
    tag="$(jq -r '.tag_name // empty' <<< "${release_json}")"
    asset_name="$(jq -r '[.assets[] | select(.name | endswith(".jar"))][0].name // empty' <<< "${release_json}")"
    DOWNLOAD_URL="$(jq -r '[.assets[] | select(.name | endswith(".jar"))][0].browser_download_url // empty' <<< "${release_json}")"

    if [[ -z "${DOWNLOAD_URL}" || -z "${asset_name}" ]]; then
        log_err "ERROR: No .jar asset found in Leaf release '${tag}'."
        exit 1
    fi

    RESOLVED_VERSION="${tag#ver-}"
    RESOLVED_BUILD="${asset_name%.jar}"
}

resolve_leaves() {
    local ver="${MINECRAFT_VERSION}"
    local build="${SERVER_BUILD}"
    local api_base="https://api.leavesmc.org/v2/projects/leaves"

    if [[ "${ver}" == "latest" ]]; then
        ver="$(api_get "${api_base}" | jq -r '.versions[-1]')"
    fi
    if [[ -z "${ver}" || "${ver}" == "null" ]]; then
        log_err "ERROR: Failed to resolve Leaves version."
        exit 1
    fi

    local builds_json selected file_name
    builds_json="$(api_get "${api_base}/versions/${ver}/builds")"

    if [[ "${build}" == "latest" ]]; then
        selected="$(jq -c '.builds[-1]' <<< "${builds_json}")"
    else
        selected="$(jq -c --arg b "${build}" '.builds | map(select((.build | tostring) == $b)) | .[0]' <<< "${builds_json}")"
    fi

    if [[ -z "${selected}" || "${selected}" == "null" ]]; then
        log_err "ERROR: Failed to resolve Leaves build '${build}' for version ${ver}."
        exit 1
    fi

    RESOLVED_VERSION="${ver}"
    RESOLVED_BUILD="$(jq -r '.build' <<< "${selected}")"
    file_name="$(jq -r '.downloads.application.name // empty' <<< "${selected}")"
    if [[ -z "${file_name}" ]]; then
        log_err "ERROR: Leaves API did not return an application filename."
        exit 1
    fi
    DOWNLOAD_URL="${api_base}/versions/${ver}/builds/${RESOLVED_BUILD}/downloads/${file_name}"
}

resolve_vanilla() {
    local ver="${MINECRAFT_VERSION}"
    local manifest version_url

    manifest="$(api_get "https://piston-meta.mojang.com/mc/game/version_manifest_v2.json")"
    if [[ "${ver}" == "latest" ]]; then
        ver="$(jq -r '.latest.release' <<< "${manifest}")"
    fi

    version_url="$(jq -r --arg v "${ver}" '.versions[] | select(.id == $v) | .url' <<< "${manifest}" | head -n 1)"
    if [[ -z "${version_url}" ]]; then
        log_err "ERROR: Vanilla version '${ver}' not found in Mojang manifest."
        exit 1
    fi

    DOWNLOAD_URL="$(api_get "${version_url}" | jq -r '.downloads.server.url // empty')"
    if [[ -z "${DOWNLOAD_URL}" ]]; then
        log_err "ERROR: No server jar download found for Vanilla ${ver}."
        exit 1
    fi

    RESOLVED_VERSION="${ver}"
    RESOLVED_BUILD="official"
}

download_server_jar() {
    case "${SERVER_TYPE}" in
        purpur)   resolve_purpur ;;
        leaf)     resolve_leaf ;;
        leaves)   resolve_leaves ;;
        paper)    resolve_papermc_v3 "paper" ;;
        folia)    resolve_papermc_v3 "folia" ;;
        velocity) resolve_papermc_v3 "velocity" ;;
        vanilla)  resolve_vanilla ;;
        custom)
            RESOLVED_VERSION="${MINECRAFT_VERSION}"
            RESOLVED_BUILD="custom"
            DOWNLOAD_URL="${CUSTOM_JAR_URL}"
            ;;
    esac

    local desired_meta="${SERVER_TYPE}|${RESOLVED_VERSION}|${RESOLVED_BUILD}|${DOWNLOAD_URL}"
    if [[ -f "${SERVER_JAR}" && -f "${META_FILE}" ]]; then
        local current_meta
        current_meta="$(<"${META_FILE}")"
        if [[ "${current_meta}" == "${desired_meta}" ]]; then
            log_ok "Server jar is already up to date (${SERVER_TYPE} ${RESOLVED_VERSION} build ${RESOLVED_BUILD})."
            return 0
        fi
    fi

    log "Downloading ${SERVER_TYPE} (${RESOLVED_VERSION}, build ${RESOLVED_BUILD})..."
    local tmp_jar="${DATA_DIR}/.server.jar.$$.tmp"
    rm -f "${tmp_jar}"
    if ! curl -fsSL --retry 3 --retry-delay 2 -H "User-Agent: ${USER_AGENT}" -o "${tmp_jar}" "${DOWNLOAD_URL}"; then
        rm -f "${tmp_jar}"
        log_err "ERROR: Failed to download server jar from ${DOWNLOAD_URL}"
        exit 1
    fi

    if [[ ! -s "${tmp_jar}" ]]; then
        rm -f "${tmp_jar}"
        log_err "ERROR: Downloaded server jar is empty."
        exit 1
    fi

    mv -f "${tmp_jar}" "${SERVER_JAR}"
    printf '%s\n' "${desired_meta}" > "${META_FILE}"
    printf '%s\n' "${RESOLVED_VERSION}" > "${MC_VERSION_FILE}"
    log_ok "Downloaded ${SERVER_JAR} (${SERVER_TYPE} ${RESOLVED_VERSION}, build ${RESOLVED_BUILD})."
}

sync_server_properties() {
    local props="${DATA_DIR}/server.properties"
    if [[ "${SERVER_TYPE}" == "velocity" ]]; then
        return 0
    fi
    if [[ "${SYNC_SERVER_PROPERTIES,,}" != "true" ]]; then
        return 0
    fi

    if [[ ! -f "${props}" ]]; then
        printf 'server-port=%s\n' "${SERVER_PORT}" > "${props}"
        return 0
    fi

    if grep -qE '^server-port=' "${props}"; then
        sed -i "s/^server-port=.*/server-port=${SERVER_PORT}/" "${props}"
    else
        printf '\nserver-port=%s\n' "${SERVER_PORT}" >> "${props}"
    fi
}

validate_inputs

mkdir -p "${DATA_DIR}" "${PLUGINS_DIR}"
if [[ -w "${BACKUPS_DIR}" ]]; then
    mkdir -p "${BACKUPS_DIR}"
fi

# Enforce EULA for non-proxy servers
if [[ "${SERVER_TYPE}" != "velocity" ]]; then
    if [[ "${EULA^^}" == "TRUE" ]]; then
        printf 'eula=true\n' > "${DATA_DIR}/eula.txt"
    else
        log_err "ERROR: You must accept the Minecraft EULA by setting EULA=TRUE."
        exit 1
    fi
fi

if [[ "${AUTO_UPDATE,,}" == "true" ]] || [[ ! -f "${SERVER_JAR}" ]]; then
    download_server_jar
else
    log_warn "AUTO_UPDATE=false and ${SERVER_JAR} exists; skipping download/update."
fi

if [[ ! -f "${SERVER_JAR}" ]]; then
    log_err "ERROR: ${SERVER_JAR} not found."
    exit 1
fi

sync_server_properties

# Create and hold open a FIFO (named pipe) so /app/send-command.sh can send commands
rm -f "${CONSOLE_FIFO}"
mkfifo -m 0600 "${CONSOLE_FIFO}"
exec 3<>"${CONSOLE_FIFO}"

shutdown() {
    if (( SHUTTING_DOWN == 1 )); then
        return 0
    fi
    SHUTTING_DOWN=1
    log_warn "Shutdown signal received; stopping ${SERVER_TYPE} server gracefully..."

    if [[ -n "${SERVER_PID}" ]] && kill -0 "${SERVER_PID}" 2>/dev/null; then
        local stop_cmd="stop"
        if [[ "${SERVER_TYPE}" == "velocity" ]]; then
            stop_cmd="end"
        fi
        printf '%s\n' "${stop_cmd}" > "${CONSOLE_FIFO}" 2>/dev/null || true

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
    log_ok "Minecraft server stopped."
    exit 0
}

trap shutdown SIGTERM SIGINT

JAVA_ARGS=(
    "-Xms${SERVER_MEMORY}"
    "-Xmx${SERVER_MEMORY}"
    "-Dterminal.jline=false"
    "-Dterminal.ansi=true"
)

if [[ "${USE_AIKAR_FLAGS,,}" == "true" && "${SERVER_TYPE}" != "velocity" ]]; then
    JAVA_ARGS+=(
        "-XX:+UseG1GC"
        "-XX:+ParallelRefProcEnabled"
        "-XX:MaxGCPauseMillis=200"
        "-XX:+UnlockExperimentalVMOptions"
        "-XX:+DisableExplicitGC"
        "-XX:+AlwaysPreTouch"
        "-XX:G1NewSizePercent=30"
        "-XX:G1MaxNewSizePercent=40"
        "-XX:G1HeapRegionSize=8M"
        "-XX:G1ReservePercent=20"
        "-XX:G1HeapWastePercent=5"
        "-XX:G1MixedGCCountTarget=4"
        "-XX:InitiatingHeapOccupancyPercent=15"
        "-XX:G1MixedGCLiveThresholdPercent=90"
        "-XX:G1RSetUpdatingPauseTimePercent=5"
        "-XX:SurvivorRatio=32"
        "-XX:+PerfDisableSharedMem"
        "-XX:MaxTenuringThreshold=1"
        "-Dusing.aikars.flags=https://mcflags.emc.gs"
        "-Daikars.new.flags=true"
    )
fi

if [[ -n "${JVM_EXTRA_ARGS}" ]]; then
    read -r -a JVM_EXTRA_ARR <<< "${JVM_EXTRA_ARGS}"
    JAVA_ARGS+=("${JVM_EXTRA_ARR[@]}")
fi

JAVA_ARGS+=("-jar" "${SERVER_JAR}")

if [[ "${SERVER_TYPE}" != "velocity" ]]; then
    JAVA_ARGS+=("--nogui")
fi

if [[ -n "${SERVER_EXTRA_ARGS}" ]]; then
    read -r -a SERVER_EXTRA_ARR <<< "${SERVER_EXTRA_ARGS}"
    JAVA_ARGS+=("${SERVER_EXTRA_ARR[@]}")
fi

log "Starting ${SERVER_TYPE} with ANSI PTY (memory=${SERVER_MEMORY}, port=${SERVER_PORT}, java=$(java -version 2>&1 | head -n 1))..."
cd "${DATA_DIR}"

if command -v script >/dev/null 2>&1; then
    JAVA_CMD="$(printf '%q ' java "${JAVA_ARGS[@]}")"
    script -qefc "${JAVA_CMD}" /dev/null <&3 &
else
    java "${JAVA_ARGS[@]}" <&3 &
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
log "Minecraft server exited (exit code: ${EXIT_CODE})."
exit "${EXIT_CODE}"
