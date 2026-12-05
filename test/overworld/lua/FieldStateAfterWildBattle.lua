-- The field state a wild battle is started from must come back when the battle ends.
--
-- Hoenn Route 104's south beach has elevation-3 sand at (14,55) facing ocean water at (13,55),
-- a tall-grass band at (20..29, 56..58) and a land/water/fishing encounter table, so one map
-- covers surfing, both bikes and a follower.
--
-- Surf music is regional, so two more cases swim Cherrygrove City's west sea and Cinnabar
-- Island's south sea for MUS_HG_SURF and MUS_RG_SURF.
--
-- Each case reaches the state with real player input (A -> Surf Yes on the beach, SELECT on the
-- registered bike), walks until a wild battle starts, runs from it, and then reads the avatar
-- flags, the playing song, the player's tile, the follower and whether the field is walkable.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/FieldStateAfterWildBattle.lua
-- (PW_FSAWB_CASE=name,name runs a subset; PW_FSAWB_SEED=N mashes the two transitions.)

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "FieldStateAfterWildBattle")

local HUB_GROUP = 100
local GRP_HOENN, MAP_ROUTE104, MAP_ROUTE103 = 0, 19, 18
local GRP_JOHTO, MAP_CHERRYGROVE = 75, 1
local GRP_KANTO, MAP_CINNABAR = 37, 8
local BEACH = { 14, 55 }
local GRASS = { 24, 57 }

local AVATAR_ON_FOOT = 1 << 0
local AVATAR_MACH    = 1 << 1
local AVATAR_ACRO    = 1 << 2
local AVATAR_SURFING = 1 << 3
local AVATAR_BIKE    = AVATAR_MACH | AVATAR_ACRO

local MUS_SURF, MUS_CYCLING = 365, 403
local MUS_HG_SURF, MUS_RG_SURF = 670, 517
local ITEM_MACH_BIKE, ITEM_ACRO_BIKE, ITEM_SURF_TOOL = 707, 708, 876
local SPECIES_LAPRAS = 131
local ID_PLAYER, ID_FOLLOWER = 255, 254
local MAP_OFFSET = 7
local CONTEXT_RUNNING = 0
local B_OUTCOME_RAN = 4
local BM_ABILITY, ABILITY_RUN_AWAY = 32, 50
local ACTION_RUN = 3
local TRAINER_FLAGS_START = 0x500
local SCRIPT_BUF = 0x02020000

local NAMES = { [0] = "MUS_DUMMY", [365] = "MUS_SURF", [403] = "MUS_CYCLING",
                [670] = "MUS_HG_SURF", [517] = "MUS_RG_SURF" }
local function musName(id) return (NAMES[id] or ("song " .. tostring(id))) .. "(" .. tostring(id) .. ")" end

-- ---- state readers ---------------------------------------------------------------------------
local function avatar() return F.r8(S.gPlayerAvatar) end
local function surfing() return (avatar() & AVATAR_SURFING) ~= 0 end
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function where()
  local x, y = F.pos()
  return string.format("grp=%d map=%d (%d,%d) avatar=0x%02X", F.grp(), F.mapn(), x, y, avatar())
end
local function playingSong()
  local hdr = F.r32(S.gMPlayInfo_BGM)
  if hdr == 0 then return 0 end
  for id = 0, 700 do
    if F.r32(S.gSongTable + id * 8) == hdr then return id end
  end
  return -1
end
local function waitSong(want, frames)
  for _ = 1, (frames or 240) do
    if playingSong() == want then return want end
    F.idle(1)
  end
  return playingSong()
end
local function obj(localId)
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 and F.r8(b + S.ObjectEvent.localId) == localId then return b end
  end
  return nil
end
local function followerState()
  local b = obj(ID_FOLLOWER)
  if not b then return false, false, -1, -1 end
  local invisible = (F.r8(b + S.ObjectEvent.flags1) & 0x20) ~= 0
  return true, not invisible,
         F.r16(b + S.ObjectEvent.x) - MAP_OFFSET, F.r16(b + S.ObjectEvent.y) - MAP_OFFSET
end

-- ---- setup -----------------------------------------------------------------------------------
local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function le16(b, v) b[#b + 1] = v & 0xFF; b[#b + 1] = (v >> 8) & 0xFF end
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

-- Give X… / Pokémon (Basic): the species spinner starts at 1, so it yields 1 + the spun value.
local function giveMon(species, level)
  local v = species - 1
  F.dbg(); F.idle(50); tapDown(3); F.press("A", 3); F.idle(50)
  tapDown(1); F.press("A", 3); F.idle(40)
  F.spin(d(v)); F.idle(20)
  F.spin(d(level)); F.idle(60)
  F.bOut(6)
end

-- Warping to the map the player already stands on moves nobody and leaves the debug menu open,
-- so every case hops through Route 103 first. It also puts a surfing player back on land.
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

-- ---- seeded button mash ----------------------------------------------------------------------
-- PW_FSAWB_SEED > 0 mashes a single-button stream through the battle's intro transition and
-- through the fade back to the field: the two moments this seam hands control over.
local MASH_KEYS = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
local seed = tonumber(os.getenv and os.getenv("PW_FSAWB_SEED") or "0") or 0
local rngState = seed
local function rnd(n)
  rngState = (rngState * 1103515245 + 12345) & 0x7FFFFFFF
  return (rngState >> 16) % n + 1
end
local function mashing() return seed > 0 end
local function mashFrames(n)
  for _ = 1, n do
    F.press(MASH_KEYS[rnd(#MASH_KEYS)], 2)
    F.idle(2)
  end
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
-- Mash the intro: from the frame the encounter fires until the action menu is up.
local function mashIntro(tag)
  if not mashing() then return end
  for _ = 1, 120 do
    if isAction() then break end
    if F.reportCrash(tag .. "_intro_mash") then return end
    mashFrames(1)
  end
  F.L(string.format("  %s: mashed the intro (seed %d), action=%s", tag, seed, tostring(isAction())))
end

local function escapeBattle(tag, announce)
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
  if announce then
    F.check(tag .. ": the player runs from the wild battle",
      not inBattle() and F.outcome() == B_OUTCOME_RAN,
      string.format("inBattle=%s outcome=%d", tostring(inBattle()), F.outcome()))
  end
  -- The fade back to the field is the other half of the seam.
  if mashing() then
    for _ = 1, 60 do
      if hasControl() then break end
      if F.reportCrash(tag .. "_return_mash") then break end
      mashFrames(1)
    end
  end
  for i = 1, 3000 do
    if hasControl() then break end
    F.idle(1)
    if i % 30 == 0 then F.press("B", 2) end
  end
  -- A mashed Start can leave the start menu or a save prompt up; B until the field answers.
  if mashing() then
    for _ = 1, 40 do
      if hasControl() and F.ow() then break end
      F.press("B", 2); F.idle(20)
    end
  end
  F.idle(90)
end

-- The player still stands on an encounter tile, so the overworld encounter system can walk a
-- second wild Pokemon up the moment control returns. That is the game working, not the seam
-- breaking, so resolve it before the field assertions read the state.
local function runAway(tag)
  escapeBattle(tag, true)
  for _ = 1, 3 do
    if hasControl() and not inBattle() then break end
    for _ = 1, 600 do
      if inBattle() then break end
      F.idle(1)
    end
    if inBattle() then
      F.L("  " .. tag .. ": another wild encounter started on the way back; running from it too")
      escapeBattle(tag .. "_again", false)
    else
      F.idle(60)
    end
  end
end

-- Patrol between waypoints until a wild battle starts. Stepping outside the encounter tiles
-- would end a Surf (stepping ashore dismounts), so the walk never leaves the given points.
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
    if i % 100 == 0 then
      local px, py = F.pos()
      F.L(string.format("  %s: step %d at (%d,%d) moved=%d blocked=%d cb2=%08X ctx=%d avatar=0x%02X",
        tag, i, px, py, moved, blocked, F.cb2(), F.r8(S.sGlobalScriptContextStatus), avatar()))
    end
  end
  F.L(string.format("  %s: no battle in %d steps (%d moved, %d blocked)", tag, maxSteps or 700, moved, blocked))
  return inBattle()
end

-- ---- cases -----------------------------------------------------------------------------------
local function assertAfter(tag, want)
  local song = waitSong(want.song, 240)
  local x, y = F.pos()
  local fActive, fVisible, fx, fy = followerState()
  F.L(string.format("%s: after battle %s song=%s follower active=%s visible=%s (%d,%d)",
    tag, where(), musName(song), tostring(fActive), tostring(fVisible), fx, fy))
  F.shot(tag .. "_after")
  F.check(tag .. ": control returns to the field", hasControl(), where())
  F.check(tag .. ": the avatar keeps its " .. want.name .. " state",
    (avatar() & want.mask) ~= 0, string.format("avatar=0x%02X want mask 0x%02X", avatar(), want.mask))
  F.check(tag .. ": the player is back on the tile the battle started from",
    x == want.x and y == want.y, string.format("(%d,%d) want (%d,%d)", x, y, want.x, want.y))
  F.check(tag .. ": " .. musName(want.song) .. " is playing again", song == want.song, musName(song))
  if want.follower then
    F.check(tag .. ": the follower is back on the map and visible", fActive and fVisible,
      string.format("active=%s visible=%s (%d,%d)", tostring(fActive), tostring(fVisible), fx, fy))
    F.check(tag .. ": the follower stands beside the player",
      fActive and math.abs(fx - x) + math.abs(fy - y) <= 1,
      string.format("follower (%d,%d) player (%d,%d)", fx, fy, x, y))
  end
  -- The field is walkable: a step lands, then step back.
  local moved = F.step(want.back)
  if moved then F.step(want.there) end
  F.check(tag .. ": the field is walkable again", moved, where())
end

-- Mount Surf from a beach tile with real input, walk the water lane until a wild battle starts,
-- run, and check the surf blob, the region's own surf theme and the tile all came back.
local function caseSurfOn(spec)
  local tag = spec.tag
  if not F.check(tag .. ": reaches the " .. spec.place .. " beach",
    warpToCoords(spec.grp, spec.map, spec.beach[1], spec.beach[2], tag)) then return end
  instantText(); F.idle(60)
  F.face(spec.face); F.idle(20)
  F.shot(tag .. "_beach")
  for _ = 1, 8 do
    F.press("A", 2); F.idle(45)
    if surfing() then break end
    if F.reportCrash(tag .. "_mount") then return end
  end
  if not F.check(tag .. ": A on the beach starts Surf", surfing(), where()) then
    F.shot(tag .. "_nosurf"); return
  end
  F.idle(120)
  local before = waitSong(spec.song, 240)
  F.check(tag .. ": " .. musName(spec.song) .. " plays before the battle",
    before == spec.song, musName(before))
  F.shot(tag .. "_surfing")
  -- The waypoints stay inside the water body; stepping back onto the sand would dismount.
  if not F.check(tag .. ": a wild battle starts while surfing",
    walkIntoBattle(tag, spec.lane, spec.steps)) then return end
  local bgrp, bmap = F.grp(), F.mapn()
  local bx, by = F.pos()
  F.L(string.format("%s: battle starts at (%d,%d) avatar=0x%02X environment=%d",
    tag, bx, by, avatar(), F.r8(S.gBattleEnvironment)))
  F.shot(tag .. "_battle")
  mashIntro(tag)
  runAway(tag)
  F.check(tag .. ": the battle ends on the map it started from",
    F.grp() == bgrp and F.mapn() == bmap, where())
  assertAfter(tag, { name = "surf", mask = AVATAR_SURFING, x = bx, y = by,
                     song = spec.song, back = spec.back, there = spec.there })
end

local function caseSurf()
  -- (9,53)-(9,61) is Route 104's elevation-1 ocean lane.
  caseSurfOn({ tag = "surf", place = "Route 104", grp = GRP_HOENN, map = MAP_ROUTE104,
               beach = BEACH, face = "Left", lane = { { 9, 61 }, { 9, 53 } },
               song = MUS_SURF, back = "Right", there = "Left" })
end

local function caseSurfJohto()
  -- Cherrygrove City's west sea: (7..24, 10) is open water beside the shore tile at (25,10).
  caseSurfOn({ tag = "surf_johto", place = "Cherrygrove City", grp = GRP_JOHTO, map = MAP_CHERRYGROVE,
               beach = { 25, 10 }, face = "Left", lane = { { 12, 10 }, { 23, 10 } },
               song = MUS_HG_SURF, back = "Right", there = "Left" })
end

local function caseSurfKanto()
  -- Cinnabar Island's south sea: row 15 is open water below the shore tile at (8,14).
  -- MAP_CINNABAR_ISLAND's water encounter rate is 1, so this lane needs a long walk.
  caseSurfOn({ tag = "surf_kanto", place = "Cinnabar Island", grp = GRP_KANTO, map = MAP_CINNABAR,
               beach = { 8, 14 }, face = "Down", lane = { { 5, 15 }, { 20, 15 } }, steps = 3000,
               song = MUS_RG_SURF, back = "Right", there = "Left" })
end

local function caseBike(tag, item, mask, name)
  if not F.check(tag .. ": reaches the Route 104 grass",
    warpToCoords(GRP_HOENN, MAP_ROUTE104, GRASS[1], GRASS[2], tag)) then return end
  instantText(); F.idle(60)
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, item)
  for _ = 1, 6 do
    F.press("Select", 2); F.idle(60)
    if (avatar() & mask) ~= 0 then break end
    if F.reportCrash(tag .. "_mount") then return end
  end
  if not F.check(tag .. ": SELECT puts the player on the " .. name, (avatar() & mask) ~= 0, where()) then
    F.shot(tag .. "_nobike"); return
  end
  F.idle(90)
  local before = waitSong(MUS_CYCLING, 240)
  F.check(tag .. ": cycling music plays before the battle", before == MUS_CYCLING, musName(before))
  F.shot(tag .. "_riding")
  if not F.check(tag .. ": a wild battle starts on the " .. name,
    walkIntoBattle(tag, { { 21, 57 }, { 28, 57 } })) then return end
  local bx, by = F.pos()
  F.L(string.format("%s: battle starts at (%d,%d) avatar=0x%02X environment=%d",
    tag, bx, by, avatar(), F.r8(S.gBattleEnvironment)))
  mashIntro(tag)
  runAway(tag)
  assertAfter(tag, { name = name, mask = mask, x = bx, y = by,
                     song = MUS_CYCLING, back = "Right", there = "Left" })
end

-- On foot in the same grass, with the party's follower out.
local function caseFollower()
  local tag = "follower"
  if not F.check(tag .. ": reaches the Route 104 grass",
    warpToCoords(GRP_HOENN, MAP_ROUTE104, GRASS[1], GRASS[2], tag)) then return end
  instantText(); F.idle(90)
  -- Sample the map's own song on arrival: a step can bump an overworld encounter, and the
  -- battle song starts before gMain.callback2 reaches the battle.
  local songBefore = playingSong()
  -- An earlier case may have left the player on a bike; SELECT dismounts.
  for _ = 1, 4 do
    if (avatar() & AVATAR_BIKE) == 0 then break end
    F.press("Select", 2); F.idle(60)
  end
  F.check(tag .. ": the player is on foot", (avatar() & AVATAR_ON_FOOT) ~= 0, where())
  -- A follower spawned by a map load starts invisible and emerges on the player's first step.
  for _ = 1, 3 do F.step("Left"); F.step("Right") end
  if inBattle() then runAway(tag .. "_warmup") end
  F.idle(120)
  F.L(string.format("%s: the map's song is %s", tag, musName(songBefore)))
  local act, vis, fx, fy = followerState()
  F.L(string.format("%s: before the battle follower active=%s visible=%s (%d,%d) %s",
    tag, tostring(act), tostring(vis), fx, fy, where()))
  F.shot(tag .. "_before")
  if not F.check(tag .. ": the follower is out before the battle", act and vis,
    string.format("active=%s visible=%s", tostring(act), tostring(vis))) then return end
  if not F.check(tag .. ": a wild battle starts with the follower out",
    walkIntoBattle(tag, { { 21, 57 }, { 28, 57 } })) then return end
  local bx, by = F.pos()
  F.L(string.format("%s: battle starts at (%d,%d) environment=%d", tag, bx, by, F.r8(S.gBattleEnvironment)))
  mashIntro(tag)
  runAway(tag)
  assertAfter(tag, { name = "on foot", mask = AVATAR_ON_FOOT, x = bx, y = by,
                     song = songBefore, follower = true,
                     back = "Right", there = "Left" })
end

local CASES = {
  surf = caseSurf,
  surf_johto = caseSurfJohto,
  surf_kanto = caseSurfKanto,
  mach = function() caseBike("mach", ITEM_MACH_BIKE, AVATAR_MACH, "Mach Bike") end,
  acro = function() caseBike("acro", ITEM_ACRO_BIKE, AVATAR_ACRO, "Acro Bike") end,
  follower = caseFollower,
}
local ORDER = { "surf", "mach", "acro", "follower", "surf_johto", "surf_kanto" }

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot", false); F.finish(); return end
  if F.reportCrash("post_boot") then F.check("boot survived", false); F.finish(); return end
  instantText()

  -- The runner's --rtc decides whether this is a day or a night run; say which in the log.
  F.L(string.format("clock: %02d:%02d gTimeOfDay=%d (0 morning, 1 day, 2 evening, 3 night)",
    F.r8(S.gLocalTime + 2), F.r8(S.gLocalTime + 3), F.r8(S.gTimeOfDay)))

  giveMon(SPECIES_LAPRAS, 100)
  local n = F.r8(S.gPartiesCount)
  if not F.check("a Lapras is in the party", n >= 1, "gPartiesCount=" .. n) then F.finish(); return end

  addItem(ITEM_SURF_TOOL, 1)
  addItem(ITEM_MACH_BIKE, 1)
  addItem(ITEM_ACRO_BIKE, 1)
  F.check("the Surf tool is in KEY ITEMS", F.keyItemSlot(ITEM_SURF_TOOL) >= 0)
  F.check("both bikes are in KEY ITEMS",
    F.keyItemSlot(ITEM_MACH_BIKE) >= 0 and F.keyItemSlot(ITEM_ACRO_BIKE) >= 0)

  -- Route 104's own trainers must not interrupt a wild-encounter walk.
  for i = 0, 63 do F.w8(F.sb1() + S.SaveBlock1.flags + (TRAINER_FLAGS_START // 8) + i, 0xFF) end

  local pick = os.getenv and os.getenv("PW_FSAWB_CASE") or nil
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
