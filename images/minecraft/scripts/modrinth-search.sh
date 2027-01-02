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

readonly USER_AGENT="pal-game-images/1.0 (https://github.com/flaouve/pal-game-images)"
readonly MODRINTH_API_URL="${MODRINTH_API_URL:-https://api.modrinth.com/v2}"

if [[ "$#" -lt 1 || "$#" -gt 2 ]]; then
    printf '%sUsage:%s %s "<query>" [limit]\n' "${C_WARN}" "${C_RESET}" "$0" >&2
    exit 1
fi

QUERY="$1"
LIMIT="${2:-10}"

if [[ -z "${QUERY}" ]]; then
    printf '%sERROR: Search query cannot be empty.%s\n' "${C_ERR}" "${C_RESET}" >&2
    exit 1
fi

if ! [[ "${LIMIT}" =~ ^[0-9]+$ ]] || (( LIMIT < 1 || LIMIT > 50 )); then
    printf '%sERROR: Limit must be an integer between 1 and 50.%s\n' "${C_ERR}" "${C_RESET}" >&2
    exit 1
fi

printf '%s[modrinth]%s Searching plugins for "%s" (limit=%d)...\n' "${C_INFO}" "${C_RESET}" "${QUERY}" "${LIMIT}"

RESPONSE="$(curl -fsSLG \
    -H "User-Agent: ${USER_AGENT}" \
    --data-urlencode "query=${QUERY}" \
    --data-urlencode 'facets=[["project_type:plugin"]]' \
    --data-urlencode "limit=${LIMIT}" \
    "${MODRINTH_API_URL}/search")"

COUNT="$(jq -r '.hits | length' <<< "${RESPONSE}")"
if (( COUNT == 0 )); then
    printf '%s[modrinth]%s No matching plugins found.\n' "${C_WARN}" "${C_RESET}"
    exit 0
fi

jq -r '.hits[] | [.slug, .title, (.downloads | tostring), (.description | gsub("[\\r\\n]+"; " ") | .[0:72])] | @tsv' <<< "${RESPONSE}" \
    | while IFS=$'\t' read -r slug title downloads desc; do
        printf '  %s%-26s%s %-24s %s(%s dl)%s %s\n' \
            "${C_OK}" "${slug}" "${C_RESET}" "${title}" "${C_DIM}" "${downloads}" "${C_RESET}" "${desc}"
    done

printf '%s[modrinth]%s Install with: /app/modrinth-install.sh <slug>\n' "${C_INFO}" "${C_RESET}"
exit 0
