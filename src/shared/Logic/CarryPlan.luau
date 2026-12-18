--!strict
-- Decides what the carrier's body should show. Pure logic: no Roblox APIs, no requires.
-- During a fake hide the egg and its glow are removed for everyone, so a follower cannot tell fake from real.

local CarryPlan = {}

export type Info = { glowing: boolean, speedFactor: number, fakeUntil: number? }
export type Plan = { hasEgg: boolean, showEgg: boolean, glow: boolean, speed: number, hideUntil: number? }

local BASE_SPEED = 16

-- info is nil when the player carries nothing; now and fakeUntil use the same clock.
function CarryPlan.compute(info: Info?, now: number): Plan
	if info == nil then
		return { hasEgg = false, showEgg = false, glow = false, speed = BASE_SPEED, hideUntil = nil }
	end
	local faking = info.fakeUntil ~= nil and now < info.fakeUntil
	return {
		hasEgg = true,
		showEgg = not faking,
		glow = info.glowing and not faking,
		speed = if faking then BASE_SPEED else BASE_SPEED * info.speedFactor, -- a slowed carrier with no egg would give the fake away
		hideUntil = if faking then info.fakeUntil else nil,
	}
end

return CarryPlan
