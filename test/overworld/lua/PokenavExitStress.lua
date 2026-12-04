-- Every normal way out of the PokeNav (PokeGear outside Hoenn), in all three regions, with the
-- shutdown fade mashed.
--
-- Stress pass 14 (#1075) rewrote the PokeNav's teardown: Task_Pokenav state 5 now frees the open
-- menu through its own PokenavMenuCallbacks free2/free1 around FreePokenavMainMenuFrame, where it
-- used to free the main menu's substructs by name inside WaitForPokenavShutdownFade. Each case
-- opens the PokeNav from the Start menu with real input, plays one feature (the MAP with a zoom,
-- CONDITION's party graph and search menu, MATCH CALL's contact menu, RIBBONS' summary), backs out
-- to the main menu with B, and leaves either with B or with SWITCH OFF while a seeded stream of
-- every button but the reset chord is mashed through the fade. Then the field must come back
-- with control, gPokenavResources freed, the heap's free bytes and the live sprite count exactly
-- as before the PokeNav opened, and the next screen (the Bag) must open and close cleanly. Last,
-- a soft reset is held in the middle of the shutdown fade and Continue must bring the field back.
--
-- PW_PNX_SEED=<n> reseeds the mash (default 1514).
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PokenavExitStress.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "PokenavExitStress")

local HUB = 100
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKENAV_GET, FLAG_OPENED_START_MENU = 0x948, 0x94A, 0xDC7
local FLAG_ENABLE_MOM_MATCH_CALL, FLAG_ADDED_MATCH_CALL_TO_POKENAV = 0xD8, 0x130
local FLAG_SYS_RIBBON_GET = 0x948 + 0x3B
local USM_ICO_POKENAV, USM_ICO_BAG, USM_ICO_SAVE = 3, 2, 7
local SPECIES_ZIGZAGOON, SPECIES_TAILLOW, MOVE_TACKLE = 288, 304, 33

-- PokenavMenuCallbacks indices (gPokenavResources->currentMenuIndex)
local MAIN = { [0] = true, [1] = true, [4] = true, [5] = true }
local IDX_CONDITION_MENU, IDX_REGION_MAP, IDX_MATCH_CALL, IDX_RIBBONS = 2, 6, 11, 12

local STOPS = {
  { tag = "hoenn", warp = { 0, 0, 0, 0, 0, 1 }, grp = 0, map = 1 },
  { tag = "johto", warp = { 0, 8, 3, 0, 0, 0 }, grp = 83, map = 0 },
  { tag = "kanto", warp = { 0, 3, 7, 0, 0, 0 }, grp = 37, map = 0 },
}
-- Main menu rows, top down, with the menu each one opens.
local FEATURES = {
  { row = 0, tag = "map", idx = IDX_REGION_MAP },
  { row = 1, tag = "condition", own = true }, -- its PARTY/SEARCH/CANCEL menu is the main menu's
  { row = 2, tag = "matchcall", idx = IDX_MATCH_CALL },
  { row = 3, tag = "ribbons", idx = IDX_RIBBONS },
}
local SWITCH_OFF_ROW = 4

local seed = tonumber(os.getenv("PW_PNX_SEED") or "") or 1514
local function rnd(n)
  seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF
  return (seed >> 8) % n
end
local MASH_KEYS = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }

local function setFlag(id)
  local a = F.sb1() + S.SaveBlock1.flags + id // 8
  F.w8(a, F.r8(a) | (1 << (id % 8)))
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function runScript(bytes)
  local buf = S.gStringVar4 + 960
  for i, b in ipairs(bytes) do F.w8(buf + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, buf)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(20)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, MOVE_TACKLE); le16(b, 0); le16(b, 0); le16(b, 0)
  b[#b + 1] = 0x02
  runScript(b)
end
-- A Cool contest ribbon on a party Pokemon, so the main menu offers RIBBONS (the misc substruct's
-- ribbon word, re-encrypted, with the checksum recomputed).
local function giveRibbon(mon)
  local pid = F.r32(mon)
  local key = pid ~ F.r32(mon + 4)
  local misc = F.r8(S.sSubstructOffsets + 3 * 24 + pid % 24)
  local word = mon + 32 + misc * 12 + 8
  F.w32(word, ((F.r32(word) ~ key) | 1) ~ key)
  local sum = 0
  for off = 32, 76, 4 do
    local w = F.r32(mon + off) ~ key
    sum = sum + (w & 0xFFFF) + (w >> 16)
  end
  F.w16(mon + 28, sum & 0xFFFF)
end

-- Free bytes in the malloc arena (as TownMapScreenStress walks it).
local function heap()
  local p, total = S.gHeap, 0
  for _ = 1, 1024 do
    assert(p >= S.gHeap and p < S.gHeap + 0x1c500, "heap link outside arena")
    assert(F.r16(p + 2) == 0xa3a3, "heap guard corrupted")
    if F.r16(p) & 1 ~= 0 then total = total + (F.r32(p + 4) & 0x3ffff) end
    p = F.r32(p + 12); if p == S.gHeap then return total end
  end
  error("heap chain does not terminate")
end
-- Live sprites less the object events' own and their shadows: wandering NPCs spawn and despawn
-- both at the edge of the view, which says nothing about what the PokeNav left behind.
local SPRITE_CALLBACK = 0x1C
local function liveSprites()
  local n = 0
  for i = 0, S.Sprite.count - 1 do
    local b = S.gSprites + i * S.Sprite.stride
    if F.r8(b + S.Sprite.inUse) & 1 ~= 0 and (F.r32(b + SPRITE_CALLBACK) & ~1) ~= (S.UpdateShadowFieldEffect & ~1) then
      n = n + 1
    end
  end
  return n - #F.objdump()
end

local function nav() return F.r32(S.gPokenavResources) end
local function menuIdx()
  local p = nav()
  if p < 0x02000000 or p >= 0x02040000 then return -1 end
  return F.r32(p + 4)
end
-- The main menu handler's menuType: the CONDITION and SEARCH menus are the main menu redrawn.
local SUBSTRUCT_MAIN_MENU_HANDLER = 1
local MENU_TYPE_CONDITION, MENU_TYPE_CONDITION_SEARCH = 3, 4
local function menuType()
  local p = nav()
  if p < 0x02000000 or p >= 0x02040000 then return -1 end
  local h = F.r32(p + 16 + SUBSTRUCT_MAIN_MENU_HANDLER * 4)
  if h < 0x02000000 or h >= 0x02040000 then return -1 end
  return F.r16(h)
end
local function waitType(t, frames)
  for _ = 1, (frames or 400) // 5 do
    if menuType() == t then F.idle(20); return true end
    F.idle(5)
  end
  return menuType() == t
end
local function waitIdx(pred, frames)
  for _ = 1, (frames or 400) // 5 do
    if pred(menuIdx()) then F.idle(20); return true end
    F.idle(5)
  end
  return pred(menuIdx())
end

local function onField()
  return F.ow() and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN and F.r32(S.sUsmMemory) == 0
end
local function backToField(tag)
  for _ = 1, 60 do
    if F.reportCrash(tag) then return false end
    if onField() and hasControl() then F.idle(20); if onField() then return true end end
    F.press("B", 2); F.idle(30)
  end
  F.shot(tag .. "_nofield")
  return false
end

local function openPokenav(tag)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_POKENAV) then F.L("  " .. tag .. ": no PokeNav icon"); return false end
  F.press("A", 2)
  -- The menu index is set before the opening slide ends, and input is ignored until it has.
  if not waitIdx(function(i) return MAIN[i] end, 600) then return false end
  F.idle(90)
  return true
end

local function backToMain(tag)
  for _ = 1, 12 do
    if MAIN[menuIdx()] then F.idle(30); return true end
    F.press("B", 2); F.idle(70)
  end
  F.shot(tag .. "_nomain")
  return MAIN[menuIdx()] == true
end

-- Play inside the feature a little, with real input.
local function playFeature(f, tag)
  if f.tag == "map" then
    F.press("A", 2); F.idle(120)      -- zoom in
    F.press("Right", 2); F.idle(30)
    F.shot(tag .. "_zoomed")
    F.press("B", 2); F.idle(90)       -- zoom out
  elseif f.tag == "condition" then
    -- Each screen takes its input only once its slide-in ends, a while after the index is set.
    F.check(tag .. ": CONDITION opens its menu", waitType(MENU_TYPE_CONDITION), "type " .. menuType())
    F.idle(30)
    F.press("A", 2)                   -- PARTY
    F.check(tag .. ": PARTY opens the condition graph", waitIdx(function(i) return i == 7 end, 400),
      "menu " .. menuIdx())
    F.idle(90)
    F.press("Down", 2); F.idle(60)
    F.shot(tag .. "_graph")
    F.press("B", 2)
    waitIdx(function(i) return i == IDX_CONDITION_MENU end, 400); F.idle(90)
    F.press("Down", 2); F.idle(20)
    F.press("A", 2)                   -- SEARCH
    F.check(tag .. ": SEARCH opens the search menu", waitType(MENU_TYPE_CONDITION_SEARCH), "type " .. menuType())
    F.idle(30)
    F.press("B", 2)
    waitType(MENU_TYPE_CONDITION); F.idle(30)
    -- The condition menu and the main menu share an index: one B, not backToMain's B-until-main.
    F.press("B", 2)
    for _ = 1, 80 do if menuType() < MENU_TYPE_CONDITION then break end F.idle(5) end
    F.idle(60)
  elseif f.tag == "matchcall" then
    F.press("A", 2); F.idle(60)       -- contact's CALL/CHECK/CANCEL menu
    F.shot(tag .. "_contact")
    F.press("B", 2); F.idle(60)
  elseif f.tag == "ribbons" then
    F.idle(90)
    F.press("A", 2)                   -- the ribbon summary of the first Pokemon
    F.check(tag .. ": A opens the ribbon summary", waitIdx(function(i) return i == 13 end, 400),
      "menu " .. menuIdx())
    F.shot(tag .. "_summary")
  end
end

local function exitCase(stop, f, viaSwitchOff)
  local tag = string.format("%s_%s_%s", stop.tag, f.tag, viaSwitchOff and "off" or "b")
  local heap0, spr0 = heap(), liveSprites()
  if not F.check(tag .. ": the PokeNav opens", openPokenav(tag)) then backToField(tag); return end
  for _ = 1, f.row do F.press("Down", 2); F.idle(20) end
  F.press("A", 2)
  if f.idx and not F.check(tag .. ": the row opens its feature", waitIdx(function(i) return i == f.idx end, 600),
    "menu " .. menuIdx()) then
    backToMain(tag)
  else
    playFeature(f, tag)
    F.check(tag .. ": B backs out to the main menu", f.own and menuType() < MENU_TYPE_CONDITION or backToMain(tag), "menu " .. menuIdx())
  end
  if viaSwitchOff then
    for _ = f.row + 1, SWITCH_OFF_ROW do F.press("Down", 2); F.idle(20) end
  end
  F.shot(tag .. "_leaving")
  F.press(viaSwitchOff and "A" or "B", 2)
  -- Mash the shutdown fade and whatever comes after it.
  local frames = 10 + rnd(70)
  for _ = 1, frames do
    if rnd(3) == 0 then joypad.set({ [MASH_KEYS[rnd(#MASH_KEYS) + 1]] = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  joypad.set({})
  F.check(tag .. ": the field comes back with control", backToField(tag))
  F.check(tag .. ": the PokeNav's resources are freed", nav() == 0, string.format("%08X", nav()))
  F.check(tag .. ": the heap is as before the PokeNav opened", heap() == heap0,
    string.format("%d -> %d", heap0, heap()))
  F.check(tag .. ": the live sprite count is as before", liveSprites() == spr0,
    string.format("%d -> %d", spr0, liveSprites()))
  F.shot(tag .. "_field")
  -- The next screen opened must draw and close cleanly.
  F.press("Start", 2); F.idle(60)
  if F.selectStartIcon(USM_ICO_BAG) then
    F.press("A", 2)
    local opened = false
    for _ = 1, 200 do
      if F.cb2() == (S.CB2_BagMenuRun & ~1) and F.taskLive(S.Task_BagMenu_HandleInput) then opened = true; break end
      F.idle(2)
    end
    F.check(tag .. ": the Bag opens after the PokeNav", opened)
    F.idle(30)
    F.shot(tag .. "_bag")
  else
    F.check(tag .. ": the Start menu offers the Bag after the PokeNav", false)
  end
  F.check(tag .. ": the Bag closes back to the field", backToField(tag .. "_bag"))
  F.check(tag .. ": the field is walkable", F.ensureFree())
  F.check(tag .. ": no crash screen", not F.crashScreen())
end

F.run(function()
  if not F.check("boots to the hub", F.boot(HUB)) then F.finish(); return end
  for _, id in ipairs({ FLAG_OPENED_START_MENU, FLAG_SYS_POKEMON_GET, FLAG_SYS_POKENAV_GET,
                        FLAG_ENABLE_MOM_MATCH_CALL, FLAG_ADDED_MATCH_CALL_TO_POKENAV, FLAG_SYS_RIBBON_GET }) do
    setFlag(id)
  end
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, F.r8(F.sb2() + S.SaveBlock2.introDoneBits) | 7)
  createMon(SPECIES_ZIGZAGOON, 30)
  createMon(SPECIES_TAILLOW, 30)
  giveRibbon(S.gParties)
  for _ = 1, 10 do if F.ensureFree() then break end F.press("B", 3); F.idle(30) end

  for _, stop in ipairs(STOPS) do
    local w = stop.warp
    F.L("== " .. stop.tag)
    if F.check(stop.tag .. ": warped in", F.warpTo(w[1], w[2], w[3], w[4], w[5], w[6], 0, 0, 0,
        stop.grp, stop.map, stop.tag)) then
      backToField(stop.tag .. "_arrive")
      F.ensureFree()
      for i, f in ipairs(FEATURES) do exitCase(stop, f, (i % 2) == 0) end
    end
  end

  -- A soft reset held in the middle of the shutdown fade, then Continue from a save made here
  -- through the Start menu.
  F.L("== reset")
  F.w16(S.gSaveAttemptStatus, 0xFFFF)
  F.press("Start", 2); F.idle(60)
  if F.check("reset: the Start menu offers SAVE", F.selectStartIcon(USM_ICO_SAVE)) then
    for i = 1, 3000 do
      if F.r16(S.gSaveAttemptStatus) ~= 0xFFFF then break end
      if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
      emu.frameadvance()
    end
    joypad.set({})
  end
  F.check("reset: the game saved", F.r16(S.gSaveAttemptStatus) == 1, tostring(F.r16(S.gSaveAttemptStatus)))
  backToField("reset_saved")
  local savedGrp, savedMap = F.grp(), F.mapn()
  if F.check("reset: the PokeNav opens", openPokenav("reset")) then
    F.press("B", 2)
    F.idle(2 + rnd(10))
    local before = F.cb2()
    for held = 1, 600 do
      joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance()
      if held >= 10 and F.cb2() ~= before then break end
    end
    joypad.set({})
    F.idle(120)
    F.check("reset: Continue after a reset mid-fade", F.boot(nil, true))
    F.check("reset: Continue lands where the game was saved", F.grp() == savedGrp and F.mapn() == savedMap,
      string.format("%d/%d, saved on %d/%d", F.grp(), F.mapn(), savedGrp, savedMap))
    F.check("reset: the field is walkable after Continue", F.ensureFree())
  end
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
