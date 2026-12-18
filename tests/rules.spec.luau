--!strict
local TestKit = require("./TestKit")
local Config = require("../src/shared/Logic/Config")
local Rules = require("../src/shared/Logic/Rules")

return function(test: (name: string, fn: () -> ()) -> (), T: typeof(TestKit))
	local launch = Config.THRESHOLDS_LAUNCH

	test("config values", function()
		T.eq(Config.RANKS, { "Normal", "Rare", "Epic", "Legend", "Mythic" })
		T.eq(Config.ELEMENTS, { "plain", "fire", "grass" })
		T.eq(Config.THRESHOLDS_LAUNCH, { 0, 300, 1200, 3600, 10800 })
		T.eq(Config.THRESHOLDS_TEST, { 0, 30, 120, 360, 1080 })
		T.eq(Config.SLOTS, 3)
		T.eq(Config.PING, { cooldown = 10, bands = { 60, 40, 20, 8 } })
		T.eq(Config.CARRY_SLOW, { 0, 0.10, 0.20, 0.30, 0.35 })
		T.eq(Config.SHELLS_ON_FOUND, { 1, 1, 2, 3, 5 })
		T.eq(Config.DASH, { duration = 0.4, cooldown = 10 })
		T.eq(Config.DROP, { dropperLock = 2, pickerImmune = 2, timeout = 30, pickHold = 0.5 })
		T.eq(Config.FAKE, { cooldown = 20, invisible = 20 })
		T.eq(Config.HIDE_PING_GRACE, 60)
		T.eq(Config.RESEARCH_COOLDOWN, 30)
		T.eq(
			Config.EMPTY_REWARD,
			{ coinChance = 0.20, coinMin = 10, coinMax = 30, shellChance = 0.03 }
		)
		T.eq(Config.HOLD_TOLERANCE, 0.25)
		-- core-loop-greybox ships to the private test experience with test thresholds (must be false before launch)
		T.eq(Config.TEST_MODE, true)
		T.eq(Rules.thresholds(Config, false), Config.THRESHOLDS_TEST)
	end)

	test("rankIndex boundaries", function()
		T.eq(Rules.rankIndex(0, launch), 1)
		T.eq(Rules.rankIndex(299, launch), 1)
		T.eq(Rules.rankIndex(300, launch), 2)
		T.eq(Rules.rankIndex(1199, launch), 2)
		T.eq(Rules.rankIndex(1200, launch), 3)
		T.eq(Rules.rankIndex(3600, launch), 4)
		T.eq(Rules.rankIndex(10799, launch), 4)
		T.eq(Rules.rankIndex(10800, launch), 5)
		T.eq(Rules.rankIndex(99999, launch), 5)
	end)

	test("warmRate", function()
		T.eq(Rules.warmRate("fire", "fire"), 2)
		T.eq(Rules.warmRate("grass", "grass"), 2)
		T.eq(Rules.warmRate("plain", "plain"), 1)
		T.eq(Rules.warmRate("fire", "grass"), 1)
		T.eq(Rules.warmRate("fire", "plain"), 1)
	end)

	test("pingBand", function()
		local b = Config.PING.bands
		T.eq(Rules.pingBand(nil, b), 0)
		T.eq(Rules.pingBand(60, b), 0)
		T.eq(Rules.pingBand(59.9, b), 1)
		T.eq(Rules.pingBand(40, b), 1)
		T.eq(Rules.pingBand(39, b), 2)
		T.eq(Rules.pingBand(20, b), 2)
		T.eq(Rules.pingBand(19, b), 3)
		T.eq(Rules.pingBand(8, b), 3)
		T.eq(Rules.pingBand(7.9, b), 4)
		T.eq(Rules.pingBand(0, b), 4)
	end)

	test("carrySlow and shellsFor", function()
		T.eq(Rules.carrySlow(4, Config), 0.30)
		T.eq(Rules.carrySlow(1, Config), 0)
		T.eq(Rules.shellsFor(5, Config), 5)
		T.eq(Rules.shellsFor(1, Config), 1)
	end)

	test("holdValid", function()
		T.eq(Rules.holdValid(0, 1.7, 2, 0.25), false)
		T.eq(Rules.holdValid(0, 1.75, 2, 0.25), true)
		T.eq(Rules.holdValid(0, 2, 2, 0.25), true)
		T.eq(Rules.holdValid(5, 4, 1, 0.25), false)
		T.eq(Rules.holdValid(5, 4, 0, 0.25), false)
	end)

	test("holdEnd", function()
		T.eq(Rules.holdEnd(1, nil, 5), 5)
		T.eq(Rules.holdEnd(1, 1.2, 5), 1.2)
		T.eq(Rules.holdEnd(1, 0.5, 5), 5)
		T.eq(Rules.holdValid(1, Rules.holdEnd(1, 1.2, 5), 2, 0.25), false)
	end)

	test("thresholds selection", function()
		T.eq(Rules.thresholds(Config, true), Config.THRESHOLDS_TEST)
		-- the launch build (TEST_MODE = false) outside Studio uses the launch thresholds
		local launchConfig = table.clone(Config)
		launchConfig.TEST_MODE = false
		T.eq(Rules.thresholds(launchConfig, false), Config.THRESHOLDS_LAUNCH)
		local testMode = { TEST_MODE = true, THRESHOLDS_TEST = { 1 }, THRESHOLDS_LAUNCH = { 2 } }
		T.eq(Rules.thresholds(testMode, false), { 1 })
		local off = { TEST_MODE = false, THRESHOLDS_TEST = { 1 }, THRESHOLDS_LAUNCH = { 2 } }
		T.eq(Rules.thresholds(off, false), { 2 })
	end)
end
