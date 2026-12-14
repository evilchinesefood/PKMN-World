-- The Battle Tower's Apprentice and Scott in his own house, met by a League champion.
--
-- Lane frontier5 item 5. Both of these are Battle Frontier people nothing in the suite set had
-- ever spoken to. `grep -rl Apprentice lua/` finds only LiveSignsStress, which clears the Johto
-- overworld's unrelated hide flags; `grep -rl Scott lua/` finds only suites that name the tile he
-- stands on so they can walk around him. So both conversations below are played here for the first
-- time, and both are played as a champion, which is the state a save-and-Continue can lose: the
-- Battle Frontier is a Hoenn map section while the campaign is the persisted region the player last
-- crossed into, and Johto's badge bank lives in SaveBlock3.
--
-- NEITHER CASE SEEDS A FLAG. That is the point of playing them rather than reading them:
--   * BattleFrontier_BattleTowerLobby_OnTransition clears FLAG_HIDE_APPRENTICE and runs
--     apprentice_setgfx on every entry while FLAG_DAILY_APPRENTICE_LEAVES is clear, so a fresh
--     save shows the Apprentice at (1,5) with no setup at all.
--   * BattleFrontier_ScottsHouse_EventScript_Scott takes its WelcomeToFrontier branch while
--     FLAG_SCOTT_GIVES_BATTLE_POINTS is unset, which is the fresh-save state.
-- Where a flag would normally be asserted, the suite walks out and walks back in and plays the
-- conversation a SECOND time instead, because that is what the flag is for and it is observable:
-- the Apprentice has to be gone from the lobby, and Scott has to hand over no second helping of
-- Battle Points. A warp to the same map no-ops and leaves the debug menu open, so each return trip
-- goes out through the Frontier's own outside map first.
--
-- What it asserts, apprentice:
--   * the Apprentice is standing in the lobby on arrival, with no flag written to put him there.
--   * the first-meeting conversation runs: the pages ask to be taught, and the yes/no menu and the
--     Lv 50 / Open Level menu both come up live. F.pick READS menu.c's cursor rather than counting
--     blind Downs, so a changed row order fails instead of silently picking the other mode.
--   * picking Lv 50 writes PLAYER_APPRENTICE.lvlMode = APPRENTICE_LVL_MODE_50. The macro is worth
--     naming: `apprentice_setlvlmode VAR_RESULT` copies VAR_RESULT into VAR_0x8005 and then
--     `addvar VAR_0x8005, 1`, so menu row 0 (gText_Lv50) has to land as lvlMode 1, not 0.
--   * apprentice_shufflespecies filled PLAYER_APPRENTICE.speciesIds, so he left with a party to
--     ask questions about.
--   * a second entry to the lobby does not bring him back, which is Apprentice_EventScript_
--     SetHideFlags and the lobby's OnTransition agreeing.
--   * no Battle Point and no money changed hands for any of it, and the champion state survived.
--
-- What it asserts, scott:
--   * Scott is in his house and the first conversation is the welcome.
--   * it pays Battle Points -- GiveFrontierBattlePoints, 1 to 4 of them by VAR_SCOTT_STATE -- and
--     the money is untouched, because BP and money are different currencies and the script moves
--     only one of them.
--   * a second visit pays NOTHING and says nothing about Battle Points, which is
--     FLAG_SCOTT_GIVES_BATTLE_POINTS doing its job.
--   * the champion state survived.
--
-- PW_REGION picks the campaign: kanto (default), johto or hoenn.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/ChampionApprenticeAndScott.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local SUITE = os.getenv("PW_CASE_NAME") or "ChampionApprenticeAndScott"
local F = require("lib").new(S, SUITE)
local C = require("frontier_champion")
local R = C.R

-- MAP_BATTLE_FRONTIER_* = (num | (26 << 8)), from include/constants/map_groups.h.
local HUB, FRONTIER = 100, 26
local TOWER_LOBBY, OUTSIDE_EAST, SCOTTS_HOUSE, OUTSIDE_WEST = 5, 14, 46, 4
-- SaveBlock2.playerApprentice, struct PlayersApprentice in include/global.h: id at 0xB0, then a
-- packed byte at 0xB1 (lvlMode:2, questionsAnswered:4, leadMonId:2) and speciesIds[MULTI_PARTY_SIZE]
-- at 0xB4. lvlMode 0 is unassigned, 1 is Lv 50, 2 is Open Level.
local APPRENTICE = 0xB0
local APPRENTICE_LVL_MODE_50 = 1
local MULTI_PARTY_SIZE = 3
local CONTEXT_RUNNING = 0

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function free()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function apprenticeLvlMode() return F.r8(F.sb2() + APPRENTICE + 1) & 3 end
local function apprenticeSpecies()
  local out = {}
  for i = 0, MULTI_PARTY_SIZE - 1 do out[#out + 1] = F.r8(F.sb2() + APPRENTICE + 4 + i) end
  return out
end
local function anyNonZero(t) for _, v in ipairs(t) do if v ~= 0 then return true end end return false end

-- Is an object event live on the tile (x,y)? objdump() already subtracts the 7-tile border.
-- An object event only lives while it is inside the spawn window around the camera, so read this
-- from a tile next to the one being asked about, never from across the map.
local function objectAt(x, y)
  for _, o in ipairs(F.objdump()) do if o.x == x and o.y == y then return o.i end end
  return nil
end
local function objectList()
  local t = {}
  for _, o in ipairs(F.objdump()) do t[#t + 1] = string.format("%d@(%d,%d)", o.i, o.x, o.y) end
  return table.concat(t, " ")
end

-- Page a conversation, collecting gStringVar4 as each page changes, and stop as soon as the script
-- hands control back. One loop pass is one page advance OR one menu probe, never a raw frame, so
-- `steps` counts pages and not frames. `picks` is the cursor row wanted from each menu, in order;
-- the menu probe is tried BEFORE the A press every pass so a blind A can never take a menu row.
local function converse(tag, steps, picks)
  local pages, last, picked, done, request = {}, nil, 0, false, ""
  for i = 1, (steps or 200) do
    local t = C.decode(F, S.gStringVar4, 220)
    if t ~= "" and t ~= last then pages[#pages + 1] = t; last = t end
    if i > 3 and free() then done = true; break end
    if picks and picked < #picks and F.menuLive() then
      -- The two-row Apprentice menus do not wrap. menuLive has moved down
      -- to the second row. Go back up and verify it before accepting.
      if picked == 0 then request = C.decode(F, S.gStringVar4, 1024):lower() end
      local target = picks[picked + 1]
      if F.mcur() ~= target then F.press(target == 0 and "Up" or "Down", 2); F.idle(10) end
      if not F.check(tag .. ": selected menu row " .. target, F.mcur() == target, "cursor=" .. F.mcur()) then break end
      picked = picked + 1
      F.shot(tag .. "_menu" .. picked)
      F.press("A", 2); F.idle(45)
    else
      F.press("A", 2); F.idle(26)
    end
  end
  F.shot(tag)
  F.L(string.format("  %s said (%d pages, control back=%s): %s", tag, #pages, tostring(done),
    table.concat(pages, " // "):sub(1, 900)))
  return pages, picked, done, request
end

local function joined(pages) return table.concat(pages, " "):lower() end

----------------------------------------------------------------------------------------------------
-- The Apprentice
----------------------------------------------------------------------------------------------------
local function caseApprentice()
  F.L("== apprentice: the Battle Tower lobby, as the " .. R.name .. " champion ==")
  if not F.warpTo(0, 2, 6, 0, 0, 5, 0, 0, 0, FRONTIER, TOWER_LOBBY, "tower_lobby") then
    F.check("warped into the Battle Tower lobby", false, where()); return
  end
  C.awaitControl(F, S, "tower_lobby", 4000)

  local mode0, species0, bp0, money0 = apprenticeLvlMode(), apprenticeSpecies(), F.bp(), F.money()
  F.shot("apprentice_before")
  F.check("he has no level mode yet", mode0 == 0, "lvlMode=" .. mode0)
  F.check("he has no party species yet", not anyNonZero(species0),
    "speciesIds=" .. table.concat(species0, ","))

  -- Rows 6, 7 and 8 of the lobby are wall-to-wall walkable; the counter row 5 is open only at
  -- x = 0..3, 6, 10, 14 and 18, which is why he stands at (1,5) and is bumped from (1,6). The way
  -- in is the warp at (12,9).
  if not F.route({ { 12, 7 }, { 1, 7 }, { 1, 6 } }, "to_apprentice") then
    F.check("walked up to the Apprentice", false, where()); return
  end
  -- ★ Look for him from (1,6) and NOT from the warp tile. Object events only live while they are
  -- inside the spawn window around the camera, and (1,5) is eleven tiles from the warp at (12,9),
  -- so the first version of this check read nil for a man who was standing right there -- and,
  -- worse, the matching "he is gone" check after the second visit then passed for the same empty
  -- reason rather than because he had left. Both reads are taken from the same tile now.
  local standing = objectAt(1, 5)
  F.check("the Apprentice is in the lobby with no flag seeded for him", standing ~= nil,
    "localId=" .. tostring(standing) .. " at " .. where() .. " objects=" .. objectList())
  F.face("Up")
  F.tap("A")
  -- Yes to teaching (VAR_RESULT 1 is the reject branch, so row 0), then Lv 50 (row 0 is
  -- gText_Lv50, row 1 gText_OpenLevel).
  local pages, picked, done, request = converse("apprentice_first_meeting", 220, { 0, 0 })
  C.awaitControl(F, S, "after_apprentice", 4000)

  F.check("the first-meeting conversation ran", done and #pages >= 2, "#pages=" .. #pages)
  F.check("both of his menus came up live", picked == 2, "menus taken=" .. picked)
  -- Each of the 16 introductions uses its own wording. Check the full
  -- request at the first question, before the reply and level prompt.
  local asked = request:find("teach") or request:find("advice") or request:find("apprentice")
      or request:find("wisdom") or request:find("my master") or request:find("my mentor")
  F.check("the Apprentice asked to be taught", asked ~= nil, request:sub(-160))
  local mode1, species1 = apprenticeLvlMode(), apprenticeSpecies()
  F.check("picking Lv 50 wrote lvlMode = APPRENTICE_LVL_MODE_50", mode1 == APPRENTICE_LVL_MODE_50,
    "lvlMode=" .. mode1 .. " (0 unassigned, 1 Lv50, 2 Open)")
  F.check("apprentice_shufflespecies gave him a party to ask about", anyNonZero(species1),
    "speciesIds=" .. table.concat(species1, ","))
  F.check("teaching him cost no Battle Point", F.bp() == bp0, string.format("%d -> %d", bp0, F.bp()))
  F.check("teaching him moved no money", F.money() == money0,
    string.format("%d -> %d", money0, F.money()))

  -- He sets FLAG_HIDE_APPRENTICE and FLAG_DAILY_APPRENTICE_LEAVES and walks off. Rather than read
  -- those flags, leave and come back: the lobby's OnTransition is what has to keep him away.
  if not F.warpTo(0, 2, 6, 0, 1, 4, 0, 0, 0, FRONTIER, OUTSIDE_EAST, "outside_east") then
    F.check("stepped back outside the Battle Tower", false, where()); return
  end
  C.awaitControl(F, S, "outside_east", 4000)
  if not F.warpTo(0, 2, 6, 0, 0, 5, 0, 0, 0, FRONTIER, TOWER_LOBBY, "tower_lobby_again") then
    F.check("walked back into the Battle Tower lobby", false, where()); return
  end
  C.awaitControl(F, S, "tower_lobby_again", 4000)
  -- Walk back to the very tile he was read from, so "gone" means gone and not merely out of the
  -- object spawn window.
  if not F.route({ { 12, 7 }, { 1, 7 }, { 1, 6 } }, "to_apprentice_again") then
    F.check("walked back to the Apprentice's corner", false, where()); return
  end
  F.shot("apprentice_after_second_entry")
  local back = objectAt(1, 5)
  F.check("he is gone from the lobby on the next visit", back == nil,
    "object at (1,5)=" .. tostring(back) .. " at " .. where() .. " objects=" .. objectList())
  F.check("his level mode survived the second entry", apprenticeLvlMode() == APPRENTICE_LVL_MODE_50,
    "lvlMode=" .. apprenticeLvlMode())
  F.check("the lobby is walkable after all of it", F.ensureFree(), where())
end

----------------------------------------------------------------------------------------------------
-- Scott
----------------------------------------------------------------------------------------------------
local function caseScott()
  F.L("== scott: his own house, as the " .. R.name .. " champion ==")
  if not F.warpTo(0, 2, 6, 0, 4, 6, 0, 0, 0, FRONTIER, SCOTTS_HOUSE, "scotts_house") then
    F.check("warped into Scott's house", false, where()); return
  end
  C.awaitControl(F, S, "scotts_house", 4000)

  local bp0, money0 = F.bp(), F.money()
  F.shot("scott_before")
  local scott = objectAt(2, 3)
  F.check("Scott is standing in his house", scott ~= nil,
    "object at (2,3)=" .. tostring(scott) .. " at " .. where())

  -- 6x8 map, Scott at (2,3), the door at (2,7). Column 2 is walkable from row 6 up to row 2.
  if not F.route({ { 2, 4 } }, "to_scott") then
    F.check("walked up to Scott", false, where()); return
  end
  F.face("Up")
  F.tap("A")
  local pages1 = converse("scott_welcome", 220)
  C.awaitControl(F, S, "after_scott", 4000)

  local bp1, text1 = F.bp(), joined(pages1)
  F.check("the welcome conversation ran", #pages1 >= 3, "#pages=" .. #pages1)
  F.check("Scott welcomed the player to the Battle Frontier", text1:find("frontier") ~= nil,
    table.concat(pages1, " // "):sub(1, 300))
  F.check("he paid Battle Points, 1 to 4 of them", bp1 > bp0 and bp1 - bp0 <= 4,
    string.format("BP %d -> %d", bp0, bp1))
  F.check("the Battle Points said so in words", text1:find("battle point") ~= nil,
    table.concat(pages1, " // "):sub(1, 300))
  F.check("paying Battle Points moved no money", F.money() == money0,
    string.format("%d -> %d", money0, F.money()))

  -- FLAG_SCOTT_GIVES_BATTLE_POINTS and FLAG_TEMP_2 are both set by now, and FLAG_TEMP_2 is cleared
  -- by the map change, so the second visit has to come down EventScript_CheckGiveItems instead of
  -- the welcome: no symbols, no 50-win Tower streak, so it ends at RandomComment. Leave and come
  -- back for it.
  if not F.warpTo(0, 2, 6, 0, 0, 4, 0, 0, 0, FRONTIER, OUTSIDE_WEST, "outside_west") then
    F.check("stepped back outside Scott's house", false, where()); return
  end
  C.awaitControl(F, S, "outside_west", 4000)
  if not F.warpTo(0, 2, 6, 0, 4, 6, 0, 0, 0, FRONTIER, SCOTTS_HOUSE, "scotts_house_again") then
    F.check("walked back into Scott's house", false, where()); return
  end
  C.awaitControl(F, S, "scotts_house_again", 4000)
  if not F.route({ { 2, 4 } }, "to_scott_again") then
    F.check("walked up to Scott a second time", false, where()); return
  end
  F.face("Up")
  F.tap("A")
  local pages2 = converse("scott_second_visit", 120)
  C.awaitControl(F, S, "after_scott_again", 4000)

  local bp2, text2 = F.bp(), joined(pages2)
  F.check("the second visit paid no more Battle Points", bp2 == bp1,
    string.format("BP %d -> %d", bp1, bp2))
  F.check("the second visit said nothing about Battle Points", text2:find("battle point") == nil,
    table.concat(pages2, " // "):sub(1, 300))
  F.check("the second visit still said something", #pages2 >= 1, "#pages=" .. #pages2)
  F.check("his house is walkable after all of it", F.ensureFree(), where())
end

----------------------------------------------------------------------------------------------------
F.run(function()
  if not F.boot(HUB) then F.check("boot to the hub", false); F.finish(); return end
  if not C.setup(F, S) then F.finish(); return end

  caseApprentice()
  caseScott()

  -- The champion reads, once, at the end: neither conversation should have touched any of it.
  F.check("the campaign survived both conversations", C.campaign(F, S) == R.id,
    "currentRegion=" .. C.campaign(F, S))
  F.check("the eight " .. R.name .. " badges survived", C.ownBadges(F, S) == 8,
    "badges=" .. C.ownBadges(F, S))
  F.check("no other region's badge was lit", C.otherBadges(F, S) == 0,
    "others=" .. C.otherBadges(F, S))
  F.check("the champion flag survived", C.flagGet(F, S, R.champion))
  F.check("still HARD difficulty", C.difficulty(F, S) == C.DIFFICULTY_HARD,
    "VAR_DIFFICULTY=" .. C.difficulty(F, S))

  F.finish()
end)
