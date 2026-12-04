-- Fishing at every kind of water in all three regions, by day and by night, and in each region's
-- Safari Zone, through the SELECT key-item path.
--
-- Each spot is an on-foot shore cell (picked from the reachability flood) facing fishable water of
-- one kind: sea, lake, river, pond and cave water in each region, and the Safari Zone's water. The
-- Super Rod is cast until a fish bites (at most eight casts); the foe must be in that map's
-- fishing_mons (src/data/wild_encounters.json), the battle must be a Safari battle exactly when
-- Safari mode is on, and fleeing must give the field back with the rod away, a step that lands and
-- the follower beside the player. In the Safari Zones the cast must not spend a step or a ball. The
-- night pass winds the clock to 22:30 and repeats one spot per region with screenshots of the cast,
-- the bite and the battle (the rod sprite must take the night tint like the player). The Old and
-- Good Rods are each cast once per spot; with no bite they must say "Not even a nibble".
--
-- PW_FISH_ONLY=<text> runs only the cases whose tag contains it.
-- Run via test/overworld/mgba-run.sh test/overworld/lua/FishingWaterKinds.lua <rom> --timeout 1800

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "FishingWaterKinds")

local HUB_GROUP = 100
local CONTEXT_RUNNING = 0
local PARTY_SIZE = 6
local SPECIES_LAPRAS = 131
local MOVE_SURF, MOVE_ICE_BEAM = 57, 58
local ITEM_OLD_ROD, ITEM_GOOD_ROD, ITEM_SUPER_ROD = 709, 710, 711
local ITEM_SURF_TOOL = 876
local AVATAR_SURFING = 1 << 3
local OBJ_EVENT_ID_FOLLOWER = 0xFE
local VAR_REPEL_STEP_COUNT = 0x4021
local FLAG_SYS_SAFARI_MODE = 0x948 + 0x2C
local BATTLE_TYPE_SAFARI = 1 << 7
local FISHING_WAIT_FOR_A, FISHING_A_PRESS_NO_MINIGAME, FISHING_START_ENCOUNTER = 8, 9, 12
local FISHING_SHOW_DOTS = 4
local ONLY = os.getenv("PW_FISH_ONLY")

local OPP = { Up = "Down", Down = "Up", Left = "Right", Right = "Left" }
local function set(t) local s = {} for _, v in ipairs(t) do s[v] = true end return s end

-- Shore cells from ValidateReachability's flood (on foot at elevation 3, facing fishable water of
-- another elevation, as CanFish needs), with each map's fishing_mons species ids.
local SPOTS = {
  { tag = "johto sea Route 40", g = 87, m = 1, x = 16, y = 22, face = "Down", back = "Up", fish = set({ 98, 99, 120, 129, 222 }) },
  { tag = "johto lake Lake of Rage", g = 91, m = 4, x = 42, y = 31, face = "Up", back = "Right", fish = set({ 129, 130 }) },
  { tag = "johto pond Route 42", g = 91, m = 1, x = 19, y = 12, face = "Right", back = "Up", fish = set({ 118, 119, 129 }) },
  { tag = "johto cave Union Cave B1F", g = 82, m = 3, x = 15, y = 22, face = "Up", back = "Down", fish = set({ 118, 119, 129 }) },
  { tag = "johto safari Safari Zone", g = 96, m = 6, x = 15, y = 14, face = "Right", back = "Down", safari = true,
    fish = set({ 98, 99, 118, 119, 129, 223 }) },
  { tag = "kanto sea Route 19", g = 37, m = 37, x = 11, y = 13, face = "Down", back = "Up", fish = set({ 54, 98, 116, 117, 129, 130 }) },
  { tag = "kanto river Route 24", g = 37, m = 43, x = 8, y = 15, face = "Down", back = "Up", fish = set({ 54, 98, 116, 129, 130 }) },
  { tag = "kanto pond Celadon", g = 37, m = 6, x = 24, y = 20, face = "Down", back = "Up", fish = set({ 88, 129 }) },
  { tag = "kanto cave Seafoam B4F", g = 35, m = 87, x = 29, y = 6, face = "Down", back = "Up", fish = set({ 54, 98, 116, 129, 130 }) },
  { tag = "kanto safari Safari Zone", g = 35, m = 63, x = 17, y = 17, face = "Right", back = "Down", safari = true,
    fish = set({ 54, 60, 118, 119, 129, 147, 148 }) },
  { tag = "hoenn sea Route 110", g = 0, m = 25, x = 17, y = 23, face = "Up", back = "Down", fish = set({ 72, 129, 320 }) },
  { tag = "hoenn pond Route 102", g = 0, m = 17, x = 40, y = 7, face = "Up", back = "Down", fish = set({ 118, 129, 341 }) },
  { tag = "hoenn river Route 120", g = 0, m = 35, x = 24, y = 64, face = "Down", back = "Up", fish = set({ 118, 129, 339 }) },
  { tag = "hoenn cave Meteor Falls", g = 24, m = 0, x = 10, y = 20, face = "Up", back = "Down", fish = set({ 118, 129, 339 }) },
  { tag = "hoenn safari Safari Zone", g = 26, m = 2, x = 19, y = 20, face = "Up", back = "Down", safari = true,
    fish = set({ 118, 119, 129 }) },
}
local NIGHT = { "johto sea Route 40", "kanto river Route 24", "hoenn pond Route 102" }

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

local function case(tag, body)
  if ONLY and not tag:find(ONLY, 1, true) then return end
  F.L("== " .. tag .. " ==")
  local ok, err = pcall(body)
  if not ok then F.check(tag .. ": ran without a Lua error", false, tostring(err)) end
end

local function settled(tag, spot, gfx)
  F.check(tag .. ": player graphics restored", playerGfx() == gfx,
    string.format("gfx %04X want %04X", playerGfx(), gfx))
  local moved = F.step(spot.back)
  local x, y = F.pos()
  F.check(tag .. ": a step " .. spot.back .. " lands", moved, string.format("(%d,%d)", x, y))
  if not moved then return end
  F.step(OPP[spot.back]); F.face(spot.face)
  local fol = follower()
  x, y = F.pos()
  if fol and not surfing() then
    local dist = math.abs(fol.x - x) + math.abs(fol.y - y)
    F.check(tag .. ": follower beside the player", not fol.hidden and dist == 1,
      string.format("follower (%d,%d) hidden=%s player (%d,%d)", fol.x, fol.y, tostring(fol.hidden), x, y))
  end
end

local function fishSpot(spot, label, shots)
  local tag = label .. " " .. spot.tag
  if not warpToCoords(spot.g, spot.m, spot.x, spot.y, fileTag(tag)) then F.check(tag .. ": warp", false); return end
  if spot.safari then enterSafari() end
  F.face(spot.face)
  if shots then F.shot(fileTag(tag) .. "_shore") end
  local balls0, steps0 = F.r8(S.gNumSafariBalls), F.r16(S.gSafariZoneStepCounter)
  -- Old and Good Rod: one cast each; a bite must be a fish from the table too.
  for _, rod in ipairs({ { "old", ITEM_OLD_ROD }, { "good", ITEM_GOOD_ROD } }) do
    local ctag = string.format("%s %s rod", tag, rod[1])
    local outcome, foe, flags, gfx = cast(ctag, rod[2], false)
    F.L(string.format("  %s -> %s foe=%s flags=%s", ctag, tostring(outcome), tostring(foe), tostring(flags)))
    F.check(ctag .. ": cast ends in a battle or not even a nibble", outcome == "bite" or outcome == "nibble", outcome)
    if outcome ~= "bite" and outcome ~= "nibble" then return end
    if outcome == "bite" then
      F.check(ctag .. ": foe is in the map's fishing table", spot.fish[foe] ~= nil, tostring(foe))
    end
    settled(ctag, spot, gfx)
  end
  local bites = 0
  balls0, steps0 = F.r8(S.gNumSafariBalls), F.r16(S.gSafariZoneStepCounter)
  for n = 1, 8 do
    local ctag = string.format("%s super rod cast %d", tag, n)
    local outcome, foe, flags, gfx = cast(ctag, ITEM_SUPER_ROD, shots)
    F.L(string.format("  %s -> %s foe=%s flags=%s", ctag, tostring(outcome), tostring(foe), tostring(flags)))
    F.check(ctag .. ": cast ends in a battle or not even a nibble", outcome == "bite" or outcome == "nibble", outcome)
    if outcome ~= "bite" and outcome ~= "nibble" then return end
    if outcome == "bite" then
      bites = bites + 1
      F.check(ctag .. ": foe is in the map's fishing table", spot.fish[foe] ~= nil, tostring(foe))
      F.check(ctag .. (spot.safari and ": a Safari battle" or ": not a Safari battle"),
        ((flags & BATTLE_TYPE_SAFARI) ~= 0) == (spot.safari == true), string.format("flags=%08X", flags))
    end
    if spot.safari then
      F.check(ctag .. ": the cast spends no Safari step or ball",
        F.r8(S.gNumSafariBalls) == balls0 and F.r16(S.gSafariZoneStepCounter) == steps0,
        string.format("balls %d->%d steps %d->%d", balls0, F.r8(S.gNumSafariBalls), steps0, F.r16(S.gSafariZoneStepCounter)))
    end
    if outcome == "bite" then
      -- the settle step is a real Safari step; take the counters after it
      settled(ctag, spot, gfx)
      break
    end
    settled(ctag, spot, gfx)
    steps0 = F.r16(S.gSafariZoneStepCounter)
  end
  F.check(tag .. ": a fish bites within eight Super Rod casts", bites > 0)
  if spot.safari then
    flag(FLAG_SYS_SAFARI_MODE, false)
    F.w8(S.gNumSafariBalls, 0); F.w16(S.gSafariZoneStepCounter, 0)
  end
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.w8(F.sb2() + 0x14, (F.r8(F.sb2() + 0x14) & ~7) | 3)
  F.check("a Lapras leads", createMon(SPECIES_LAPRAS, 100, { MOVE_SURF, MOVE_ICE_BEAM }) == 1)
  addItem(ITEM_OLD_ROD, 1); addItem(ITEM_GOOD_ROD, 1); addItem(ITEM_SUPER_ROD, 1); addItem(ITEM_SURF_TOOL, 1)
  F.check("three rods in the bag", F.itemCount(ITEM_OLD_ROD) == 1 and F.itemCount(ITEM_GOOD_ROD) == 1
    and F.itemCount(ITEM_SUPER_ROD) == 1)
  F.w16(F.sb1() + S.SaveBlock1.vars + (VAR_REPEL_STEP_COUNT - 0x4000) * 2, 250)

  setLocalTime(14)
  for _, spot in ipairs(SPOTS) do
    case("day " .. spot.tag, function() fishSpot(spot, "day", false) end)
  end

  setLocalTime(22)
  for _, name in ipairs(NIGHT) do
    for _, spot in ipairs(SPOTS) do
      if spot.tag == name then
        case("night " .. spot.tag, function()
          fishSpot(spot, "night", true)
          local h = localTime()
          F.check("night " .. spot.tag .. ": still night (" .. h .. "h)", h >= 20 or h < 4, tostring(h))
          F.check("night " .. spot.tag .. ": gTimeOfDay is night", F.r8(S.gTimeOfDay) == 3, "gTimeOfDay=" .. F.r8(S.gTimeOfDay))
        end)
      end
    end
  end

  F.L("frames used: " .. emu.framecount())
  F.finish()
end)
