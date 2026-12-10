-- The PokeNav's two Pokemon lists, RIBBONS and a CONDITION search, must show each row's own
-- Pokemon. Both lists are arrays of 4-byte PokenavMonListItem, but each handed the list widget
-- sizeof(struct PokenavListItem) as the row stride. That union also holds PokenavMatchCallEntry,
-- which grew to 8 bytes when MAPSEC was widened to u16, so row n drew entry 2n: the second row
-- showed the third Pokemon, the rows after half the list were blank "Lv0" lines, and A on a row
-- opened the Pokemon the row should have named, not the one it showed.
--
-- Setup gives the party Pikachu, Bulbasaur, Charmander and Squirtle with 1, 4, 2 and 3 ribbons
-- and Cool 10, 40, 20 and 30, so both lists sort them Bulbasaur, Squirtle, Charmander, Pikachu.
-- Opening the PokeNav, RIBBONS, CONDITION > SEARCH > COOL and choosing a row are real input in
-- Slateport City. On each list the suite reads the screen: each of the four rows' 60 px name
-- field must show exactly its Pokemon's name in the ROM's font (glyphtext.lua), the first row
-- giving the list's text origin; then Down and A on the second row must open the ribbon summary
-- or the condition graph with Squirtle's name drawn on it.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PokenavMonListRows.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "PokenavMonListRows")
local G = require("glyphtext").new(F, S)

local HUB = 100
local CONTEXT_RUNNING = 0
local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKENAV_GET, FLAG_OPENED_START_MENU = 0x948, 0x94A, 0xDC7
local FLAG_ENABLE_MOM_MATCH_CALL, FLAG_ADDED_MATCH_CALL_TO_POKENAV = 0xD8, 0x130
local FLAG_SYS_RIBBON_GET = 0x948 + 0x3B
local USM_ICO_POKENAV = 3
-- PokenavMenuCallbacks indices (gPokenavResources->currentMenuIndex)
local MAIN = { [0] = true, [1] = true, [4] = true, [5] = true }
local IDX_SEARCH_RESULTS, IDX_GRAPH_SEARCH, IDX_RIBBONS, IDX_RIBBON_SUMMARY = 8, 9, 12, 13
local MENU_TYPE_CONDITION, MENU_TYPE_CONDITION_SEARCH = 3, 4
local ROW_STEP, NAME_W, NAME_H = 16, 60, 12

-- Party order, with the ribbons (Champion, Winning, Victory, Artist, first n) and Cool each gets.
local PARTY = {
  { species = 25, name = "Pikachu", ribbons = 1, cool = 10 },
  { species = 1, name = "Bulbasaur", ribbons = 4, cool = 40 },
  { species = 4, name = "Charmander", ribbons = 2, cool = 20 },
  { species = 7, name = "Squirtle", ribbons = 3, cool = 30 },
}
local ROWS = { "Bulbasaur", "Squirtle", "Charmander", "Pikachu" }

local function setFlag(id)
  local a = F.sb1() + S.SaveBlock1.flags + id // 8
  F.w8(a, F.r8(a) | (1 << (id % 8)))
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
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
  le16(b, 33); le16(b, 0); le16(b, 0); le16(b, 0)
  b[#b + 1] = 0x02
  runScript(b)
end
-- Rewrites one byte of a substruct (2: EVs and condition, 3: misc) or, with mask, one word, then
-- re-encrypts it and recomputes the checksum.
local function editSubstruct(mon, sub, off, fn)
  local pid = F.r32(mon)
  local key = pid ~ F.r32(mon + 4)
  local idx = F.r8(S.sSubstructOffsets + sub * 24 + pid % 24)
  local word = mon + 32 + idx * 12 + (off & ~3)
  F.w32(word, fn(F.r32(word) ~ key, (off & 3) * 8) ~ key)
  local sum = 0
  for o = 32, 76, 4 do
    local w = F.r32(mon + o) ~ key
    sum = sum + (w & 0xFFFF) + (w >> 16)
  end
  F.w16(mon + 28, sum & 0xFFFF)
end
local RIBBONS_WORD, COOL_BYTE, CHAMPION_BIT = 8, 6, 15
local function setRibbons(mon, n)
  editSubstruct(mon, 3, RIBBONS_WORD, function(v) return v | (((1 << n) - 1) << CHAMPION_BIT) end)
end
local function setCool(mon, value)
  editSubstruct(mon, 2, COOL_BYTE, function(v, sh) return (v & ~(0xFF << sh)) | (value << sh) end)
end

local function nav() return F.r32(S.gPokenavResources) end
local function inEwram(p) return p >= 0x02000000 and p < 0x02040000 end
local function menuIdx() local p = nav(); return inEwram(p) and F.r32(p + 4) or -1 end
local SUBSTRUCT_MAIN_MENU_HANDLER = 1
local function menuType()
  local p = nav(); if not inEwram(p) then return -1 end
  local h = F.r32(p + 16 + SUBSTRUCT_MAIN_MENU_HANDLER * 4)
  return inEwram(h) and F.r16(h) or -1
end
local function waitFor(pred, frames)
  for _ = 1, (frames or 400) // 5 do if pred() then F.idle(20); return true end F.idle(5) end
  return pred()
end
local function waitIdx(i, frames) return waitFor(function() return menuIdx() == i end, frames) end

local function openPokenav(tag)
  for _ = 1, 10 do if hasControl() then break end F.press("B", 2); F.idle(20) end
  local offered = false
  for _ = 1, 3 do
    F.press("Start", 2); F.idle(60)
    offered = F.selectStartIcon(USM_ICO_POKENAV)
    if offered then break end
    for _ = 1, 4 do F.press("B", 2); F.idle(30) end
  end
  if not F.check(tag .. ": the Start menu offers the PokeNav", offered) then return false end
  F.press("A", 2)
  -- The menu index is set before the opening slide ends, and input is ignored until it has.
  local ok = waitFor(function() return MAIN[menuIdx()] end, 600)
  F.idle(90)
  return F.check(tag .. ": the PokeNav opens", ok, "menu " .. menuIdx())
end
local function closePokenav()
  for _ = 1, 40 do
    if hasControl() and nav() == 0 then F.idle(20); return true end
    F.press("B", 2); F.idle(40)
  end
  return false
end

-- The screen's pixels in a box, read once.
local function grab(x0, y0, x1, y1)
  local img, px = client.screenshotImage(), {}
  for y = y0, y1 do
    for x = x0, x1 do px[y * 256 + x] = img:getPixel(x, y) & 0xFFFFFF end
  end
  return px
end
-- True when the w x h box at (ox, oy) shows exactly `text` rendered from its top-left.
local function shows(px, ox, oy, w, h, buf)
  local colour = {}
  for y = 0, h - 1 do
    for x = 0, w - 1 do
      local code, c = buf[y * w + x], px[(oy + y) * 256 + ox + x]
      if c == nil then return false end
      colour[code] = colour[code] or c
      if colour[code] ~= c then return false end
    end
  end
  return colour[1] ~= nil and colour[1] ~= colour[0]
end
-- The top-left of a w x h box in x0..x1, y0..y1 that shows `text`, or nil.
local function find(px, text, x0, x1, y0, y1, w)
  w = w or G.width("normal", text)
  local buf = G.render(w, NAME_H, { { font = "normal", x = 0, y = 0, text = text } })
  for oy = y0, y1 do
    for ox = x0, x1 do
      if shows(px, ox, oy, w, NAME_H, buf) then return ox, oy end
    end
  end
  return nil
end

-- Each row's name field, from the first row's text origin; returns how many rows read right.
local function checkRows(tag)
  local px = grab(96, 0, 239, 159)
  local ox, oy = find(px, ROWS[1], 100, 124, 4, 22, NAME_W)
  if not F.check(tag .. ": the first row reads " .. ROWS[1], ox ~= nil) then return end
  F.L(string.format("  %s: first row's text at (%d,%d)", tag, ox, oy))
  for r = 2, #ROWS do
    local y = oy + (r - 1) * ROW_STEP
    local buf = G.render(NAME_W, NAME_H, { { font = "normal", x = 0, y = 0, text = ROWS[r] } })
    local got
    for _, other in ipairs(ROWS) do
      local b = G.render(NAME_W, NAME_H, { { font = "normal", x = 0, y = 0, text = other } })
      if shows(px, ox, y, NAME_W, NAME_H, b) then got = other end
    end
    F.check(string.format("%s: row %d reads %s", tag, r, ROWS[r]), shows(px, ox, y, NAME_W, NAME_H, buf),
      "it reads " .. (got or "none of the four names"))
  end
end
-- Down to the second row and A: the screen it opens names that row's Pokemon.
local function checkOpened(tag, idx, what)
  F.press("Down", 2); F.idle(60)
  F.press("A", 2)
  local opened = waitIdx(idx, 600)
  F.idle(120)
  F.shot(tag .. "_row2")
  if not F.check(tag .. ": A on the second row opens the " .. what, opened, "menu " .. menuIdx()) then return end
  local px = grab(0, 0, 239, 63)
  F.check(string.format("%s: the %s shows %s, the second row's name", tag, what, ROWS[2]),
    find(px, ROWS[2], 60, 200, 0, 40) ~= nil,
    find(px, ROWS[3], 60, 200, 0, 40) and ("it shows " .. ROWS[3]) or "the name is not on the screen")
end

F.run(function()
  if not F.check("boots to the hub", F.boot(HUB)) then F.finish(); return end
  for _, id in ipairs({ FLAG_OPENED_START_MENU, FLAG_SYS_POKEMON_GET, FLAG_SYS_POKENAV_GET,
                        FLAG_ENABLE_MOM_MATCH_CALL, FLAG_ADDED_MATCH_CALL_TO_POKENAV, FLAG_SYS_RIBBON_GET }) do
    setFlag(id)
  end
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, F.r8(F.sb2() + S.SaveBlock2.introDoneBits) | 7)
  for i, m in ipairs(PARTY) do
    createMon(m.species, 30)
    local mon = S.gParties + (i - 1) * S.Pokemon.size
    setRibbons(mon, m.ribbons)
    setCool(mon, m.cool)
  end
  F.check("Slateport: warped in", F.warpTo(0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, "slateport"))
  closePokenav()
  F.ensureFree()

  -- RIBBONS, the fourth row of the main menu.
  if openPokenav("ribbons") then
    for _ = 1, 3 do F.press("Down", 2); F.idle(20) end
    F.press("A", 2)
    local opened = waitIdx(IDX_RIBBONS, 600)
    F.idle(120)
    F.shot("ribbons_list")
    if F.check("ribbons: RIBBONS opens the list", opened, "menu " .. menuIdx()) then
      checkRows("ribbons")
      checkOpened("ribbons", IDX_RIBBON_SUMMARY, "ribbon summary")
    end
  end
  F.check("ribbons: the PokeNav closes to the field", closePokenav())

  -- CONDITION > SEARCH > COOL.
  if openPokenav("search") then
    F.press("Down", 2); F.idle(20)
    F.press("A", 2)
    F.check("search: CONDITION opens its menu", waitFor(function() return menuType() == MENU_TYPE_CONDITION end))
    F.idle(30)
    F.press("Down", 2); F.idle(20)
    F.press("A", 2)
    F.check("search: SEARCH opens the categories", waitFor(function() return menuType() == MENU_TYPE_CONDITION_SEARCH end))
    F.idle(30)
    F.press("A", 2)
    local opened = waitIdx(IDX_SEARCH_RESULTS, 600)
    F.idle(120)
    F.shot("search_cool")
    if F.check("search: COOL opens the results", opened, "menu " .. menuIdx()) then
      checkRows("search")
      checkOpened("search", IDX_GRAPH_SEARCH, "condition graph")
    end
  end
  F.check("search: the PokeNav closes to the field", closePokenav())
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
