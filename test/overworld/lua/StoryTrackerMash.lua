-- The Story screen under a seeded mash, in four option sets.
--
-- Johto's GS Ball chain is under way (stage johto.gs-shrine from story-progress/stages.lua, set with
-- the game's own script commands), so Story has five detail pages and a destination map. For each
-- option set (text speed and window frame, written to the options as the Options menu stores them,
-- and the player's gender) Story is opened from the Start menu by real input and drawn once; then
-- A, B, the D-pad, L, R, Start and Select are mashed from a fixed seed through the overview, the
-- pages, the map and its fades. Whenever B lands the player back in the Start menu, the menu is
-- closed and Story opened again by real input.
-- Oracles: no crash screen; the first drawn page is the same in every option set (Story reads none
-- of them); after each round the player gets back to the field, the flags, vars, party and bag are
-- unchanged, the heap holds what it held before Story opened, and the player can walk.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/StoryTrackerMash.lua <rom.gba>
-- PW_MASH_SEED=<n> changes the seed (default 20).

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. here .. "../story-progress/?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "StoryTrackerMash")
local STAGES = require("stages")

local USM_ICO_QUESTS = 6
local OP_END, OP_SETVAR, OP_SETFLAG, OP_ADDITEM = 0x02, 0x16, 0x29, 0x44
local VAR_RENEWABLE_ITEM_STEP_COUNTER = 0xA064
local KEYS = { "A", "B", "Up", "Down", "Left", "Right", "L", "R", "Start", "Select" }
local SEED = tonumber(os.getenv("PW_MASH_SEED") or "20")

local function inStory() return (F.cb2() & ~1) == (S.CB2_Story & ~1) end

local function runScript(bytes)
  for i, v in ipairs(bytes) do F.w8(S.gStringVar4 + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, S.gStringVar4)
  F.w8(S.sGlobalScriptContextStatus, 0)
  for _ = 1, 120 do F.idle(1); if F.r8(S.sGlobalScriptContextStatus) == 2 then return true end end
  return false
end
local function setStage(id)
  for _, stage in ipairs(STAGES) do
    if stage.id == id then
      local t = {}
      local function cmd(op, ...) t[#t + 1] = op; for _, v in ipairs({ ... }) do t[#t + 1] = v & 0xFF; t[#t + 1] = v >> 8 end end
      for _, f in ipairs(stage.flags) do cmd(OP_SETFLAG, f) end
      for _, kv in ipairs(stage.vars) do cmd(OP_SETVAR, kv[1], kv[2]) end
      for _, i in ipairs(stage.items) do cmd(OP_ADDITEM, i, 1) end
      t[#t + 1] = OP_END
      local a = F.sb2() + S.SaveBlock2.introDoneBits
      F.w8(a, F.r8(a) | (stage.intro[1] ~= 0 and 1 or 0) | (stage.intro[2] ~= 0 and 2 or 0) | (stage.intro[3] ~= 0 and 4 or 0))
      return runScript(t)
    end
  end
  return false
end

local function heap()
  local p, total = S.gHeap, 0
  for _ = 1, 1024 do
    if F.r16(p + 2) ~= 0xa3a3 then return -1 end
    if F.r16(p) & 1 ~= 0 then total = total + (F.r32(p + 4) & 0x3ffff) end
    p = F.r32(p + 12); if p == S.gHeap then return total end
  end
  return -1
end
local function bytes(addr, n) local t = {}; for i = 0, n - 1 do t[#t + 1] = string.char(F.r8(addr + i)) end; return table.concat(t) end
-- Bag slots with their quantities decrypted: the field return re-keys the save blocks.
local function bag()
  local t, key = {}, F.r16(F.sb2() + S.SaveBlock2.encryptionKey)
  for p = 0, 4 do
    local ptr = F.r32(S.gBagPockets + p * S.BagPocket.stride)
    for i = 0, F.pocketCap(p) - 1 do
      t[#t + 1] = string.format("%d:%d,", F.r16(ptr + i * 4), F.r16(ptr + i * 4 + 2) ~ key)
    end
  end
  return table.concat(t)
end
-- Region vars without the renewable-item step counter, which the walk that proves control moves.
local function regionVars()
  local v = bytes(F.sb3() + S.SaveBlock3.regionVars, 768)
  local at = (VAR_RENEWABLE_ITEM_STEP_COUNTER - 0xA000) * 2
  return v:sub(1, at) .. v:sub(at + 3)
end
-- Flags, region vars, the Johto flag bank, the party and every bag slot.
local function snapshot()
  return bytes(F.sb1() + S.SaveBlock1.flags, 0x206) .. regionVars()
    .. bytes(F.sb3() + S.SaveBlock3.johtoFlags, 128) .. bytes(S.gParties, 600) .. bag()
end
local function bodyHash()
  local w = S.gWindows + 1 * S.Window.stride
  local data, n = F.r32(w + S.Window.tileData), F.r8(w + S.Window.width) * F.r8(w + S.Window.height) * 32
  local h = 0
  for i = 0, n - 1, 4 do h = (h * 31 + F.r32(data + i)) & 0xFFFFFFFF end
  return h
end

local function openStory()
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_QUESTS) then F.press("B", 2); F.idle(60); return false end
  F.press("A", 2); F.idle(100)
  return inStory()
end
-- B until the map, Story and the Start menu are all closed: four presses, each answered after
-- its fade. A press during a fade is dropped, so keep pressing for up to 900 frames.
local function backToField()
  local field = 0
  for _ = 1, 30 do
    F.press("B", 2); F.idle(28)
    if F.ow() and not inStory() then field = field + 1 else field = 0 end
    if field >= 3 then return F.dismiss(20) end
  end
  return false
end

local rng = SEED
local function rand(n) rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF; return (rng >> 16) % n end

local OPTIONS = {
  { tag = "male_instant_frame0", gender = 0, speed = 3, frame = 0 },
  { tag = "female_slow_frame7", gender = 1, speed = 0, frame = 7 },
  { tag = "male_mid_frame13", gender = 0, speed = 1, frame = 13 },
  { tag = "female_fast_frame19", gender = 1, speed = 2, frame = 19 },
}

F.run(function()
  if not F.check("boots to the hub", F.boot(100)) then F.finish(); return end
  F.check("GS Ball chain stage set", setStage("johto.gs-shrine"))
  -- The first Start press sets FLAG_OPENED_START_MENU; open and close once so it is in the baseline.
  F.check("Story opens and closes once", openStory() and backToField())
  local firstHash
  for _, o in ipairs(OPTIONS) do
    local a = F.sb2() + S.SaveBlock2.optionsU16
    F.w16(a, (F.r16(a) & ~0xFF) | o.speed | (o.frame << 3))
    F.w8(F.sb2() + S.SaveBlock2.playerGender, o.gender)
    local before, heapBefore = snapshot(), heap()
    if not F.check(o.tag .. ": Story opens", openStory()) then break end
    for _ = 1, (1 - F.r8(S.sStoryRegion)) % 3 do F.press("Down", 2); F.idle(40) end
    F.press("A", 2); F.idle(40)
    local h = bodyHash()
    firstHash = firstHash or h
    F.check(o.tag .. ": first page drawn as in every option set", h == firstHash, string.format("%08X vs %08X", h, firstHash))
    F.shot(o.tag .. "_page1")
    local reopened, crashed = 0, false
    for i = 1, 400 do
      F.press(KEYS[rand(#KEYS) + 1], 2); F.idle(rand(9))
      if i % 8 == 0 and F.reportCrash(o.tag .. "_" .. i) then crashed = true; break end
      if F.ow() and not inStory() then
        backToField(); reopened = reopened + 1
        if not openStory() then break end
      end
    end
    F.check(o.tag .. ": no crash screen", not crashed)
    F.L(string.format("  %s: Story reopened %d times during the mash", o.tag, reopened))
    local back = backToField()
    if not back then F.shot(o.tag .. "_not_back") end
    F.check(o.tag .. ": back on the field", back)
    local after = snapshot()
    local diff = {}
    for i = 1, #after do
      if after:byte(i) ~= before:byte(i) and #diff < 8 then
        diff[#diff + 1] = string.format("%d:%02X>%02X", i - 1, before:byte(i), after:byte(i))
      end
    end
    F.check(o.tag .. ": flags, vars, party and bag unchanged", #diff == 0, table.concat(diff, " "))
    F.check(o.tag .. ": heap as before Story opened", heap() == heapBefore, heap() .. " vs " .. heapBefore)
  end
  F.finish()
end)
