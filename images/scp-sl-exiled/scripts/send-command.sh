#!/usr/bin/env bash
set -euo pipefail

readonly CONSOLE_FIFO="${CONSOLE_FIFO:-/tmp/scpsl-console.in}"

if [[ "$#" -ne 1 ]]; then
    echo "Kullanım: $0 \"<command>\"" >&2
    exit 1
fi

COMMAND="$1"

if [[ -z "${COMMAND}" ]]; then
    echo "HATA: Gönderilecek komut boş olamaz." >&2
    exit 1
fi

# Satır sonu enjeksiyonunu engelle (tek satır konsol komutu)
if [[ "${COMMAND}" == *$'\n'* || "${COMMAND}" == *$'\r'* ]]; then
    echo "HATA: Komut satır sonu karakteri içeremez." >&2
    exit 1
fi

if [[ ! -p "${CONSOLE_FIFO}" ]]; then
    echo "HATA: Konsol kanalı hazır değil (${CONSOLE_FIFO}). Sunucu çalışıyor mu?" >&2
    exit 1
fi

if command -v timeout >/dev/null 2>&1; then
    timeout 5 bash -c 'printf "%s\n" "$1" > "$2"' _ "${COMMAND}" "${CONSOLE_FIFO}"
else
    printf '%s\n' "${COMMAND}" > "${CONSOLE_FIFO}"
fi

exit 0
