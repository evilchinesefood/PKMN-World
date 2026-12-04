-- The fishing chain, a bite with a full party and full PC boxes, and soft resets in the middle of a
-- cast, on New Bark Town's shore (Johto) through the SELECT key-item path.
--
-- Chain (I_FISHING_CHAIN, an XY approximation shared with upstream expansion): every hooked fish
-- adds one to gChainFishingDexNavStreak, "Not even a nibble" sets it to 0, and so does a map load;
-- walking on the same map keeps it (upstream has no step reset). Full party and full boxes: a bite
-- still starts a battle, the last-ball shortcut is hidden and R throws nothing, no ball is spent, fleeing
-- gives the field back with the party and every box slot unchanged. Soft reset: after a save on the
-- shore, the chord is held while the rod is out (dots), at "Oh! A bite!", at "A POKéMON's on the
-- hook!" and on the battle transition; Continue must put the player back on the saved tile with
-- normal graphics, the field free, the rod still in the Bag, a step that lands and a new cast that
-- works.
--
-- Bag: the Super Rod used from the Bag's Key Items pocket at night (the Bag closes, the cast runs,
-- the field comes back tinted), and facing land, where the Bag shows ELM's advice and gives back the
-- field.
--
-- PW_FISH_ONLY=<chain|full|reset|bag> runs one part.
-- Run via test/overworld/mgba-run.sh test/overworld/lua/FishingChainStress.lua <rom> --timeout 1800

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "FishingChainStress")

local HUB_GROUP = 100
local CONTEXT_RUNNING = 0
local PARTY_SIZE = 6
local SPECIES_LAPRAS = 131
local MOVE_SURF, MOVE_ICE_BEAM = 57, 58
local ITEM_OLD_ROD, ITEM_GOOD_ROD, ITEM_SUPER_ROD = 709, 710, 711
local ITEM_POKE_BALL = 1
local ITEM_SURF_TOOL = 876
local AVATAR_SURFING = 1 << 3
local OBJ_EVENT_ID_FOLLOWER = 0xFE
local VAR_REPEL_STEP_COUNT = 0x4021
local FISHING_WAIT_FOR_A, FISHING_A_PRESS_NO_MINIGAME, FISHING_START_ENCOUNTER = 8, 9, 12
local FISHING_SHOW_DOTS = 4
local USM_ICO_SAVE = 7
local BOXES, PER_BOX, BOX_MON = 14, 30, S.BoxPokemon.size
local ONLY = os.getenv("PW_FISH_ONLY")
local SHORE = { g = 75, m = 0, x = 24, y = 12, face = "Right", back = "Left" }
local NEWBARK_FISH = { [170] = true, [171] = true, [129] = true, [90] = true, [72] = true, [73] = true }
local OPP = { Up = "Down", Down = "Up", Left = "Right", Right = "Left" }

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
-- With `started` the cast was already begun (from the Bag) and `gfx` is the player's graphics.
local function cast(tag, rod, shots, started, gfx0)
  local gfx = gfx0 or playerGfx()
  if not started then
    F.w16(F.sb1() + S.SaveBlock1.registeredItem, rod)
    for k = 0, 6 do F.w16(F.sb1() + S.SaveBlock1.registeredItem + 2 + 2 * k, 0) end
    F.press("Select", 2)
  end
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
local function streak() return F.r8(S.gChainFishingDexNavStreak) end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function atShore()
  local x, y = F.pos()
  return F.grp() == SHORE.g and F.mapn() == SHORE.m and x == SHORE.x and y == SHORE.y
end
local function toShore(tag)
  if not warpToCoords(SHORE.g, SHORE.m, SHORE.x, SHORE.y, tag) then return false end
  F.face(SHORE.face)
  return true
end
local function partySum()
  local s = 0
  for i = 0, PARTY_SIZE * S.Pokemon.size - 4, 4 do s = (s + F.r32(S.gParties + i)) & 0xFFFFFFFF end
  return s
end
local function storage() return F.r32(S.gPokemonStoragePtr) end
local function boxSum()
  local s, n = 0, 0
  for k = 0, BOXES * PER_BOX - 1 do
    local a = storage() + 4 + k * BOX_MON
    if F.r32(a) ~= 0 or F.r32(a + 4) ~= 0 then n = n + 1 end
    for o = 0, BOX_MON - 4, 4 do s = (s + F.r32(a + o) * (k + 1)) & 0xFFFFFFFF end
  end
  return s, n
end
local function ballQty(id)
  local ptr, key, q = F.r32(S.gBagPockets + 1 * S.BagPocket.stride), F.r16(F.sb2() + S.SaveBlock2.encryptionKey), 0
  for i = 0, F.pocketCap(1) - 1 do
    if F.r16(ptr + i * 4) == id then q = q + (F.r16(ptr + i * 4 + 2) ~ key) end
  end
  return q
end
local function tapDown(n) for _ = 1, n do F.press("Down", 3); F.idle(16) end end
local function drain(tries)
  for i = 1, tries or 40 do
    F.press("B", 3); F.idle(20)
    if i % 5 == 0 and F.ensureFree() then return true end
  end
  return F.ensureFree()
end
local function debugAction(path, tag)
  F.dbg(); F.idle(60)
  for i, row in ipairs(path) do
    tapDown(row); F.press("A", 3); F.idle(i == #path and 240 or 60)
  end
  if not drain(20) then F.L("  debug action " .. tag .. " did not return to the field") return false end
  return true
end
local function atActionMenu()
  local cb = F.r32(S.gBattlerControllerFuncs) & ~1
  for _, fn in ipairs(S.ActionInputFunctions) do if cb == (fn & ~1) then return true end end
  return false
end


local USM_ICO_BAG, POCKET_KEY = 2, 4
local function inBag() return F.cb2() == (S.CB2_BagMenuRun & ~1) end
local function onItemList() return F.taskLive(S.Task_BagMenu_HandleInput) end
local function menuOpen()
  return F.taskLive(S.Task_ItemContext_MultipleRows) or F.taskLive(S.Task_ItemContext_SingleRow)
end
local function waitUntil(pred, frames)
  for _ = 1, (frames or 600) // 5 do if pred() then return true end; F.idle(5) end
  return pred()
end
local function qtyKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function setKeyPocket(ids)
  local ptr, cap = F.r32(S.gBagPockets + POCKET_KEY * S.BagPocket.stride), F.pocketCap(POCKET_KEY)
  for k = 0, cap - 1 do F.w16(ptr + k * 4, 0); F.w16(ptr + k * 4 + 2, qtyKey()) end
  for k, id in ipairs(ids) do F.w16(ptr + (k - 1) * 4, id); F.w16(ptr + (k - 1) * 4 + 2, 1 ~ qtyKey()) end
end
-- Start menu, Bag, Key Items, the first item, A (action menu), A on USE.
local function useFirstKeyItem(tag)
  F.w8(S.gBagPosition + 5, POCKET_KEY)
  for p = 0, 4 do F.w16(S.gBagPosition + 8 + p * 2, 0); F.w16(S.gBagPosition + 18 + p * 2, 0) end
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_BAG) then return "no bag icon" end
  F.press("A", 2)
  if not waitUntil(inBag, 300) or not waitUntil(onItemList, 300) then return "bag not open" end
  F.idle(40)
  F.press("A", 2)
  if not waitUntil(menuOpen, 200) then return "no action menu" end
  F.idle(20); F.shot(tag .. "_menu")
  F.press("A", 2)
  return "used"
end

local function driveSave()
  for _ = 1, 300 do if hasControl() then break end F.idle(1) end
  F.w16(S.gSaveAttemptStatus, 0xFFFF)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= 0xFFFF then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1 and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end
local function softReset()
  local before = F.cb2()
  for held = 1, 600 do
    joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance()
    if held >= 10 and F.cb2() ~= before then break end
  end
  joypad.set({})
end

-- Start a cast and stop at `stage`: "dots", "bite", "hooked" or "battle". Returns true when the
-- cast reached it.
local function castTo(stage)
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_SUPER_ROD)
  F.press("Select", 2)
  local hooked = false
  for _ = 1, 4000 do
    local t = fishTask()
    local st = t and F.rs16(t + S.Task.data) or -1
    if stage == "dots" and st == FISHING_SHOW_DOTS and F.rs16(t + S.Task.data + 4) >= 2 then return true end
    if st == FISHING_WAIT_FOR_A or st == FISHING_A_PRESS_NO_MINIGAME then
      if stage == "bite" then F.idle(8); return true end
      F.press("A", 2)
    end
    if st == FISHING_START_ENCOUNTER then
      if stage == "hooked" then F.idle(10); return true end
      hooked = true
      F.press("A", 2); F.idle(20)
    end
    -- "Not even a nibble" waits for a press
    if st > FISHING_START_ENCOUNTER then F.press("B", 2); F.idle(10) end
    -- the hook's task ends as the battle transition starts
    if stage == "battle" and hooked and not t then F.idle(20); return true end
    if inBattle() then return stage == "battle" end
    -- a nibble ends the cast: start another
    if not t and not hooked and hasControl() then F.idle(30); F.press("Select", 2) end
    F.idle(1)
  end
  return false
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.w8(F.sb2() + 0x14, (F.r8(F.sb2() + 0x14) & ~7) | 3)
  F.check("a Lapras leads", createMon(SPECIES_LAPRAS, 100, { MOVE_SURF, MOVE_ICE_BEAM }) == 1)
  addItem(ITEM_OLD_ROD, 1); addItem(ITEM_GOOD_ROD, 1); addItem(ITEM_SUPER_ROD, 1); addItem(ITEM_SURF_TOOL, 1)
  addItem(ITEM_POKE_BALL, 5)
  F.w16(F.sb1() + S.SaveBlock1.vars + (VAR_REPEL_STEP_COUNT - 0x4000) * 2, 250)

  case("chain", function()
    if not F.check("chain: shore reached", toShore("chain"), where()) then return end
    F.check("chain: a map load starts the streak at 0", streak() == 0, "streak=" .. streak())
    local run, nibbles, walked = 0, 0, false
    for n = 1, 24 do
      local before = streak()
      local outcome, foe = cast("chain cast " .. n, ITEM_SUPER_ROD, false)
      if outcome ~= "bite" and outcome ~= "nibble" then F.check("chain cast " .. n .. ": ends cleanly", false, outcome); return end
      F.L(string.format("  chain cast %d -> %s foe=%s streak %d -> %d", n, outcome, tostring(foe), before, streak()))
      if outcome == "bite" then
        run = run + 1
        F.check("chain cast " .. n .. ": a hooked fish adds one", streak() == before + 1, before .. " -> " .. streak())
        F.check("chain cast " .. n .. ": the fish is New Bark's", NEWBARK_FISH[foe] == true, tostring(foe))
      else
        nibbles = nibbles + 1
        F.check("chain cast " .. n .. ": not even a nibble breaks the chain", streak() == 0, before .. " -> " .. streak())
        run = 0
      end
      if run >= 2 and not walked then
        local s = streak()
        F.step(SHORE.back); F.step(OPP[SHORE.back]); F.face(SHORE.face)
        F.check("chain: walking on the map keeps the streak (upstream behaviour)", streak() == s, s .. " -> " .. streak())
        walked = true
      end
      if walked and nibbles > 0 and run >= 2 then break end
      F.face(SHORE.face)
    end
    F.check("chain: a streak of two was played", walked)
    local s = streak()
    warpToCoords(75, 0, 20, 9, "chain_away")
    toShore("chain_back")
    F.check("chain: a map load breaks the chain", streak() == 0, s .. " -> " .. streak())
  end)

  case("full", function()
    for _, sp in ipairs({ 19, 21, 27, 29, 32 }) do
      if F.r8(S.gPartiesCount) < PARTY_SIZE then createMon(sp, 10, { 33 }) end
    end
    F.check("full: a party of six", F.r8(S.gPartiesCount) == PARTY_SIZE, "count=" .. F.r8(S.gPartiesCount))
    local _, n0 = boxSum()
    if n0 < BOXES * PER_BOX then debugAction({ 1, 1, 0 }, "fill_pc") end
    local box0, nBox = boxSum()
    F.check("full: every box slot filled", nBox == BOXES * PER_BOX, "boxed=" .. nBox)
    if not F.check("full: shore reached", toShore("full"), where()) then return end
    local party0, balls0 = partySum(), ballQty(ITEM_POKE_BALL)
    F.check("full: five Poke Balls in the Bag", balls0 == 5, tostring(balls0))
    local bit = false
    for n = 1, 10 do
      F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_SUPER_ROD)
      if not castTo("battle") then
        F.L("  full cast " .. n .. ": no bite")
        for _ = 1, 400 do if hasControl() then break end F.press("B", 2); F.idle(8) end
        F.face(SHORE.face)
      else
        bit = true; break
      end
    end
    if not F.check("full: a fish bites with a full party and full boxes", bit, where()) then return end
    for _ = 1, 1500 do if F.battlers() >= 2 and atActionMenu() then break end; F.idle(1) end
    F.idle(20)
    local foe = F.r16(S.gBattleMons + S.BattlePokemon.size)
    F.check("full: the foe is New Bark's", NEWBARK_FISH[foe] == true, tostring(foe))
    F.shot("full_action")
    local refused = 0
    -- R shortcut, then the action menu again
    if F.r8(S.gLastUsedBallMenuPresent) ~= 0 then
      F.press("R", 2); F.idle(30); F.shot("full_after_R")
      for i = 1, 600 do
        if atActionMenu() then refused = refused + 1; break end
        if i % 30 == 0 then F.press("B", 2) end
        F.idle(1)
      end
      F.check("full: the R ball is refused and the action menu returns", refused == 1 and inBattle())
    else
      -- CanThrowLastUsedBall hides the shortcut when CanThrowBall refuses (no room)
      F.check("full: the last-ball shortcut is hidden with no room", true)
      F.press("R", 2); F.idle(60); F.shot("full_after_R_hidden")
      local back = false
      for i = 1, 600 do
        if atActionMenu() then back = true; break end
        if i % 30 == 0 then F.press("B", 2) end
        F.idle(1)
      end
      F.check("full: R throws nothing and the action menu is back", back and inBattle() and ballQty(ITEM_POKE_BALL) == balls0)
    end
    F.check("full: no ball spent", ballQty(ITEM_POKE_BALL) == balls0, ballQty(ITEM_POKE_BALL) .. " vs " .. balls0)
    F.check("full: the foe is still there", F.r16(S.gBattleMons + S.BattlePokemon.size) == foe and inBattle())
    local _, flags = flee("full")
    F.check("full: the field is back", hasControl(), where())
    F.check("full: the party is unchanged", partySum() == party0)
    local box1, nBox1 = boxSum()
    F.check("full: every box slot is unchanged", box1 == box0 and nBox1 == nBox, string.format("%08X/%d vs %08X/%d", box1, nBox1, box0, nBox))
    F.check("full: a step lands", F.step(SHORE.back))
  end)

  case("reset", function()
    if not F.check("reset: shore reached", toShore("reset"), where()) then return end
    F.check("reset: saved on the shore", driveSave() == "done")
    F.face(SHORE.face)
    local party0, gfx0 = partySum(), playerGfx()
    for _, stage in ipairs({ "dots", "bite", "hooked", "battle" }) do
      local tag = "reset at " .. stage
      if not atShore() then toShore(tag:gsub("%W", "_")) end
      F.face(SHORE.face)
      local reached = castTo(stage)
      F.check(tag .. ": the cast reaches the stage", reached, where())
      F.shot(tag:gsub("%W", "_") .. "_before")
      softReset()
      F.idle(60)
      local booted = F.boot(nil, true)
      F.check(tag .. ": Continue reaches the field", booted)
      if not booted then return end
      for _ = 1, 1200 do if hasControl() then break end F.idle(1) end
      if F.reportCrash(tag) then F.check(tag .. ": no crash screen", false); return end
      F.shot(tag:gsub("%W", "_") .. "_continued")
      F.check(tag .. ": back on the saved tile", atShore(), where())
      F.check(tag .. ": the field is free", hasControl())
      F.check(tag .. ": normal player graphics", playerGfx() == gfx0, string.format("%04X vs %04X", playerGfx(), gfx0))
      F.check(tag .. ": no fishing task", fishTask() == nil)
      F.check(tag .. ": the party as saved", partySum() == party0)
      F.check(tag .. ": the rods are still in the Bag", F.itemCount(ITEM_SUPER_ROD) == 1 and F.itemCount(ITEM_OLD_ROD) == 1)
      F.check(tag .. ": a step lands", F.step(SHORE.back) and F.step(OPP[SHORE.back]))
      F.face(SHORE.face)
      local outcome = cast(tag .. " recast", ITEM_SUPER_ROD, false)
      F.check(tag .. ": a new cast works", outcome == "bite" or outcome == "nibble", tostring(outcome))
    end
  end)


  case("bag", function()
    setLocalTime(22)
    if not F.check("bag: shore reached at night", toShore("bag"), where()) then return end
    setKeyPocket({ ITEM_SUPER_ROD, ITEM_OLD_ROD, ITEM_GOOD_ROD, ITEM_SURF_TOOL })
    local bites = 0
    for n = 1, 6 do
      local tag = "bag cast " .. n
      local gfx = playerGfx()
      local why = useFirstKeyItem(tag:gsub("%W", "_"))
      if not F.check(tag .. ": USE from the Bag", why == "used", why) then return end
      local started = waitUntil(function() return fishTask() ~= nil end, 600)
      F.check(tag .. ": the Bag closes and the rod is cast", started and not inBag(), string.format("cb2=%08X", F.cb2()))
      if n == 1 then F.idle(30); F.shot("bag_cast_night") end
      local outcome, foe = cast(tag, ITEM_SUPER_ROD, false, true, gfx)
      F.L(string.format("  %s -> %s foe=%s", tag, tostring(outcome), tostring(foe)))
      F.check(tag .. ": cast ends in a battle or not even a nibble", outcome == "bite" or outcome == "nibble", tostring(outcome))
      if outcome ~= "bite" and outcome ~= "nibble" then return end
      if outcome == "bite" then
        bites = bites + 1
        F.check(tag .. ": the fish is New Bark's", NEWBARK_FISH[foe] == true, tostring(foe))
      end
      F.check(tag .. ": player graphics restored", playerGfx() == gfx, string.format("%04X vs %04X", playerGfx(), gfx))
      F.check(tag .. ": a step lands", F.step(SHORE.back) and F.step(OPP[SHORE.back]))
      F.face(SHORE.face)
      if bites >= 2 then break end
    end
    F.check("bag: a fish bites through the Bag", bites >= 1)
    F.shot("bag_after_night")
    -- facing land: the region's adviser in the Bag, then back to the field
    F.face(SHORE.back)
    for k = 0, 7 do F.w8(S.gStringVar4 + k, 0xFF) end
    local why = useFirstKeyItem("bag_land")
    F.check("bag land: USE from the Bag", why == "used", why)
    F.idle(90); F.shot("bag_land_message")
    local got = string.format("%02X %02X %02X %02X", F.r8(S.gStringVar4), F.r8(S.gStringVar4 + 1), F.r8(S.gStringVar4 + 2), F.r8(S.gStringVar4 + 3))
    F.check("bag land: ELM's advice, no cast", got == "BF C6 C7 B4" and fishTask() == nil, got)
    for _ = 1, 40 do
      if hasControl() then break end
      F.press("B", 2); F.idle(25)
    end
    F.check("bag land: back on the field with control", hasControl())
    F.check("bag land: a step lands", F.step(SHORE.back))
    setLocalTime(14)
  end)

  F.check("no crash", not F.crashScreen())
  F.L("frames used: " .. emu.framecount())
  F.finish()
end)
