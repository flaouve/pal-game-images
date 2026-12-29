#!/usr/bin/env bash
set -euo pipefail

readonly DATA_DIR="/data"
readonly BACKUPS_DIR="/backups"

if [[ ! -d "${DATA_DIR}" ]]; then
    echo "ERROR: Data directory not found: ${DATA_DIR}" >&2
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

TAR_EXIT=0
tar --warning=no-file-changed -czf "${TMP_PATH}" -C "${DATA_DIR}" . || TAR_EXIT=$?

# GNU tar: 0 = success, 1 = file changed as we read it (acceptable for live backups)
if (( TAR_EXIT > 1 )); then
    echo "ERROR: Failed to create backup archive (tar exit code: ${TAR_EXIT})." >&2
    exit "${TAR_EXIT}"
fi

mv -f "${TMP_PATH}" "${FINAL_PATH}"
trap - EXIT

echo "${FINAL_PATH}"
exit 0
