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

readonly DATA_DIR="/data"
readonly BACKUPS_DIR="/backups"

if [[ "$#" -ne 1 ]]; then
    printf '%sUsage:%s %s /backups/<archive-name>.tar.gz\n' "${C_WARN}" "${C_RESET}" "$0" >&2
    exit 1
fi

INPUT_ARCHIVE="$1"

if [[ -z "${INPUT_ARCHIVE}" ]]; then
    printf '%sERROR: Archive path cannot be empty.%s\n' "${C_ERR}" "${C_RESET}" >&2
    exit 1
fi

if [[ ! -d "${BACKUPS_DIR}" ]]; then
    printf '%sERROR: Backups directory not found: %s%s\n' "${C_ERR}" "${BACKUPS_DIR}" "${C_RESET}" >&2
    exit 1
fi

if [[ -L "${INPUT_ARCHIVE}" ]]; then
    printf '%sERROR: Symlink archive files are not allowed.%s\n' "${C_ERR}" "${C_RESET}" >&2
    exit 1
fi

if [[ ! -f "${INPUT_ARCHIVE}" ]]; then
    printf '%sERROR: Archive file not found: %s%s\n' "${C_ERR}" "${INPUT_ARCHIVE}" "${C_RESET}" >&2
    exit 1
fi

BACKUPS_REAL="$(realpath -e -- "${BACKUPS_DIR}")"
ARCHIVE_REAL="$(realpath -e -- "${INPUT_ARCHIVE}")"

if [[ "${ARCHIVE_REAL}" != "${BACKUPS_REAL}/"* ]]; then
    printf '%sERROR: Archive must reside inside %s.%s\n' "${C_ERR}" "${BACKUPS_DIR}" "${C_RESET}" >&2
    exit 1
fi

if [[ "${ARCHIVE_REAL}" != *.tar.gz && "${ARCHIVE_REAL}" != *.tgz ]]; then
    printf '%sERROR: Only .tar.gz or .tgz archives are supported.%s\n' "${C_ERR}" "${C_RESET}" >&2
    exit 1
fi

# Validate against path traversal and absolute paths
while IFS= read -r member; do
    if [[ "${member}" == /* ]]; then
        printf '%sERROR: Absolute path detected in archive: %s%s\n' "${C_ERR}" "${member}" "${C_RESET}" >&2
        exit 1
    fi
    if [[ "${member}" == ".." || "${member}" == ../* || "${member}" == */.. || "${member}" == */../* ]]; then
        printf '%sERROR: Unsafe path (path traversal) detected in archive: %s%s\n' "${C_ERR}" "${member}" "${C_RESET}" >&2
        exit 1
    fi
done < <(tar -tzf "${ARCHIVE_REAL}")

# Reject special files (device/FIFO) and symlinks escaping /data
while IFS= read -r entry; do
    entry_type="${entry:0:1}"
    case "${entry_type}" in
        b|c|p)
            printf '%sERROR: Disallowed special file detected in archive: %s%s\n' "${C_ERR}" "${entry}" "${C_RESET}" >&2
            exit 1
            ;;
        l)
            if [[ "${entry}" == *" -> "* ]]; then
                link_target="${entry#* -> }"
                if [[ "${link_target}" == /* || "${link_target}" == ".." || "${link_target}" == ../* || "${link_target}" == */.. || "${link_target}" == */../* ]]; then
                    printf '%sERROR: Unsafe symlink target detected in archive: %s%s\n' "${C_ERR}" "${entry}" "${C_RESET}" >&2
                    exit 1
                fi
            fi
            ;;
    esac
done < <(tar -tvzf "${ARCHIVE_REAL}")

mkdir -p "${DATA_DIR}"
tar -xzf "${ARCHIVE_REAL}" -C "${DATA_DIR}" --no-same-owner --no-same-permissions

printf '%sRestore completed:%s %s -> %s\n' "${C_OK}" "${C_RESET}" "${ARCHIVE_REAL}" "${DATA_DIR}"
exit 0
