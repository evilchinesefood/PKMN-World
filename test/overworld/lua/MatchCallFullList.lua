-- The Match Call list with every contact the game can register, opened in Johto.
--
-- LoopedTask_BuildMatchCallList (src/pokenav_match_call_list.c) fills matchCallEntries[99] with the
-- enabled special headers (Mr. Stone to Wallace, and since #989 Joey, Wade and Liz) and then every
-- registered Hoenn rematch entry that no header owns. With one rival per gender that is 24 + 64 = 88
-- rows, the most any save can hold. No suite had opened a list that long, scrolled it to both ends,
-- or called and checked its last rows.
--
-- Setup sets the flags a finished Hoenn game and the three Johto contacts leave (the PokeNav, the
-- contact menu, every header's enable flag, every Hoenn registered-trainer flag) and warps to Violet
-- City. Opening the list, scrolling, paging, Call, Check and the seeded mash are real input.
-- Oracle: 88 rows built and 88 rows in the list window, every row a distinct valid header or
-- rematch id in build order, the cursor reaches row 87 and stops there, a call to the last row, a
-- middle row and Joey prints that contact's own message, the Check page opens and closes, and after a
-- seeded mash the player is back on a walkable field with every flag unchanged and no crash screen.
-- The list has no delete: its options are Call, Check and Cancel.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/MatchCallFullList.lua <rom>
--   PW_MCF_SEED=<n> reseeds the mash.

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "MatchCallFullList")

local HUB = 100
local VIOLET, VIOLET_CENTER_DOOR = { 75, 6 }, 2
local CONTEXT_RUNNING = 0
local FLAG_SYS_POKENAV_GET, FLAG_HAS_MATCH_CALL, FLAG_ADDED_MATCH_CALL_TO_POKENAV = 0x94A, 0x12F, 0x130
local TRAINER_REGISTERED_FLAGS_START = 0x15C
local REMATCH_WALLY_VR, REMATCH_KANTO_START = 64, 78
local FLAG_JOHTO_BASE = 0x6000
-- Mr Stone, Birch, rival, Wally, Norman, Mom, Steven, Scott, the seven Hoenn leaders' enables.
local HEADER_FLAGS = { 0xBC, 0x119, 0xFD, 0xD6, 0x132, 0xD8, 0x131, 0xD7, 0x1D3, 0x1D4, 0x1D5, 0x1D6, 0x1D7, 0x1D8, 0x1D9,
  FLAG_JOHTO_BASE + 0xF0, -- Baoba
  25188, 25189, 25190 }   -- Joey, Wade, Liz
local MC_HEADER_COUNT, MC_HEADER_JOEY = 25, 22
local EXPECTED_ROWS = 24 + (REMATCH_WALLY_VR - 0)
local USM_ICO_POKENAV = 3
local SUBSTRUCT_MATCH_CALL_MAIN, SUBSTRUCT_LIST = 5, 17
local MC = { numRegistered = 10, numSpecial = 12, initFinished = 16, callback = 24, entries = 28 }
local WS = 2184 -- struct PokenavList.windowState
local seed = tonumber(os.getenv("PW_MCF_SEED") or "") or 8801

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function flagAddr(id)
  if id >= FLAG_JOHTO_BASE then return F.sb3() + S.SaveBlock3.johtoFlags + (id - FLAG_JOHTO_BASE) // 8, id % 8 end
  return F.sb1() + S.SaveBlock1.flags + id // 8, id % 8
end
local function flagGet(id) local a, b = flagAddr(id); return (F.r8(a) >> b) & 1 == 1 end
local function flagSet(id) local a, b = flagAddr(id); F.w8(a, F.r8(a) | (1 << b)) end
local function allFlags()
  local t = {}
  for _, f in ipairs(HEADER_FLAGS) do t[#t + 1] = flagGet(f) and "1" or "0" end
  for i = 0, REMATCH_KANTO_START - 1 do t[#t + 1] = flagGet(TRAINER_REGISTERED_FLAGS_START + i) and "1" or "0" end
  return table.concat(t)
end
local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function warp(m, w, tag)
  local gh, gt, go = d(m[1]); local mh, mt, mo = d(m[2]); local wh, wt, wo = d(w)
  return F.warpTo(gh, gt, go, mh, mt, mo, wh, wt, wo, m[1], m[2], tag)
end
local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  F.idle(20)
end
local function createMon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for _ = 1, 4 do le16(b, 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end

local function decode(addr, max)
  local out = {}
  for i = 0, (max or 300) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 or c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0xB8 then out[#out + 1] = ","
    elseif c == 0xF0 then out[#out + 1] = ":"
    else out[#out + 1] = "?" end
  end
  return table.concat(out)
end
local function substruct(i)
  local res = F.r32(S.gPokenavResources)
  if res < 0x02000000 or res >= 0x02040000 then return nil end
  local p = F.r32(res + 16 + i * 4)
  if p < 0x02000000 or p >= 0x02040000 then return nil end
  return p
end
local function listReady()
  local p = substruct(SUBSTRUCT_MATCH_CALL_MAIN)
  return p and F.r32(p + MC.initFinished) ~= 0 and (F.r32(p + MC.callback) & ~1) == (S.CB2_HandleMatchCallInput & ~1)
end
local function selected()
  local l = substruct(SUBSTRUCT_LIST)
  if not l then return -1, -1 end
  return F.r16(l + WS) + F.r16(l + WS + 6), F.r16(l + WS + 2)
end
local function entry(i)
  local p = substruct(SUBSTRUCT_MATCH_CALL_MAIN)
  local a = p + MC.entries + i * 8 -- bool8, u16 mapSec (MAPSEC widening), u16 headerId; apcs-gnu pads to 8
  return F.r8(a) ~= 0, F.r16(a + 4)
end

local function openMatchCall(tag)
  for _ = 1, 10 do if hasControl() then break end F.press("B", 2); F.idle(20) end
  local offered = false
  for _ = 1, 3 do
    F.press("Start", 2); F.idle(60)
    offered = F.selectStartIcon(USM_ICO_POKENAV)
    if offered then break end
    for _ = 1, 4 do F.press("B", 2); F.idle(30) end
  end
  if not F.check(tag .. ": the Start menu offers the PokeGear", offered) then return false end
  F.press("A", 2); F.idle(240)
  F.press("Down", 2); F.idle(20); F.press("Down", 2); F.idle(20)
  F.press("A", 2)
  for _ = 1, 600 do if listReady() then break end F.idle(1) end
  F.idle(60)
  return F.check(tag .. ": the Match Call list opened", listReady(), where())
end
local function cursorTo(row, tag)
  for _ = 1, 200 do
    local s = selected()
    if s == row then break end
    F.press(s < row and "Down" or "Up", 1); F.idle(12)
  end
  F.idle(30)
  local s = selected()
  return F.check(tag .. ": the cursor is on row " .. row, s == row, "selected=" .. s)
end
-- A, Call: the message the game prints, then back to the list.
local function call(tag)
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2); F.idle(30)
  F.press("A", 2)
  for t = 1, 900 do
    if F.r8(S.gStringVar4) ~= 0xFF then break end
    if t % 40 == 0 then F.press("A", 2) else F.idle(1) end
  end
  local text = decode(S.gStringVar4)
  F.idle(120)
  F.shot(tag .. "_call")
  for _ = 1, 40 do
    if listReady() then break end
    F.press("A", 2); F.idle(40)
  end
  F.L("  " .. tag .. " call: " .. text)
  F.check(tag .. ": the call returns to the list", listReady())
  return text
end
-- A, Check: the check page opens; B closes it.
local function checkPage(tag)
  F.press("A", 2); F.idle(30)
  F.press("Down", 2); F.idle(20)
  F.press("A", 2); F.idle(120)
  local p = substruct(SUBSTRUCT_MATCH_CALL_MAIN)
  local onPage = p and (F.r32(p + MC.callback) & ~1) ~= (S.CB2_HandleMatchCallInput & ~1)
  F.shot(tag .. "_check")
  F.press("Down", 2); F.idle(40)
  F.press("B", 2); F.idle(120)
  for _ = 1, 10 do if listReady() then break end F.press("B", 2); F.idle(40) end
  F.check(tag .. ": the Check page opened", onPage)
  F.check(tag .. ": B returns to the list", listReady())
end

local rng = seed
local function rand(n) rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF; return (rng >> 16) % n end
local MASH = { "A", "B", "Up", "Down", "Left", "Right", "L", "R", "Select", "Up", "Down" }

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  F.L("  seed=" .. seed)
  createMon(25, 30)
  for _, f in ipairs({ FLAG_SYS_POKENAV_GET, FLAG_HAS_MATCH_CALL, FLAG_ADDED_MATCH_CALL_TO_POKENAV }) do flagSet(f) end
  for _, f in ipairs(HEADER_FLAGS) do flagSet(f) end
  for i = 0, REMATCH_KANTO_START - 1 do flagSet(TRAINER_REGISTERED_FLAGS_START + i) end
  local flags0 = allFlags()
  if not F.check("warped to Violet City", warp(VIOLET, VIOLET_CENTER_DOOR, "violet"), where()) then F.finish(); return end
  F.dismiss(20)

  if not openMatchCall("full list") then F.finish(); return end
  local p = substruct(SUBSTRUCT_MATCH_CALL_MAIN)
  local n, nSpecial = F.r16(p + MC.numRegistered), 0
  local _, len = selected()
  F.shot("full_list_top")
  F.check("the list holds every contact the game can register", n == EXPECTED_ROWS, "numRegistered=" .. n)
  F.check("the list window shows every row", len == n, "listLength=" .. len)
  -- Header rows first, then rematch rows, each in ascending id order with no repeats.
  local okRows, last, why, inNormals = true, -1, "", false
  for i = 0, n - 1 do
    local special, id = entry(i)
    if special then nSpecial = nSpecial + 1 end
    if not special and not inNormals then inNormals = true; last = -1 end
    local valid = (special and not inNormals and id < MC_HEADER_COUNT) or (not special and id < REMATCH_WALLY_VR)
    if not valid or id <= last then okRows = false; why = string.format("row %d %s %d after %d", i, special and "header" or "rematch", id, last) end
    last = id
  end
  F.check("every row is a distinct valid contact in build order", okRows, why)
  F.check("24 special rows lead the list", nSpecial == 24, "special=" .. nSpecial)

  -- Scroll to the end and past it, page back and forth, and return to the top.
  for _ = 1, 100 do F.press("Down", 1); F.idle(7) end
  F.idle(60)
  F.shot("full_list_bottom")
  F.check("Down reaches the last row and stops there", selected() == n - 1, "selected=" .. selected())
  F.press("Right", 2); F.idle(60)
  F.check("paging down at the last row stays there", selected() == n - 1, "selected=" .. selected())
  F.press("Left", 2); F.idle(60)
  local paged = selected()
  F.check("paging up from the last row moves up", paged < n - 1 and paged >= 0, "selected=" .. paged)
  for _ = 1, 20 do F.press("Left", 2); F.idle(30) end
  F.check("paging up reaches the first row", selected() == 0, "selected=" .. selected())
  F.shot("full_list_paged_top")

  -- The last row, a middle row and Joey.
  local rows = { { n - 1, "last" }, { 44, "middle" } }
  for i = 0, nSpecial - 1 do
    local _, id = entry(i)
    if id == MC_HEADER_JOEY then rows[#rows + 1] = { i, "joey" } end
  end
  for _, r in ipairs(rows) do
    if cursorTo(r[1], r[2]) then
      local special, id = entry(r[1])
      local text = call(r[2])
      F.check(r[2] .. ": the call printed a message", #text > 10, text)
      if r[2] == "joey" then F.check("joey: Joey answers his own call", text:sub(1, 5) == "JOEY:", text) end
      F.check(r[2] .. ": the message ends inside the buffer", F.r8(S.gStringVar4 + #text) == 0xFF)
      checkPage(r[2])
      F.L(string.format("  %s row %d: %s id %d", r[2], r[1], special and "header" or "rematch", id))
    end
  end

  -- A seeded mash over the list, its options, calls and check pages.
  for i = 1, 1500 do
    if not listReady() and F.ow() then break end
    F.press(MASH[rand(#MASH) + 1], 1 + rand(2)); F.idle(rand(10))
    if i % 300 == 0 and F.reportCrash("mash") then break end
  end
  F.check("no crash screen after the mash", not F.reportCrash("mash end"))
  for _ = 1, 20 do if F.ow() then break end F.press("B", 2); F.idle(90) end
  for _ = 1, 10 do if hasControl() then break end F.press("B", 2); F.idle(20) end
  F.shot("after_mash")
  F.check("back on the field after the mash", F.ow() and hasControl(), where())
  F.check("the field is walkable", F.ensureFree(), where())
  F.check("still in Violet City", F.grp() == VIOLET[1] and F.mapn() == VIOLET[2], where())
  F.check("every contact is still registered", allFlags() == flags0)

  -- Reopen: the list is rebuilt with the same rows.
  if openMatchCall("reopened") then
    F.check("reopened: the same row count", F.r16(substruct(SUBSTRUCT_MATCH_CALL_MAIN) + MC.numRegistered) == n)
    for _ = 1, 20 do if F.ow() then break end F.press("B", 2); F.idle(90) end
    for _ = 1, 10 do if hasControl() then break end F.press("B", 2); F.idle(20) end
    F.check("reopened: back on the field", F.ow() and hasControl(), where())
  end
  F.check("no crash screen", not F.reportCrash("end"))
  F.finish()
end)
