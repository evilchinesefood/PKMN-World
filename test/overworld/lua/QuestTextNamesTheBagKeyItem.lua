-- Hand-written quest text must name an item the way the Bag names it.
--
-- ITEM_DEVON_GOODS and ITEM_OAKS_PARCEL are only aliases (include/constants/items.h: "Pre-Gen VI
-- name", "Pre-Gen IV name") for ITEM_DEVON_PARTS and ITEM_PARCEL, and src/data/items.h names those
-- items "Devon Parts" and "Parcel". So every place the game builds the name itself -- the Bag, the
-- putitemaway message, Common_EventScript_PlayerHandedOverTheItem -- says Devon Parts or Parcel,
-- while the hand-written script text said DEVON GOODS (8 strings) and OAK'S PARCEL (2 strings).
-- In the Viridian Mart the two spellings land in consecutive message boxes: the clerk's own line
-- said "received OAK'S PARCEL" and the very next box said "put away the Parcel".
--
-- The oracle is not a hardcoded name. The suite asks the game for each item's name with a real
-- bufferitemname, which is the same CopyItemName the Bag draws from, and then requires every
-- message the played scenes print to spell the item that way and no other.
--
-- Played with real input:
--   1. Slateport, Stern's Shipyard 1F. The player holds ITEM_DEVON_PARTS and talks to DOCK, whose
--      script gates the line on `checkitem ITEM_DEVON_PARTS` and then asks "Are they ...?".
--   2. Viridian City Mart. The real on-frame parcel scene: the clerk's hand-over message and the
--      putitemaway message that follows it, in one conversation.
--   3. Pallet Town, Prof. Oak's lab. Oak's delivery scene prints "{PLAYER} delivered ...".
--   4. Route 30, MR. POKéMON. He offers the item the game calls "Exp. Share" for the Red Scale;
--      his line ran the name together as EXP.SHARE, the only one of eleven mentions that does.
--   5. Goldenrod Radio Tower. The receptionist's quiz, answered YES twice to reach question 3,
--      which called the ball Kurt makes a POKéBALL, the only one of 27 mentions that does.
--   6. Olivine port. The sailor turns an empty-handed player away and names the ticket twice in
--      one box; Johto wrote S.S.TICKET where Kanto's half of the same crossing writes S.S. TICKET.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/QuestTextNamesTheBagKeyItem.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "QuestTextNamesTheBagKeyItem")

local HUB_GROUP = 100
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local MAIN_VBLANK_COUNTER1 = 0x20

local ITEM_DEVON_PARTS, ITEM_PARCEL = 733, 746
local ITEM_POKE_BALL, ITEM_EXP_SHARE, ITEM_RED_SCALE = 1, 461, 886
local ITEM_SS_TICKET = 727
local FLAG_HIDE_OAK_IN_HIS_LAB = 2667                 -- 0xA40 + 0x2B
local FLAG_HIDE_MRPOKEMON = 25052                     -- a Johto flag, set by new_game.c
local VAR_MAP_SCENE_VIRIDIAN_CITY_MART = 0xA030       -- region var bank, set through the real setvar
local VAR_MAP_SCENE_PALLET_TOWN_PROFESSOR_OAKS_LAB = 0xA02E
local VAR_NEWBARKTOWN_LABSTATE, VAR_SSAQUA_STATE = 0xA081, 0xA0A8

-- group, map, and the walkable cell to stand on, from each map.json plus a blockdata flood.
local SHIPYARD = { 9, 0, 4, 5, "Right" }     -- MAP_SLATEPORT_CITY_STERNS_SHIPYARD_1F, DOCK at (5,5)
local VIRIDIAN_MART = { 39, 3, 4, 7 }        -- MAP_VIRIDIAN_CITY_MART, the middle door tile
local OAKS_LAB = { 38, 3, 6, 4, "Up" }       -- MAP_PALLET_TOWN_PROFESSOR_OAKS_LAB, OAK at (6,3)
local MR_POKEMON = { 98, 7, 5, 5, "Up" }     -- MAP_ROUTE30_MR_POKEMONS_HOUSE, MR. POKéMON at (5,4)
local RADIO_TOWER = { 84, 18, 14, 8, "Down" }-- MAP_GOLDENROD_CITY_RADIO_TOWER_1F, across the counter
local OLIVINE_PORT = { 88, 8, 8, 16, "Down" }-- MAP_OLIVINE_CITY_PORT_INSIDE, the sailor at (8,17)

local function vblank() return F.r32(S.gMain + MAIN_VBLANK_COUNTER1) end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end

-- The charmap's letter, digit and punctuation runs, the decoder BadgeSpeechRules uses.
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

-- Setup only, through the game's own script commands so region vars land in the right bank.
local function addItem(id) local b = { 0x44 }; le16(b, id); le16(b, 1); b[#b + 1] = 0x02; runScript(b) end
local function setVar(id, v) local b = { 0x16 }; le16(b, id); le16(b, v); b[#b + 1] = 0x02; runScript(b) end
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

local function saying(seen, needle)
  for _, t in ipairs(seen) do if t:find(needle, 1, true) then return t end end
  return nil
end

-- Every message of a scene must spell the item the way the Bag does, and never the legacy name.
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

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  instantText()

  local devon, parcel = bagName(ITEM_DEVON_PARTS), bagName(ITEM_PARCEL)
  F.L("Bag names: ITEM_DEVON_PARTS=" .. devon .. " ITEM_PARCEL=" .. parcel)
  F.check("the Bag names ITEM_DEVON_PARTS", devon:len() > 0 and not devon:find("~"), devon)
  F.check("the Bag names ITEM_PARCEL", parcel:len() > 0 and not parcel:find("~"), parcel)

  -- 1. DOCK, whose line is gated on holding the very item he asks about.
  addItem(ITEM_DEVON_PARTS)
  F.check("the player holds the Devon parts", F.itemCount(ITEM_DEVON_PARTS) == 1,
    "slots=" .. F.itemCount(ITEM_DEVON_PARTS))
  if F.check("warp to Stern's Shipyard",
    warpScript(SHIPYARD[1], SHIPYARD[2], SHIPYARD[3], SHIPYARD[4], "shipyard"), where()) then
    instantText()
    F.face(SHIPYARD[5])
    F.press("A", 2)
    local dock = record("dock", 3000, "A", 40, nil, function(t)
      return t:find("deliver that to him", 1, true) ~= nil
    end)
    F.idle(45)
    F.shot("dock_asks_about_the_item")
    pageShots("dock_asks_about_the_item", 3)
    namesTheBagItem("dock", dock, "Are they", devon, "DEVON GOODS")
    settle("dock")
    F.check("the shipyard floor is still walkable", F.ensureFree(), where())
  end

  -- 2. The Viridian Mart hand-over: the clerk's own line and the putitemaway box after it.
  setVar(VAR_MAP_SCENE_VIRIDIAN_CITY_MART, 0)
  if F.check("warp into the Viridian Mart",
    warpScript(VIRIDIAN_MART[1], VIRIDIAN_MART[2], VIRIDIAN_MART[3], VIRIDIAN_MART[4], "mart"), where()) then
    instantText()
    local clerk = record("mart", 5000, "A", 40, nil, function(t)
      return t:find("received", 1, true) ~= nil
    end)
    F.idle(45)
    F.shot("mart_clerk_hands_the_item_over")
    clerk = record("mart", 2000, "A", 40, clerk, function(t)
      return t:find("POCKET", 1, true) ~= nil
    end)
    F.idle(45)
    F.shot("mart_item_goes_in_the_pocket")
    clerk = record("mart", 1200, "A", 40, clerk)
    F.check("the clerk handed the item over", F.itemCount(ITEM_PARCEL) == 1,
      "slots=" .. F.itemCount(ITEM_PARCEL))
    namesTheBagItem("clerk", clerk, "received", parcel, "OAK'S PARCEL")
    namesTheBagItem("pocket", clerk, "put away", parcel, "OAK'S PARCEL")
    settle("mart")
  end

  -- 3. Oak's delivery scene names the item on its way into his hands.
  clearFlag(FLAG_HIDE_OAK_IN_HIS_LAB)
  setVar(VAR_MAP_SCENE_PALLET_TOWN_PROFESSOR_OAKS_LAB, 5)
  if F.check("warp to Prof. Oak's lab",
    warpScript(OAKS_LAB[1], OAKS_LAB[2], OAKS_LAB[3], OAKS_LAB[4], "lab"), where()) then
    instantText()
    F.face(OAKS_LAB[5])
    F.press("A", 2)
    local oak = record("oak", 6000, "A", 40, nil, function(t)
      return t:find("delivered", 1, true) ~= nil
    end)
    F.idle(45)
    F.shot("oak_receives_the_item")
    oak = record("oak", 2000, "A", 40, oak, function(t)
      return t:find("custom POK", 1, true) ~= nil
    end)
    namesTheBagItem("oak", oak, "delivered", parcel, "OAK'S PARCEL")
  end

  -- 4. Johto. MR. POKéMON offers the Exp. Share for the Red Scale; his line ran the name together.
  local expShare, pokeBall = bagName(ITEM_EXP_SHARE), bagName(ITEM_POKE_BALL)
  F.L("Bag names: ITEM_EXP_SHARE=" .. expShare .. " ITEM_POKE_BALL=" .. pokeBall)
  clearFlag(FLAG_HIDE_MRPOKEMON)
  addItem(ITEM_RED_SCALE)
  if F.check("warp to MR. POKéMON's house",
    warpScript(MR_POKEMON[1], MR_POKEMON[2], MR_POKEMON[3], MR_POKEMON[4], "mrpokemon"), where()) then
    instantText()
    F.face(MR_POKEMON[5])
    F.press("A", 2)
    local trade = record("mrpokemon", 3000, "A", 40, nil, function(t)
      return t:find("I can offer", 1, true) ~= nil
    end)
    F.idle(45)
    pageShots("mr_pokemon_offers_the_item", 4)
    namesTheBagItem("mrpokemon", trade, "I can offer", expShare, "EXP.SHARE")
    F.press("B", 2); F.idle(60)
    settle("mrpokemon")
  end

  -- 5. Johto. The Radio Tower quiz's third question names the ball Kurt makes.
  if F.check("warp to the Goldenrod Radio Tower",
    warpScript(RADIO_TOWER[1], RADIO_TOWER[2], RADIO_TOWER[3], RADIO_TOWER[4], "radio"), where()) then
    instantText()
    F.face(RADIO_TOWER[5])
    F.press("A", 2)
    -- A takes the quiz and answers YES, which is the right answer to questions 1 and 2.
    local quiz = record("radio", 6000, "A", 40, nil, function(t)
      return t:find("creator", 1, true) ~= nil
    end)
    F.idle(45)
    pageShots("radio_quiz_question3", 2)
    namesTheBagItem("radio", quiz, "creator", pokeBall, "POK~BALL")
    F.press("B", 2); F.idle(60)
    settle("radio")
  end

  -- 6. Johto. The Olivine sailor turns an empty-handed player away, naming the ticket twice in one
  -- box, while the Kanto side of the same crossing spells it with the space.
  local ticket = bagName(ITEM_SS_TICKET)
  F.L("Bag names: ITEM_SS_TICKET=" .. ticket)
  setVar(VAR_NEWBARKTOWN_LABSTATE, 11)
  setVar(VAR_SSAQUA_STATE, 0)
  F.check("the player holds no S.S. Ticket", F.itemCount(ITEM_SS_TICKET) == 0,
    "slots=" .. F.itemCount(ITEM_SS_TICKET))
  if F.check("warp to the Olivine port",
    warpScript(OLIVINE_PORT[1], OLIVINE_PORT[2], OLIVINE_PORT[3], OLIVINE_PORT[4], "olivine"), where()) then
    instantText()
    F.face(OLIVINE_PORT[5])
    F.press("A", 2)
    -- A boards (YES), and with no ticket in the Bag the sailor refuses by name.
    local sailor = record("olivine", 4000, "A", 40, nil, function(t)
      return t:find("tried to show", 1, true) ~= nil
    end)
    F.idle(45)
    pageShots("olivine_sailor_refuses", 3)
    namesTheBagItem("olivine", sailor, "tried to show", ticket, "S.S.TICKET")
    settle("olivine")
  end

  F.check("no crash screen", not F.crashScreen(), F.crashScreen() or "")
  F.finish()
end)
