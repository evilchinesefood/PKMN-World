-- The map's weather must reach the battle and come back to the field afterwards.
--
-- Four weathers, each reached with real input on the map that owns it and left by running from the
-- wild battle it starts:
--   snow       Mt. Silver's snowfield (header WEATHER_SNOW) -> B_WEATHER_SNOW, B_OVERWORLD_SNOW is
--              GEN_LATEST in include/config/battle.h
--   sand       Route 111's desert, entered on foot over Route111_EventScript_SandstormTrigger so
--              `doweather` runs live, then straight into the deep sand while the fade is still
--              running -> B_WEATHER_SANDSTORM
--   ash        Route 113's ash fall -> no battle weather at all (volcanic ash is scenery, there is
--              no WEATHER_VOLCANIC_ASH case in FIELD_EFFECT_OVERWORLD_WEATHER)
--   thunder    Lake of Rage under WEATHER_RAIN_THUNDERSTORM, hooked with the Super Rod -> rain plus
--              Electric Terrain (B_THUNDERSTORM_TERRAIN is TRUE)
--
-- Each case reads gWeather.currWeather before the battle, gBattleWeather and gFieldStatuses at the
-- first action menu, then currWeather, the player's tile, control and a step after the battle, and
-- screenshots the field each time.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/MapWeatherBattleHandoff.lua
-- (PW_MWBH_CASE=name,name runs a subset.)

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "MapWeatherBattleHandoff")

local HUB_GROUP = 100
local GRP_HOENN, MAP_ROUTE111, MAP_ROUTE113, MAP_ROUTE103 = 0, 26, 28, 18
local GRP_JOHTO_NE, MAP_LAKE_OF_RAGE = 91, 4
local GRP_MT_SILVER, MAP_MT_SILVER_SNOW = 97, 7

-- struct Weather (src/field_weather.c); currWeather is the settled weather, nextWeather the one a
-- `doweather` transition is fading in.
local WEATHER_CURR, WEATHER_NEXT = 0x210, 0x211
local WEATHER_SUNNY, WEATHER_SNOW, WEATHER_RAIN_THUNDERSTORM = 2, 4, 5
local WEATHER_VOLCANIC_ASH, WEATHER_SANDSTORM = 7, 8

local B_WEATHER_RAIN_NORMAL = 1 << 0
local B_WEATHER_SANDSTORM, B_WEATHER_HAIL, B_WEATHER_SNOW = 1 << 5, 1 << 6, 1 << 7
local STATUS_FIELD_ELECTRIC_TERRAIN = 1 << 8
local STATUS_FIELD_TERRAIN_ANY = (1 << 6) | (1 << 7) | (1 << 8) | (1 << 9)

local CONTEXT_RUNNING = 0
local B_OUTCOME_RAN = 4
local BM_ABILITY, ABILITY_RUN_AWAY = 32, 50
local ACTION_RUN = 3
local SPECIES_LAPRAS = 131
local ITEM_SUPER_ROD, ITEM_GO_GOGGLES = 711, 734
local SCRIPT_BUF = 0x02020000
local TRAINER_FLAGS_START = 0x500

-- ---- readers ---------------------------------------------------------------------------------
local function curWeather() return F.r8(S.gWeather + WEATHER_CURR) end
local function nextWeather() return F.r8(S.gWeather + WEATHER_NEXT) end
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function battleWeather() return F.r16(S.gBattleWeather) end
local function fieldStatuses() return F.r32(S.gFieldStatuses) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function where()
  local x, y = F.pos()
  return string.format("grp=%d map=%d (%d,%d) weather=%d/%d", F.grp(), F.mapn(), x, y, curWeather(), nextWeather())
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

-- Warping to the map the player already stands on moves nobody and leaves the debug menu open.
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

-- The warp spinners pick a warp id; overriding sWarpDestination's x/y each frame lands the player
-- on an arbitrary tile of the destination map instead.
local function warpToCoords(grp, map, x, y, tag)
  warpAway(grp, map)
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(grp)); F.spin(d(map))
    F.press("A", 2)
    for _ = 1, 600 do
      F.w8(S.sWarpDestination + 2, 0xFF)
      F.w16(S.sWarpDestination + 4, x)
      F.w16(S.sWarpDestination + 6, y)
      F.idle(1)
      local px, py = F.pos()
      if F.ow() and F.grp() == grp and F.mapn() == map and px == x and py == y then F.idle(150); return true end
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

-- Wait for the first action menu, which is after the overworld weather script has run.
local function waitAction(tag, maxFrames)
  for i = 1, (maxFrames or 2400) do
    if not inBattle() then return false end
    if isAction() then return true end
    F.idle(1)
    if i % 12 == 0 then F.press("A", 2) end
    if F.reportCrash(tag .. "_intro") then return false end
  end
  return false
end

local function runAway(tag)
  for _ = 1, 12 do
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
  F.check(tag .. ": the player leaves the wild battle",
    not inBattle() and F.outcome() == B_OUTCOME_RAN,
    string.format("inBattle=%s outcome=%d", tostring(inBattle()), F.outcome()))
  for i = 1, 3000 do
    if hasControl() then break end
    F.idle(1)
    if i % 30 == 0 then F.press("B", 2) end
  end
  F.idle(150)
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

-- ---- shared assertions ------------------------------------------------------------------------
-- wantBattle: the exact gBattleWeather the map's weather must produce.
-- wantTerrain: STATUS_FIELD_* bits the map's weather must set, or 0 for none.
local function checkBattleAndReturn(tag, grp, map, mapWeather, wantBattle, wantTerrain)
  if not F.check(tag .. ": the battle reaches its first action menu", waitAction(tag), where()) then
    F.shot(tag .. "_nomenu"); return
  end
  local bw, fs = battleWeather(), fieldStatuses()
  F.L(string.format("%s: in battle gBattleWeather=0x%04X gFieldStatuses=0x%08X environment=%d",
    tag, bw, fs, F.r8(S.gBattleEnvironment)))
  F.shot(tag .. "_battle")
  F.check(tag .. string.format(": the battle weather is 0x%04X", wantBattle), bw == wantBattle,
    string.format("gBattleWeather=0x%04X", bw))
  if wantTerrain == 0 then
    F.check(tag .. ": the battle sets no terrain", (fs & STATUS_FIELD_TERRAIN_ANY) == 0,
      string.format("gFieldStatuses=0x%08X", fs))
  else
    F.check(tag .. string.format(": the battle sets terrain 0x%X", wantTerrain),
      (fs & STATUS_FIELD_TERRAIN_ANY) == wantTerrain, string.format("gFieldStatuses=0x%08X", fs))
  end

  local bx, by = F.pos()
  runAway(tag)
  local x, y = F.pos()
  F.L(string.format("%s: after the battle %s", tag, where()))
  F.shot(tag .. "_after")
  F.check(tag .. ": control returns to the field", hasControl(), where())
  F.check(tag .. ": the player is still on the same map", F.grp() == grp and F.mapn() == map, where())
  F.check(tag .. ": the player stands where the battle started", x == bx and y == by,
    string.format("(%d,%d) want (%d,%d)", x, y, bx, by))
  F.check(tag .. ": the map's weather is back on the field", curWeather() == mapWeather,
    string.format("currWeather=%d want %d (next=%d)", curWeather(), mapWeather, nextWeather()))
  local moved = F.step("Left")
  if moved then F.step("Right") else moved = F.step("Right") end
  if not moved then moved = F.step("Up") end
  F.check(tag .. ": the field is walkable again", moved, where())
end

-- ---- cases -----------------------------------------------------------------------------------
-- Mt. Silver's snowfield: the header weather is WEATHER_SNOW and B_OVERWORLD_SNOW is GEN_LATEST,
-- so a wild battle in its tall grass must open under snow, not hail and not clear.
local function caseSnow()
  local tag = "snow"
  if not F.check(tag .. ": reaches Mt. Silver's snowfield",
    warpToCoords(GRP_MT_SILVER, MAP_MT_SILVER_SNOW, 25, 16, tag)) then return end
  instantText(); F.idle(120)
  F.L(string.format("%s: on arrival %s", tag, where()))
  F.shot(tag .. "_arrival")
  if not F.check(tag .. ": the snowfield's own weather is up", curWeather() == WEATHER_SNOW,
    "currWeather=" .. curWeather()) then return end
  if not F.check(tag .. ": a wild battle starts in the frosty grass",
    walkIntoBattle(tag, { { 38, 16 }, { 25, 16 } })) then F.shot(tag .. "_nobattle"); return end
  checkBattleAndReturn(tag, GRP_MT_SILVER, MAP_MT_SILVER_SNOW, WEATHER_SNOW, B_WEATHER_SNOW, 0)
end

-- Route 111's desert. The player walks in from the sunny west side and crosses the sandstorm
-- trigger, so `doweather` runs its transition live, then steps straight into the deep sand: the
-- battle starts on top of the weather fade.
local function caseSand()
  local tag = "sand"
  if not F.check(tag .. ": reaches Route 111 west of the desert",
    warpToCoords(GRP_HOENN, MAP_ROUTE111, 7, 63, tag)) then return end
  instantText(); F.idle(120)
  F.L(string.format("%s: on arrival %s", tag, where()))
  F.shot(tag .. "_arrival")
  F.check(tag .. ": the route is sunny west of the desert", curWeather() == WEATHER_SUNNY,
    "currWeather=" .. curWeather())

  -- Walk east to the sandstorm trigger at (12,62), then north into the deep sand.
  for _ = 1, 6 do
    local x, y = F.pos()
    if x >= 12 then break end
    if not F.step("Right") then break end
  end
  local x, y = F.pos()
  F.L(string.format("%s: at the desert mouth (%d,%d)", tag, x, y))
  if not F.check(tag .. ": reaches the tile below the sandstorm trigger", x == 12 and y == 63,
    string.format("(%d,%d)", x, y)) then F.shot(tag .. "_lost"); return end
  F.step("Up")
  for i = 1, 600 do
    if hasControl() then break end
    F.idle(1)
    if i % 30 == 0 then F.press("B", 2) end
  end
  F.L(string.format("%s: on the trigger %s", tag, where()))
  F.shot(tag .. "_trigger")
  F.check(tag .. ": the trigger starts the sandstorm",
    curWeather() == WEATHER_SANDSTORM or nextWeather() == WEATHER_SANDSTORM,
    string.format("currWeather=%d next=%d", curWeather(), nextWeather()))

  if not F.check(tag .. ": a wild battle starts in the deep sand",
    walkIntoBattle(tag, { { 12, 59 }, { 12, 61 } })) then F.shot(tag .. "_nobattle"); return end
  checkBattleAndReturn(tag, GRP_HOENN, MAP_ROUTE111, WEATHER_SANDSTORM, B_WEATHER_SANDSTORM, 0)
end

-- Route 113's falling ash. Volcanic ash has no battle weather at all, so the fight must open clear
-- and the ash must still be falling afterwards.
local function caseAsh()
  local tag = "ash"
  if not F.check(tag .. ": reaches Route 113's ash field",
    warpToCoords(GRP_HOENN, MAP_ROUTE113, 48, 2, tag)) then return end
  instantText(); F.idle(120)
  F.L(string.format("%s: on arrival %s", tag, where()))
  F.shot(tag .. "_arrival")
  if not F.check(tag .. ": the ash is falling", curWeather() == WEATHER_VOLCANIC_ASH,
    "currWeather=" .. curWeather()) then return end
  if not F.check(tag .. ": a wild battle starts in the ash grass",
    walkIntoBattle(tag, { { 54, 2 }, { 43, 2 } })) then F.shot(tag .. "_nobattle"); return end
  checkBattleAndReturn(tag, GRP_HOENN, MAP_ROUTE113, WEATHER_VOLCANIC_ASH, 0, 0)
end

-- Lake of Rage in its thunderstorm, hooked with the Super Rod: rain in battle and, because
-- B_THUNDERSTORM_TERRAIN is TRUE, Electric Terrain with it.
local function caseThunder()
  local tag = "thunder"
  if not F.check(tag .. ": reaches the Lake of Rage shore",
    warpToCoords(GRP_JOHTO_NE, MAP_LAKE_OF_RAGE, 48, 25, tag)) then return end
  instantText(); F.idle(120)
  F.L(string.format("%s: on arrival %s", tag, where()))
  F.shot(tag .. "_arrival")
  if not F.check(tag .. ": the lake's thunderstorm is up", curWeather() == WEATHER_RAIN_THUNDERSTORM,
    "currWeather=" .. curWeather()) then return end

  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_SUPER_ROD)
  F.face("Left"); F.idle(20)
  local started = false
  for cast = 1, 30 do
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
  if not F.check(tag .. ": the Super Rod hooks a wild battle", started, where()) then
    F.shot(tag .. "_nobite"); return
  end
  checkBattleAndReturn(tag, GRP_JOHTO_NE, MAP_LAKE_OF_RAGE, WEATHER_RAIN_THUNDERSTORM,
    B_WEATHER_RAIN_NORMAL, STATUS_FIELD_ELECTRIC_TERRAIN)
end

local CASES = { snow = caseSnow, sand = caseSand, ash = caseAsh, thunder = caseThunder }
local ORDER = { "snow", "sand", "ash", "thunder" }

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot", false); F.finish(); return end
  if F.reportCrash("post_boot") then F.check("boot survived", false); F.finish(); return end
  instantText()

  giveMon(SPECIES_LAPRAS, 100)
  local n = F.r8(S.gPartiesCount)
  if not F.check("a Lapras is in the party", n >= 1, "gPartiesCount=" .. n) then F.finish(); return end
  addItem(ITEM_SUPER_ROD, 1)
  addItem(ITEM_GO_GOGGLES, 1)
  F.check("the Super Rod is in KEY ITEMS", F.keyItemSlot(ITEM_SUPER_ROD) >= 0)
  F.check("the Go-Goggles are in KEY ITEMS", F.keyItemSlot(ITEM_GO_GOGGLES) >= 0)
  for i = 0, 63 do F.w8(F.sb1() + S.SaveBlock1.flags + (TRAINER_FLAGS_START // 8) + i, 0xFF) end

  local pick = os.getenv and os.getenv("PW_MWBH_CASE") or nil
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
