-- The Battle Pike fortune teller's gold eye: the challenge that ends in the Pike Queen's room. Before it
-- the teller walks up with her warning, and asking her again draws no eye.
-- PikeFortuneEye.lua describes the play and the knobs; the driver is pike_challenge.lua.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PikeFortuneEyeQueen.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path

require("pike_challenge")("PikeFortuneEyeQueen", {
  { name = "eye_queen", fortune = true, salt = 31676, streak = 14 },
})
