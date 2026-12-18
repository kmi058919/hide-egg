# Hide an Egg — Core Loop Greybox Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A playable grey-box place where players hide, search, ping, carry, dash and claim eggs at their nest, plus hatch them, built from code into `build/HideAnEgg.rbxlx` and published to the private test experience.

**Architecture:** All game rules live in pure Luau modules under `src/shared/Logic` that use no Roblox APIs, so they run under Lune here and are unit-tested. Roblox-side scripts are thin adapters: they build the grey-box map, turn ProximityPrompt and remote input into calls on one server-only `EggWorld`, and turn the events it returns into visuals and client messages. Hidden eggs exist only in `EggWorld` memory on the server, never as instances.

**Tech Stack:** Luau, Rojo 7 (build `.rbxlx`), Lune (local tests), selene (lint, `roblox` std), curl + Roblox Open Cloud (publish, Luau Execution).

**Spec:** `docs/superpowers/specs/2026-12-18-hide-an-egg-design.md` (sections 5.1–5.7, 5.10 hatch only, 5.12 layout, 5.15, 6). Out of this slice: art, pets/coins, save, cat, NPC eggs, tutorial, quests, leaderboard, sound, final UI.

## Global Constraints

- Rank names, in order: `Normal`, `Rare`, `Epic`, `Legend`, `Mythic` (幻). Elements: `plain`, `fire`, `grass`.
- Rank thresholds (seconds of hidden warmth): launch `{0, 300, 1200, 3600, 10800}`; test mode `{0, 30, 120, 360, 1080}`. Test mode is on whenever `RunService:IsStudio()` or `Config.TEST_MODE = true`.
- Warm rate ×2 only when egg element is `fire`/`grass` and equals the spot element; `plain` eggs are always ×1.
- Egg slots: 3. Carry at most 1 egg on the back.
- Prompts depend only on what the player carries: nothing → `search`; own egg → `hide` + `fake`; someone else's or NPC egg → none.
- A spot holds any number of eggs. Search returns one egg: own egg first, else a random non-protected other egg, else empty.
- Hold time = spot open time (1, 2 or 4 s) for search/hide/fake; pick up dropped egg 0.5 s. Server rejects holds shorter than required − 0.25 s.
- Newly hidden eggs are invisible to PING for 60 s. Protected (starter) eggs never show to PING and never come out of another player's search.
- PING: cooldown 10 s; range bands by distance d (studs) to nearest findable egg: d ≥ 60 → 0, 40 ≤ d < 60 → 1, 20 ≤ d < 40 → 2, 8 ≤ d < 20 → 3, d < 8 → 4.
- Carry slowdown by rank: `{0, 0.10, 0.20, 0.30, 0.35}`. Legend and Mythic carriers get a through-wall Highlight for everyone.
- Dash: 0.4 s burst, cooldown 10 s. A dash hit makes a carrier of a non-own egg drop it. Own eggs never drop.
- Dropped egg: dropper cannot pick it for 2 s; picker is tag-immune 2 s; after 30 s unpicked it returns to its original owner if in the server, else it is removed. Original owner picking it up gets it back as own egg on back.
- Non-own eggs become yours only by entering your nest; they cannot be hidden. Picking up/finding needs a free slot.
- Shells to the original owner when their egg is found, once per egg: `{1, 1, 2, 3, 5}` by rank.
- Fake hide: cooldown 20 s; own back egg invisible to others for 20 s.
- Same player re-searching the same spot: 30 s cooldown. Empty search: 20% coins 10–30, 3% one shell (emitted as events only in this slice).
- Starter egg: `fire`, protected, given on join when the player owns no eggs.
- Test-only commands work only when `RunService:IsStudio()`.
- UI text in English. Top-left screen corner, bottom-left and bottom-right corners stay empty.

## Review Focus

1. A player leaves while carrying someone's egg, or while their own egg is being carried → no orphan eggs; spec 5.14 rule applies (test in Task 5).
2. Two players search the same spot holding one egg in the same frame → exactly one gets it (test in Task 4).
3. An exploiter fires a prompt without holding → server rejects (test of `Rules.holdValid` in Task 2, wired in Task 6).
4. Finding an egg with all 3 slots used → egg stays in the spot, player gets `slots_full` (test in Task 4).
5. Dash ping-pong: dropper re-grabs instantly or a fresh picker is tagged instantly → blocked by 2 s rules (test in Task 5).

---

### Task 1: Toolchain, project skeleton and test runner

**Files:**
- Create: `default.project.json`, `selene.toml`, `.gitignore` (`build/`), `scripts/check.sh`
- Create: `tests/TestKit.luau`, `tests/run.luau`, `tests/smoke.spec.luau`
- Create: `src/server/Main.server.luau`, `src/client/Main.client.luau`, `src/shared/Logic/.gitkeep`

**Interfaces:**
- Produces: `TestKit.eq(actual, expected, msg?)`, `TestKit.truthy(v, msg?)`, `TestKit.near(a, b, eps, msg?)`; each `tests/*.spec.luau` returns `function(test: (name: string, fn: () -> ()) -> (), T: TestKit)`. `lune run tests/run` runs all specs, prints failures, exits 1 on any failure.
- Produces: Rojo tree — `ReplicatedStorage.Shared` ← `src/shared`, `ServerScriptService.Server` ← `src/server`, `StarterPlayer.StarterPlayerScripts.Client` ← `src/client`.
- Produces: `scripts/check.sh` = `lune run tests/run && selene src && rojo build -o build/HideAnEgg.rbxlx`.

- [ ] **Step 1:** `cargo install rojo lune selene --locked` (crates.io; GitHub downloads are blocked here). Expected: `rojo --version`, `lune --version`, `selene --version` all print.
- [ ] **Step 2:** Write `tests/smoke.spec.luau` with `test("kit works", function() T.eq(1 + 1, 2) end)` and a second test that is expected to fail (`T.eq(1, 2)`).
- [ ] **Step 3:** Run `lune run tests/run`. Expected: fails (runner not written yet).
- [ ] **Step 4:** Implement `TestKit` and `run.luau` (discover `tests/*.spec.luau` with `@lune/fs`, `pcall` each test, `process.exit(1)` on failure).
- [ ] **Step 5:** Run `lune run tests/run`. Expected: 1 pass, 1 fail, exit 1. Delete the failing test, rerun: exit 0.
- [ ] **Step 6:** Add project files and placeholder `Main` scripts (each prints `"[HideAnEgg] server up"` / `"client up"`). Run `scripts/check.sh`. Expected: `build/HideAnEgg.rbxlx` exists, selene reports 0 errors.
- [ ] **Step 7:** Commit `chore: rojo/lune/selene skeleton with test runner`.

### Task 2: `Config` and `Rules` (pure rule functions)

**Files:**
- Create: `src/shared/Logic/Config.luau`, `src/shared/Logic/Rules.luau`
- Test: `tests/rules.spec.luau`

**Interfaces:**
- Produces `Config` (table, all Global Constraints values): `RANKS`, `ELEMENTS`, `THRESHOLDS_LAUNCH`, `THRESHOLDS_TEST`, `SLOTS = 3`, `PING = {cooldown=10, bands={60,40,20,8}}`, `CARRY_SLOW`, `SHELLS_ON_FOUND`, `DASH = {duration=0.4, cooldown=10}`, `DROP = {dropperLock=2, pickerImmune=2, timeout=30, pickHold=0.5}`, `FAKE = {cooldown=20, invisible=20}`, `HIDE_PING_GRACE=60`, `RESEARCH_COOLDOWN=30`, `EMPTY_REWARD = {coinChance=0.20, coinMin=10, coinMax=30, shellChance=0.03}`, `HOLD_TOLERANCE=0.25`, `TEST_MODE=false`.
- Produces `Rules` (no requires; config passed in):
  - `Rules.rankIndex(warmth: number, thresholds: {number}) -> number` (1..5)
  - `Rules.warmRate(eggElement: string, spotElement: string) -> number` (1 or 2)
  - `Rules.pingBand(distance: number?, bands: {number}) -> number` (0..4; `nil` → 0)
  - `Rules.carrySlow(rankIndex: number, config) -> number`
  - `Rules.shellsFor(rankIndex: number, config) -> number`
  - `Rules.holdValid(beganAt: number, endedAt: number, required: number, tolerance: number) -> boolean`
  - `Rules.thresholds(config, isStudio: boolean) -> {number}`

- [ ] **Step 1: Write failing tests**, including:
  - `rankIndex(0)=1`, `rankIndex(299)=1`, `rankIndex(300)=2`, `rankIndex(1200)=3`, `rankIndex(3600)=4`, `rankIndex(10800)=5`, `rankIndex(99999)=5` with launch thresholds.
  - `warmRate("fire","fire")=2`, `warmRate("grass","grass")=2`, `warmRate("plain","plain")=1`, `warmRate("fire","grass")=1`, `warmRate("fire","plain")=1`.
  - `pingBand(nil)=0`, `pingBand(60)=0`, `pingBand(59.9)=1`, `pingBand(40)=1`, `pingBand(39)=2`, `pingBand(20)=2`, `pingBand(19)=3`, `pingBand(8)=3`, `pingBand(7.9)=4`.
  - `carrySlow(4)=0.30`, `shellsFor(5)=5`.
  - `holdValid(0, 1.8, 2, 0.25)=false`, `holdValid(0, 1.75, 2, 0.25)=true`, `holdValid(5, 4, 1, 0.25)=false` (end before begin).
  - `thresholds(Config, true)` equals the test values; `thresholds(Config, false)` equals launch unless `TEST_MODE`.
- [ ] **Step 2:** `lune run tests/run` → FAIL (module missing).
- [ ] **Step 3:** Implement `Config` and `Rules`.
- [ ] **Step 4:** `lune run tests/run` → all pass.
- [ ] **Step 5:** Commit `feat: tuning config and pure rule functions`.

### Task 3: `SpotLayout` (grey-box spots and nests as data)

**Files:**
- Create: `src/shared/Logic/SpotLayout.luau`
- Test: `tests/layout.spec.luau`

**Interfaces:**
- Produces `SpotLayout.spots: {SpotDef}` with `SpotDef = {id: string, room: "living"|"kids", kind: string, element: "plain"|"fire"|"grass", openTime: 1|2|4, climb: boolean, pos: {x: number, y: number, z: number}, size: {x: number, y: number, z: number}}`.
- Produces `SpotLayout.nests: {NestDef}` with `NestDef = {id: number, pos: {x,y,z}, facing: {x,y,z}}` (10 nests along baseboards).
- Produces `SpotLayout.rooms: {living = {min={x,y,z}, max={x,y,z}}, kids = {...}}`, `SpotLayout.door: {pos, size}`, `SpotLayout.climbs: {{pos, size, kind: "steps"|"ramp"|"rope"}}`.

- [ ] **Step 1: Write failing tests:** 30 spots; 6 `fire`, 6 `grass`, 18 `plain`; ids unique; every `openTime` ∈ {1,2,4}; every spot with `openTime == 4` has `climb == true`; every spot and nest lies inside its room's bounds; 10 nests with unique ids; no two spots closer than 8 studs (so PING bands mean something); at least one `fire` spot within 30 studs of nest 1 (starter-egg path).
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Write the data. Living room 260×200 studs, kids room 200×180, ceiling 120, joined by one door. Furniture scale: sofa seat ≈ 15 studs high (≈3 players).
- [ ] **Step 4:** Run → pass.
- [ ] **Step 5:** Commit `feat: grey-box spot and nest layout`.

### Task 4: `EggWorld` — players, eggs, hide, fake, search, warming

**Files:**
- Create: `src/shared/Logic/EggWorld.luau`
- Test: `tests/eggworld_hide_search.spec.luau`

**Interfaces:**
- Consumes: `Config`, `Rules`, `SpotLayout` shapes (Tasks 2–3), passed in, not required.
- Produces:
  - `EggWorld.new(deps: {config, rules, spots: {SpotDef}, nests: {NestDef}, clock: () -> number, rng: (m: number, n: number) -> number, isStudio: boolean}) -> World`
  - `Egg = {id: string, ownerId: number?, originalOwnerId: number?, element: string, warmth: number, origin: "starter"|"shop"|"found"|"shells", protected: boolean, shellsPaid: boolean, state: "hidden"|"back"|"nest"|"dropped", spotId: string?, carrierId: number?, hiddenAt: number?, droppedAt: number?, droppedBy: number?}`
  - `Result = {ok: boolean, err: string?, events: {Event}}`; `Event = {type: string, [string]: any}`
  - `world:addPlayer(playerId: number) -> Result` — assigns the lowest free nest; gives the starter egg (`fire`, protected, on back) when the player owns no eggs. Events: `NestAssigned{playerId, nestId}`, `EggGiven{playerId, eggId}`.
  - `world:giveEgg(playerId, element, origin, protected: boolean) -> Result` — `err="slots_full"` when the player already owns 3.
  - `world:ownedEggs(playerId) -> {Egg}`; `world:carried(playerId) -> Egg?`; `world:promptsFor(playerId) -> {"search"} | {"hide","fake"} | {}`
  - `world:hide(playerId, spotId) -> Result` — needs own egg on back; event `EggHidden{playerId, eggId, spotId, rate}`.
  - `world:fakeHide(playerId, spotId) -> Result` — needs own egg on back; `err="cooldown"` within 20 s; event `FakeHide{playerId, eggId, untilTime}`.
  - `world:search(playerId, spotId) -> Result` — needs empty back; `err="cooldown"` within 30 s of this player's last search of this spot. Events: `EggRetrieved{playerId, eggId}` | `EggFound{finderId, eggId, originalOwnerId, rankIndex, shells}` | `SearchEmpty{playerId, coins, shell}`; `err="slots_full"` leaves the egg in place.
  - `world:tick(dt: number) -> {Event}` — adds `dt * rate` warmth to hidden eggs; emits `RankUp{ownerId, eggId, rankIndex}` when the rank index rises.
  - `world:rankOf(egg) -> number`

- [ ] **Step 1: Write failing tests** (fake clock and seeded rng):
  - `addPlayer(1)` gives a protected `fire` egg on the back; `promptsFor(1)` = `{"hide","fake"}`.
  - Starter `fire` egg hidden on a `fire` spot (test thresholds): after `tick(14)` rank 1; after one more `tick(1)` rank 2 (30 warmth) with a `RankUp` event; after a total of 60 s rank 3 (120 warmth).
  - A `plain` egg in a `plain` spot warms at ×1: rank 1 after 29 s, rank 2 after 30 s.
  - Hiding twice into the same spot by two players succeeds (spot holds many).
  - `search` by owner returns own egg first even when another player's egg is in the same spot.
  - `search` by player 2 never returns player 1's protected starter egg (`SearchEmpty`).
  - Player 2 finds player 1's unprotected egg: event `EggFound` with `shells = Rules.shellsFor(rank)`; egg now `state="back"`, `carrierId=2`, removed from `ownedEggs(1)`; `promptsFor(2)` = `{}`; second find of the same egg pays no extra shells (`shellsPaid`).
  - Same-frame race: players 2 and 3 search the spot holding one egg → exactly one `EggFound`, the other `SearchEmpty`.
  - Player with 3 owned eggs searching → `err="slots_full"`, egg still in the spot.
  - Search again within 30 s → `err="cooldown"`; at 30 s → allowed.
  - `fakeHide` keeps the egg on the back, returns `untilTime = now + 20`; a second within 20 s → `err="cooldown"`.
  - `hide` while carrying a non-own egg → `err="not_own"`.
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement. Ids: `"e" .. counter`. Random choice uses `deps.rng`. Empty-search rewards use `deps.rng` against `EMPTY_REWARD`.
- [ ] **Step 4:** Run → pass.
- [ ] **Step 5:** Commit `feat: EggWorld hide/search/warming core`.

### Task 5: `EggWorld` — ping, carry, dash, drop, nest, hatch, leave

**Files:**
- Modify: `src/shared/Logic/EggWorld.luau`
- Test: `tests/eggworld_carry.spec.luau`

**Interfaces:**
- Produces:
  - `world:ping(playerId, pos: {x,y,z}) -> Result` — event `Ping{playerId, band}`; `err="cooldown"` within 10 s. Findable = hidden, not own, not protected, `now - hiddenAt >= 60`. Distance uses spot `pos`.
  - `world:carrySpeedFactor(playerId) -> number` — `1 - Rules.carrySlow(rank)` for any carried egg (own or not); 1 when carrying nothing.
  - `world:isGlowing(playerId) -> boolean` (carrying rank ≥ 4).
  - `world:dashHit(dasherId, targetId) -> Result` — `err="cooldown"` if dasher dashed within 10 s (`world:dash(playerId)` starts it); `err="immune"` within 2 s of the target's pickup; no-op `ok` if the target carries own egg. Event `EggDropped{eggId, droppedBy, pos?}`.
  - `world:dash(playerId) -> Result` — starts cooldown; event `Dashed{playerId}`.
  - `world:pickUp(playerId, eggId) -> Result` — `err="locked"` for the dropper within 2 s; original owner → `EggRecovered{playerId, eggId}` (own again, on back); others need a free slot → `EggPicked{playerId, eggId}`.
  - `world:enterNest(playerId) -> Result` — carried non-own egg becomes owned (`state="nest"`), event `EggClaimed{playerId, eggId, rankIndex}`; carried own egg → stored (`state="nest"`); nothing carried → `ok` no events.
  - `world:takeFromNest(playerId, eggId) -> Result` — needs empty back.
  - `world:hatch(playerId, eggId) -> Result` — own egg in nest or on back; event `Hatched{playerId, eggId, element, rankIndex}`; egg removed.
  - `world:removePlayer(playerId) -> Result` — own hidden/nest/back eggs removed and returned in event `PlayerEggsReturned{playerId, eggs}`; carried non-own egg → back to its original owner (state `nest`) if present, else removed; dropped eggs whose original owner left are removed on timeout.
  - `tick` additionally: dropped eggs older than 30 s → `EggReturned{eggId, ownerId}` or `EggRemoved{eggId}`.

- [ ] **Step 1: Write failing tests:**
  - PING: egg hidden 59 s ago → band 0; at 60 s within 7 studs → 4; own egg and protected egg ignored; second ping within 10 s → `cooldown`.
  - Carry slow: carrying a rank-4 egg → factor 0.70; `isGlowing` true at rank 4, false at rank 3.
  - Dash: thief (2) carries 1's egg; 3 dashes and hits 2 → `EggDropped`; 2 cannot `pickUp` for 2 s (`locked`), 3 can at once and is `immune` to a hit for 2 s.
  - Owner 1 picks up own dropped egg → `EggRecovered`, `ownedEggs(1)` includes it, shells already paid stay paid.
  - Dash on a player carrying own egg → no drop.
  - Dropped egg unpicked 30 s → `EggReturned` to owner 1 (present) / `EggRemoved` when owner 1 has left.
  - `enterNest(2)` while carrying 1's egg → `EggClaimed`, egg owner = 2, `state="nest"`; `promptsFor(2)` = `{"search"}`.
  - `hatch` emits `Hatched` with the egg's rank; the slot frees.
  - Leave cases: player 2 leaves carrying 1's egg → egg goes to 1's nest; player 1 leaves while 2 carries 1's egg → 2 keeps carrying and claims it at the nest; player 1 leaves with hidden eggs → `PlayerEggsReturned` lists them with warmth, spots no longer contain them.
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run → pass.
- [ ] **Step 5:** Commit `feat: EggWorld carry, dash, drop, nest, hatch, leave`.

### Task 6: Server — map, prompts, interaction

**Files:**
- Create: `src/shared/Net.luau`, `src/server/MapBuilder.luau`, `src/server/Interact.luau`
- Modify: `src/server/Main.server.luau`

**Interfaces:**
- Consumes: `EggWorld`, `Rules`, `Config`, `SpotLayout`.
- Produces `Net` (server creates, client waits): RemoteEvents `Notify` (server→client `{type, ...}` events), `Ping`, `Dash`, `HatchRequest`, `NestAction`; `Net.get(name) -> RemoteEvent`.
- Produces `MapBuilder.build(layout) -> {spotModels: {[string]: Model}, nestParts: {[number]: BasePart}}`: grey anchored parts for floors, walls, door, climbs; one Model per spot named `Spot_<id>` with attributes `SpotId`, `Element`, `OpenTime`, and three ProximityPrompts named `Search`, `Hide`, `Fake` (`HoldDuration = OpenTime`, `RequiresLineOfSight = false`, `MaxActivationDistance = 10`, `Style = Custom`, all `Enabled = true` — the client hides the ones that do not apply); `Fake` uses `KeyboardKeyCode = F`, others `E`. Nest part named `Nest_<id>` with a nameplate BillboardGui.
- Produces `Interact.start(world, map)`: records `PromptButtonHoldBegan` time per (player, prompt); on `Triggered` checks `Rules.holdValid`, player within 12 studs of the spot, and that the action is in `world:promptsFor(player.UserId)`; then calls `world:search/hide/fakeHide`, forwards events through `Notify`. Sets player attribute `Carry` = `"none"|"own"|"other"` after every world change.
- `Main.server`: builds the map, creates the world (`clock = os.clock`, `rng = Random.new():NextInteger`), `addPlayer` on join (spawn at nest), `removePlayer` on leave, `RunService.Heartbeat` → `world:tick(dt)`, nest touch → `world:enterNest`.

- [ ] **Step 1:** Implement the files.
- [ ] **Step 2:** `scripts/check.sh` → tests pass, selene 0 errors, rbxlx built.
- [ ] **Step 3:** Commit `feat: grey-box map and server interaction`.

### Task 7: Server — carry visuals, dash, test commands

**Files:**
- Create: `src/server/CarryView.luau`, `src/server/DashService.luau`, `src/server/DebugCommands.luau`
- Modify: `src/server/Main.server.luau`

**Interfaces:**
- `CarryView.refresh(player, world)`: welds an egg part (ellipsoid via SpecialMesh `Sphere`, colour by element: fire `#FF7A1A`, grass `#37C25C`, plain `#B8B4CC`) to the character's back; `Humanoid.WalkSpeed = 16 * world:carrySpeedFactor(id)`; a `Highlight` on the character when `world:isGlowing(id)`; during fake-hide the egg part `Transparency = 1` server-side until `untilTime`.
- `DashService.start(world)`: on `Dash` remote, `world:dash`, apply a 0.4 s forward `LinearVelocity` burst; during the burst, every Heartbeat find other characters within 6 studs (server positions) and call `world:dashHit`.
- `DebugCommands.start(world)` (only when `RunService:IsStudio()`): chat commands via `TextChatService` `/egg fire|grass|plain`, `/warm <seconds>`, `/ping0` (reset cooldowns).

- [ ] **Step 1:** Implement.
- [ ] **Step 2:** `scripts/check.sh` → pass.
- [ ] **Step 3:** Commit `feat: carry visuals, dash and studio test commands`.

### Task 8: Client — grey-box HUD

**Files:**
- Create: `src/client/PromptView.luau`, `src/client/Hud.luau`
- Modify: `src/client/Main.client.luau`

**Interfaces:**
- `PromptView.start()`: watches the local player's `Carry` attribute; enables only `Search` (none), `Hide`+`Fake` (own), nothing (other) on every spot; draws the custom prompt (ring + label, `x2` when element matches the carried egg's element attribute `CarryElement`).
- `Hud.start()`: disables default PlayerList and Backpack; top-right placeholder for coins/shells; bottom-centre 3 slot frames fed by `Notify` events; PING button (right 112, bottom 100, 86 px) and DASH button (right 22, bottom 128, 64 px) with cooldown rings; one toast at a time at top-centre; big banner for `EggFound`/your egg found/`EggDropped`/`EggClaimed`. Positions per `mockups/ui-v2-pop.html`; plain colours for now.

- [ ] **Step 1:** Implement.
- [ ] **Step 2:** `scripts/check.sh` → pass.
- [ ] **Step 3:** Commit `feat: grey-box HUD and context prompts`.

### Task 9: Publish to the test experience and run a cloud smoke test

**Files:**
- Create: `cloud.json` (`{"universeId": <n>, "placeId": <n>}` — not secret; from the user), `scripts/publish.sh`, `scripts/cloud-smoke.sh`, `tests/cloud/smoke.luau`

**Interfaces:**
- `scripts/publish.sh`: `POST https://apis.roblox.com/universes/v1/{universeId}/places/{placeId}/versions?versionType=Published`, `Content-Type: application/xml`, body `build/HideAnEgg.rbxlx`. The API key is injected by the network proxy (`x-api-key`); scripts send no key. Prints the new `versionNumber`.
- `scripts/cloud-smoke.sh`: creates a Luau Execution task (`POST /cloud/v2/universes/{u}/places/{p}/luau-execution-session-tasks`) with `tests/cloud/smoke.luau`, polls until done, prints logs, exits 1 unless output contains `SMOKE OK`.
- `tests/cloud/smoke.luau`: requires `ServerScriptService.Server` modules are present, builds a world with `SpotLayout`, runs one hide → tick → search cycle with two fake player ids, checks `Workspace` has 30 `Spot_*` models, prints `SMOKE OK`.

- [ ] **Step 1:** Blocked until the user sends universe and place IDs; write the scripts first.
- [ ] **Step 2:** Run `scripts/publish.sh`. Expected: HTTP 200 and a version number.
- [ ] **Step 3:** Run `scripts/cloud-smoke.sh`. Expected: `SMOKE OK`.
- [ ] **Step 4:** Commit `chore: open cloud publish and smoke test`, push, and send the user the checklist: join the test experience on PC and phone; hide the starter egg at a fire spot; watch rank rise; with a second account or Studio 2-player test, search, carry, dash, claim at nest.
