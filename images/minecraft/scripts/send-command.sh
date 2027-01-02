#!/usr/bin/env bash
set -euo pipefail

export TERM="${TERM:-xterm-256color}"
export COLORTERM="${COLORTERM:-truecolor}"
export FORCE_COLOR="${FORCE_COLOR:-1}"
export CLICOLOR_FORCE="${CLICOLOR_FORCE:-1}"
unset NO_COLOR

readonly C_RESET=$'\033[0m'
readonly C_WARN=$'\033[33m'
readonly C_ERR=$'\033[31m'

readonly CONSOLE_FIFO="${CONSOLE_FIFO:-/tmp/minecraft-console.in}"

if [[ "$#" -ne 1 ]]; then
    printf '%sUsage:%s %s "<command>"\n' "${C_WARN}" "${C_RESET}" "$0" >&2
    exit 1
fi

COMMAND="$1"

if [[ -z "${COMMAND}" ]]; then
    printf '%sERROR: Command cannot be empty.%s\n' "${C_ERR}" "${C_RESET}" >&2
    exit 1
fi

# Prevent newline injection (single-line console command only)
if [[ "${COMMAND}" == *$'\n'* || "${COMMAND}" == *$'\r'* ]]; then
    printf '%sERROR: Command cannot contain newline characters.%s\n' "${C_ERR}" "${C_RESET}" >&2
    exit 1
fi

if [[ ! -p "${CONSOLE_FIFO}" ]]; then
    printf '%sERROR: Console pipe is not ready (%s). Is the server running?%s\n' "${C_ERR}" "${CONSOLE_FIFO}" "${C_RESET}" >&2
    exit 1
fi

if command -v timeout >/dev/null 2>&1; then
    timeout 5 bash -c 'printf "%s\n" "$1" > "$2"' _ "${COMMAND}" "${CONSOLE_FIFO}"
else
    printf '%s\n' "${COMMAND}" > "${CONSOLE_FIFO}"
fi

exit 0
