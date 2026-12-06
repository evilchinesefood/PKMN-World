-- Where a LOST Battle Pike challenge's win streak comes from.
--
-- PikeChampionLoss (lane frontier4) lost a Pike challenge for the first time and found #1125 doing
-- it. One thing it could not answer: the run entered a single room and cleared none, and the Pike's
-- win streak and record both still moved 0 -> 1. Its MANIFEST entry records that as an open
-- question and logs the two values instead of asserting them, because nothing had watched the
-- field itself. This suite watches it.
--
-- The harness has no watchpoint API: mgba_shim.lua keeps mGBA's core object private and exposes no
-- debugger, so there is nothing to arm on an address. What it can do is sample the save field once
-- a frame and, at each change, record the map underfoot, how many battles the run had seen and the
-- live sGlobalScriptContext.scriptPtr -- which names the writer, because a script-driven write
-- leaves the pointer inside the label that did it while a write from C code leaves the context
-- idle. pike_challenge.lua's `watch` case option does that and prints one line per write.
--
-- The claim it then asserts, instead of reasoning about it: the Pike counts FOURTEEN rooms in a
-- challenge, not seven. NUM_PIKE_ROOMS is 14, GetCurrentFacilityWinStreak / 14 is the challenge
-- number, and a won challenge raises the streak by 14 for seven rooms played. The three-path
-- room's own door pick is one of those fourteen and the room behind the arch is the next:
-- BattlePikeThreePathRoom_EventScript_RoomWarp raises PIKE_DATA_WIN_STREAK as the player steps
-- through an arch (data/scripts/battle_pike.inc), and each room's _EventScript_Exit raises it again
-- on the way out. A run lost in room k therefore has k door picks and k - 1 room exits behind it
-- and reads 2k - 1, with no write from the battle at all.
--
-- So the checks are: every write is a single step up, no write happens inside a battle, the writes
-- on the three-path room number exactly the rooms entered, the writes inside a room number one
-- fewer, the ending streak is 2k - 1, and the first write of all lands on the three-path room
-- before the run's first battle. Together those say the +1 is the door the player walked through,
-- not a battle the player lost -- and they fail loudly if a battle ever writes the field.
--
-- No champion setup: the question is about the Pike's own room counting and does not touch the
-- campaign, so this runs on the fresh game and stays inside the sweep's frame budget.
-- PikeChampionLoss is the champion-state version of the same loss.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PikeLostRunStreakWrites.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path

require("pike_challenge")(os.getenv("PW_CASE_NAME") or "PikeLostRunStreakWrites", {
  { name = "lost_run_streak_writes", lose = true, watch = true },
})
