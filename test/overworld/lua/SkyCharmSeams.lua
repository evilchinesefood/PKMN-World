-- The Sky Charm must not carry the player across two map seams: into Route 28 while the Reception
-- Gate's guard still blocks the way to Mt. Silver, and into Saffron's stand-in at any time.
--
-- The guard (ReceptionGate obj 2) stands until the Johto Hall of Fame sets
-- FLAG_INDIGOJUNCTION_HIDE_SILVER_GUARD, the flag the Hub's Mt. Silver arrival also reads. Route 28
-- joins Route 26 North by a seam walkers never reach, but the Sky Charm (Johto's Storm Badge) flew
-- over it. Five badges reached Mt. Silver, its Center and the summit, where Red's win runs GameClear
-- (the Hall of Fame, champion ribbons, the any-region game-clear flag) before any League.
--
-- Routes 5 to 8 connect to SaffronCity_Connection_Frlg, scenery drawn in place of the walled city,
-- with no people, doors or warps; the real city is entered through its gatehouses. A flier entered
-- it, and so did a walker stepping off the sealed pockets those routes keep beside each seam.
--
-- Both seams also draw their far side wrongly (issue #1150): Route 26 North and Route 28 colour the
-- same rock with different primary tilesets, and the stand-in is drawn with each route's tilesets.
-- The generated flight-seam table (SkyCharmTilesetSeams.lua) stops a flier short of them, seven
-- columns from the Route 26 North / Route 28 seam on either side whatever the guard, and three or
-- four tiles from the stand-in. Route 5's pocket now lies inside its strip; that suite continues a
-- save landed there. The Sky Charm refuses to land in the pockets of Routes 7 and 8 at row 6
-- (issue #1162, SkyCharmSealedPockets.lua); a player who landed there before still walks to the
-- seam, so the debug menu puts one on foot in each pocket and the walk must stay on the route.
-- Saffron City's west yard, a sealed pocket on the city side of Route 7's seam, sees no seam (the
-- ROM loads no connections for Saffron): the Sky Charm lands there and the yard walks.
--
-- Setup writes badges, gives the Sky Charm on Select and warps; every takeoff, flight, landing and
-- step uses real input. Two controls: a player already on Mt. Silver (a save that flew in before)
-- still flies over Route 28 and lands at the Reception Gate's west door, and after the Hall of Fame's
-- own first-clear script a walker crosses the Reception Gate to Route 28 and flies on to Mt. Silver.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/SkyCharmSeams.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "SkyCharmSeams")

local HUB = 100
local ROUTE26, ROUTE26_NORTH, ROUTE28 = { 98, 0 }, { 98, 1 }, { 97, 10 }
local RECEPTION_GATE = { 98, 10 }
local MT_SILVER, MT_SILVER_CENTER = { 97, 0 }, { 97, 9 }
local ROUTE5, ROUTE6, ROUTE7, ROUTE8 = { 37, 23 }, { 37, 24 }, { 37, 25 }, { 37, 26 }
local STAND_IN, SAFFRON = { 37, 11 }, { 37, 10 }
local ITEM_SKY_CHARM = 891
local FLAG_JOHTO_BADGE_1 = 0x63F8
local FLAG_KANTO_BADGE_3 = 0xA40 + 0x0D
local FLAG_GUARD_GONE = 0x6000 + 0x1E5
local VAR_ECRUTEAK_CITY_THEATER = 0xA080 + 0x04
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2

local function on(m) return F.grp() == m[1] and F.mapn() == m[2] end
local function flying() return F.r8(S.sFlightActive) ~= 0 end
local function where()
  local x, y = F.pos()
  return string.format("%d/%d (%d,%d) flying=%s", F.grp(), F.mapn(), x, y, tostring(flying()))
end
local function johtoFlag(id)
  local a, b = F.sb3() + S.SaveBlock3.johtoFlags + (id - 0x6000) // 8, (id - 0x6000) % 8
  return a, b
end
local function johtoFlagSet(id) local a, b = johtoFlag(id); F.w8(a, F.r8(a) | (1 << b)) end
local function varAddr(id) return F.sb3() + S.SaveBlock3.regionVars + (id - 0xA000) * 2 end
local function johtoFlagGet(id) local a, b = johtoFlag(id); return (F.r8(a) >> b) & 1 == 1 end
local function flagSet(id) local a = F.sb1() + S.SaveBlock1.flags + id // 8; F.w8(a, F.r8(a) | (1 << (id % 8))) end
local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function warp(m, w, tag)
  local gh, gt, go = d(m[1]); local mh, mt, mo = d(m[2]); local wh, wt, wo = d(w)
  return F.warpTo(gh, gt, go, mh, mt, mo, wh, wt, wo, m[1], m[2], tag)
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
-- Debug "Warp to map warp" to the map, with the destination overridden to the tile. Flight never
-- survives a warp, so the player arrives on foot.
local function warpToCoords(m, x, y, tag)
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(m[1])); F.spin(d(m[2]))
    F.press("A", 2)
    for _ = 1, 400 do
      F.w8(S.sWarpDestination + 2, 0xFF)
      F.w16(S.sWarpDestination + 4, x)
      F.w16(S.sWarpDestination + 6, y)
      F.idle(1)
      local px, py = F.pos()
      if F.ow() and on(m) and px == x and py == y then F.idle(120); return true end
    end
    F.bOut(5)
  end
  F.shot(tag .. "_warpfail")
  return false
end
local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do
    F.idle(4)
    if hasControl() then break end
  end
  F.idle(30)
end

-- One tile in `dir`; a map seam counts, since the map changes across it.
local function move(dir)
  local g0, m0 = F.grp(), F.mapn()
  local x0, y0 = F.pos()
  for _ = 1, 40 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 or F.grp() ~= g0 or F.mapn() ~= m0 then F.idle(10); return true end
  end
  F.idle(10)
  return false
end
local function goUntil(dir, done, limit, tag)
  for _ = 1, limit do
    if done() then return true end
    if not move(dir) then
      F.L("  " .. tag .. " stopped at " .. where())
      F.idle(40)
      return done()
    end
  end
  return done()
end
-- Press on in `dir` until the player stops; returns the map the player ends on.
local function pressOn(dir, tag)
  for _ = 1, 30 do
    if not move(dir) then break end
  end
  F.idle(40)
  F.L("  " .. tag .. " ended at " .. where())
  return F.grp(), F.mapn()
end
local function settle()
  for _ = 1, 20 do
    if hasControl() then break end
    F.press("B", 4); F.idle(30)
  end
  F.idle(20)
end
local function skyCharm(tag)
  F.press("Select", 4); F.idle(60)
  if tag then F.shot(tag) end
  F.idle(90)
  for _ = 1, 10 do
    if hasControl() then break end
    F.press("B", 4); F.idle(40)
  end
  F.idle(20)
end
local function mtSilverClosed()
  if not F.check("silver: warped to Route 26 North", warp(ROUTE26_NORTH, 0, "route26north"), where()) then return end
  settle()
  F.check("silver: the guard still stands", not johtoFlagGet(FLAG_GUARD_GONE))
  skyCharm("silver_takeoff")
  F.check("silver: took off on Route 26 North", flying(), where())
  goUntil("Left", function() return not on(ROUTE26_NORTH) end, 20, "west")
  F.shot("silver_west")
  F.check("silver: five badges are stopped seven columns short of Route 26 North's west edge",
    on(ROUTE26_NORTH) and select(1, F.pos()) == 7, where())
  if on(ROUTE28) then goUntil("Right", function() return on(ROUTE26_NORTH) end, 20, "back") end
  goUntil("Right", function() return on(ROUTE26_NORTH) and select(1, F.pos()) >= 12 end, 20, "to_door")
  goUntil("Down", function() return select(2, F.pos()) >= 7 end, 2, "below_trigger")
  skyCharm("silver_land")
  F.check("silver: landed below the Reception Gate's door", on(ROUTE26_NORTH) and not flying(), where())
  F.check("silver: walkable after the landing", not flying() and F.step("Down") and F.step("Up"), where())

  skyCharm("seam_takeoff")
  local south = goUntil("Down", function() return on(ROUTE26) end, 40, "south")
  F.check("seam: flight still crosses an open seam, Route 26 North into Route 26", south and flying(), where())
end

-- A save that flew to Mt. Silver before the seam closed still flies over Route 28, stops seven
-- columns short of Route 26 North (whose rock Route 28 colours wrongly), and lands at the gate.
local function mtSilverSideOpen()
  if not F.check("silver side: warped to Mt. Silver", warp(MT_SILVER, 0, "mt_silver"), where()) then return end
  settle()
  F.step("Down")
  skyCharm("silver_side_takeoff")
  F.check("silver side: took off on Mt. Silver", flying(), where())
  goUntil("Down", function() return select(2, F.pos()) >= 16 end, 10, "silver_side_row")
  local r28 = goUntil("Right", function() return on(ROUTE28) end, 50, "silver_side_east")
  F.check("silver side: flight crosses east into Route 28 before the guard leaves", r28, where())
  goUntil("Down", function() return select(2, F.pos()) >= 29 end, 25, "silver_side_down")
  goUntil("Right", function() return on(ROUTE26_NORTH) end, 80, "silver_side_home")
  F.shot("silver_side_east")
  F.check("silver side: flight stops seven columns short of Route 26 North",
    on(ROUTE28) and select(1, F.pos()) == 59 and flying(), where())
  goUntil("Up", function() return select(2, F.pos()) <= 13 end, 20, "silver_side_up")
  goUntil("Left", function() return select(1, F.pos()) <= 53 end, 10, "silver_side_gate")
  skyCharm("silver_side_land")
  F.check("silver side: landed at the Reception Gate's west door", on(ROUTE28) and not flying(), where())
  F.step("Up")
  for _ = 1, 120 do if on(RECEPTION_GATE) then break end F.idle(2) end
  settle()
  F.check("silver side: and walked into the Reception Gate", on(RECEPTION_GATE), where())
end

local function saffron()
  flagSet(FLAG_KANTO_BADGE_3)
  if not F.check("saffron: warped to Route 5's gatehouse door", warp(ROUTE5, 2, "route5"), where()) then return end
  settle()
  F.step("Up")
  skyCharm("route5_takeoff")
  F.check("saffron: took off on Route 5", flying(), where())
  goUntil("Down", function() return not on(ROUTE5) end, 20, "route5_south")
  F.shot("route5_south")
  F.check("saffron: flight from Route 5 stops four rows short of its south edge",
    on(ROUTE5) and select(2, F.pos()) == 35 and flying(), where())
  F.check("saffron: never inside the stand-in from Route 5", not on(STAND_IN), where())

  if not F.check("saffron: warped to Route 6's gatehouse door", warp(ROUTE6, 1, "route6"), where()) then return end
  settle()
  skyCharm("route6_takeoff")
  local x6 = select(1, F.pos())
  goUntil("Up", function() return not on(ROUTE6) end, 20, "route6_north")
  F.shot("route6_north")
  F.check("saffron: flight from Route 6 stops three rows short of its north edge in the same column",
    on(ROUTE6) and select(2, F.pos()) == 3 and select(1, F.pos()) == x6, where())
  if on(STAND_IN) then
    goUntil("Down", function() return on(ROUTE6) end, 10, "route6_back")
    F.L("  back on Route 6 at " .. where() .. ", took off at x=" .. x6)
  end

  if not F.check("saffron: warped to Route 8's gatehouse door", warp(ROUTE8, 1, "route8"), where()) then return end
  settle()
  skyCharm("route8_takeoff")
  goUntil("Up", function() return select(2, F.pos()) <= 6 end, 5, "route8_row")
  goUntil("Left", function() return not on(ROUTE8) end, 20, "route8_west")
  F.check("saffron: flight from Route 8 stops three columns short of its west edge, over its pocket",
    on(ROUTE8) and select(1, F.pos()) == 3 and select(2, F.pos()) == 6, where())
  if on(STAND_IN) then move("Right") end
  skyCharm("route8_pocket_land")
  F.check("saffron: the Sky Charm refuses to land in Route 8's pocket", on(ROUTE8) and flying(), where())
  if F.check("saffron: on foot in Route 8's pocket at (3,6), as a save landed there before",
    warpToCoords(ROUTE8, 3, 6, "route8_pocket") and not flying(), where()) then
    settle()
    local g, m = pressOn("Left", "route8_pocket_walk")
    F.shot("route8_pocket_walk")
    F.check("saffron: walking west out of Route 8's pocket stays on Route 8",
      g == ROUTE8[1] and m == ROUTE8[2] and select(1, F.pos()) == 0, where())
  end

  if not F.check("saffron: warped to Route 7's gatehouse door", warp(ROUTE7, 1, "route7"), where()) then return end
  settle()
  skyCharm("route7_takeoff")
  goUntil("Up", function() return select(2, F.pos()) <= 6 end, 5, "route7_row")
  goUntil("Right", function() return not on(ROUTE7) end, 20, "route7_east")
  F.check("saffron: flight from Route 7 stops three columns short of its east edge, over its pocket",
    on(ROUTE7) and select(1, F.pos()) == 20 and select(2, F.pos()) == 6, where())
  if on(STAND_IN) then move("Left") end
  skyCharm("route7_pocket_land")
  F.check("saffron: the Sky Charm refuses to land in Route 7's pocket", on(ROUTE7) and flying(), where())
  if F.check("saffron: on foot in Route 7's pocket at (20,6), as a save landed there before",
    warpToCoords(ROUTE7, 20, 6, "route7_pocket") and not flying(), where()) then
    settle()
    local g, m = pressOn("Right", "route7_pocket_walk")
    F.check("saffron: walking east out of Route 7's pocket stays on Route 7",
      g == ROUTE7[1] and m == ROUTE7[2] and select(1, F.pos()) == 23, where())
    F.check("saffron: walkable in Route 7's pocket", F.step("Left") and F.step("Right"), where())
  end

  -- Saffron City's west yard is sealed too, beside Route 7's seam, but the ROM loads no connections
  -- for Saffron (its map.json sets connections_no_include): a walker there stays in Saffron, whose
  -- edges draw its own border, so the yard is harmless and the Sky Charm lands in it.
  if not F.check("saffron: on foot in Saffron City", warpToCoords(SAFFRON, 15, 20, "saffron_yard_start"), where()) then return end
  settle()
  F.w16(F.sb1() + S.SaveBlock1.vars + (0x4021 - 0x4000) * 2, 250) -- Repel: the yard is tall grass
  skyCharm("saffron_takeoff")
  goUntil("Left", function() return select(1, F.pos()) <= 2 end, 20, "saffron_yard")
  F.check("saffron: flew over Saffron's west yard at (2,20)",
    on(SAFFRON) and select(1, F.pos()) == 2 and select(2, F.pos()) == 20 and flying(), where())
  skyCharm("saffron_yard_land")
  if not F.check("saffron: the Sky Charm lands in Saffron's west yard at (2,20)",
    on(SAFFRON) and select(1, F.pos()) == 2 and select(2, F.pos()) == 20 and not flying(), where()) then
    return
  end
  -- Each edge of the pocket: west against the seam, north, east, then down the west edge to the
  -- strip below the gatehouse and along it.
  for _, leg in ipairs({ { "Left", 0, 20 }, { "Up", 0, 19 }, { "Right", 4, 19 }, { "Down", 4, 24 }, { "Left", 0, 24 },
                         { "Down", 0, 34 }, { "Right", 5, 34 } }) do
    pressOn(leg[1], "saffron_yard_" .. leg[1])
    F.shot("saffron_yard_edge_" .. leg[2] .. "_" .. leg[3])
    F.check(string.format("saffron: the yard walks to (%d,%d) and stays in Saffron", leg[2], leg[3]),
      on(SAFFRON) and select(1, F.pos()) == leg[2] and select(2, F.pos()) == leg[3], where())
  end
end

local function mtSilverOpen()
  runScript({ 0x04, S.JohtoPokemonLeague_HallOfFame_EventScript_SetFirstGameClearFlags & 0xFF,
    (S.JohtoPokemonLeague_HallOfFame_EventScript_SetFirstGameClearFlags >> 8) & 0xFF,
    (S.JohtoPokemonLeague_HallOfFame_EventScript_SetFirstGameClearFlags >> 16) & 0xFF,
    (S.JohtoPokemonLeague_HallOfFame_EventScript_SetFirstGameClearFlags >> 24) & 0xFF, 0x02 })
  F.check("champion: the Hall of Fame's first clear sends the guard away", johtoFlagGet(FLAG_GUARD_GONE))
  -- A champion holds all eight badges and has seen the theater, so the gate's officer lets them by.
  for b = 5, 7 do johtoFlagSet(FLAG_JOHTO_BADGE_1 + b) end
  F.w16(varAddr(VAR_ECRUTEAK_CITY_THEATER), 8)
  if not F.check("champion: warped to Route 26 North", warp(ROUTE26_NORTH, 0, "route26north_champ"), where()) then return end
  settle()
  skyCharm("champ_takeoff")
  goUntil("Left", function() return on(ROUTE28) end, 20, "champ_west")
  F.check("champion: flight still stops seven columns short of Route 28",
    on(ROUTE26_NORTH) and select(1, F.pos()) == 7 and flying(), where())
  goUntil("Right", function() return select(1, F.pos()) >= 12 end, 10, "champ_door_x")
  goUntil("Down", function() return select(2, F.pos()) >= 7 end, 5, "champ_door_y")
  skyCharm("champ_land_r26n")
  -- On foot through the gate: up its middle, west past the guard's tile, out of the west door.
  goUntil("Up", function() return on(RECEPTION_GATE) end, 4, "champ_gate_door")
  for _ = 1, 120 do if on(RECEPTION_GATE) then break end F.idle(2) end
  settle()
  goUntil("Up", function() return select(2, F.pos()) <= 14 end, 6, "champ_gate_officer")
  F.idle(60)
  settle()
  goUntil("Up", function() return select(2, F.pos()) <= 7 end, 10, "champ_gate_up")
  goUntil("Left", function() return select(1, F.pos()) <= 3 end, 10, "champ_gate_west")
  F.check("champion: walked past the guard's tile in the Reception Gate",
    on(RECEPTION_GATE) and select(1, F.pos()) == 3 and select(2, F.pos()) == 7, where())
  goUntil("Down", function() return select(2, F.pos()) >= 9 end, 3, "champ_gate_down")
  goUntil("Left", function() return select(1, F.pos()) <= 1 end, 3, "champ_gate_door")
  for _ = 1, 60 do
    joypad.set({ Down = true }); emu.frameadvance()
    if on(ROUTE28) then break end
  end
  F.idle(60); settle()
  F.check("champion: walked out of the Reception Gate onto Route 28", on(ROUTE28) and not flying(), where())
  skyCharm("champ_takeoff_r28")
  F.check("champion: took off on Route 28", flying(), where())
  goUntil("Up", function() return select(2, F.pos()) <= 10 end, 40, "champ_up")
  F.check("champion: flight crosses into Mt. Silver", goUntil("Left", function() return on(MT_SILVER) end, 80, "champ_mt"),
    where())
  goUntil("Left", function() return select(1, F.pos()) <= 25 end, 40, "champ_center_x")
  goUntil("Down", function() return select(2, F.pos()) >= 15 end, 10, "champ_center_y")
  skyCharm("champ_land")
  for _ = 1, 60 do
    joypad.set({ Up = true }); emu.frameadvance()
    if on(MT_SILVER_CENTER) then break end
  end
  F.idle(90); settle()
  F.shot("champ_center")
  F.check("champion: walked into the Mt. Silver Pokemon Center", on(MT_SILVER_CENTER) and hasControl(), where())
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  for b = 0, 4 do johtoFlagSet(FLAG_JOHTO_BADGE_1 + b) end
  runScript({ 0x44, ITEM_SKY_CHARM & 0xFF, ITEM_SKY_CHARM >> 8, 1, 0, 0x02 })
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_SKY_CHARM)

  mtSilverClosed()
  mtSilverSideOpen()
  saffron()
  mtSilverOpen()
  F.check("no_crash_screen", not F.crashSeen and not F.reportCrash("end"))
  F.finish()
end)
