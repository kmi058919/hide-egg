--!strict
-- Tuning values for the core loop. Pure data; no Roblox APIs.
return {
	RANKS = { "Normal", "Rare", "Epic", "Legend", "Mythic" },
	ELEMENTS = { "plain", "fire", "grass" },
	THRESHOLDS_LAUNCH = { 0, 300, 1200, 3600, 10800 },
	THRESHOLDS_TEST = { 0, 30, 120, 360, 1080 },
	SLOTS = 3,
	PING = { cooldown = 10, bands = { 60, 40, 20, 8 } },
	CARRY_SLOW = { 0, 0.10, 0.20, 0.30, 0.35 },
	SHELLS_ON_FOUND = { 1, 1, 2, 3, 5 },
	DASH = { duration = 0.4, cooldown = 10 },
	DROP = { dropperLock = 2, pickerImmune = 2, timeout = 30, pickHold = 0.5 },
	FAKE = { cooldown = 20, invisible = 20 },
	HIDE_PING_GRACE = 60,
	RESEARCH_COOLDOWN = 30,
	EMPTY_REWARD = { coinChance = 0.20, coinMin = 10, coinMax = 30, shellChance = 0.03 },
	HOLD_TOLERANCE = 0.25,
	-- TEST_MODE must be false before launch. It is true on this branch so the private test experience
	-- (not Studio) uses THRESHOLDS_TEST (Rules.thresholds).
	TEST_MODE = true,
}
