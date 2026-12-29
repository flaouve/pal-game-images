#!/usr/bin/env bash
set -euo pipefail

readonly DATA_DIR="/data"
readonly BACKUPS_DIR="/backups"

if [[ "$#" -ne 1 ]]; then
    echo "Kullanım: $0 /backups/<arsiv-adi>.tar.gz" >&2
    exit 1
fi

INPUT_ARCHIVE="$1"

if [[ -z "${INPUT_ARCHIVE}" ]]; then
    echo "HATA: Arşiv yolu boş olamaz." >&2
    exit 1
fi

if [[ ! -d "${BACKUPS_DIR}" ]]; then
    echo "HATA: Yedek dizini bulunamadı: ${BACKUPS_DIR}" >&2
    exit 1
fi

if [[ -L "${INPUT_ARCHIVE}" ]]; then
    echo "HATA: Symlink arşiv dosyaları kabul edilmez." >&2
    exit 1
fi

if [[ ! -f "${INPUT_ARCHIVE}" ]]; then
    echo "HATA: Arşiv dosyası bulunamadı: ${INPUT_ARCHIVE}" >&2
    exit 1
fi

BACKUPS_REAL="$(realpath -e -- "${BACKUPS_DIR}")"
ARCHIVE_REAL="$(realpath -e -- "${INPUT_ARCHIVE}")"

if [[ "${ARCHIVE_REAL}" != "${BACKUPS_REAL}/"* ]]; then
    echo "HATA: Arşiv yalnızca ${BACKUPS_DIR} dizini içinden geri yüklenebilir." >&2
    exit 1
fi

if [[ "${ARCHIVE_REAL}" != *.tar.gz && "${ARCHIVE_REAL}" != *.tgz ]]; then
    echo "HATA: Yalnızca .tar.gz veya .tgz arşivleri desteklenir." >&2
    exit 1
fi

# Path traversal ve mutlak yol kontrolü
while IFS= read -r member; do
    if [[ "${member}" == /* ]]; then
        echo "HATA: Arşivde mutlak yol tespit edildi: ${member}" >&2
        exit 1
    fi
    if [[ "${member}" == ".." || "${member}" == ../* || "${member}" == */.. || "${member}" == */../* ]]; then
        echo "HATA: Arşivde güvensiz yol (path traversal) tespit edildi: ${member}" >&2
        exit 1
    fi
done < <(tar -tzf "${ARCHIVE_REAL}")

# Özel dosya (device/FIFO) ve /data dışına çıkan symlink kontrolü
while IFS= read -r entry; do
    entry_type="${entry:0:1}"
    case "${entry_type}" in
        b|c|p)
            echo "HATA: Arşivde izin verilmeyen özel dosya tespit edildi: ${entry}" >&2
            exit 1
            ;;
        l)
            if [[ "${entry}" == *" -> "* ]]; then
                link_target="${entry#* -> }"
                if [[ "${link_target}" == /* || "${link_target}" == ".." || "${link_target}" == ../* || "${link_target}" == */.. || "${link_target}" == */../* ]]; then
                    echo "HATA: Arşivde güvensiz symlink hedefi tespit edildi: ${entry}" >&2
                    exit 1
                fi
            fi
            ;;
    esac
done < <(tar -tvzf "${ARCHIVE_REAL}")

mkdir -p "${DATA_DIR}"
tar -xzf "${ARCHIVE_REAL}" -C "${DATA_DIR}" --no-same-owner --no-same-permissions

echo "Geri yükleme tamamlandı: ${ARCHIVE_REAL} -> ${DATA_DIR}"
exit 0
