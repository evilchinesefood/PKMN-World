-- Switching and fainting edges inside Battle Frontier battles, fought as a League champion on the
-- shared champion_facility.lua driver. Each edge is set up on battle 1's first live frame (moves
-- and bench HP written into the battle's own state, never the thing under test) and then played by
-- real input; the round is lost afterwards, so the shared loss checks run too.
--
--   * TowerDoublesLastOneMash: a double with one live member left on the bench. The forced switch
--     refuses B, takes that member under a mashed Send Out (40 presses three frames apart) and never
--     puts one Pokemon in both slots (checked every battle frame).
--   * TowerUturnFaintedSlot: U-turn with one fainted and one live member on the bench. The switch
--     refuses the fainted one ("has no energy left to battle!") and sends out the live one.
--   * TowerBatonPassNoBench: Baton Pass with every bench member fainted fails and opens no party menu.
--
-- PW_REGION: kanto (default), johto or hoenn. A --case-name ending in one key runs that case alone.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/ChampionFacilitySwitchEdges.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path

local SUITE = os.getenv("PW_CASE_NAME") or "ChampionFacilitySwitchEdges"

require("champion_facility")(SUITE, { "TowerDoublesLastOneMash", "TowerUturnFaintedSlot", "TowerBatonPassNoBench" })
