# Open Cloud publish and smoke test

## Setup
1. `cp cloud.example.json cloud.json` and fill in `universeId` and `placeId` of the test experience. These IDs are not secret, but `cloud.json` is git-ignored.
2. The API key is never in the repo or in these scripts. The environment's network proxy injects it as the `x-api-key` header on requests to `apis.roblox.com` (a network secret on the environment). The scripts send no key and print no headers.
3. The key needs the scopes `universe-places:write` (publish) and `universe.place.luau-execution-session:write` (smoke test). A missing scope shows up as HTTP 401/403; the scripts print the response body.

Both scripts exit 2 with `cloud.json missing: ...` if `cloud.json` is missing or still holds zeros.

**Test mode:** `Config.TEST_MODE` is `true` on this branch, so the published test place uses the short test rank thresholds. It must be set to `false` before launch.

## Commands
```
scripts/publish.sh --dry-run        # runs scripts/check.sh, prints method, URL, file size; sends nothing
scripts/publish.sh                  # check.sh, then POST build/HideAnEgg.rbxlx; prints versionNumber
scripts/cloud-smoke.sh --dry-run    # prints URL and request size; sends nothing
scripts/cloud-smoke.sh [version]    # run tests/cloud/smoke.luau on the latest (or the given) published version
```

## How it works
- `publish.sh` posts the freshly built place to `/universes/v1/{u}/places/{p}/versions?versionType=Published`.
- `cloud-smoke.sh` creates a Luau Execution task (`/cloud/v2/universes/{u}/places/{p}[/versions/{v}]/luau-execution-session-tasks`), polls every 3 s (up to about 5 min) until COMPLETE/FAILED/CANCELLED, prints the task logs and any error, and exits 0 only if the task is COMPLETE and the output contains `SMOKE OK`. HTTP 429 is retried with backoff.
- `tests/cloud/smoke.luau` builds the map if it is missing, checks 30 `Spot_*` models, then runs hide, tick, rank-up and find with two fake player ids on its own `EggWorld`. It never touches real players.
- Pass the version printed by `publish.sh` to `cloud-smoke.sh` to test exactly that version.
