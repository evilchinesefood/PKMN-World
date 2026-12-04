-- Feebas on Route 119, fished with real casts at the tiles the save's seed picks.
--
-- Emerald hides Feebas on six of Route 119's 447 fishing spots: the spots are numbered left to
-- right, top to bottom in three bands (y 0-45, 46-91, 92-139), and FeebasRandom, seeded with
-- dewfordTrends[0].rand, picks six numbers (spots 1-3 are skipped). A cast facing one of them
-- gives Feebas half the time; every other spot gives the map's fishing table. The suite reads the
-- save's seed, reproduces the pick from Emerald's algorithm over the shipped layout (the spot list
-- below is generated from data/layouts/Route119 with ValidateReachability's tile rules, with the
-- facing from a reachable surf cell), surfs to a cell beside a Feebas spot and casts with all three
-- rods until twelve fish have bitten: at least one must be Feebas (level 20-25), the others from
-- Route 119's table (Magikarp, Tentacool, Carvanha). A water tile beside it that is not a Feebas
-- spot is the control: six bites, no Feebas. Every cast must end with the rod away and the player
-- still surfing.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/FishingFeebasRoute119.lua <rom> --timeout 1800

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "FishingFeebasRoute119")

local HUB_GROUP = 100
local CONTEXT_RUNNING = 0
local PARTY_SIZE = 6
local SPECIES_LAPRAS, SPECIES_FEEBAS = 131, 349
local MOVE_SURF, MOVE_ICE_BEAM = 57, 58
local ITEM_OLD_ROD, ITEM_GOOD_ROD, ITEM_SUPER_ROD = 709, 710, 711
local ITEM_SURF_TOOL = 876
local AVATAR_SURFING = 1 << 3
local OBJ_EVENT_ID_FOLLOWER = 0xFE
local VAR_REPEL_STEP_COUNT = 0x4021
local FISHING_WAIT_FOR_A, FISHING_A_PRESS_NO_MINIGAME, FISHING_START_ENCOUNTER = 8, 9, 12
local FISHING_SHOW_DOTS = 4
local ROUTE119 = { g = 0, m = 34 }
local DEWFORD_TRENDS = 12908 -- offsetof(struct SaveBlock1, dewfordTrends), probed with the build's flags
local NUM_SPOTS, NUM_FEEBAS_SPOTS = 447, 6
local TABLE = { [72] = "TENTACOOL", [129] = "MAGIKARP", [318] = "CARVANHA" }
local FACE_OF = { U = "Up", D = "Down", L = "Left", R = "Right" }
local STEP = { Up = { 0, -1 }, Down = { 0, 1 }, Left = { -1, 0 }, Right = { 1, 0 } }

-- Spot n (1-based) is "x,y,f": its coordinates and the facing from a reachable surf cell beside it
-- (f = "-" when none). Generated from the layout; 447 entries, as NUM_FISHING_SPOTS.
local SPOT_LIST = "9,7,-;7,13,-;15,16,-;18,18,U;18,19,D;19,19,U;16,20,L;17,20,U;18,20,D;19,20,D;17,21,D;18,21,D;19,21,D;17,22,D;18,22,D;19,22,D;17,23,D;18,23,D;19,23,D;17,24,D;18,24,D;19,24,D;17,29,D;18,29,D;19,29,D;17,30,D;18,30,D;19,30,D;16,31,U;17,31,D;18,31,D;19,31,D;20,31,U;16,32,D;17,32,D;18,32,D;19,32,D;20,32,D;16,35,D;17,35,D;18,35,D;19,35,D;20,35,D;16,36,D;17,36,D;18,36,D;19,36,D;20,36,D;16,37,D;17,37,D;18,37,D;19,37,D;20,37,D;16,38,D;17,38,D;18,38,D;19,38,D;20,38,D;21,38,U;22,38,U;16,39,D;17,39,D;18,39,D;19,39,D;20,39,D;21,39,D;22,39,D;16,40,D;17,40,D;18,40,D;19,40,D;20,40,D;21,40,D;22,40,D;16,41,D;17,41,D;18,41,D;19,41,D;20,41,D;21,41,D;22,41,D;16,42,D;17,42,D;18,42,D;19,42,D;20,42,D;21,42,D;22,42,D;23,42,U;16,43,D;17,43,D;18,43,D;19,43,D;20,43,D;21,43,D;22,43,D;23,43,D;24,43,U;25,43,U;26,43,U;27,43,U;28,43,U;29,43,U;30,43,U;19,44,-;20,44,D;21,44,D;22,44,D;23,44,D;24,44,D;25,44,D;26,44,D;27,44,D;28,44,D;29,44,D;30,44,D;31,44,U;32,44,U;20,45,-;21,45,D;22,45,D;23,45,D;24,45,D;25,45,D;26,45,D;27,45,D;28,45,D;29,45,D;30,45,D;31,45,D;32,45,D;23,46,-;24,46,D;25,46,D;26,46,D;27,46,D;28,46,D;29,46,D;30,46,D;31,46,D;32,46,D;33,46,U;34,46,U;27,47,-;28,47,D;29,47,D;30,47,D;31,47,D;32,47,D;33,47,D;34,47,D;30,48,D;31,48,D;32,48,D;33,48,D;34,48,D;31,49,D;32,49,D;33,49,D;34,49,D;35,49,R;31,50,D;32,50,D;33,50,D;31,51,D;32,51,D;33,51,D;31,52,D;32,52,D;33,52,D;34,52,U;35,52,U;31,53,D;32,53,D;33,53,D;34,53,D;35,53,D;33,54,D;34,54,D;35,54,D;33,55,D;34,55,D;35,55,D;31,56,U;32,56,U;33,56,D;34,56,D;35,56,D;31,57,D;32,57,D;33,57,D;34,57,D;35,57,D;30,58,U;31,58,D;32,58,D;33,58,D;34,58,D;35,58,D;27,59,U;28,59,U;29,59,U;30,59,D;31,59,D;32,59,D;33,59,D;34,59,D;26,60,U;27,60,D;28,60,D;29,60,D;30,60,D;31,60,D;32,60,D;33,60,D;26,61,D;27,61,D;28,61,D;29,61,D;30,61,D;31,61,D;26,62,D;27,62,D;28,62,D;29,62,D;30,62,D;31,62,D;26,63,D;27,63,D;28,63,D;29,63,D;30,63,D;31,63,D;32,63,R;24,64,U;25,64,U;26,64,D;27,64,D;28,64,D;29,64,D;24,65,D;25,65,D;26,65,D;27,65,D;28,65,D;22,66,U;23,66,U;24,66,D;25,66,D;26,66,D;27,66,D;28,66,D;22,67,D;23,67,D;24,67,D;25,67,D;26,67,D;27,67,D;28,67,D;22,68,D;23,68,D;24,68,D;25,68,D;26,68,D;20,69,U;21,69,U;22,69,D;23,69,D;24,69,D;25,69,D;26,69,D;20,70,D;21,70,D;22,70,D;23,70,D;24,70,D;25,70,D;20,71,D;21,71,D;22,71,D;23,71,D;24,71,D;25,71,D;20,72,D;21,72,D;22,72,D;23,72,D;24,72,D;25,72,D;20,73,D;21,73,D;22,73,D;23,73,D;21,74,D;21,75,D;21,83,-;22,83,-;23,83,-;14,98,U;14,99,D;14,100,D;15,100,U;16,100,U;19,100,U;20,100,U;23,100,U;24,100,U;14,101,D;15,101,D;16,101,D;17,101,U;18,101,U;19,101,D;20,101,D;21,101,U;22,101,U;23,101,D;24,101,D;14,102,D;15,102,D;16,102,D;17,102,D;18,102,D;19,102,D;20,102,D;21,102,D;22,102,D;23,102,D;24,102,D;14,103,D;15,103,D;16,103,D;17,103,D;18,103,D;19,103,D;20,103,D;21,103,D;22,103,D;23,103,D;24,103,D;14,104,D;15,104,D;16,104,D;17,104,D;18,104,D;19,104,D;20,104,D;21,104,D;22,104,D;23,104,D;24,104,D;25,104,U;14,105,D;15,105,D;16,105,D;17,105,D;18,105,D;19,105,D;20,105,D;21,105,D;22,105,D;23,105,D;24,105,D;25,105,D;9,106,U;10,106,U;11,106,U;12,106,U;13,106,U;14,106,D;15,106,D;16,106,D;17,106,D;18,106,D;19,106,D;20,106,D;23,106,D;24,106,D;25,106,D;7,107,L;8,107,L;9,107,D;10,107,D;11,107,D;12,107,D;13,107,D;14,107,D;15,107,D;16,107,D;17,107,D;18,107,D;19,107,D;20,107,D;23,107,D;24,107,D;25,107,D;9,108,D;10,108,D;11,108,D;12,108,D;13,108,D;14,108,D;15,108,D;16,108,D;17,108,D;18,108,D;19,108,D;20,108,D;21,108,U;22,108,U;23,108,D;24,108,D;25,108,D;9,109,D;10,109,D;11,109,D;12,109,D;13,109,D;14,109,D;15,109,D;16,109,D;17,109,D;18,109,D;19,109,D;20,109,D;21,109,D;22,109,D;23,109,D;8,110,U;9,110,D;10,110,D;11,110,D;12,110,D;13,110,D;14,110,D;15,110,D;16,110,D;17,110,D;18,110,D;19,110,D;8,111,D;9,111,D;10,111,D;11,111,D;12,111,D;7,112,L;8,112,D"
local SPOTS = {}
for x, y, f in SPOT_LIST:gmatch("(%d+),(%d+),([UDLR%-])") do SPOTS[#SPOTS + 1] = { x = tonumber(x), y = tonumber(y), f = f } end

local lastLevel = 0 -- the hooked foe's level, read while its battle runs
local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
  return F.r8(S.gPartiesCount)
end
local function addItem(id, qty)
  runScript({ 0x44, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }); F.idle(10)
end
-- The gate attendants run EnterSafariMode; call it the same way (callnative) to skip the walk in.
local function enterSafari()
  local b = { 0x23 }; le32(b, S.EnterSafariMode | 1); b[#b + 1] = 0x02
  runScript(b); F.idle(10)
end
local function flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + id // 8, 1 << (id % 8)
  if on == nil then return (F.r8(a) & m) ~= 0 end
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end

local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function surfing() return (F.r8(S.gPlayerAvatar) & AVATAR_SURFING) ~= 0 end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function playerObj() return S.gObjectEvents + F.r8(S.gPlayerAvatar + 5) * S.ObjectEvent.stride end
local function playerGfx() return F.r16(playerObj() + S.ObjectEvent.graphicsId) end
local function objByLocal(id)
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 and F.r8(o + S.ObjectEvent.localId) == id then return o end
  end
end
local function follower()
  local o = objByLocal(OBJ_EVENT_ID_FOLLOWER)
  if not o then return nil end
  return { hidden = ((F.r8(o + 1) >> 5) & 1) == 1, x = F.rs16(o + 0x10) - 7, y = F.rs16(o + 0x12) - 7 }
end
local function fishTask()
  for i = 0, S.Task.count - 1 do
    local t = S.gTasks + i * S.Task.stride
    if F.r8(t + S.Task.isActive) ~= 0 and (F.r32(t + S.Task.func) & ~1) == (S.Task_Fishing & ~1) then return t end
  end
end
local function inBattle() return (F.cb2() & ~1) == (S.BattleMainCB2 & ~1) end

local function localTime() return F.rs8(S.gLocalTime + S.Time.hours), F.rs8(S.gLocalTime + S.Time.minutes) end
-- gLocalTime = sRtc - localTimeOffset, so winding the offset forward winds the clock back.
local function setLocalTime(targetHour)
  local off = F.sb2() + S.SaveBlock2.localTimeOffset
  local h, m = localTime()
  local deltaMin = ((h * 60 + m) - (targetHour * 60 + 30)) % (24 * 60)
  local newMin = F.rs8(off + S.Time.minutes) + (deltaMin % 60)
  local carry = 0
  if newMin >= 60 then newMin, carry = newMin - 60, 1 end
  F.w8(off + S.Time.minutes, newMin % 60)
  F.w8(off + S.Time.hours, (F.rs8(off + S.Time.hours) + (deltaMin // 60) + carry) % 24)
end

-- Debug warp with sWarpDestination held at WARP_ID_NONE, so SetPlayerCoordsFromWarp takes x,y.
local function warpToCoords(g, m, x, y, tag)
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(g)); F.spin(d(m))
    F.press("A", 2)
    for _ = 1, 400 do
      F.w8(S.sWarpDestination + 2, 0xFF)
      F.w16(S.sWarpDestination + 4, x)
      F.w16(S.sWarpDestination + 6, y)
      F.idle(1)
      local px, py = F.pos()
      if F.ow() and F.grp() == g and F.mapn() == m and px == x and py == y then
        F.idle(120)
        for i = 1, 900 do
          if hasControl() then break end
          if i % 20 == 0 then F.press("B", 2) else F.idle(1) end
        end
        F.L(string.format("  WARP %s ok (%d,%d) surfing=%s", tag, px, py, tostring(surfing())))
        return true
      end
    end
    F.bOut(5)
  end
  F.shot(tag .. "_warpfail")
  return false
end

local function fileTag(s) return (s:gsub("%W", "_")) end

-- Returns the foe species and the battle type flags once control is back.
local function flee(tag)
  local foe, flags = 0, 0
  for _ = 1, 900 do
    foe = F.r16(S.gBattleMons + S.BattlePokemon.size)
    if F.r8(S.gBattlersCount) > 0 and foe ~= 0 then break end
    F.idle(1)
  end
  flags = F.battleFlags()
  lastLevel = F.r8(S.gParties + PARTY_SIZE * S.Pokemon.size + S.Pokemon.level)
  for i = 1, 6000 do
    if F.ow() and hasControl() then break end
    if inBattle() then F.w8(S.gActionSelectionCursor, 3) end
    if i % 120 == 0 and F.reportCrash(tag .. "_battle") then break end
    if i % 10 == 0 then F.press("A", 2) else F.idle(1) end
  end
  return foe, flags
end

-- One cast. Returns "bite" (a battle ran and ended), "nibble", or a failure string; then the
-- foe, the battle flags and the player graphics before the cast.
local function cast(tag, rod, shots)
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, rod)
  for k = 0, 6 do F.w16(F.sb1() + S.SaveBlock1.registeredItem + 2 + 2 * k, 0) end
  local gfx = playerGfx()
  F.press("Select", 2)
  local seenTask, bitten, gone, outcome = false, false, 0, nil
  local hooked, dotsShot, biteShot = 0, false, false
  for _ = 1, 3000 do
    local t = fishTask()
    if t then
      seenTask = true
      local st = F.rs16(t + S.Task.data)
      if st == FISHING_SHOW_DOTS and shots and not dotsShot and F.rs16(t + S.Task.data + 4) >= 2 then
        F.shot(fileTag(tag) .. "_rod_out"); dotsShot = true
      end
      if st == FISHING_WAIT_FOR_A or st == FISHING_A_PRESS_NO_MINIGAME then
        bitten = true
        if shots and not biteShot then F.idle(10); F.shot(fileTag(tag) .. "_bite"); biteShot = true end
        F.press("A", 2)
      elseif st == FISHING_START_ENCOUNTER then
        hooked = hooked + 1
        if hooked % 30 == 0 then F.press("A", 2) end
      end
    elseif seenTask then
      gone = gone + 1
    end
    if inBattle() then outcome = "bite"; break end
    if gone > 400 and hasControl() then break end
    if F.reportCrash(tag .. "_cast") then return "crash" end
    if gone > 0 and F.ow() then
      F.press("B", 2); F.idle(6); gone = gone + 8
    else
      F.idle(1)
    end
  end
  if not seenTask then
    F.shot(fileTag(tag) .. "_norod")
    return "no rod task"
  end
  local foe, flags
  if outcome == "bite" then
    if shots then
      for _ = 1, 400 do if F.r8(S.gBattlersCount) > 0 then break end F.idle(1) end
      F.idle(150); F.shot(fileTag(tag) .. "_battle")
    end
    foe, flags = flee(tag)
  else
    outcome = bitten and "unreeled bite" or "nibble"
  end
  for _ = 1, 900 do
    if hasControl() then break end
    F.press("B", 2); F.idle(8)
  end
  if F.reportCrash(tag .. "_after") then return "crash" end
  if not hasControl() then F.shot(fileTag(tag) .. "_stuck"); return "stuck" end
  return outcome, foe, flags, gfx
end

-- Emerald's pick (CheckFeebasAtCoords): FeebasRandom = ISO_RANDOMIZE2 >> 16, seeded with the trend
-- seed; spot 0 reads as NUM_SPOTS and spots 1-3 are skipped.
local function feebasSpots(seed)
  local rng, out = seed, {}
  while #out < NUM_FEEBAS_SPOTS do
    rng = (1103515245 * rng + 12345) & 0xFFFFFFFF
    local v = (rng >> 16) % NUM_SPOTS
    if v == 0 then v = NUM_SPOTS end
    if v >= 4 then out[#out + 1] = v end
  end
  return out
end
-- Turn without walking: a press toward the way the player already faces moves a surfing player.
local DIR_CODE = { Down = 1, Up = 2, Left = 3, Right = 4 }
local function turn(dir)
  if (F.r8(playerObj() + S.ObjectEvent.facing) & 0xF) ~= DIR_CODE[dir] then F.face(dir) end
end
local function enemyLevel() return lastLevel end

-- Surf to the cell beside spot `n` and fish until `want` bites. Returns the bite species list.
local function fishAt(tag, n, want)
  local sp = SPOTS[n]
  local face = FACE_OF[sp.f]
  local dx, dy = STEP[face][1], STEP[face][2]
  local sx, sy = sp.x - dx, sp.y - dy
  F.L(string.format("  %s: spot %d at (%d,%d), standing (%d,%d) facing %s", tag, n, sp.x, sp.y, sx, sy, face))
  if not warpToCoords(ROUTE119.g, ROUTE119.m, sx, sy, fileTag(tag)) then F.check(tag .. ": warp", false); return nil end
  F.check(tag .. ": arrives surfing", surfing())
  turn(face)
  F.shot(fileTag(tag) .. "_spot")
  local bites, casts = {}, 0
  local rods = { ITEM_OLD_ROD, ITEM_GOOD_ROD, ITEM_SUPER_ROD, ITEM_SUPER_ROD }
  while #bites < want and casts < want * 6 do
    casts = casts + 1
    local ctag = string.format("%s cast %d", tag, casts)
    local outcome, foe, _, gfx = cast(ctag, rods[(casts - 1) % #rods + 1], false)
    if outcome ~= "bite" and outcome ~= "nibble" then
      F.check(ctag .. ": cast ends in a battle or not even a nibble", false, outcome); return nil
    end
    if outcome == "bite" then
      local lvl = enemyLevel()
      bites[#bites + 1] = foe
      F.L(string.format("  %s -> %s (L%d)", ctag, foe == SPECIES_FEEBAS and "FEEBAS" or (TABLE[foe] or tostring(foe)), lvl))
      if foe == SPECIES_FEEBAS then
        F.check(ctag .. ": Feebas is level 20-25", lvl >= 20 and lvl <= 25, "L" .. lvl)
        F.shot(fileTag(tag) .. "_after_feebas")
      else
        F.check(ctag .. ": a non-Feebas bite is from Route 119's table", TABLE[foe] ~= nil, tostring(foe))
      end
    end
    if playerGfx() ~= gfx or not surfing() then
      F.check(ctag .. ": rod away and still surfing", false, string.format("gfx %04X want %04X surfing=%s",
        playerGfx(), gfx, tostring(surfing())))
      return nil
    end
    local px, py = F.pos()
    if px ~= sx or py ~= sy then F.check(ctag .. ": the player stays on the cell", false, string.format("(%d,%d)", px, py)); return nil end
    turn(face)
  end
  F.check(tag .. ": " .. want .. " bites within " .. casts .. " casts", #bites >= want, "bites=" .. #bites)
  return bites
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.w8(F.sb2() + 0x14, (F.r8(F.sb2() + 0x14) & ~7) | 3)
  F.check("a Lapras leads", createMon(SPECIES_LAPRAS, 100, { MOVE_SURF, MOVE_ICE_BEAM }) == 1)
  addItem(ITEM_OLD_ROD, 1); addItem(ITEM_GOOD_ROD, 1); addItem(ITEM_SUPER_ROD, 1); addItem(ITEM_SURF_TOOL, 1)
  F.w16(F.sb1() + S.SaveBlock1.vars + (VAR_REPEL_STEP_COUNT - 0x4000) * 2, 250)
  F.check("the spot list has every fishing spot", #SPOTS == NUM_SPOTS, tostring(#SPOTS))

  local seed = F.r16(F.sb1() + DEWFORD_TRENDS + 2)
  local picks = feebasSpots(seed)
  local isFeebas = {}
  for _, v in ipairs(picks) do isFeebas[v] = true end
  local desc = {}
  for _, v in ipairs(picks) do desc[#desc + 1] = string.format("%d(%d,%d,%s)", v, SPOTS[v].x, SPOTS[v].y, SPOTS[v].f) end
  F.L(string.format("trend seed %04X: Feebas spots %s", seed, table.concat(desc, " ")))

  local target
  for _, v in ipairs(picks) do if SPOTS[v].f ~= "-" then target = v; break end end
  if not F.check("a Feebas spot is reachable by Surf", target ~= nil) then F.finish(); return end
  local bites = fishAt("feebas spot", target, 12)
  if bites then
    local n = 0
    for _, s in ipairs(bites) do if s == SPECIES_FEEBAS then n = n + 1 end end
    F.check("Feebas bites at its spot", n >= 1, string.format("%d of %d bites", n, #bites))
  end

  -- control: the nearest reachable spot that is not a Feebas spot
  local control
  for dn = 1, NUM_SPOTS do
    for _, c in ipairs({ target + dn, target - dn }) do
      if not control and c >= 4 and c <= NUM_SPOTS and not isFeebas[c] and SPOTS[c].f ~= "-" then control = c end
    end
    if control then break end
  end
  bites = fishAt("control spot", control, 6)
  if bites then
    local n = 0
    for _, s in ipairs(bites) do if s == SPECIES_FEEBAS then n = n + 1 end end
    F.check("no Feebas away from the Feebas spots", n == 0, string.format("%d of %d bites", n, #bites))
  end
  F.check("no crash", not F.crashScreen())
  F.L("frames used: " .. emu.framecount())
  F.finish()
end)
