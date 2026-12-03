-- The Battle Pike fortune teller's gold eye, played over whole challenges on pike_challenge.lua.
--
-- In every three-path room the player walks to the fortune teller and asks. A seeded choice accepts
-- (the eye must lie before the arch she names and nowhere else, and her words must name that side),
-- accepts and then declines a second ask (the eye stays), or declines (no eye). The player then
-- walks through the marked arch, and the room behind it must be of a kind her fortune describes.
-- Each new three-path room must start with no eye. In the `queen` case the last room is the Pike
-- Queen's: the teller walks up with her warning, and asking her again draws no eye.
--
-- A challenge is about 100,000 frames and five are 35 three-path rooms, so they are played as three
-- cases that each fit the runner's default frame budget: `eye_a` and `eye_b` (Lv. 50 and Open Level)
-- here, `eye_c` and `eye_d` (chosen entrants, a follower) in PikeFortuneEyeEntrants.lua, and
-- `eye_queen` in PikeFortuneEyeQueen.lua. `--env PW_CASE=<text>` runs the cases whose name contains
-- the text; `--env PW_PIKE_SEED=<n>` reseeds the answers and the doors of declined rooms.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PikeFortuneEye.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path

require("pike_challenge")("PikeFortuneEye", {
  { name = "eye_a", fortune = true, salt = 0 },
  { name = "eye_b", fortune = true, salt = 7919, open = true },
})
