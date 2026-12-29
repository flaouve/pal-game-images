#!/usr/bin/env bash
set -euo pipefail

readonly CONSOLE_FIFO="${CONSOLE_FIFO:-/tmp/scpsl-console.in}"

if [[ "$#" -ne 1 ]]; then
    echo "Usage: $0 \"<command>\"" >&2
    exit 1
fi

COMMAND="$1"

if [[ -z "${COMMAND}" ]]; then
    echo "ERROR: Command cannot be empty." >&2
    exit 1
fi

# Prevent newline injection (single-line console command only)
if [[ "${COMMAND}" == *$'\n'* || "${COMMAND}" == *$'\r'* ]]; then
    echo "ERROR: Command cannot contain newline characters." >&2
    exit 1
fi

if [[ ! -p "${CONSOLE_FIFO}" ]]; then
    echo "ERROR: Console pipe is not ready (${CONSOLE_FIFO}). Is the server running?" >&2
    exit 1
fi

if command -v timeout >/dev/null 2>&1; then
    timeout 5 bash -c 'printf "%s\n" "$1" > "$2"' _ "${COMMAND}" "${CONSOLE_FIFO}"
else
    printf '%s\n' "${COMMAND}" > "${CONSOLE_FIFO}"
fi

exit 0
