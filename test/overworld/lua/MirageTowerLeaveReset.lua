-- Mirage Tower left by every way out, and soft reset at each step of its collapse (stress pass 19,
-- lane trickhouse2).
--
-- The default run plays the watcher, then the tower, in one boot; PW_CASE_NAME=MirageIslandWatcher
-- or MirageTowerLeave plays one.
--
-- MirageIslandWatcher: the Pacifidlog watcher and the telescope beside him, walked in from the town.
--   With the island out (VAR_MIRAGE_RND_H matching the lead's personality) and gone, each must say
--   the same as IsMirageIslandPresent, the telescope must show the island or the sea while the
--   scope window is open, and a seeded mash must close it. Then the clock passes midnight in the
--   house: the day steps the key and both answers turn to "gone" together.
--
-- MirageTowerLeave, before the collapse: the player walks in from Route 111. On 1F the Sky Charm is
--   refused (an underground map) and the HUB PASS takes the player to the hub with the tower
--   untouched. Back in, the player walks up to 2F and reaches 4F (a warp script stands in for the
--   Mach Bike floors), saves under the Root Fossil, takes it, and soft resets at four points of the
--   collapse: the "obtained" message, the camera shake, Route 111 while the tower disintegrates
--   (state 1) and the fossil's fall (state 2, before control), each with an autosave due and no
--   save written on the way. Each Continue must land under the fossil with the tower standing,
--   both fossils there and none in the Bag. An Escape Rope after the last Continue lands on the
--   doorstep (19,59).
-- The collapse: the Claw Fossil is taken with a seeded mash. The player lands on (19,59) with the
--   Claw Fossil, the tower state 2 and the ruin drawn.
-- After the collapse: the Sky Charm is refused over the ruin's walled side (18,58) and lands on its
--   step (19,58) without a warp into the gone tower. The HUB PASS leaves at state 2; the walk back
--   in sets state 3 and keeps the ruin. The Desert Underpass gives the fossil not taken.
--
-- Debug setup only reaches scenes: party, items, badge and tower flags, the island key, the clock
-- and warp scripts to the doorstep, 4F, the underpass and Pacifidlog. Every walk, talk, choice,
-- item use, save and reset is real input.
-- PW_MIRAGE_SEED seeds the mash; PW_MIRAGE_TEXT sets the text speed (default 3, instant).
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/MirageTowerLeaveReset.lua pokemonworld.gba
--        [--case-name MirageIslandWatcher|MirageTowerLeave] --out _pwtest/mirage --timeout 1800

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "MirageTowerLeaveReset"
local F = require("lib").new(S, CASE)

local SEED = tonumber(os.getenv("PW_MIRAGE_SEED") or "") or 19111
local TEXT_SPEED = tonumber(os.getenv("PW_MIRAGE_TEXT") or "") or 3

local HUB_GROUP = 100
local ROUTE111 = { g = 0, m = 26 }
local TOWER = { { g = 24, m = 94 }, { g = 24, m = 95 }, { g = 24, m = 96 }, { g = 24, m = 97 } }
local UNDERPASS = { g = 24, m = 98 }
local PACIFIDLOG, WATCH_HOUSE = { g = 0, m = 15 }, { g = 7, m = 1 }
local DOOR, DOORSTEP = { 19, 58 }, { 19, 59 }
local ROOT_AT, CLAW_AT = { 5, 4 }, { 7, 4 }   -- 4F fossils, talked to from the tile below

local FLAG_SYS_POKEMON_GET, FLAG_BADGE06_GET = 0x948, 0x954
local FLAG_FORCE_TOWER_VISIBLE, FLAG_TOWER_VISIBLE = 0x9D, 0x14E
local FLAG_CHOSE_ROOT, FLAG_CHOSE_CLAW = 0x14F, 0x150
local FLAG_HIDE_ROOT, FLAG_HIDE_CLAW = 0x3C3, 0x3C4
local FLAG_HIDE_UNDERPASS_FOSSIL = 0x36A
local FLAG_SYS_CLOCK_SET = 0x97D
local VAR_REPEL_STEP_COUNT, VAR_MIRAGE_RND_H, VAR_MIRAGE_TOWER_STATE, VAR_DAYS = 0x4021, 0x4024, 0x40CB, 0x4040
local SCOPE_VIEW_SEA, SCOPE_VIEW_MIRAGE_ISLAND = 3, 4

local ITEM_ESCAPE_ROPE, ITEM_ROOT_FOSSIL, ITEM_CLAW_FOSSIL = 120, 168, 169
local ITEM_GO_GOGGLES, ITEM_SKY_CHARM, ITEM_HUB_RETURN = 734, 891, 893
local SPECIES_SWAMPERT, MOVE_SURF, MOVE_ROCK_SMASH = 260, 57, 249
local MB_NON_ANIMATED_DOOR = 96
local MT_RUIN_LEFT, MT_RUIN_STEP = 0x3F3, 0x3F4
local POCKET_ITEMS, USM_ICO_BAG = 0, 2

local W = require("livewalk").new(S, F, SEED)
local flagGet, flagSet, varGet, varSet, mapIs, where = W.flagGet, W.flagSet, W.varGet, W.varSet, W.mapIs, W.where
local hasControl, awaitControl, tile, tileText = W.hasControl, W.awaitControl, W.tile, W.tileText
local go, through, walkable, warpScript = W.go, W.through, W.walkable, W.warpScript
local createMon, addItem, qty, driveSave, softReset = W.createMon, W.addItem, W.qty, W.driveSave, W.softReset

-- QoL #7 autosave, made due by rewinding its interval stamp (AutosaveStress does the same) rather
-- than idling ten emulated minutes. gSaveCounter counts every save written.
local AUTOSAVE_BIT, AUTOSAVE_INTERVAL = 13, 60 * 600
local function autosaveOn()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, F.r16(a) | (1 << AUTOSAVE_BIT))
end
local function autosaveDue() F.w32(S.sLastAutosaveFrame, (F.r32(S.gMain + 0x20) - AUTOSAVE_INTERVAL - 10) & 0xFFFFFFFF) end
local function saves() return F.r32(S.gSaveCounter) end

local function at(t, x, y) local px, py = F.pos(); return mapIs(t) and px == x and py == y end
local function state() return varGet(VAR_MIRAGE_TOWER_STATE) end
local function flying() return F.r8(S.sFlightActive) ~= 0 end
local function towerDrawn() local t = tile(DOOR[1], DOOR[2]); return t ~= nil and t.behavior == MB_NON_ANIMATED_DOOR end
local function ruinDrawn() return tile(18, 58).id == MT_RUIN_LEFT and tile(19, 58).id == MT_RUIN_STEP end
local function fossilsShown() local o = W.objTiles(); return o["5,4"] ~= nil and o["7,4"] ~= nil end
local function towerText()
  return string.format("state=%d visible=%s root=%s/%s claw=%s/%s bag root=%d claw=%d door=%s", state(),
    tostring(flagGet(FLAG_TOWER_VISIBLE)), tostring(flagGet(FLAG_CHOSE_ROOT)), tostring(flagGet(FLAG_HIDE_ROOT)),
    tostring(flagGet(FLAG_CHOSE_CLAW)), tostring(flagGet(FLAG_HIDE_CLAW)), qty(ITEM_ROOT_FOSSIL), qty(ITEM_CLAW_FOSSIL),
    tileText(tile(DOOR[1], DOOR[2])))
end
local function untouched() return state() == 0 and not flagGet(FLAG_CHOSE_ROOT) and not flagGet(FLAG_CHOSE_CLAW)
  and not flagGet(FLAG_HIDE_ROOT) and not flagGet(FLAG_HIDE_CLAW)
  and qty(ITEM_ROOT_FOSSIL) == 0 and qty(ITEM_CLAW_FOSSIL) == 0 end

-- A YES/NO box found by moving its cursor (item messages run no script); A pages text ahead of it.
local function yesNo(want, tag)
  for _ = 1, 24 do
    if F.reportCrash("yesno_" .. tag) then return false end
    local c0 = F.mcur()
    F.press("Down", 2); F.idle(12)
    local live = F.mcur() ~= c0
    if not live then c0 = F.mcur(); F.press("Up", 2); F.idle(12); live = F.mcur() ~= c0 end
    if live then
      for _ = 1, 6 do
        if F.mcur() == want then F.press("A", 2); F.idle(60); return true end
        F.press(F.mcur() > want and "Up" or "Down", 2); F.idle(12)
      end
      return false
    end
    F.press("A", 2); F.idle(35)
  end
  return false
end

-- The SELECT key item, as a player who registered it would use it.
local function useRegistered(item)
  awaitControl(300)
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, item)
  F.press("Select", 2); F.idle(60)
end
local function hubPass(tag)
  useRegistered(ITEM_HUB_RETURN)
  F.shot(tag .. "_hubpass")
  local asked = yesNo(0, tag)
  for i = 1, 600 do
    if F.ow() and F.grp() == HUB_GROUP then break end
    if i % 10 == 0 then F.press("B", 2) else F.idle(4) end
  end
  local ok = F.grp() == HUB_GROUP and awaitControl(900)
  F.shot(tag .. "_hub")
  return asked and ok
end
-- Press Select with the Sky Charm registered; dismiss a refusal with B.
local function skyCharm()
  useRegistered(ITEM_SKY_CHARM)
  F.idle(90)
  for _ = 1, 10 do
    if hasControl() then break end
    F.press("B", 2); F.idle(40)
  end
  F.idle(20)
end
local function fly(dir)
  local x0, y0 = F.pos()
  for _ = 1, 30 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 then joypad.set({}); F.idle(24); return true end
  end
  joypad.set({}); F.idle(10)
  return false
end

local function inBag() return F.cb2() == (S.CB2_BagMenuRun & ~1) end
-- Escape Rope from the Bag: the rope is the first Items slot and the Bag opens on it.
local function escapeRope(tag)
  W.setPocket({ { ITEM_ESCAPE_ROPE, 5 } })
  F.w8(S.gBagPosition + 5, POCKET_ITEMS)
  F.w16(S.gBagPosition + 8 + POCKET_ITEMS * 2, 0)
  F.w16(S.gBagPosition + 18 + POCKET_ITEMS * 2, 0)
  awaitControl(300)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_BAG) then return false end
  F.press("A", 2)
  for _ = 1, 150 do if inBag() then break end; F.idle(2) end
  F.idle(40)
  F.press("A", 2); F.idle(40)
  F.press("A", 2); F.idle(90)
  for i = 1, 600 do
    if mapIs(ROUTE111) and F.ow() then break end
    if i % 20 == 0 then F.press("A", 2) else F.idle(2) end
  end
  local ok = mapIs(ROUTE111) and awaitControl(900)
  F.shot(tag .. "_landed")
  return ok
end

local function toDoorstep(tag)
  local ok = warpScript(ROUTE111, DOORSTEP[1], DOORSTEP[2])
  F.check(tag .. ": on the Route 111 doorstep", ok and at(ROUTE111, DOORSTEP[1], DOORSTEP[2]), where())
  return ok
end
local function enterTower(tag)
  local ok = through(DOOR[1], DOOR[2], TOWER[1], tag .. "_in", "Up")
  F.check(tag .. ": walked into Mirage Tower 1F", ok, where())
  return ok
end

-- ---- before the collapse -----------------------------------------------------------------------
local function leaveBeforeCollapse()
  if not toDoorstep("enter") then return false end
  F.check("enter: the tower stands with its door at (19,58)", towerDrawn() and flagGet(FLAG_TOWER_VISIBLE), towerText())
  if not enterTower("enter") then return false end

  skyCharm()
  F.shot("sky_1f")
  F.check("sky 1F: the Sky Charm is refused underground", not flying() and mapIs(TOWER[1]) and hasControl(), where())
  F.check("sky 1F: walkable after the refusal", walkable("sky_1f"))

  F.check("hub 1F: the HUB PASS takes the player to the hub", hubPass("hub_1f"), where())
  F.check("hub 1F: walkable in the hub", walkable("hub_1f"))
  F.check("hub 1F: the tower is untouched", untouched(), towerText())

  if not toDoorstep("reenter") then return false end
  F.check("reenter: the tower still stands", towerDrawn(), towerText())
  if not enterTower("reenter") then return false end
  -- 2F and 3F are crossed on the Mach Bike over cracked floors (MirageOddPaths falls through them);
  -- a warp script stands in for that ride.
  local up = through(15, 2, TOWER[2], "to2f") and warpScript(TOWER[4], ROOT_AT[1], ROOT_AT[2] + 1)
  F.check("reenter: walked up to 2F and reached 4F", up, where())
  if not up then return false end
  F.check("reenter: both fossils on 4F", fossilsShown())
  return true
end

-- Take the Root Fossil with YES and press on until `stop()`, then soft reset and Continue.
local function resetDuring(name, stop)
  local tag = "reset " .. name
  F.check(tag .. ": stands under the Root Fossil", go(ROOT_AT[1], ROOT_AT[2] + 1, name) and at(TOWER[4], ROOT_AT[1], ROOT_AT[2] + 1), where())
  F.face("Up")
  autosaveDue()
  local saves0 = saves()
  W.clearMenu()
  F.press("A", 2)
  local answered, hit = false, false
  for i = 1, 4000 do
    if not answered and W.menuMax() == 1 then
      F.idle(6)
      for _ = 1, 4 do if F.mcur() == 0 then break end; F.press("Up", 2); F.idle(8) end
      F.press("A", 2); answered = true
    elseif answered and stop() then hit = true; break
    elseif i % 20 == 0 then F.press("A", 2) end
    joypad.set({}); emu.frameadvance()
    if i % 60 == 0 and F.reportCrash(name) then break end
  end
  F.shot(name .. "_before_reset")
  F.L(string.format("  %s: reset at %s %s", name, where(), towerText()))
  F.check(tag .. ": reached the reset point", answered and hit, where() .. " " .. towerText())
  F.check(tag .. ": no save was written during the collapse, with an autosave due", saves() == saves0,
    string.format("saves %d -> %d", saves0, saves()))
  softReset(); F.idle(60)
  local booted = F.boot(nil, true)
  F.check(tag .. ": Continue reaches the field", booted)
  if not booted then return false end
  F.idle(30)
  F.check(tag .. ": no crash after Continue", not F.reportCrash(name))
  F.check(tag .. ": Continue lands under the Root Fossil on 4F", at(TOWER[4], ROOT_AT[1], ROOT_AT[2] + 1), where())
  F.check(tag .. ": the collapse is undone", untouched(), towerText())
  F.check(tag .. ": both fossils are back", fossilsShown())
  F.check(tag .. ": control and walkable", awaitControl(600) and walkable(name))
  F.shot(name .. "_continued")
  return true
end

local function resetCollapse()
  F.check("save 4F: stands under the Root Fossil", go(ROOT_AT[1], ROOT_AT[2] + 1, "save4f"), where())
  F.face("Up")
  autosaveOn()
  F.check("save 4F: saved with autosave on", driveSave(), where())
  local points = {
    { "obtained", function() return qty(ITEM_ROOT_FOSSIL) == 1 end },
    { "shake", function() return flagGet(FLAG_CHOSE_ROOT) end },
    { "disintegrate", function() return mapIs(ROUTE111) and F.ow() and state() == 1 end },
    { "fall", function() return mapIs(ROUTE111) and state() == 2 and not hasControl() end },
  }
  for _, p in ipairs(points) do
    if not resetDuring(p[1], p[2]) then return false end
  end
  autosaveDue()
  local saves0 = saves()
  F.check("rope 4F: the Escape Rope after Continue lands on the doorstep", escapeRope("rope_4f")
    and at(ROUTE111, DOORSTEP[1], DOORSTEP[2]), where())
  for _ = 1, 60 do if saves() ~= saves0 then break end; F.idle(10) end
  F.check("rope 4F: control, the due autosave fires after a scriptless warp", saves() == saves0 + 1,
    string.format("saves %d -> %d", saves0, saves()))
  awaitControl(600)
  F.check("rope 4F: the tower still stands", towerDrawn() and state() == 0, towerText())
  F.check("rope 4F: walkable", walkable("rope_4f"))
  return true
end

-- ---- the collapse and after ----------------------------------------------------------------------
local function collapse()
  if not warpScript(TOWER[4], CLAW_AT[1], CLAW_AT[2] + 1) then F.check("claw: reached 4F", false, where()); return false end
  local pages = W.talk(nil, nil, "Up", "claw", "mash")
  F.check("claw: the take prompt was shown", W.said(pages, "CLAW FOSSIL"), table.concat(pages, " // "))
  local landed = awaitControl(1500) and at(ROUTE111, DOORSTEP[1], DOORSTEP[2])
  F.shot("claw_landed")
  F.check("claw: control returns on the doorstep", landed, where())
  F.check("claw: the Claw Fossil and only it", qty(ITEM_CLAW_FOSSIL) == 1 and qty(ITEM_ROOT_FOSSIL) == 0, towerText())
  F.check("claw: flags and tower state 2", flagGet(FLAG_CHOSE_CLAW) and not flagGet(FLAG_CHOSE_ROOT)
    and flagGet(FLAG_HIDE_ROOT) and flagGet(FLAG_HIDE_CLAW) and state() == 2, towerText())
  F.check("claw: the underpass fossil is shown", not flagGet(FLAG_HIDE_UNDERPASS_FOSSIL))
  F.check("claw: the ruin is drawn", ruinDrawn(), tileText(tile(18, 58)) .. " / " .. tileText(tile(19, 58)))
  F.check("claw: walkable", walkable("claw"))
  return landed
end

local function afterCollapse()
  -- Sky Charm over the ruin
  F.check("sky ruin: back on the doorstep", go(DOORSTEP[1], DOORSTEP[2], "sky_start"), where())
  skyCharm()
  F.check("sky ruin: took off on Route 111", flying(), where())
  local over = fly("Left") and fly("Up") and at(ROUTE111, 18, 58)
  F.check("sky ruin: over the ruin's walled side (18,58)", over, where())
  skyCharm()
  F.shot("sky_ruin_left")
  F.check("sky ruin: landing on the wall is refused", flying() and at(ROUTE111, 18, 58), where())
  F.check("sky ruin: over the ruin step (19,58)", fly("Right") and at(ROUTE111, 19, 58), where())
  skyCharm()
  F.shot("sky_ruin_step")
  F.check("sky ruin: landed on the step without a warp", not flying() and at(ROUTE111, 19, 58) and hasControl(), where())
  F.check("sky ruin: walk off the step and back on", F.step("Down") and F.step("Up") and at(ROUTE111, 19, 58), where())
  F.check("sky ruin: state still 2", state() == 2, towerText())

  F.check("hub ruin: the HUB PASS leaves at state 2", hubPass("hub_ruin"), where())
  F.check("hub ruin: back on Route 111 below the ruin", warpScript(ROUTE111, 19, 60), where())
  F.check("hub ruin: the next visit sets state 3 and keeps the ruin", state() == 3 and ruinDrawn() and not towerDrawn(),
    towerText())
  F.check("hub ruin: the ruin step does not lead into the tower", F.step("Up") and F.step("Up") and at(ROUTE111, 19, 58), where())
  F.check("hub ruin: walkable", walkable("hub_ruin"))

  -- SetWarpDestination takes s8 coordinates, so the warp lands at x 120 and the walk does the rest.
  if not F.check("underpass: reached the fossil", warpScript(UNDERPASS, 120, 10) and go(131, 10, "underpass"), where()) then return end
  F.face("Right")
  local pages = W.readFacing("underpass")
  F.check("underpass: the fossil not taken is given", qty(ITEM_ROOT_FOSSIL) == 1 and qty(ITEM_CLAW_FOSSIL) == 1
    and flagGet(FLAG_HIDE_UNDERPASS_FOSSIL), towerText() .. " " .. table.concat(pages, " // "))
  F.check("underpass: walkable", walkable("underpass"))
end

-- ---- Mirage Island watcher and telescope ---------------------------------------------------------
local function leadKey() return F.r32(S.gParties) & 0xFFFF end   -- player party slot 0 personality, low half
local function islandText()
  return string.format("key=%04x lead=%04x days=%d %s", varGet(VAR_MIRAGE_RND_H), leadKey(), varGet(VAR_DAYS), W.clockText())
end
local function askWatcher(tag) return W.talk(9, 5, "Up", tag) end
-- The telescope (9,2), read from (9,3): open the scope view, shoot it, then mash it shut.
local function telescope(tag)
  if not go(9, 3, tag .. "_walk") then F.check(tag .. ": reaches the telescope", false, where()); return {}, nil end
  F.face("Up")
  F.w8(S.gStringVar4, 0xFF)
  local pages, last, view = {}, "", nil
  F.press("A", 2)
  for i = 1, 900 do
    local t = W.decode(S.gStringVar4)
    if t ~= "" and t ~= last then pages[#pages + 1] = t; last = t end
    if F.r8(S.sScopeViewOpen) ~= 0 then view = F.r16(S.gSpecialVar_0x8004); break end
    if i % 20 == 0 then F.press("A", 2) end
    joypad.set({}); emu.frameadvance()
  end
  F.idle(30)
  F.shot(tag .. "_scope")
  for i = 1, 1200 do
    local t = W.decode(S.gStringVar4)
    if t ~= "" and t ~= last then pages[#pages + 1] = t; last = t end
    if hasControl() and i > 60 then break end
    if i % 3 == 0 then F.press(W.rand(2) == 0 and "A" or "B", 1 + W.rand(2)) end
    joypad.set({}); emu.frameadvance()
  end
  F.L("  " .. tag .. ": view=" .. tostring(view) .. " " .. table.concat(pages, " // "))
  return pages, view
end
local function checkIsland(tag, present)
  local p = askWatcher(tag .. "_watcher")
  F.check(tag .. ": the watcher says the island is " .. (present and "out" or "not out"),
    W.said(p, present and "can see MIRAGE ISLAND today" or "can't see MIRAGE ISLAND today"), islandText() .. " " .. table.concat(p, " // "))
  local t, view = telescope(tag .. "_telescope")
  F.check(tag .. ": the telescope shows " .. (present and "the island" or "the sea"),
    view == (present and SCOPE_VIEW_MIRAGE_ISLAND or SCOPE_VIEW_SEA), "view=" .. tostring(view))
  F.check(tag .. ": the telescope's words agree", W.said(t, present and "MIRAGE ISLAND is out there today" or "Nothing but open sea today"),
    table.concat(t, " // "))
  F.check(tag .. ": the scope window closed and control returned", F.r8(S.sScopeViewOpen) == 0 and awaitControl(300), where())
  F.check(tag .. ": walkable", walkable(tag))
end
local function watcherCase()
  flagSet(FLAG_SYS_CLOCK_SET, true)
  if not warpScript(PACIFIDLOG, 17, 22) then F.check("watcher: in Pacifidlog below the house", false, where()); return end
  F.check("watcher: walked into the watcher's house", through(17, 21, WATCH_HOUSE, "house_in", "Up"), where())
  varSet(VAR_MIRAGE_RND_H, leadKey())
  checkIsland("out", true)
  varSet(VAR_MIRAGE_RND_H, (leadKey() + 1) & 0xFFFF)
  checkIsland("gone", false)

  varSet(VAR_MIRAGE_RND_H, leadKey())
  W.setTime(23, 59)
  local key, days = varGet(VAR_MIRAGE_RND_H), varGet(VAR_DAYS)
  for _ = 1, 12 do
    if varGet(VAR_DAYS) ~= days then break end
    F.idle(600)
  end
  F.idle(30)
  F.check("midnight: the day turned in the house and stepped the key", varGet(VAR_DAYS) == days + 1 and varGet(VAR_MIRAGE_RND_H) ~= key,
    string.format("key %04x -> %s", key, islandText()))
  checkIsland("midnight", false)
  F.check("midnight: walked out to Pacifidlog", through(4, 8, PACIFIDLOG, "house_out", "Down"), where())
end

F.run(function()
  F.L(string.format("case=%s seed=%d text=%d", CASE, SEED, TEXT_SPEED))
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | TEXT_SPEED)
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, 7)
  flagSet(FLAG_SYS_POKEMON_GET, true)
  flagSet(FLAG_BADGE06_GET, true)
  flagSet(FLAG_FORCE_TOWER_VISIBLE, true)
  createMon(SPECIES_SWAMPERT, 70, { MOVE_SURF, MOVE_ROCK_SMASH })
  for _, id in ipairs({ ITEM_GO_GOGGLES, ITEM_SKY_CHARM, ITEM_HUB_RETURN }) do addItem(id, 1) end
  varSet(VAR_REPEL_STEP_COUNT, 999)
  F.check("setup: one Pokemon", F.r8(S.gPartiesCount) == 1, "party=" .. F.r8(S.gPartiesCount))
  if CASE ~= "MirageTowerLeave" then watcherCase() end
  if CASE ~= "MirageIslandWatcher" and leaveBeforeCollapse() and resetCollapse() and collapse() then afterCollapse() end
  F.L("frames used: " .. emu.framecount())
  F.finish()
end)
