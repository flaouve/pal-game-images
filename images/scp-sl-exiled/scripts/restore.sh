#!/usr/bin/env bash
set -euo pipefail

readonly DATA_DIR="/data"
readonly BACKUPS_DIR="/backups"

if [[ "$#" -ne 1 ]]; then
    echo "Usage: $0 /backups/<archive-name>.tar.gz" >&2
    exit 1
fi

INPUT_ARCHIVE="$1"

if [[ -z "${INPUT_ARCHIVE}" ]]; then
    echo "ERROR: Archive path cannot be empty." >&2
    exit 1
fi

if [[ ! -d "${BACKUPS_DIR}" ]]; then
    echo "ERROR: Backups directory not found: ${BACKUPS_DIR}" >&2
    exit 1
fi

if [[ -L "${INPUT_ARCHIVE}" ]]; then
    echo "ERROR: Symlink archive files are not allowed." >&2
    exit 1
fi

if [[ ! -f "${INPUT_ARCHIVE}" ]]; then
    echo "ERROR: Archive file not found: ${INPUT_ARCHIVE}" >&2
    exit 1
fi

BACKUPS_REAL="$(realpath -e -- "${BACKUPS_DIR}")"
ARCHIVE_REAL="$(realpath -e -- "${INPUT_ARCHIVE}")"

if [[ "${ARCHIVE_REAL}" != "${BACKUPS_REAL}/"* ]]; then
    echo "ERROR: Archive must reside inside ${BACKUPS_DIR}." >&2
    exit 1
fi

if [[ "${ARCHIVE_REAL}" != *.tar.gz && "${ARCHIVE_REAL}" != *.tgz ]]; then
    echo "ERROR: Only .tar.gz or .tgz archives are supported." >&2
    exit 1
fi

# Validate against path traversal and absolute paths
while IFS= read -r member; do
    if [[ "${member}" == /* ]]; then
        echo "ERROR: Absolute path detected in archive: ${member}" >&2
        exit 1
    fi
    if [[ "${member}" == ".." || "${member}" == ../* || "${member}" == */.. || "${member}" == */../* ]]; then
        echo "ERROR: Unsafe path (path traversal) detected in archive: ${member}" >&2
        exit 1
    fi
done < <(tar -tzf "${ARCHIVE_REAL}")

# Reject special files (device/FIFO) and symlinks escaping /data
while IFS= read -r entry; do
    entry_type="${entry:0:1}"
    case "${entry_type}" in
        b|c|p)
            echo "ERROR: Disallowed special file detected in archive: ${entry}" >&2
            exit 1
            ;;
        l)
            if [[ "${entry}" == *" -> "* ]]; then
                link_target="${entry#* -> }"
                if [[ "${link_target}" == /* || "${link_target}" == ".." || "${link_target}" == ../* || "${link_target}" == */.. || "${link_target}" == */../* ]]; then
                    echo "ERROR: Unsafe symlink target detected in archive: ${entry}" >&2
                    exit 1
                fi
            fi
            ;;
    esac
done < <(tar -tvzf "${ARCHIVE_REAL}")

mkdir -p "${DATA_DIR}"
tar -xzf "${ARCHIVE_REAL}" -C "${DATA_DIR}" --no-same-owner --no-same-permissions

echo "Restore completed: ${ARCHIVE_REAL} -> ${DATA_DIR}"
exit 0
