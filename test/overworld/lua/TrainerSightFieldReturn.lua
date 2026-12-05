-- A trainer who spots the player mid-jump must hand the field back the way it was.
--
-- Route 116's ledge at (22,12) is MB_JUMP_SOUTH: a step down from (22,11) jumps the player over
-- it and lands them on (22,13), three tiles in front of Karen at (22,16), who faces up and down
-- on her own schedule. So the spot happens during forced movement, not on an ordinary step, and
-- the battle starts from a tile the player never stood on.
--
-- Each case reaches the ledge with a debug warp, takes the jump with real input, wins the battle
-- by mashing through it, and then reads the avatar flags, the playing song, the player's tile,
-- the follower, whether Karen is still on the map, whether she re-challenges (her spotted flag)
-- and whether the field is walkable.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/TrainerSightFieldReturn.lua
-- (PW_TSFR_CASE=name,name runs a subset; PW_TSFR_SEED=N mashes the two transitions.)

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "TrainerSightFieldReturn")

local HUB_GROUP = 100
local GRP_HOENN, MAP_ROUTE116, MAP_ROUTE104 = 0, 31, 19
local LEDGE_TOP = { 22, 11 }
local LANDING = { 22, 13 }
local KAREN = { 22, 16 }

local AVATAR_ON_FOOT = 1 << 0
local AVATAR_MACH    = 1 << 1
local AVATAR_ACRO    = 1 << 2
local AVATAR_BIKE    = AVATAR_MACH | AVATAR_ACRO

local MUS_CYCLING = 403
local ITEM_MACH_BIKE, ITEM_ACRO_BIKE = 707, 708
local SPECIES_LAPRAS = 131
local ID_FOLLOWER, ID_KAREN = 254, 17
local CONTEXT_RUNNING = 0
local MAP_OFFSET = 7
local SCRIPT_BUF = 0x02020000
local FLAG_HOENN_BADGE1 = 0x948 + 7
local FLAG_KANTO_BADGE1 = 0xA40 + 0x0B
local FLAG_JOHTO_BADGE1 = 0x6000 + 0x3F8

local NAMES = { [0] = "MUS_DUMMY", [403] = "MUS_CYCLING" }
local function musName(id) return (NAMES[id] or ("song " .. tostring(id))) .. "(" .. tostring(id) .. ")" end

-- ---- state readers ---------------------------------------------------------------------------
local function avatar() return F.r8(S.gPlayerAvatar) end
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
-- Karen is Route 116's local object 17.
local function karenState()
  local b = obj(ID_KAREN)
  if not b then return false, -1, -1 end
  return true, F.r16(b + S.ObjectEvent.x) - MAP_OFFSET, F.r16(b + S.ObjectEvent.y) - MAP_OFFSET
end

-- ---- setup helpers ---------------------------------------------------------------------------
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
-- The Johto badge flags live in their own bank, well past SaveBlock1's flag array, so set every
-- badge through the game's own setflag rather than by poking bytes.
local TRAINER_KAREN_1 = 280
-- Each case needs her to challenge again, so clear the flag her defeat set.
local function clearTrainerFlag(id)
  runScript({ 0x62, id & 0xFF, (id >> 8) & 0xFF, 0x02 })
end
local function setFlags(ids)
  local b = {}
  for _, id in ipairs(ids) do b[#b + 1] = 0x29; b[#b + 1] = id & 0xFF; b[#b + 1] = (id >> 8) & 0xFF end
  b[#b + 1] = 0x02
  runScript(b)
end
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

-- Warping to the map the player already stands on moves nobody, so hop through Route 104 first.
local function warpAway(grp, map)
  if not (F.grp() == grp and F.mapn() == map) then return end
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(GRP_HOENN)); F.spin(d(MAP_ROUTE104))
    F.press("A", 2)
    for _ = 1, 400 do
      F.idle(1)
      if F.ow() and F.grp() == GRP_HOENN and F.mapn() == MAP_ROUTE104 then F.idle(90); return end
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
local MASH_KEYS = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
local seed = tonumber(os.getenv and os.getenv("PW_TSFR_SEED") or "0") or 0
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
-- While waiting to be spotted, the D-pad would walk the player out of the sight line and SELECT
-- would get off the bike, so that wait only mashes the keys that cannot move or dismount.
local STILL_KEYS = { "A", "B", "L", "R" }
local function mashStill(n)
  for _ = 1, n do
    F.press(STILL_KEYS[rnd(#STILL_KEYS)], 2)
    F.idle(2)
  end
end

-- ---- the jump and the battle -----------------------------------------------------------------
-- Press Down from (22,11). The ledge sends the player over (22,12) and onto (22,13); the spot
-- lands while that jump is still running, so the battle starts from a tile mid-movement.
local function jumpTheLedge(tag)
  F.face("Down"); F.idle(20)
  for i = 1, 240 do
    if inBattle() then break end
    local x, y = F.pos()
    if x == LANDING[1] and y == LANDING[2] then break end
    F.press("Down", 8); F.idle(6)
    if F.reportCrash(tag .. "_jump") then return false end
  end
  local x, y = F.pos()
  F.L(string.format("  %s: after the jump the player is at (%d,%d) %s", tag, x, y,
    inBattle() and "in a battle" or "on the field"))
  return x == LANDING[1] and y == LANDING[2] or inBattle()
end

-- She walks up and says her line before the battle; A advances it, the way a player would.
local function waitForSpot(tag, frames)
  for i = 1, (frames or 1800) do
    if inBattle() then return true end
    if F.reportCrash(tag .. "_spot") then return false end
    if mashing() and i % 4 == 0 then
      mashStill(1)
    else
      F.idle(1)
      if i % 16 == 0 then F.press("A", 2) end
    end
  end
  return inBattle()
end

-- Mash the battle to its end, then clear the trainer's defeat speech.
local function winBattle(tag)
  for i = 1, 9000 do
    if not inBattle() then break end
    -- How the battle is won is not under test. A level 100 Lapras leads with Rain Dance, so aim
    -- at the second slot, Hydro Pump, and keep its PP up.
    F.w8(S.gMoveSelectionCursor, 1)
    F.w8(S.gBattleMons + S.BattlePokemon.pp + 1, 5)
    if i % 10 == 0 then F.press("A", 2) end
    F.idle(1)
    if F.reportCrash(tag .. "_battle") then return false end
  end
  F.check(tag .. ": the trainer battle ends", not inBattle(),
    string.format("cb2=%08X outcome=%d", F.cb2(), F.outcome()))
  F.L(string.format("  %s: outcome=%d, the lead has %d/%d HP", tag, F.outcome(),
    F.r16(S.gParties + S.Pokemon.hp), F.r16(S.gParties + S.Pokemon.maxHP)))
  if mashing() then
    for _ = 1, 80 do
      if hasControl() then break end
      if F.reportCrash(tag .. "_return_mash") then break end
      mashFrames(1)
    end
  end
  for i = 1, 4000 do
    if hasControl() then break end
    F.idle(1)
    if i % 12 == 0 then F.press("A", 2) end
  end
  for _ = 1, 40 do
    if hasControl() and F.ow() then break end
    F.press("B", 2); F.idle(20)
  end
  F.idle(90)
  return not inBattle()
end

-- ---- cases -----------------------------------------------------------------------------------
local function caseSpot(spec)
  local tag = spec.tag
  if not F.check(tag .. ": reaches the Route 116 ledge",
    warpToCoords(GRP_HOENN, MAP_ROUTE116, LEDGE_TOP[1], LEDGE_TOP[2], tag)) then return end
  instantText(); F.idle(90)
  clearTrainerFlag(TRAINER_KAREN_1)
  local mapSong = playingSong()
  local songBefore = mapSong

  -- Put the player in the field state this case is about, with real input.
  if spec.bike then
    F.w16(F.sb1() + S.SaveBlock1.registeredItem, spec.bike)
    for _ = 1, 6 do
      F.press("Select", 2); F.idle(60)
      if (avatar() & spec.mask) ~= 0 then break end
      if F.reportCrash(tag .. "_mount") then return end
    end
    if not F.check(tag .. ": SELECT puts the player on the " .. spec.name, (avatar() & spec.mask) ~= 0, where()) then
      F.shot(tag .. "_nobike"); return
    end
    songBefore = waitSong(MUS_CYCLING, 240)
    F.check(tag .. ": cycling music plays before the battle", songBefore == MUS_CYCLING, musName(songBefore))
  else
    for _ = 1, 4 do
      if (avatar() & AVATAR_BIKE) == 0 then break end
      F.press("Select", 2); F.idle(60)
    end
    F.check(tag .. ": the player is on foot", (avatar() & AVATAR_ON_FOOT) ~= 0, where())
  end
  -- A follower spawned by a map load stays invisible until the player's first ordinary step,
  -- and the ledge jump is forced movement, so walk it out before the jump.
  for _ = 1, 3 do F.step("Right"); F.step("Left") end
  local fa0, fv0, fx0, fy0 = followerState()
  F.L(string.format("%s: the map's song is %s, follower active=%s visible=%s (%d,%d)",
    tag, musName(songBefore), tostring(fa0), tostring(fv0), fx0, fy0))
  -- A follower rides along hidden while the player cycles, so only the on-foot case sees it.
  F.check(tag .. ": the follower is on the map before the jump", fa0,
    string.format("active=%s visible=%s", tostring(fa0), tostring(fv0)))
  if not spec.bike then
    F.check(tag .. ": the follower is out before the jump", fv0, tostring(fv0))
  end
  F.L(string.format("%s: the lead is level %d with %d/%d HP", tag,
    F.r8(S.gParties + S.Pokemon.level), F.r16(S.gParties + S.Pokemon.hp),
    F.r16(S.gParties + S.Pokemon.maxHP)))
  F.shot(tag .. "_before")

  if not F.check(tag .. ": the ledge jump lands below the ledge", jumpTheLedge(tag)) then
    F.shot(tag .. "_nojump"); return
  end
  if not F.check(tag .. ": Karen spots the player and the battle starts", waitForSpot(tag)) then
    F.shot(tag .. "_nospot"); return
  end
  local bx, by = F.pos()
  F.L(string.format("%s: the battle starts at (%d,%d) avatar=0x%02X environment=%d",
    tag, bx, by, avatar(), F.r8(S.gBattleEnvironment)))
  F.shot(tag .. "_battle")
  if not winBattle(tag) then F.shot(tag .. "_stuck"); return end

  local song = waitSong(songBefore, 240)
  local x, y = F.pos()
  local fActive, fVisible, fx, fy = followerState()
  F.L(string.format("%s: after the battle %s song=%s follower active=%s visible=%s (%d,%d)",
    tag, where(), musName(song), tostring(fActive), tostring(fVisible), fx, fy))
  F.shot(tag .. "_after")

  -- A seeded mash presses SELECT too, which gets off the bike on the way back. That is the
  -- player's own input, so the run then has to come back on foot, with the map's own music.
  local wantMask, wantSong, wantName = spec.mask, songBefore, spec.name
  if mashing() and spec.bike and (avatar() & AVATAR_ON_FOOT) ~= 0 then
    wantMask, wantSong, wantName = AVATAR_ON_FOOT, mapSong, "on foot after a mashed SELECT"
    F.L("  " .. tag .. ": the mash pressed SELECT, so the player is back on foot")
  end

  F.check(tag .. ": control returns to the field", hasControl(), where())
  F.check(tag .. ": the avatar keeps its " .. wantName .. " state",
    (avatar() & wantMask) ~= 0, string.format("avatar=0x%02X want mask 0x%02X", avatar(), wantMask))
  F.check(tag .. ": the player stands where the battle started",
    x == bx and y == by, string.format("(%d,%d) want (%d,%d)", x, y, bx, by))
  song = waitSong(wantSong, 240)
  F.check(tag .. ": " .. musName(wantSong) .. " is playing again", song == wantSong, musName(song))
  F.check(tag .. ": the follower comes back the way it went in",
    fActive == fa0 and (fVisible == fv0 or (mashing() and spec.bike)),
    string.format("active=%s visible=%s (%d,%d) before active=%s visible=%s",
      tostring(fActive), tostring(fVisible), fx, fy, tostring(fa0), tostring(fv0)))
  -- The ledge jump leaves the follower on the terrace above. Walking should bring it back:
  -- give it six steps along the row below the ledge before asking.
  local near, lastx, lasty = false, fx, fy
  if fActive and math.abs(fx - x) + math.abs(fy - y) <= 1 then near = true end
  for i = 1, (near and 0 or 6) do
    F.step(i % 2 == 1 and "Right" or "Left")
    local px, py = F.pos()
    local a, v, nx, ny = followerState()
    lastx, lasty = nx, ny
    F.L(string.format("  %s: step %d player (%d,%d) follower (%d,%d) visible=%s",
      tag, i, px, py, nx, ny, tostring(v)))
    if a and math.abs(nx - px) + math.abs(ny - py) <= 1 then near = true; break end
  end
  F.shot(tag .. "_followup")
  local px, py = F.pos()
  F.check(tag .. ": the follower catches up with the player", near,
    string.format("follower (%d,%d) player (%d,%d)", lastx, lasty, px, py))
  local kOn, kx, ky = karenState()
  F.check(tag .. ": the trainer is still an object on the map", kOn,
    string.format("active=%s (%d,%d)", tostring(kOn), kx, ky))

  -- Her spotted flag: standing in the same sight line must not start the battle again.
  local again = false
  for i = 1, 420 do
    F.idle(1)
    if inBattle() then again = true; break end
  end
  F.check(tag .. ": the beaten trainer does not challenge again", not again, where())

  local moved = F.step("Left")
  if not moved then moved = F.step("Right") end
  if moved then F.step(moved and "Right" or "Left") end
  F.check(tag .. ": the field is walkable again", moved, where())
end

local CASES = {
  foot = function() caseSpot({ tag = "foot", name = "on foot", mask = AVATAR_ON_FOOT }) end,
  mach = function() caseSpot({ tag = "mach", name = "Mach Bike", mask = AVATAR_MACH, bike = ITEM_MACH_BIKE }) end,
  acro = function() caseSpot({ tag = "acro", name = "Acro Bike", mask = AVATAR_ACRO, bike = ITEM_ACRO_BIKE }) end,
}
local ORDER = { "foot", "mach", "acro" }

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot", false); F.finish(); return end
  if F.reportCrash("post_boot") then F.check("boot survived", false); F.finish(); return end
  instantText()

  F.L(string.format("clock: %02d:%02d gTimeOfDay=%d (0 morning, 1 day, 2 evening, 3 night)",
    F.r8(S.gLocalTime + 2), F.r8(S.gLocalTime + 3), F.r8(S.gTimeOfDay)))

  -- A debug-given level 100 Lapras is somebody else's Pokemon, so with no badges it disobeys:
  -- it naps through the battle while Leech Seed drains it. Eight badges make it fight.
  for _, base in ipairs({ FLAG_HOENN_BADGE1, FLAG_KANTO_BADGE1, FLAG_JOHTO_BADGE1 }) do
    local badges = {}
    for i = 0, 7 do badges[#badges + 1] = base + i end
    setFlags(badges)
  end
  local hoenn8 = FLAG_HOENN_BADGE1 + 7
  F.L(string.format("badges: Hoenn flag 0x%X reads %s", hoenn8,
    tostring((F.r8(F.sb1() + S.SaveBlock1.flags + (hoenn8 // 8)) & (1 << (hoenn8 % 8))) ~= 0)))

  giveMon(SPECIES_LAPRAS, 100)
  local n = F.r8(S.gPartiesCount)
  if not F.check("a Lapras is in the party", n >= 1, "gPartiesCount=" .. n) then F.finish(); return end

  addItem(ITEM_MACH_BIKE, 1)
  addItem(ITEM_ACRO_BIKE, 1)
  F.check("both bikes are in KEY ITEMS",
    F.keyItemSlot(ITEM_MACH_BIKE) >= 0 and F.keyItemSlot(ITEM_ACRO_BIKE) >= 0)

  local pick = os.getenv and os.getenv("PW_TSFR_CASE") or nil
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
