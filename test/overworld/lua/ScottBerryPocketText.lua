-- Scott's "your pocket is full" line names the Bag pocket the way the Bag does (#1219).
--
-- Scott gives a Berry for the seven silver symbols (and again for the gold ones). When the Berry
-- fits, the game's own obtain message prints "put away the LANSAT BERRY in the BERRIES POCKET",
-- the pocket name out of gPocketNamesStringsTable. When it does not fit, Scott said "Your BERRY
-- POCKET seems to be stuffed." The Bag has no BERRY pocket; every other line that names it says
-- BERRIES POCKET. Emerald has the same slip against its own table.
--
-- The oracle is the game, not a hardcoded name: the suite plays the gift twice by real input and
-- requires the full-pocket line to name the pocket exactly as the put-away line of the same gift
-- does.
--   1. Seven silver symbols, the Berries pocket filled with 46 other Berries: talk to Scott. His
--      full-pocket line is read and shot.
--   2. The 46 Berries removed: talk again. The Lansat Berry fits, and the put-away line gives the
--      pocket's own name.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/ScottBerryPocketText.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "ScottBerryPocketText")

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local REGION_HOENN = 3
local FLAG_COLLECTED_ALL_SILVER_SYMBOLS, FLAG_SCOTT_GIVES_BATTLE_POINTS = 92, 465
local FLAG_SYS_SILVER = { 2476, 2478, 2480, 2482, 2484, 2486, 2488 }   -- Tower .. Pyramid
local ITEM_CHERI_BERRY, ITEM_LANSAT_BERRY, BERRY_SLOTS = 514, 572, 46
local SCOTTS_HOUSE, BELOW_SCOTT = { 26, 46 }, { 2, 4 }

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function setRegion(r)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, r)
  F.w32(S.gCurrentRegion, r)
end
local function flag(id, v)
  local a, bit = F.sb1() + S.SaveBlock1.flags + id // 8, 1 << (id % 8)
  F.w8(a, v and (F.r8(a) | bit) or (F.r8(a) & (~bit & 255)))
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end

-- The charmap's letter, digit and punctuation runs; any other byte (a control code) reads "~".
local function decode(addr, max)
  local out = {}
  for i = 0, (max or 500) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 or c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAC then out[#out + 1] = "?"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xAE then out[#out + 1] = "-"
    elseif c == 0xB8 then out[#out + 1] = ","
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0x1B then out[#out + 1] = "e"
    else out[#out + 1] = "~" end
  end
  return table.concat(out)
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(20)
end
-- Setup only: additem (0x44) or removeitem (0x45) for each Berry in turn, six to a script.
local function berries(op)
  local n, b = 0, {}
  for item = ITEM_CHERI_BERRY, ITEM_LANSAT_BERRY + 2 do
    if item ~= ITEM_LANSAT_BERRY and n < BERRY_SLOTS then
      b[#b + 1] = op; le16(b, item); le16(b, 1)
      n = n + 1
      if #b >= 30 then b[#b + 1] = 0x02; runScript(b); b = {} end
    end
  end
  if #b > 0 then b[#b + 1] = 0x02; runScript(b) end
  return n
end
local function warp(map, at, tag)
  local b = { 0x39, map[1], map[2], 0xFF }
  le16(b, at[1]); le16(b, at[2]); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 500 do
    F.idle(4)
    if F.reportCrash(tag) then return false end
    if F.grp() == map[1] and F.mapn() == map[2] and hasControl() then break end
  end
  F.idle(30)
  return F.check(tag .. ": arrived", F.grp() == map[1] and F.mapn() == map[2], where())
end

-- Face Scott, press A, and read every page until control returns. Returns each distinct text.
local function talkToScott(tag)
  F.press("Up", 2); F.idle(20)
  local seen, last = {}, nil
  F.press("A", 2)
  for i = 1, 40 do
    F.idle(40)
    local text = decode(S.gStringVar4, 400)
    if text ~= last then
      seen[#seen + 1] = text; last = text
      F.L(tag .. " text: " .. text)
      if text:find("POCKET", 1, true) then F.shot(tag .. "_pocket") end
    end
    if hasControl() then break end
    F.press("A", 2)
  end
  return seen
end
local function lineWith(texts, word)
  for _, t in ipairs(texts) do if t:find(word, 1, true) then return t end end
  return nil
end

F.run(function()
  if not F.check("boots to the hub", F.boot(100)) then F.finish(); return end
  instantText()
  setRegion(REGION_HOENN)
  flag(FLAG_SCOTT_GIVES_BATTLE_POINTS, true)
  flag(FLAG_COLLECTED_ALL_SILVER_SYMBOLS, false)
  for _, f in ipairs(FLAG_SYS_SILVER) do flag(f, true) end
  F.check("46 other Berries fill the pocket", berries(0x44) == BERRY_SLOTS)

  if warp(SCOTTS_HOUSE, BELOW_SCOTT, "full") then
    local full = lineWith(talkToScott("full"), "POCKET")
    F.check("full: Scott says the pocket is full", full ~= nil, tostring(full))
    berries(0x45)
    warp(SCOTTS_HOUSE, BELOW_SCOTT, "room")
    local put = lineWith(talkToScott("room"), "put away")
    local pocket = put and put:match("in the (.-) POCKET")
    F.check("room: the Lansat Berry is put away in a named pocket", pocket ~= nil, tostring(put))
    if full and pocket then
      F.check("full: the line names the pocket as the put-away line does (" .. pocket .. " POCKET)",
        full:find(pocket .. " POCKET", 1, true) ~= nil, full)
    end
  end

  F.check("no crash screen", not F.crashScreen(), F.crashScreen() or "")
  F.finish()
end)
