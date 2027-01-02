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
readonly C_DIM=$'\033[2m'
readonly C_ERR=$'\033[31m'

readonly PLUGINS_DIR="/data/plugins"
JSON_MODE=0

if [[ "${1:-}" == "--json" ]]; then
    JSON_MODE=1
elif [[ "$#" -gt 0 ]]; then
    printf '%sUsage:%s %s [--json]\n' "${C_WARN}" "${C_RESET}" "$0" >&2
    exit 1
fi

if [[ ! -d "${PLUGINS_DIR}" ]]; then
    printf '%sERROR: Plugins directory not found: %s%s\n' "${C_ERR}" "${PLUGINS_DIR}" "${C_RESET}" >&2
    exit 1
fi

shopt -s nullglob
enabled_files=("${PLUGINS_DIR}"/*.jar)
disabled_files=("${PLUGINS_DIR}"/*.jar.disabled)
shopt -u nullglob

if (( JSON_MODE == 1 )); then
    items=()
    for f in "${enabled_files[@]}"; do
        [[ -f "${f}" && ! -L "${f}" ]] || continue
        name="$(basename -- "${f}")"
        size="$(stat -c '%s' -- "${f}")"
        items+=("$(jq -nc --arg name "${name}" --arg status "enabled" --argjson size "${size}" '{name:$name,status:$status,size_bytes:$size}')")
    done
    for f in "${disabled_files[@]}"; do
        [[ -f "${f}" && ! -L "${f}" ]] || continue
        name="$(basename -- "${f}")"
        size="$(stat -c '%s' -- "${f}")"
        items+=("$(jq -nc --arg name "${name}" --arg status "disabled" --argjson size "${size}" '{name:$name,status:$status,size_bytes:$size}')")
    done
    if [[ "${#items[@]}" -eq 0 ]]; then
        printf '[]\n'
    else
        printf '%s\n' "${items[@]}" | jq -s '.'
    fi
    exit 0
fi

printf '%s[plugins]%s Directory: %s\n' "${C_INFO}" "${C_RESET}" "${PLUGINS_DIR}"

total=0
for f in "${enabled_files[@]}"; do
    [[ -f "${f}" && ! -L "${f}" ]] || continue
    name="$(basename -- "${f}")"
    size_h="$(du -h -- "${f}" | awk '{print $1}')"
    printf '  %s[ENABLED ]%s %-42s %s%s%s\n' "${C_OK}" "${C_RESET}" "${name}" "${C_DIM}" "${size_h}" "${C_RESET}"
    total=$(( total + 1 ))
done

for f in "${disabled_files[@]}"; do
    [[ -f "${f}" && ! -L "${f}" ]] || continue
    name="$(basename -- "${f}")"
    size_h="$(du -h -- "${f}" | awk '{print $1}')"
    printf '  %s[DISABLED]%s %-42s %s%s%s\n' "${C_WARN}" "${C_RESET}" "${name}" "${C_DIM}" "${size_h}" "${C_RESET}"
    total=$(( total + 1 ))
done

if (( total == 0 )); then
    printf '  %s(no plugins installed)%s\n' "${C_DIM}" "${C_RESET}"
fi

printf '%s[plugins]%s Total: %d plugin(s)\n' "${C_INFO}" "${C_RESET}" "${total}"
exit 0
