#!/usr/bin/env bash
# Publish build/HideAnEgg.rbxlx to the test place via Open Cloud. Usage: scripts/publish.sh [--dry-run]
set -euo pipefail
cd "$(dirname "$0")/.."
DRY=0
case "${1:-}" in
"") ;;
--dry-run) DRY=1 ;;
*)
	echo "usage: scripts/publish.sh [--dry-run]" >&2
	exit 64
	;;
esac
[ "$#" -le 1 ] || { echo "usage: scripts/publish.sh [--dry-run]" >&2; exit 64; }
# shellcheck source=scripts/cloud-config.sh
source scripts/cloud-config.sh

scripts/check.sh
FILE=build/HideAnEgg.rbxlx
URL="https://apis.roblox.com/universes/v1/$U/places/$P/versions?versionType=Published"
SIZE=$(wc -c <"$FILE")

if [ "$DRY" = 1 ]; then
	echo "DRY RUN: POST $URL ($FILE, $SIZE bytes); nothing sent"
	exit 0
fi

# No key here: the proxy adds x-api-key. Headers are never printed.
BODY=$(curl -sS --fail-with-body -X POST "$URL" -H "Content-Type: application/xml" --data-binary @"$FILE") || {
	echo "publish failed (401/403 usually means the key lacks universe-places:write): $BODY" >&2
	exit 1
}
VERSION=$(printf '%s' "$BODY" | jq -r '.versionNumber // empty')
if [ -z "$VERSION" ]; then
	echo "no versionNumber in response: $BODY" >&2
	exit 1
fi
echo "published versionNumber: $VERSION"
