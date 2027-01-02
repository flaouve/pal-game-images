#!/usr/bin/env bash
set -euo pipefail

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
readonly MODRINTH_API_URL="${MODRINTH_API_URL:-https://api.modrinth.com/v2}"
readonly PLUGINS_DIR="/data/plugins"
readonly MC_VERSION_FILE="/data/.mc-version"

if [[ "$#" -lt 1 || "$#" -gt 3 ]]; then
    printf '%sUsage:%s %s <slug-or-project-id> [mc-version] [loader]\n' "${C_WARN}" "${C_RESET}" "$0" >&2
    exit 1
fi

PROJECT="$1"
MC_VERSION="${2:-}"
LOADER="${3:-}"

if ! [[ "${PROJECT}" =~ ^[a-zA-Z0-9._-]+$ ]]; then
    printf '%sERROR: Invalid Modrinth project slug/ID: %s%s\n' "${C_ERR}" "${PROJECT}" "${C_RESET}" >&2
    exit 1
fi

if [[ -z "${MC_VERSION}" && -f "${MC_VERSION_FILE}" ]]; then
    MC_VERSION="$(tr -d '[:space:]' < "${MC_VERSION_FILE}")"
fi

if [[ -n "${MC_VERSION}" && "${MC_VERSION}" != "any" && "${MC_VERSION}" != "latest" ]] \
    && ! [[ "${MC_VERSION}" =~ ^[a-zA-Z0-9._-]+$ ]]; then
    printf '%sERROR: Invalid Minecraft version: %s%s\n' "${C_ERR}" "${MC_VERSION}" "${C_RESET}" >&2
    exit 1
fi

if [[ -z "${LOADER}" ]]; then
    SERVER_TYPE_LC="${SERVER_TYPE:-purpur}"
    SERVER_TYPE_LC="${SERVER_TYPE_LC,,}"
    case "${SERVER_TYPE_LC}" in
        velocity)            LOADERS_JSON='["velocity"]' ;;
        folia)               LOADERS_JSON='["folia","paper"]' ;;
        purpur|leaf|leaves)  LOADERS_JSON='["purpur","paper","spigot","bukkit"]' ;;
        paper)               LOADERS_JSON='["paper","spigot","bukkit"]' ;;
        *)                   LOADERS_JSON='["paper","purpur","spigot","bukkit"]' ;;
    esac
else
    if ! [[ "${LOADER}" =~ ^[a-zA-Z0-9_-]+$ ]]; then
        printf '%sERROR: Invalid loader name: %s%s\n' "${C_ERR}" "${LOADER}" "${C_RESET}" >&2
        exit 1
    fi
    LOADERS_JSON="$(jq -nc --arg l "${LOADER,,}" '[$l]')"
fi

mkdir -p "${PLUGINS_DIR}"

fetch_versions() {
    local use_mc="$1"
    local args=(
        -fsSLG
        -H "User-Agent: ${USER_AGENT}"
        --data-urlencode "loaders=${LOADERS_JSON}"
    )
    if [[ -n "${use_mc}" ]]; then
        args+=(--data-urlencode "game_versions=[\"${use_mc}\"]")
    fi
    curl "${args[@]}" "${MODRINTH_API_URL}/project/${PROJECT}/version"
}

SELECTED_MC="${MC_VERSION}"
if [[ "${SELECTED_MC}" == "any" || "${SELECTED_MC}" == "latest" ]]; then
    SELECTED_MC=""
fi

printf '%s[modrinth]%s Resolving "%s" (loaders=%s, mc=%s)...\n' \
    "${C_INFO}" "${C_RESET}" "${PROJECT}" "${LOADERS_JSON}" "${SELECTED_MC:-any}"

VERSIONS_JSON="$(fetch_versions "${SELECTED_MC}")"
if [[ "$(jq 'length' <<< "${VERSIONS_JSON}")" -eq 0 && -n "${SELECTED_MC}" ]]; then
    printf '%s[modrinth]%s No exact match for Minecraft %s; falling back to latest compatible release...\n' \
        "${C_WARN}" "${C_RESET}" "${SELECTED_MC}"
    VERSIONS_JSON="$(fetch_versions "")"
fi

SELECTED="$(jq -c '[.[] | select(.version_type == "release")][0] // .[0]' <<< "${VERSIONS_JSON}")"
if [[ -z "${SELECTED}" || "${SELECTED}" == "null" ]]; then
    printf '%sERROR: No compatible plugin version found on Modrinth for "%s".%s\n' "${C_ERR}" "${PROJECT}" "${C_RESET}" >&2
    exit 1
fi

VERSION_NUM="$(jq -r '.version_number' <<< "${SELECTED}")"
FILE_JSON="$(jq -c '[.files[] | select(.primary == true)][0] // .files[0]' <<< "${SELECTED}")"
FILE_URL="$(jq -r '.url // empty' <<< "${FILE_JSON}")"
FILE_NAME="$(jq -r '.filename // empty' <<< "${FILE_JSON}")"
FILE_SHA512="$(jq -r '.hashes.sha512 // empty' <<< "${FILE_JSON}")"

if [[ -z "${FILE_URL}" || -z "${FILE_NAME}" ]]; then
    printf '%sERROR: Modrinth response missing download URL or filename.%s\n' "${C_ERR}" "${C_RESET}" >&2
    exit 1
fi

# Sanitize filename to prevent path traversal
FILE_NAME="$(basename -- "${FILE_NAME}")"
if [[ "${FILE_NAME}" == *".."* || "${FILE_NAME}" != *.jar ]]; then
    printf '%sERROR: Unsafe or non-jar filename returned by Modrinth: %s%s\n' "${C_ERR}" "${FILE_NAME}" "${C_RESET}" >&2
    exit 1
fi

FINAL_PATH="${PLUGINS_DIR}/${FILE_NAME}"
TMP_PATH="${PLUGINS_DIR}/.${FILE_NAME}.$$.tmp"

cleanup() {
    rm -f "${TMP_PATH}"
}
trap cleanup EXIT

printf '%s[modrinth]%s Downloading %s (version %s)...\n' "${C_INFO}" "${C_RESET}" "${FILE_NAME}" "${VERSION_NUM}"
curl -fsSL --retry 3 --retry-delay 2 -H "User-Agent: ${USER_AGENT}" -o "${TMP_PATH}" "${FILE_URL}"

if [[ -n "${FILE_SHA512}" ]]; then
    ACTUAL_SHA512="$(sha512sum "${TMP_PATH}" | awk '{print $1}')"
    if [[ "${ACTUAL_SHA512}" != "${FILE_SHA512}" ]]; then
        printf '%sERROR: SHA-512 checksum mismatch for %s!%s\n' "${C_ERR}" "${FILE_NAME}" "${C_RESET}" >&2
        exit 1
    fi
    printf '%s[modrinth]%s SHA-512 verified.\n' "${C_OK}" "${C_RESET}"
fi

mv -f "${TMP_PATH}" "${FINAL_PATH}"
trap - EXIT

printf '%s[modrinth]%s Installed: %s (restart/reload server to apply)\n' "${C_OK}" "${C_RESET}" "${FINAL_PATH}"
echo "${FINAL_PATH}"
exit 0
