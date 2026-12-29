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
readonly C_ERR=$'\033[31m'

readonly DATA_DIR="/data"
readonly BACKUPS_DIR="/backups"

if [[ ! -d "${DATA_DIR}" ]]; then
    printf '%sERROR: Data directory not found: %s%s\n' "${C_ERR}" "${DATA_DIR}" "${C_RESET}" >&2
    exit 1
fi

mkdir -p "${BACKUPS_DIR}"

TIMESTAMP="$(date -u +'%Y%m%dT%H%M%SZ')"
ARCHIVE_NAME="scp-sl-exiled-backup-${TIMESTAMP}.tar.gz"
FINAL_PATH="${BACKUPS_DIR}/${ARCHIVE_NAME}"
TMP_PATH="${BACKUPS_DIR}/.${ARCHIVE_NAME}.$$.tmp"

cleanup() {
    rm -f "${TMP_PATH}"
}
trap cleanup EXIT

printf '%s[backup]%s Creating archive %s...\n' "${C_INFO}" "${C_RESET}" "${ARCHIVE_NAME}" >&2

TAR_EXIT=0
tar --warning=no-file-changed -czf "${TMP_PATH}" -C "${DATA_DIR}" . || TAR_EXIT=$?

# GNU tar: 0 = success, 1 = file changed as we read it (acceptable for live backups)
if (( TAR_EXIT > 1 )); then
    printf '%sERROR: Failed to create backup archive (tar exit code: %s).%s\n' "${C_ERR}" "${TAR_EXIT}" "${C_RESET}" >&2
    exit "${TAR_EXIT}"
fi

mv -f "${TMP_PATH}" "${FINAL_PATH}"
trap - EXIT

printf '%s[backup]%s Backup created: %s\n' "${C_OK}" "${C_RESET}" "${FINAL_PATH}" >&2
echo "${FINAL_PATH}"
exit 0
