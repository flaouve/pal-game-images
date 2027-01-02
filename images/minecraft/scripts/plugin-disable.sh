#!/usr/bin/env bash
set -euo pipefail

export TERM="${TERM:-xterm-256color}"
export COLORTERM="${COLORTERM:-truecolor}"
export FORCE_COLOR="${FORCE_COLOR:-1}"
export CLICOLOR_FORCE="${CLICOLOR_FORCE:-1}"
unset NO_COLOR

readonly C_RESET=$'\033[0m'
readonly C_OK=$'\033[32m'
readonly C_WARN=$'\033[33m'
readonly C_ERR=$'\033[31m'

readonly PLUGINS_DIR="/data/plugins"

if [[ "$#" -ne 1 ]]; then
    printf '%sUsage:%s %s <plugin-name-or-filename>\n' "${C_WARN}" "${C_RESET}" "$0" >&2
    exit 1
fi

INPUT="$1"
if [[ -z "${INPUT}" ]]; then
    printf '%sERROR: Plugin name cannot be empty.%s\n' "${C_ERR}" "${C_RESET}" >&2
    exit 1
fi

# Reject path traversal and directory separators
if [[ "${INPUT}" == */* || "${INPUT}" == *".."* ]]; then
    printf '%sERROR: Invalid plugin name (must be a filename inside %s).%s\n' "${C_ERR}" "${PLUGINS_DIR}" "${C_RESET}" >&2
    exit 1
fi

BASE_NAME="${INPUT%.disabled}"
BASE_NAME="${BASE_NAME%.jar}"
ENABLED_PATH="${PLUGINS_DIR}/${BASE_NAME}.jar"
DISABLED_PATH="${PLUGINS_DIR}/${BASE_NAME}.jar.disabled"

if [[ -L "${ENABLED_PATH}" || -L "${DISABLED_PATH}" ]]; then
    printf '%sERROR: Symlink plugin files are not allowed.%s\n' "${C_ERR}" "${C_RESET}" >&2
    exit 1
fi

if [[ -f "${DISABLED_PATH}" && ! -f "${ENABLED_PATH}" ]]; then
    printf '%s[plugins]%s Plugin is already disabled: %s\n' "${C_WARN}" "${C_RESET}" "${DISABLED_PATH}"
    exit 0
fi

if [[ ! -f "${ENABLED_PATH}" ]]; then
    printf '%sERROR: Enabled plugin not found: %s%s\n' "${C_ERR}" "${ENABLED_PATH}" "${C_RESET}" >&2
    exit 1
fi

if [[ -e "${DISABLED_PATH}" ]]; then
    printf '%sERROR: Target already exists: %s%s\n' "${C_ERR}" "${DISABLED_PATH}" "${C_RESET}" >&2
    exit 1
fi

mv -- "${ENABLED_PATH}" "${DISABLED_PATH}"
printf '%s[plugins]%s Disabled: %s (restart/reload server to apply)\n' "${C_OK}" "${C_RESET}" "$(basename -- "${DISABLED_PATH}")"
exit 0
