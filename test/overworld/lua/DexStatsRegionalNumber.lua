-- The Pokedex STATS page must print an entry's number with the same digits as the list and the
-- INFO page. In REGION DEX mode the list (CreateMonDexNum) and the INFO page (PrintMonInfo) print
-- the regional number with three digits ("No001 Chikorita") and the NATIONAL mode number with four
-- ("No0152"). PrintStatsScreen_NameGender printed the regional number with four digits, so one
-- entry read "No001" on INFO and "No0001" one page to the right, in every region.
--
-- Setup only warps, grants the Pokedex and the National Dex, writes the seen and caught flags and
-- picks the saved dex mode (the mode the Pokedex opens in; the player picks it with SHIFT). The
-- Pokedex, the list row, INFO, AREA and STATS are opened with real input, and the number is read
-- from the page's own window buffer: the columns of the number's line that hold the text colour
-- are split at the columns that hold none, so N, o and each digit are one run. NATIONAL mode is the control for each
-- page, region and species: it must read four digits, which proves the split does not merge two
-- glyphs, and REGION DEX must read three on both pages.
--   kanto  Pallet Town: Bulbasaur, Kanto #001, National #0001.
--   johto  Cherrygrove City: Chikorita, Johto #001, National #0152.
--   hoenn  Slateport City: Treecko, Hoenn #001, National #0252.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/DexStatsRegionalNumber.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "DexStatsRegionalNumber")

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local FLAG_SYS_POKEDEX_GET = 0x949
local USM_ICO_POKEDEX = 0
local NATIONAL_DEX_COUNT = 1025
local ITEM = 8
local COUNT_AT = (NATIONAL_DEX_COUNT + 1) * ITEM
local SEL_AT = COUNT_AT + 2
local MODE_AT = COUNT_AT + 6
local DEX_MODE_REGION, DEX_MODE_NATIONAL = 0, 1
local POKEDEX_MODE = 0x19 -- SaveBlock2 pokedex.mode
local WINDOW_STRIDE, WINDOWS_MAX = 12, 32

local REGIONS = {
  { tag = "kanto", warp = { 0, 3, 7, 0, 0, 0, 0, 0, 0, 37, 0 }, national = 1 },
  { tag = "johto", warp = { 0, 7, 5, 0, 0, 1, 0, 0, 0, 75, 1 }, national = 152 },
  { tag = "hoenn", warp = { 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 }, national = 252 },
}

-- The two windows and the number's line in each. INFO: sInfoScreen_WindowTemplates[WIN_INFO]
-- (bg 2, 32x20, base block 1), "No" plus digits at (123, 17) in FONT_NORMAL. STATS:
-- sStatsScreen_WindowTemplates[WIN_STATS_NAME_GENDER] (bg 2 at (0,2), 12x4, base block 101), the
-- number at (38, 10) in FONT_SMALL. Each band stops before the next text on the page.
local PAGES = {
  info  = { bg = 2, left = 0, top = 0, w = 32, h = 20, base = 1,   x0 = 123, x1 = 156, y0 = 18, y1 = 29, fg = 1 },
  stats = { bg = 2, left = 0, top = 2, w = 12, h = 4,  base = 101, x0 = 38,  x1 = 92,  y0 = 14, y1 = 21, fg = 15 },
}

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function runScript(bytes)
  local buf = S.gStringVar4 + 960
  for i, b in ipairs(bytes) do F.w8(buf + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0); F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, buf)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function enableNationalDex()
  local fn = S.EnableNationalPokedex | 1
  runScript({ 0x23, fn & 0xFF, (fn >> 8) & 0xFF, (fn >> 16) & 0xFF, fn >> 24, 0x02 })
  F.idle(60)
end
local function flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + id // 8, 1 << (id % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function setBit(base, n)
  local a = F.sb1() + base + (n - 1) // 8
  F.w8(a, F.r8(a) | (1 << ((n - 1) % 8)))
end
local function awaitControl()
  for _ = 1, 80 do
    if hasControl() then F.idle(10); return true end
    F.press("B", 2); F.idle(30)
  end
  return false
end
local function await(fn, frames)
  for _ = 1, (frames or 400) do
    if F.taskLive(fn) then return true end
    F.idle(1)
  end
  return false
end
local function inDex() return F.cb2() == (S.CB2_Pokedex & ~1) end
local function view() return F.r32(S.sPokedexView) end
local function sel() return F.r16(view() + SEL_AT) end
local function rowNum(i) return F.r16(view() + i * ITEM) end

local function openDex()
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_POKEDEX) then return false end
  F.press("A", 2)
  local ok = await(S.Task_HandlePokedexInput, 600)
  F.idle(90)
  return ok
end
local function closeDex()
  for _ = 1, 14 do
    if not inDex() then break end
    F.press("B", 2); F.idle(90)
  end
  return awaitControl()
end
-- Real D-pad: Right and Left jump seven rows, Up and Down one.
local function cursorTo(dexNum)
  local idx
  for i = 0, F.r16(view() + COUNT_AT) - 1 do if rowNum(i) == dexNum then idx = i; break end end
  if not idx then return false end
  for _ = 1, 400 do
    local s = sel()
    if s == idx then break end
    if idx - s >= 7 then F.press("Right", 2); F.idle(12)
    elseif s - idx >= 7 then F.press("Left", 2); F.idle(12)
    elseif idx > s then F.press("Down", 2); F.idle(14)
    else F.press("Up", 2); F.idle(14) end
  end
  F.idle(40)
  return sel() == idx
end

-- The page's window buffer, found by its template; nil while the page is not up.
local function windowData(p)
  for i = 0, WINDOWS_MAX - 1 do
    local w = S.gWindows + i * WINDOW_STRIDE
    if F.r8(w) == p.bg and F.r8(w + 1) == p.left and F.r8(w + 2) == p.top and F.r8(w + 3) == p.w
      and F.r8(w + 4) == p.h and F.r16(w + 6) == p.base then
      local data = F.r32(w + 8)
      if data ~= 0 then return data end
    end
  end
  return nil
end
-- Digits on the number's line: columns holding the text colour (not its shadow) split at the
-- columns that hold none. "No" is two runs, N and o, in both fonts.
local function numberRuns(p)
  local data = windowData(p)
  if not data then return nil end
  local runs, inRun, rows = 0, false, {}
  for y = p.y0, p.y1 do rows[#rows + 1] = {} end
  for x = p.x0, p.x1 do
    local lit = false
    for y = p.y0, p.y1 do
      local tile = (x // 8) + (y // 8) * p.w
      local b = F.r8(data + tile * 32 + (y % 8) * 4 + (x % 8) // 2)
      local px = (x % 2 == 0) and (b & 0xF) or (b >> 4)
      rows[y - p.y0 + 1][#rows[y - p.y0 + 1] + 1] = px == 0 and "." or string.format("%X", px)
      if px == p.fg then lit = true end
    end
    if lit and not inRun then runs = runs + 1 end
    inRun = lit
  end
  for i, r in ipairs(rows) do rows[i] = table.concat(r) end
  return runs - 2, rows
end

-- Open the row under the cursor, read INFO, step to STATS through AREA, read it, back out.
local function readPages(tag)
  local got = {}
  F.press("A", 2)
  if not F.check(tag .. ": INFO opens", await(S.Task_HandleInfoScreenInput, 600)) then return got end
  F.idle(30)
  got.info = numberRuns(PAGES.info)
  F.shot(tag .. "_info")
  F.press("Right", 2)
  F.check(tag .. ": AREA opens", await(S.Task_WaitForAreaScreenInput, 600))
  local stats = false
  for _ = 1, 8 do
    F.idle(40)
    F.press("Right", 2)
    stats = await(S.Task_HandleStatsScreenInput, 120)
    if stats then break end
  end
  if F.check(tag .. ": STATS opens", stats) then
    F.idle(40)
    local rows
    got.stats, rows = numberRuns(PAGES.stats)
    F.shot(tag .. "_stats")
    for _, r in ipairs(rows or {}) do F.L("    " .. r) end
  end
  for _ = 1, 10 do
    if F.taskLive(S.Task_HandlePokedexInput) then break end
    F.press("B", 2); F.idle(80)
  end
  F.idle(30)
  return got
end

local function region(r)
  F.L("== " .. r.tag)
  local w = r.warp
  if not F.check(r.tag .. ": warped in", F.warpTo(w[1], w[2], w[3], w[4], w[5], w[6], w[7], w[8], w[9], w[10], w[11], r.tag)) then return end
  F.check(r.tag .. ": control after the warp", awaitControl())
  local read = {}
  for _, mode in ipairs({ DEX_MODE_REGION, DEX_MODE_NATIONAL }) do
    local mtag = r.tag .. (mode == DEX_MODE_REGION and "_region" or "_national")
    F.w8(F.sb2() + POKEDEX_MODE, mode)
    if F.check(mtag .. ": the Pokedex opens", openDex()) then
      F.check(mtag .. ": the list is in the saved mode", F.r16(view() + MODE_AT) == mode, tostring(F.r16(view() + MODE_AT)))
      if F.check(mtag .. ": the cursor reaches the entry", cursorTo(r.national)) then
        read[mode] = readPages(mtag)
      end
      F.check(mtag .. ": control returns", closeDex())
    end
  end
  local reg, nat = read[DEX_MODE_REGION] or {}, read[DEX_MODE_NATIONAL] or {}
  F.L(string.format("  %s digits: INFO region=%s national=%s, STATS region=%s national=%s", r.tag,
    tostring(reg.info), tostring(nat.info), tostring(reg.stats), tostring(nat.stats)))
  F.check(r.tag .. ": control, NATIONAL INFO reads four digits", nat.info == 4, tostring(nat.info))
  F.check(r.tag .. ": control, NATIONAL STATS reads four digits", nat.stats == 4, tostring(nat.stats))
  F.check(r.tag .. ": REGION DEX INFO reads three digits", reg.info == 3, tostring(reg.info))
  F.check(r.tag .. ": REGION DEX STATS reads three digits, as INFO does", reg.stats == 3, tostring(reg.stats))
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  flag(FLAG_SYS_POKEDEX_GET, true)
  for _, r in ipairs(REGIONS) do
    for n = r.national, r.national + 2 do
      setBit(S.SaveBlock1.dexSeen, n); setBit(S.SaveBlock1.dexCaught, n)
    end
  end
  enableNationalDex()
  for _, r in ipairs(REGIONS) do region(r) end
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
