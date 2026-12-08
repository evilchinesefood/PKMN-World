-- The line the TOWN MAP prints before it opens must name the map page it opens. On the Orange Islands
-- it read "took a closer look at the KANTO region map." and then opened a map titled ORANGE IS. 1-3
-- (#1223: every screen names the island page with the islands' own name).
--
-- The player stands in Littleroot, Pallet, New Bark, One, Four and Six Island in turn and uses the
-- TOWN MAP from the Bag (Key Items > TOWN MAP > USE) with real input. The message box must show
-- exactly "<PLAYER> took a closer look at the" over "HOENN region map." (KANTO, JOHTO) or, on the three
-- island pages, "ORANGE ISLANDS map.", the islands' name in their own dialogue, drawn from the ROM's
-- font (glyphtext.lua). Then A opens the map on the page of the place. Each line and map is shot.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/TownMapLookCloserLine.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "TownMapLookCloserLine")
local G = require("glyphtext").new(F, S)

local SYSTEM_FLAGS, FLAG_OPENED_START_MENU = 0x948, 0xDC7
local VAR_FOUR_ISLAND = 0xA000 + 0x5F -- 1: past the rival's first scene on Four Island
local ITEM_TOWN_MAP, POCKET_KEY_ITEMS = 713, 4
local USM_ICO_BAG = 2
local CONTEXT_SHUTDOWN = 2
local RM_MAP_TYPE = 0x84 -- struct RegionMap
local WIN_MESSAGE = 0    -- the field message box
local ISLANDS = "ORANGE ISLANDS map."
local PLACES = {
  { tag = "littleroot", map = { 0, 9 },   type = 0, line2 = "HOENN region map." },
  { tag = "pallet",     map = { 37, 0 },  type = 1, line2 = "KANTO region map." },
  { tag = "newbark",    map = { 75, 0 },  type = 5, line2 = "JOHTO region map." },
  { tag = "one",        map = { 37, 12 }, type = 2, line2 = ISLANDS },
  { tag = "four",       map = { 37, 15 }, type = 3, line2 = ISLANDS },
  { tag = "six",        map = { 37, 18 }, type = 4, line2 = ISLANDS },
}

local function setFlag(n) local a = F.sb1() + S.SaveBlock1.flags + n // 8; F.w8(a, F.r8(a) | (1 << (n % 8))) end
local function var(id, value) F.w16(F.sb3() + S.SaveBlock3.regionVars + (id - 0xA000) * 2, value) end
-- Script bytes run from the tail of gStringVar4, which no message reaches.
local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0); F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  for _ = 1, 300 do F.idle(2); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then break end end
  F.idle(10)
end
local function rmap()
  local p = F.r32(S.sRegionMap)
  if p < 0x02000000 or p >= 0x02040000 then return nil end
  return p
end
local function backToField(tag)
  for _ = 1, 60 do
    if F.reportCrash(tag) then return false end
    if F.ow() and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then
      F.idle(20)
      if F.ow() then return F.ensureFree() end
    end
    F.press("B", 2); F.idle(30)
  end
  F.shot(tag .. "_nofield")
  return false
end

-- Opens the Bag on Key Items with the cursor on the TOWN MAP and picks USE.
local function useTownMap()
  local slot = F.keyItemSlot(ITEM_TOWN_MAP)
  F.press("Start", 2); F.idle(60)
  if not slot or not F.selectStartIcon(USM_ICO_BAG) then return false end
  F.press("A", 2); F.idle(120)
  for _ = 1, 6 do
    if F.r8(S.gBagPosition + 5) == POCKET_KEY_ITEMS then break end
    F.press("Left", 2); F.idle(40)
  end
  for _ = 1, 10 do F.press("Up", 2); F.idle(14) end
  for _ = 1, slot do F.press("Down", 2); F.idle(14) end
  F.press("A", 2); F.idle(50)
  F.press("A", 2)
  for _ = 1, 300 do
    F.idle(2)
    if F.ow() and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN then F.idle(90); return true end
  end
  return false
end

-- The message box shows exactly the two lines, in the normal font from the window's top left.
local function lineShown(pg)
  local w = S.gWindows + WIN_MESSAGE * S.Window.stride
  local ox, oy = F.r8(w + S.Window.tilemapLeft) * 8, F.r8(w + S.Window.tilemapTop) * 8
  local name, nameW = {}, 0
  for i = 0, 7 do
    local c = F.r8(F.sb2() + S.SaveBlock2.playerName + i)
    if c == 0xFF then break end
    name[#name + 1] = c
    nameW = nameW + F.r8(S.gFontNormalLatinGlyphWidths + c)
  end
  local line1 = " took a closer look at the"
  local width = math.max(nameW + G.width("normal", line1), G.width("normal", pg.line2))
  return G.matches(client.screenshotImage(), ox, oy, width, 32, {
    { font = "normal", x = 0, y = 1, codes = name },
    { font = "normal", x = nameW, y = 1, text = line1 },
    { font = "normal", x = 0, y = 17, text = pg.line2 },
  })
end

F.run(function()
  assert(F.boot(100), "boot")
  setFlag(FLAG_OPENED_START_MENU); setFlag(SYSTEM_FLAGS)
  local opt = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(opt, (F.r16(opt) & ~7) | 3) -- instant text
  var(VAR_FOUR_ISLAND, 1)
  for _ = 1, 10 do if F.ensureFree() then break end F.press("B", 3); F.idle(30) end
  local item = { 0x44 }; item[2] = ITEM_TOWN_MAP & 0xFF; item[3] = ITEM_TOWN_MAP >> 8; item[4] = 1; item[5] = 0; item[6] = 0x02
  runScript(item) -- giveitem ITEM_TOWN_MAP
  F.check("setup: the TOWN MAP is in the Bag", F.keyItemSlot(ITEM_TOWN_MAP) ~= nil)
  for _, pg in ipairs(PLACES) do
    local g, m = pg.map[1], pg.map[2]
    if F.check(pg.tag .. ": warped there", F.warpTo(g // 100, (g // 10) % 10, g % 10, m // 100, (m // 10) % 10, m % 10, 0, 0, 0, g, m, pg.tag)) then
      backToField(pg.tag .. "_arrive")
      if F.check(pg.tag .. ": the TOWN MAP is used from the Bag", useTownMap()) then
        F.shot(pg.tag .. "_line")
        local ok, why = lineShown(pg)
        F.check(string.format('%s: the line reads "took a closer look at the %s"', pg.tag, pg.line2), ok, why)
        F.press("A", 2)
        local opened = false
        for _ = 1, 200 do
          F.idle(2)
          if not F.ow() and rmap() then opened = true; break end
        end
        F.idle(90)
        F.shot(pg.tag .. "_map")
        local p = rmap()
        F.check(pg.tag .. ": A opens the TOWN MAP on the place's page", opened and p ~= nil and F.r8(p + RM_MAP_TYPE) == pg.type)
      end
      F.check(pg.tag .. ": back on the field", backToField(pg.tag .. "_close"))
    end
    if F.reportCrash(pg.tag) then break end
  end
  F.finish()
end)
