-- A battle started in a dark cave or off a fishing rod must hand the field back as it was.
--
-- Three states on two Hoenn maps, each reached with real input and left by running from the
-- battle: Granite Cave B1F without Flash (the smallest radius, gMaxFlashLevel - 1), the same
-- floor with FLAG_SYS_USE_FLASH so the map load opens the radius to level 1, and the Route 104
-- beach with the Old Rod on SELECT.
--
-- After the battle the suite reads SaveBlock1.flashLevel, whether the flash scanline window is
-- still switched on in REG_DISPCNT, the avatar flags, the player's tile and facing, the playing
-- song and whether a step lands, and screenshots the field.
--
-- A rod cast stands the player on land facing water, so the battle must take its environment
-- from the tile in front (I_FISHING_ENVIRONMENT, ShouldUseFishingEnvironmentInBattle): ocean at
-- this beach, never the sand underfoot.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/CaveAndRodBattleReturn.lua
-- (PW_CARBR_CASE=name,name runs a subset.)

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "CaveAndRodBattleReturn")

local HUB_GROUP = 100
local GRP_HOENN, MAP_ROUTE104, MAP_ROUTE103 = 0, 19, 18
local GRP_GRANITE, MAP_GRANITE_1F, MAP_GRANITE_B1F = 24, 7, 8
-- Row 12 is plain MB_CAVE from x=5 to x=20: no cracked floor (row 1 drops the player to B2F),
-- no ladder and no warp, so the walk stays on this floor.
local CAVE_START, CAVE_PATROL = { 12, 12 }, { { 5, 12 }, { 20, 12 } }
local BEACH = { 14, 55 }

local AVATAR_ON_FOOT, AVATAR_SURFING = 1 << 0, 1 << 3
local SB1_FLASH_LEVEL = 0x30            -- struct SaveBlock1.flashLevel (include/global.h)
local MAX_FLASH_LEVEL = 8               -- ARRAY_COUNT(sFlashLevelToRadius) - 1
local REG_DISPCNT, DISPCNT_WIN0_ON = 0x04000000, 1 << 13

local SYSTEM_FLAGS = 0x948
local FLAG_SYS_USE_FLASH = SYSTEM_FLAGS + 0x28
local TRAINER_FLAGS_START = 0x500

local ITEM_OLD_ROD = 709
local SPECIES_LAPRAS = 131
local CONTEXT_RUNNING = 0
local B_OUTCOME_RAN = 4
local BM_ABILITY, ABILITY_RUN_AWAY = 32, 50
local ACTION_RUN = 3
local ENV_SAND, ENV_WATER, ENV_POND, ENV_CAVE = 2, 4, 5, 7
local DIR_WEST = 3
local SCRIPT_BUF = 0x02020000

-- ---- readers ---------------------------------------------------------------------------------
local function avatar() return F.r8(S.gPlayerAvatar) end
local function flashLevel() return F.r8(F.sb1() + SB1_FLASH_LEVEL) end
local function win0On() return (F.r16(REG_DISPCNT) & DISPCNT_WIN0_ON) ~= 0 end
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function where()
  local x, y = F.pos()
  return string.format("grp=%d map=%d (%d,%d) avatar=0x%02X", F.grp(), F.mapn(), x, y, avatar())
end
local function playerObj()
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 and F.r8(b + S.ObjectEvent.localId) == 255 then return b end
  end
  return S.gObjectEvents
end
local function facing() return F.r16(playerObj() + S.ObjectEvent.facing) & 0xF end
local function playingSong()
  local hdr = F.r32(S.gMPlayInfo_BGM)
  if hdr == 0 then return 0 end
  for id = 0, 700 do
    if F.r32(S.gSongTable + id * 8) == hdr then return id end
  end
  return -1
end

-- ---- setup -----------------------------------------------------------------------------------
local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  F.idle(20)
end
local function addItem(id, qty) runScript({ 0x44, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }) end
local function setFlag(id) runScript({ 0x29, id & 0xFF, id >> 8, 0x02 }) end
local function clearFlag(id) runScript({ 0x2A, id & 0xFF, id >> 8, 0x02 }) end
local function options() return F.sb2() + S.SaveBlock2.optionsU16 end
local function instantText() F.w16(options(), (F.r16(options()) & ~7) | 3) end
local function tapDown(n) for _ = 1, n do F.press("Down", 3); F.idle(16) end end

local function giveMon(species, level)
  local v = species - 1
  F.dbg(); F.idle(50); tapDown(3); F.press("A", 3); F.idle(50)
  tapDown(1); F.press("A", 3); F.idle(40)
  F.spin(d(v)); F.idle(20)
  F.spin(d(level)); F.idle(60)
  F.bOut(6)
end

-- Warping to the map the player stands on moves nobody and leaves the debug menu open.
local function warpAway(grp, map)
  if not (F.grp() == grp and F.mapn() == map) then return end
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(GRP_HOENN)); F.spin(d(MAP_ROUTE103))
    F.press("A", 2)
    for _ = 1, 400 do
      F.idle(1)
      if F.ow() and F.grp() == GRP_HOENN and F.mapn() == MAP_ROUTE103 then F.idle(90); return end
    end
    F.bOut(5)
  end
end

local function warpToCoords(grp, map, x, y, tag)
  warpAway(grp, map)
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(grp)); F.spin(d(map))
    F.press("A", 2)
    for _ = 1, 500 do
      F.w8(S.sWarpDestination + 2, 0xFF)
      F.w16(S.sWarpDestination + 4, x)
      F.w16(S.sWarpDestination + 6, y)
      F.idle(1)
      local px, py = F.pos()
      if F.ow() and F.grp() == grp and F.mapn() == map and px == x and py == y then F.idle(120); return true end
    end
    F.bOut(5)
  end
  F.shot(tag .. "_warpfail")
  return false
end

-- ---- battle driver ---------------------------------------------------------------------------
local function ctrl(b) return F.r32(S.gBattlerControllerFuncs + b * 4) & ~1 end
local function isAction()
  for _, p in ipairs(S.ActionInputFunctions) do if ctrl(0) == (p & ~1) then return true end end
  return false
end
local function steer(want)
  for _ = 1, 8 do
    local cur = F.r8(S.gActionSelectionCursor)
    if cur == want then return true end
    local key
    if (cur & 1) ~= (want & 1) then key = (cur & 1) < (want & 1) and "Right" or "Left"
    else key = (cur & 2) < (want & 2) and "Down" or "Up" end
    F.press(key, 2); F.idle(10)
  end
  return F.r8(S.gActionSelectionCursor) == want
end
local function runAway(tag)
  for _ = 1, 10 do
    if not inBattle() then break end
    if isAction() then
      F.w16(S.gBattleMons + BM_ABILITY, ABILITY_RUN_AWAY)
      if steer(ACTION_RUN) then F.press("A", 2) end
    end
    for i = 1, 400 do
      if not inBattle() or (i > 60 and isAction()) then break end
      F.idle(1)
      if i % 30 == 0 then F.press("B", 2) end
    end
  end
  F.check(tag .. ": the player runs from the wild battle",
    not inBattle() and F.outcome() == B_OUTCOME_RAN,
    string.format("inBattle=%s outcome=%d", tostring(inBattle()), F.outcome()))
  for i = 1, 3000 do
    if hasControl() then break end
    F.idle(1)
    if i % 30 == 0 then F.press("B", 2) end
  end
  F.idle(90)
end

local function walkIntoBattle(tag, points, maxSteps)
  local blocked, moved, wp = 0, 0, 1
  for i = 1, (maxSteps or 700) do
    if inBattle() then
      F.L(string.format("  %s: battle after %d steps (%d moved, %d blocked)", tag, i - 1, moved, blocked))
      return true
    end
    if F.reportCrash(tag .. "_walk") then return false end
    local x, y = F.pos()
    local tx, ty = points[wp][1], points[wp][2]
    if x == tx and y == ty then
      wp = wp % #points + 1
      tx, ty = points[wp][1], points[wp][2]
    end
    local dir
    if x < tx then dir = "Right" elseif x > tx then dir = "Left"
    elseif y < ty then dir = "Down" else dir = "Up" end
    if F.step(dir) then moved = moved + 1 else blocked = blocked + 1; wp = wp % #points + 1 end
  end
  F.L(string.format("  %s: no battle in %d steps (%d moved, %d blocked)", tag, maxSteps or 700, moved, blocked))
  return inBattle()
end

-- ---- cases -----------------------------------------------------------------------------------
-- Enter B1F from Granite Cave 1F, never from a route: LoadMapFromWarp clears FLAG_SYS_USE_FLASH
-- on any outdoor map, and SetDefaultFlashLevel reads that flag as the floor loads.
local function enterFrom1F(tag)
  local ok = F.warpTo(0, 2, 4, 0, 0, 7, 0, 0, 0, GRP_GRANITE, MAP_GRANITE_1F, tag .. "_1f")
  if ok then F.idle(90); return true end
  F.shot(tag .. "_no1f")
  return false
end

local function caveCase(tag, useFlash)
  if not F.check(tag .. ": reaches Granite Cave 1F", enterFrom1F(tag)) then return end
  if useFlash then setFlag(FLAG_SYS_USE_FLASH) else clearFlag(FLAG_SYS_USE_FLASH) end
  if not F.check(tag .. ": reaches Granite Cave B1F",
    warpToCoords(GRP_GRANITE, MAP_GRANITE_B1F, CAVE_START[1], CAVE_START[2], tag)) then return end
  instantText(); F.idle(120)
  local want = useFlash and 1 or (MAX_FLASH_LEVEL - 1)
  local lvl0, win0 = flashLevel(), win0On()
  F.L(string.format("%s: on arrival flashLevel=%d win0=%s %s", tag, lvl0, tostring(win0), where()))
  F.shot(tag .. "_arrival")
  if not F.check(tag .. ": the cave opens at flash level " .. want, lvl0 == want, "flashLevel=" .. lvl0) then return end
  F.check(tag .. ": the flash window is drawn on arrival", win0, string.format("DISPCNT=%04X", F.r16(REG_DISPCNT)))

  if not F.check(tag .. ": a wild battle starts in the cave",
    walkIntoBattle(tag, CAVE_PATROL)) then return end
  local bx, by = F.pos()
  F.L(string.format("%s: battle starts at (%d,%d) environment=%d", tag, bx, by, F.r8(S.gBattleEnvironment)))
  F.check(tag .. ": the battle takes the cave environment", F.r8(S.gBattleEnvironment) == ENV_CAVE,
    "environment=" .. F.r8(S.gBattleEnvironment))
  runAway(tag)

  local lvl1, win1 = flashLevel(), win0On()
  F.L(string.format("%s: after the battle flashLevel=%d win0=%s song=%d %s",
    tag, lvl1, tostring(win1), playingSong(), where()))
  F.shot(tag .. "_after")
  F.check(tag .. ": control returns to the field", hasControl(), where())
  F.check(tag .. ": the player is still on Granite Cave B1F",
    F.grp() == GRP_GRANITE and F.mapn() == MAP_GRANITE_B1F, where())
  F.check(tag .. ": the flash level is unchanged", lvl1 == want, string.format("%d -> %d", lvl0, lvl1))
  F.check(tag .. ": the flash window is drawn again", win1, string.format("DISPCNT=%04X", F.r16(REG_DISPCNT)))
  F.check(tag .. ": the player stands where the battle started", bx == select(1, F.pos()) and by == select(2, F.pos()),
    where())
  local moved = F.step("Left")
  if moved then F.step("Right") else moved = F.step("Right") end
  F.check(tag .. ": the cave is walkable again", moved, where())
end

local function caseRod()
  local tag = "oldrod"
  if not F.check(tag .. ": reaches the Route 104 beach",
    warpToCoords(GRP_HOENN, MAP_ROUTE104, BEACH[1], BEACH[2], tag)) then return end
  instantText(); F.idle(90)
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_OLD_ROD)
  F.face("Left"); F.idle(20)
  local songBefore = playingSong()
  F.shot(tag .. "_beach")

  -- SELECT casts; mash A through the "Oh! A bite!" window until a battle or the cast ends.
  local started = false
  for cast = 1, 25 do
    F.press("Select", 2); F.idle(30)
    for i = 1, 400 do
      if inBattle() then started = true; break end
      if i % 3 == 0 then F.press("A", 2) else F.idle(2) end
      if F.reportCrash(tag .. "_cast") then return end
    end
    if started then break end
    for _ = 1, 6 do F.press("B", 2); F.idle(20) end
    if not hasControl() then F.idle(120) end
  end
  if not F.check(tag .. ": the Old Rod hooks a wild battle", started, where()) then
    F.shot(tag .. "_nobite"); return
  end
  local bx, by = F.pos()
  local env = F.r8(S.gBattleEnvironment)
  F.L(string.format("%s: battle starts at (%d,%d) environment=%d", tag, bx, by, env))
  F.shot(tag .. "_battle")
  F.check(tag .. ": the rod battle takes the water in front, not the sand underfoot",
    env == ENV_WATER or env == ENV_POND, "environment=" .. env .. " (SAND is " .. ENV_SAND .. ")")
  runAway(tag)

  local x, y = F.pos()
  F.L(string.format("%s: after the battle %s facing=%d song=%d", tag, where(), facing(), playingSong()))
  F.shot(tag .. "_after")
  F.check(tag .. ": control returns to the field", hasControl(), where())
  F.check(tag .. ": the player is still on the beach tile", x == BEACH[1] and y == BEACH[2],
    string.format("(%d,%d) want (%d,%d)", x, y, BEACH[1], BEACH[2]))
  F.check(tag .. ": the player is on foot, not surfing",
    (avatar() & AVATAR_ON_FOOT) ~= 0 and (avatar() & AVATAR_SURFING) == 0,
    string.format("avatar=0x%02X", avatar()))
  F.check(tag .. ": the player still faces the water", facing() == DIR_WEST, "facing=" .. facing())
  F.check(tag .. ": the map's song is playing again", playingSong() == songBefore,
    string.format("%d -> %d", songBefore, playingSong()))
  local moved = F.step("Right")
  if moved then F.step("Left") else moved = F.step("Up") end
  F.check(tag .. ": the beach is walkable again", moved, where())
end

local CASES = {
  cave_dark = function() caveCase("cave_dark", false) end,
  cave_flash = function() caveCase("cave_flash", true) end,
  oldrod = caseRod,
}
local ORDER = { "cave_dark", "cave_flash", "oldrod" }

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot", false); F.finish(); return end
  if F.reportCrash("post_boot") then F.check("boot survived", false); F.finish(); return end
  instantText()

  giveMon(SPECIES_LAPRAS, 100)
  local n = F.r8(S.gPartiesCount)
  if not F.check("a Lapras is in the party", n >= 1, "gPartiesCount=" .. n) then F.finish(); return end
  -- No Surf tool here: the rod case mashes A at a beach tile facing water, and with Surf
  -- unlocked that A would mount the player on the water instead of casting.
  addItem(ITEM_OLD_ROD, 1)
  F.check("the Old Rod is in KEY ITEMS", F.keyItemSlot(ITEM_OLD_ROD) >= 0)
  for i = 0, 63 do F.w8(F.sb1() + S.SaveBlock1.flags + (TRAINER_FLAGS_START // 8) + i, 0xFF) end

  local pick = os.getenv and os.getenv("PW_CARBR_CASE") or nil
  local run = {}
  if pick and pick ~= "" then
    for name in pick:gmatch("[^,]+") do run[#run + 1] = name end
  else
    run = ORDER
  end
  for _, name in ipairs(run) do
    if CASES[name] then
      F.L("== case " .. name .. " ==")
      CASES[name]()
      if F.reportCrash(name .. "_end") then break end
    end
  end
  F.finish()
end)
