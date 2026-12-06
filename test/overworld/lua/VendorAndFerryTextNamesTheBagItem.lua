-- A vendor's list and a ferry sailor's line must name an item the way the Bag names it.
--
-- Stress pass 16 fixed this for five phrases (#1112 to #1115) and left the same mistake in the
-- strings beside them. The clearest one is ten lines down the same file: pass 16 changed
-- VermilionCity_Text_OhMysticTicketTakeYouToNavelRock from MYSTICTICKET to MYSTIC TICKET and left
-- VermilionCity_Text_OhAuroraTicketTakeYouToBirthIsland saying AURORATICKET, which the Bag calls
-- "Aurora Ticket". A player holding both tickets reads both lines in one conversation, one spaced
-- and one run together.
--
-- ValidateItemNameText.py did not catch any of them because a spacing slip only failed the check
-- when some other text already spelled the same name the table's way, and these names are spelled
-- nowhere else: AURORATICKET, DEEPSEATOOTH, DEEPSEASCALE and BRIGHTPOWDER are each the only text
-- in the game that names their item.
--
-- The oracle is not a hardcoded name. The suite asks the game for each item's name with a real
-- bufferitemname, the same CopyItemName the Bag draws from, and requires every message and every
-- menu row the played scenes show to spell the item that way and never the run-together way.
--
-- Played with real input:
--   1. Vermilion City, the Seagallop pier sailor. The player holds the Mystic Ticket and the Aurora
--      Ticket, declines the hub crossing, and the sailor names both tickets in consecutive boxes.
--   2. Battle Frontier Exchange Service Corner, the hold-item clerk. The scrollable list's rows are
--      read out of sScrollableMultichoice_ListMenuItem, the live array the open menu draws from,
--      and then row 4 is bought: the row said BRIGHTPOWDER and the confirm box that follows it
--      names the same item with a real bufferitemname.
--   3. Slateport City Harbor, CAPT. STERN. Holding the Scanner, his trade offer names the two
--      items he would swap it for.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/VendorAndFerryTextNamesTheBagItem.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "VendorAndFerryTextNamesTheBagItem")

local HUB_GROUP = 100
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local MAIN_VBLANK_COUNTER1 = 0x20
local TEXT_SPEED_INSTANT = 3

local ITEM_MYSTIC_TICKET, ITEM_AURORA_TICKET = 729, 730
local ITEM_BRIGHT_POWDER = 459
local ITEM_DEEP_SEA_SCALE, ITEM_DEEP_SEA_TOOTH = 398, 399
local ITEM_SCANNER = 737

local SYSTEM_FLAGS = 0x948
local FLAG_BADGE07_GET = SYSTEM_FLAGS + 0x0D
local FLAG_ENABLE_SHIP_BIRTH_ISLAND = SYSTEM_FLAGS + 0x75
local FLAG_ENABLE_SHIP_NAVEL_ROCK = SYSTEM_FLAGS + 0x80
local FLAG_HIDE_SLATEPORT_CITY_HARBOR_CAPTAIN_STERN = 0x349

-- Region var banks, written through the game's own setvar so they land in SaveBlock3.regionVars[].
local VAR_MAP_SCENE_ONE_ISLAND_POKEMON_CENTER_1F = 0xA04F
local VAR_MAP_SCENE_VERMILION_CITY = 0xA057
local VAR_SSAQUA_STATE = 0xA0A8

local VERMILION_PIER = { 37, 5, 24, 34, "Up" }   -- LOCALID_VERMILION_FERRY_SAILOR at (24,33)
local HARBOR = { 9, 9, 6, 14, "Up" }             -- SlateportCity_Harbor, CAPT. STERN at (6,13)
local FRONTIER, CORNER = 26, 42
local HOLD_CLERK_PATH = { { 7, 7 }, { 12, 7 }, { 12, 4 } }   -- across the side counter at x=11
local BRIGHTPOWDER_ROW = 4

local function vblank() return F.r32(S.gMain + MAIN_VBLANK_COUNTER1) end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | TEXT_SPEED_INSTANT)
end

-- The charmap's letter, digit and punctuation runs.
local function decode(addr, max)
  local out = {}
  for i = 0, (max or 500) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAC then out[#out + 1] = "?"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xAE then out[#out + 1] = "-"
    elseif c == 0xB8 then out[#out + 1] = ","
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = " "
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
  F.idle(20)
end

-- Setup only, through the game's own script commands.
local function addItem(id) local b = { 0x44 }; le16(b, id); le16(b, 1); b[#b + 1] = 0x02; runScript(b) end
local function setVar(id, v) local b = { 0x16 }; le16(b, id); le16(b, v); b[#b + 1] = 0x02; runScript(b) end
local function setFlag(id) local b = { 0x29 }; le16(b, id); b[#b + 1] = 0x02; runScript(b) end
local function clearFlag(id) local b = { 0x2A }; le16(b, id); b[#b + 1] = 0x02; runScript(b) end

-- The Bag's own name for an item: a real bufferitemname into STR_VAR_1, read back out.
local function bagName(id)
  F.w8(S.gStringVar1, 0xFF)
  local b = { 0x80, 0 }; le16(b, id); b[#b + 1] = 0x02
  runScript(b)
  F.idle(10)
  return decode(S.gStringVar1, 32)
end

local function warpScript(g, n, x, y, tag)
  local b = { 0x39, g, n, 0xFF }
  le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 500 do
    F.idle(4)
    if F.reportCrash(tag) then return false end
    local px, py = F.pos()
    if F.ow() and F.grp() == g and F.mapn() == n and px == x and py == y then F.idle(90); return true end
  end
  return false
end

-- Press `key` every `gap` frames, keeping each new gStringVar4 expansion in the order it appeared.
local function record(tag, frames, key, gap, seen, stop)
  seen = seen or {}
  local lastVb, stalls = vblank(), 0
  for i = 1, frames do
    if i % 8 == 0 and F.reportCrash(tag) then break end
    local vb = vblank()
    stalls = (vb == lastVb) and (stalls + 1) or 0
    lastVb = vb
    if stalls > 60 then F.L("  " .. tag .. ": vblank stopped"); break end
    local t = decode(S.gStringVar4)
    if t ~= "" and not seen[t] then
      seen[t] = true; seen[#seen + 1] = t; F.L("  " .. tag .. ": " .. t)
    end
    if stop and stop(t) then break end
    joypad.set((key and i % gap < 2) and { [key] = true } or {})
    emu.frameadvance()
  end
  joypad.set({})
  return seen
end

-- gStringVar4 holds a whole multi-page message from its first frame, so a name on a later page
-- needs the pages walked to be on a screenshot.
local function pageShots(tag, n)
  for i = 1, n do
    F.press("A", 2); F.idle(45)
    F.shot(tag .. "_page" .. i)
  end
end

-- A stale blob in gStringVar4 outlives the scene that wrote it, and the next scene's `record`
-- would read it as its own first message. Clear it before each scene.
local function clearText() F.w8(S.gStringVar4, 0xFF) end

local function saying(seen, needle)
  for _, t in ipairs(seen) do if t:find(needle, 1, true) then return t end end
  return nil
end

-- One message of the scene spells the item the way the Bag does, and no message runs it together.
local function namesTheBagItem(tag, seen, marker, bag, legacy)
  local line = saying(seen, marker)
  F.check(tag .. ": the message naming the item was read", line ~= nil,
    table.concat(seen, " | "):sub(1, 400))
  if line then
    F.check(tag .. ": it spells the item the way the Bag does (" .. bag .. ")",
      line:upper():find(bag:upper(), 1, true) ~= nil, line)
  end
  F.check(tag .. ": no message in the scene says " .. legacy, saying(seen, legacy) == nil,
    saying(seen, legacy) or "")
end

local function settle(tag)
  for _ = 1, 40 do
    if hasControl() then break end
    F.press("B", 2); F.idle(20)
  end
  F.check(tag .. ": control returned", hasControl(),
    "lock=" .. F.r8(S.sLockFieldControls) .. " ctx=" .. F.r8(S.sGlobalScriptContextStatus))
end

local function liveTask(fn)
  for i = 0, S.Task.count - 1 do
    local t = S.gTasks + i * S.Task.stride
    if F.r8(t + S.Task.isActive) ~= 0 and (F.r32(t + S.Task.func) & ~1) == (fn & ~1) then return true end
  end
  return false
end
local function listLive() return liveTask(S.ScrollableMultichoice_ProcessInput) end
local function untilList()
  for _ = 1, 60 do
    F.idle(20)
    if listLive() then F.idle(10); return true end
    if hasControl() then return false end
    F.press("A", 2)
  end
  return false
end

-- The rows the open scrollable list is drawing, read out of the live struct ListMenuItem array
-- ShowScrollableMultichoice allocated. Each entry is { const u8 *name; int id; }.
local LIST_ITEM_STRIDE = 8
local function listRow(i)
  local items = F.r32(S.sScrollableMultichoice_ListMenuItem)
  if items < 0x02000000 then return nil end
  local name = F.r32(items + i * LIST_ITEM_STRIDE)
  if name < 0x02000000 then return nil end
  return decode(name, 40)
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  instantText()

  local mystic, aurora = bagName(ITEM_MYSTIC_TICKET), bagName(ITEM_AURORA_TICKET)
  local bright = bagName(ITEM_BRIGHT_POWDER)
  local tooth, scale = bagName(ITEM_DEEP_SEA_TOOTH), bagName(ITEM_DEEP_SEA_SCALE)
  F.L(string.format("Bag names: mystic=%s aurora=%s bright=%s tooth=%s scale=%s",
    mystic, aurora, bright, tooth, scale))
  for tag, n in pairs({ mystic = mystic, aurora = aurora, bright = bright, tooth = tooth, scale = scale }) do
    F.check("the Bag names the " .. tag .. " item", n:len() > 0 and not n:find("~"), n)
  end

  -- 1. Vermilion's Seagallop sailor names both tickets in one conversation.
  setFlag(FLAG_ENABLE_SHIP_NAVEL_ROCK)
  setFlag(FLAG_ENABLE_SHIP_BIRTH_ISLAND)
  addItem(ITEM_MYSTIC_TICKET)
  addItem(ITEM_AURORA_TICKET)
  setVar(VAR_SSAQUA_STATE, 0)
  setVar(VAR_MAP_SCENE_VERMILION_CITY, 3)
  setVar(VAR_MAP_SCENE_ONE_ISLAND_POKEMON_CENTER_1F, 5)
  F.check("the player holds both Sevii tickets",
    F.itemCount(ITEM_MYSTIC_TICKET) == 1 and F.itemCount(ITEM_AURORA_TICKET) == 1,
    string.format("mystic=%d aurora=%d", F.itemCount(ITEM_MYSTIC_TICKET), F.itemCount(ITEM_AURORA_TICKET)))
  if F.check("warp to the Vermilion Seagallop pier",
    warpScript(VERMILION_PIER[1], VERMILION_PIER[2], VERMILION_PIER[3], VERMILION_PIER[4], "pier"), where()) then
    instantText()
    clearText()
    F.face(VERMILION_PIER[5])
    F.press("A", 2)
    -- The sailor offers the hub crossing first; B answers NO and falls through to the Seagallop.
    local hub = record("pier", 900, nil, nil, nil, function(t) return t:find("WORLD TRANSIT", 1, true) ~= nil end)
    F.idle(30)
    F.shot("pier_hub_offer")
    F.press("B", 2); F.idle(60)
    local sailor = record("pier", 4000, "A", 40, hub, function(t)
      return t:find("BIRTH ISLAND", 1, true) ~= nil
    end)
    F.idle(45)
    F.shot("pier_names_both_tickets")
    F.press("A", 2); F.idle(45)
    F.shot("pier_names_both_tickets_next")
    sailor = record("pier", 1500, "A", 40, sailor)
    namesTheBagItem("pier_mystic", sailor, "NAVEL ROCK", mystic, "MYSTICTICKET")
    namesTheBagItem("pier_aurora", sailor, "BIRTH ISLAND", aurora, "AURORATICKET")
    settle("pier")
    F.check("the pier is still walkable", F.ensureFree(), where())
  end

  -- 2. The Frontier hold-item clerk's own list, then the confirm box for the row the player picked.
  if F.check("warp into the Exchange Service Corner",
    F.warpTo(0, 2, 6, 0, 4, 2, 0, 0, 0, FRONTIER, CORNER, "corner"), where()) then
    F.idle(60)
    instantText()
    F.w16(F.sb2() + S.SaveBlock2.bp, 64)
    if F.check("reached the hold-item clerk", F.route(HOLD_CLERK_PATH, "holdclerk"), where()) then
      F.face("Left")
      clearText()
      F.press("A", 2); F.idle(40)
      if F.check("the hold-item list opened", untilList()) then
        F.shot("hold_item_list")
        local row = listRow(BRIGHTPOWDER_ROW)
        F.L("  hold-item list row " .. BRIGHTPOWDER_ROW .. ": " .. tostring(row))
        F.check("the list row was read", row ~= nil and row:len() > 0, tostring(row))
        if row then
          F.check("the list row spells the item the way the Bag does (" .. bright .. ")",
            row:upper():find(bright:upper(), 1, true) ~= nil, row)
          F.check("the list row does not say BRIGHTPOWDER",
            row:upper():find("BRIGHTPOWDER", 1, true) == nil, row)
        end
        for _ = 1, BRIGHTPOWDER_ROW do F.press("Down", 2); F.idle(12) end
        F.shot("hold_item_row_selected")
        F.press("A", 2)
        local confirm = record("holdclerk", 2000, nil, nil, nil, function(t)
          return t:find("that correct", 1, true) ~= nil
        end)
        F.idle(45)
        F.shot("hold_item_confirm_box")
        namesTheBagItem("holdclerk", confirm, "chosen the", bright, "BRIGHTPOWDER")
        F.press("B", 2); F.idle(45)
        settle("holdclerk")
      else
        F.shot("hold_item_nolist")
      end
    end
  end

  -- 3. CAPT. STERN names both halves of the Scanner trade in one line. new_game.inc hides him
  -- until a Slateport script clears the flag, so the flag is cleared before the map loads.
  setFlag(FLAG_BADGE07_GET)
  clearFlag(FLAG_HIDE_SLATEPORT_CITY_HARBOR_CAPTAIN_STERN)
  addItem(ITEM_SCANNER)
  F.check("the player holds the Scanner", F.itemCount(ITEM_SCANNER) == 1,
    "slots=" .. F.itemCount(ITEM_SCANNER))
  if F.check("warp to the Slateport harbor",
    warpScript(HARBOR[1], HARBOR[2], HARBOR[3], HARBOR[4], "harbor"), where()) then
    instantText()
    clearText()
    F.face(HARBOR[5])
    F.press("A", 2)
    local stern = record("stern", 4000, "A", 40, nil, function(t)
      return t:find("that I have", 1, true) ~= nil
    end)
    F.idle(45)
    F.shot("stern_offers_the_trade")
    pageShots("stern_offers_the_trade", 3)
    namesTheBagItem("stern_tooth", stern, "trade your", tooth, "DEEPSEATOOTH")
    namesTheBagItem("stern_scale", stern, "trade your", scale, "DEEPSEASCALE")
    F.press("B", 2); F.idle(60)
    settle("stern")
  end

  F.check("no crash screen", not F.crashScreen(), F.crashScreen() or "")
  F.finish()
end)
