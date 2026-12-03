-- The Battle Pike fortune teller's gold eye: two challenges with chosen entrants, one of them with a
-- chosen follower that must walk behind the player again afterwards.
-- PikeFortuneEye.lua describes the play and the knobs; the driver is pike_challenge.lua.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PikeFortuneEyeEntrants.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path

require("pike_challenge")("PikeFortuneEyeEntrants", {
  { name = "eye_c", fortune = true, salt = 15838, picks = { 4, 5, 6 } },
  { name = "eye_d", fortune = true, salt = 23757, picks = { 2, 4, 3 }, follow = 4 },
})
