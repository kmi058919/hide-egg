#!/usr/bin/env bash
# Run tests/cloud/smoke.luau on the published place via the Luau Execution API.
# Usage: scripts/cloud-smoke.sh [--dry-run] [versionNumber]
set -euo pipefail
cd "$(dirname "$0")/.."
DRY=0
V=""
for a in "$@"; do
	case "$a" in
	--dry-run) DRY=1 ;;
	*) V="$a" ;;
	esac
done
# shellcheck source=scripts/cloud-config.sh
source scripts/cloud-config.sh

API=https://apis.roblox.com/cloud/v2
if [ -n "$V" ]; then
	URL="$API/universes/$U/places/$P/versions/$V/luau-execution-session-tasks"
else
	URL="$API/universes/$U/places/$P/luau-execution-session-tasks"
fi
REQ=$(jq -n --rawfile s tests/cloud/smoke.luau '{script: $s, timeout: "120s"}')

if [ "$DRY" = 1 ]; then
	echo "DRY RUN: POST $URL (request JSON ${#REQ} bytes); nothing sent"
	exit 0
fi

# curl with 429 backoff. Prints body; non-2xx exits 1 with the body shown. No key, no header logging.
call() {
	local method=$1 url=$2 data=${3:-} delay=5 out code
	for _ in 1 2 3 4 5 6; do
		if [ -n "$data" ]; then
			out=$(curl -sS -w '\n%{http_code}' -X "$method" "$url" -H "Content-Type: application/json" -d "$data")
		else
			out=$(curl -sS -w '\n%{http_code}' -X "$method" "$url")
		fi
		code=${out##*$'\n'}
		out=${out%$'\n'*}
		if [ "$code" = 429 ]; then
			echo "429 rate limited, retrying in ${delay}s" >&2
			sleep "$delay"
			delay=$((delay * 2))
			continue
		fi
		if [[ "$code" != 2* ]]; then
			echo "HTTP $code from $method $url (401/403 usually means a missing scope): $out" >&2
			return 1
		fi
		printf '%s' "$out"
		return 0
	done
	echo "still rate limited after retries: $url" >&2
	return 1
}

RESP=$(call POST "$URL" "$REQ")
TASK=$(printf '%s' "$RESP" | jq -r '.path // empty')
if [ -z "$TASK" ]; then
	echo "no path in response: $RESP" >&2
	exit 1
fi
echo "task: $TASK"

STATE=$(printf '%s' "$RESP" | jq -r '.state // "UNKNOWN"')
TASK_JSON=$RESP
for _ in $(seq 1 100); do # 100 x 3 s = 5 min
	case "$STATE" in COMPLETE | FAILED | CANCELLED) break ;; esac
	sleep 3
	TASK_JSON=$(call GET "$API/$TASK")
	STATE=$(printf '%s' "$TASK_JSON" | jq -r '.state // "UNKNOWN"')
done
echo "state: $STATE"
case "$STATE" in COMPLETE | FAILED | CANCELLED) ;; *)
	echo "timed out waiting for the task" >&2
	exit 1
	;;
esac

LOGS=$(call GET "$API/$TASK/logs")
LOGTEXT=$(printf '%s' "$LOGS" | jq -r '.luauExecutionSessionTaskLogs[]?.messages[]?')
printf '%s\n' "$LOGTEXT"
printf '%s' "$TASK_JSON" | jq -r 'if .error then "error: \(.error | tojson)" else empty end'
RESULTS=$(printf '%s' "$TASK_JSON" | jq -r '.output.results // [] | map(tostring) | join("\n")')

if [ "$STATE" = COMPLETE ] && printf '%s\n%s\n' "$LOGTEXT" "$RESULTS" | grep -q 'SMOKE OK'; then
	echo "SMOKE OK (cloud)"
	exit 0
fi
echo "smoke test did not pass" >&2
exit 1
