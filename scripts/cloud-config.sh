#!/usr/bin/env bash
# Sourced by publish.sh and cloud-smoke.sh. Sets $U (universeId) and $P (placeId) from cloud.json.
# Never reads or sends an API key: the network proxy injects x-api-key for apis.roblox.com.
CLOUD_JSON="${CLOUD_JSON:-$(dirname "${BASH_SOURCE[0]}")/../cloud.json}"
if [ ! -f "$CLOUD_JSON" ]; then
	echo "cloud.json missing: copy cloud.example.json and fill in universeId/placeId" >&2
	exit 2
fi
U=$(jq -r '.universeId // 0' "$CLOUD_JSON")
P=$(jq -r '.placeId // 0' "$CLOUD_JSON")
if ! [[ "$U" =~ ^[0-9]+$ && "$P" =~ ^[0-9]+$ ]] || [ "$U" = 0 ] || [ "$P" = 0 ]; then
	echo "cloud.json missing: copy cloud.example.json and fill in universeId/placeId (still zero or invalid)" >&2
	exit 2
fi
