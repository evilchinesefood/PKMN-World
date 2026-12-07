-- Leaving the Ruins of Alph chambers and B1F with an Escape Rope, Dig, the Sky Charm and the HUB
-- PASS, each entered on foot through its own outside door so the escape point is the game's own.
--
-- The Kabuto chamber by Escape Rope and the Aerodactyl chamber by Dig must land on the cell below
-- the door the player came in by; B1F, entered by its ladder door, must do the same by Escape
-- Rope. Every landing must be walkable. In the Ho-Oh chamber the Sky Charm must refuse with its
-- open-sky line and leave the player in control in the chamber, and the HUB PASS must take the
-- player to the World Transit hub with control. The rope, the Bag, the party menu's Dig and the
-- Select presses are real input; the items, the Dig user and the Select registration are setup.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/AlphChamberExits.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "AlphChamberExits")

local HUB_GROUP = 100
local USM_ICO_PARTY, USM_ICO_BAG = 1, 2
local POCKET_ITEMS = 0
local CONTEXT_RUNNING = 0
local SPECIES_ABRA = 63
local MOVE_TELEPORT, MOVE_DIG = 100, 91
local ROW_DIG = 2
local ITEM_ESCAPE_ROPE, ITEM_SKY_CHARM, ITEM_HUB_RETURN = 120, 891, 893
local OUTSIDE = { g = 75, m = 7 }
local CHAMBERS = { g = 79, m = 5 }
local B1F = { g = 79, m = 4 }

local function count() return F.r8(S.gPartiesCount) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function awaitControl(budget)
  for i = 1, budget or 600 do
    if hasControl() then return true end
    if i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function mapIs(t) return F.grp() == t.g and F.mapn() == t.m end
local function at(t, x, y) local px, py = F.pos(); return mapIs(t) and px == x and py == y end

local function flag(id)
  local base, offset
  if id >= 0x6000 and id < 0x6400 then base = F.sb3() + S.SaveBlock3.johtoFlags; offset = id - 0x6000
  else base = F.sb1() + S.SaveBlock1.flags; offset = id end
  local a = base + offset // 8
  F.w8(a, F.r8(a) | (1 << (offset % 8)))
end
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
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
  return count()
end
local function addItem(id, qty)
  runScript({ 0x44, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }); F.idle(10); awaitControl(60)
end
local function warp(t, x, y)
  runScript({ 0x39, t.g, t.m, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 600 do
    F.idle(4)
    if at(t, x, y) and hasControl() then F.idle(30); return true end
  end
  return false
end
-- Hold a direction until the map changes and the player has control again.
local function through(dir, dest, tag)
  for _ = 1, 6 do
    F.press(dir, 16)
    for _ = 1, 120 do
      if mapIs(dest) and hasControl() then F.idle(20); return true end
      F.idle(2)
    end
  end
  F.shot(tag .. "_nowarp")
  return false
end

local function inBag() return F.cb2() == (S.CB2_BagMenuRun & ~1) end
local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function qtyKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function ropeFirst(qty)
  local ptr = pocketPtr(POCKET_ITEMS)
  for s = 0, F.pocketCap(POCKET_ITEMS) - 1 do F.w16(ptr + s * 4, 0); F.w16(ptr + s * 4 + 2, qtyKey()) end
  F.w16(ptr, ITEM_ESCAPE_ROPE); F.w16(ptr + 2, qty ~ qtyKey())
end
local function inPartyMenu()
  local c = F.cb2()
  return c == S.CB2_UpdatePartyMenu or c == S.CB2_InitPartyMenu or c == S.CB2_PartyMenuFromStartMenu
end
local function settle(from, tag)
  for _ = 1, 600 do
    if not mapIs(from) and hasControl() then break end
    F.idle(2)
  end
  local ok = awaitControl(600)
  F.idle(40)
  F.shot(tag .. "_landed")
  return ok and not mapIs(from)
end
local function escapeRope(tag)
  local from = { g = F.grp(), m = F.mapn() }
  F.w8(S.gBagPosition + 5, POCKET_ITEMS)
  F.w16(S.gBagPosition + 8 + POCKET_ITEMS * 2, 0)
  F.w16(S.gBagPosition + 18 + POCKET_ITEMS * 2, 0)
  awaitControl(300)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_BAG) then return false end
  F.press("A", 2)
  for _ = 1, 150 do if inBag() then break end; F.idle(2) end
  F.idle(40)
  F.press("A", 2); F.idle(40)
  F.press("A", 2); F.idle(90)
  return settle(from, tag)
end
local function dig(tag)
  local from = { g = F.grp(), m = F.mapn() }
  awaitControl(300)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_PARTY) then return false end
  F.press("A", 3)
  for _ = 1, 240 do F.idle(4); if inPartyMenu() then break end end
  F.idle(40)
  F.press("A", 3); F.idle(50)
  for _ = 1, ROW_DIG do F.press("Down", 2); F.idle(12) end
  F.press("A", 3); F.idle(60)
  for _ = 1, 20 do
    if not inPartyMenu() then break end
    F.press("Up", 2); F.idle(6); F.press("A", 2); F.idle(30)
  end
  return settle(from, tag)
end
local function walkable()
  local x0, y0 = F.pos()
  for _, pair in ipairs({ { "Left", "Right" }, { "Right", "Left" }, { "Down", "Up" } }) do
    local g, m = F.grp(), F.mapn()
    if F.step(pair[1]) then
      local moved = F.grp() == g and F.mapn() == m
      F.step(pair[2])
      local x, y = F.pos()
      if moved and x == x0 and y == y0 then return true end
    end
  end
  return false
end
local function landing(tag, x, y)
  F.check(tag .. ": lands below the door it came in by", at(OUTSIDE, x, y), where())
  F.check(tag .. ": the landing is walkable", walkable(), where())
end

local CH = {}
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
CH[0x00] = " "; CH[0xAD] = "."
local function shownText()
  local s = {}
  for i = 0, 199 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    s[#s + 1] = CH[c] or " "
  end
  return table.concat(s)
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3)
  for _, id in ipairs({ 0xDCF, 0x51, 0xA4B, 0x63F8, 0x94F, 0x95F, 0x63FC, 0x63FD, 0x948, 0x61E5 }) do flag(id) end
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, 7)
  F.check("setup: a Dig user joins", createMon(SPECIES_ABRA, 30, { MOVE_TELEPORT, MOVE_DIG }) >= 1)
  ropeFirst(20)
  addItem(ITEM_SKY_CHARM, 1)
  addItem(ITEM_HUB_RETURN, 1)

  if F.check("rope: before the Kabuto chamber door", warp(OUTSIDE, 28, 12), where())
    and F.check("rope: walk into the Kabuto chamber", through("Up", CHAMBERS, "rope"), where()) then
    F.check("rope: the Escape Rope leaves the chamber", escapeRope("rope"), where())
    landing("rope", 28, 12)
  end

  if F.check("dig: before the Aerodactyl chamber door", warp(OUTSIDE, 34, 43), where())
    and F.check("dig: walk into the Aerodactyl chamber", through("Up", CHAMBERS, "dig"), where()) then
    F.check("dig: Dig leaves the chamber", dig("dig"), where())
    landing("dig", 34, 43)
  end

  if F.check("b1f: before B1F's door", warp(OUTSIDE, 21, 22), where())
    and F.check("b1f: walk down into B1F", through("Up", B1F, "b1f"), where()) then
    F.step("Down")
    F.check("b1f: the Escape Rope leaves B1F", escapeRope("b1f"), where())
    landing("b1f", 21, 22)
  end

  if F.check("charm: before the Ho-Oh chamber door", warp(OUTSIDE, 5, 24), where())
    and F.check("charm: walk into the Ho-Oh chamber", through("Up", CHAMBERS, "charm"), where()) then
    local x0, y0 = F.pos()
    F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_SKY_CHARM)
    F.w8(S.gStringVar4, 0xFF)
    F.press("Select", 2)
    local said = ""
    for _ = 1, 300 do F.idle(1); said = shownText(); if said:find("open sky", 1, true) then break end end
    F.shot("charm_refused")
    F.check("charm: the Sky Charm refuses under a roof", said:find("only responds", 1, true) ~= nil, said)
    F.check("charm: control returns in the chamber", awaitControl(600) and at(CHAMBERS, x0, y0), where())

    F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_HUB_RETURN)
    F.press("Select", 2); F.idle(90)
    -- The confirm's cursor rests on NO; Up before each A answers YES once the box is up.
    for _ = 1, 40 do
      if F.grp() == HUB_GROUP then break end
      F.press("Up", 2); F.idle(10); F.press("A", 2); F.idle(20)
    end
    F.idle(120)
    F.check("hub: the HUB PASS reaches the hub", F.grp() == HUB_GROUP, where())
    F.check("hub: control returns", awaitControl(600))
    F.check("hub: the player can walk in the hub", F.step("Down"), where())
  end
  F.check("no crash", not F.reportCrash("end"))
  F.finish()
end)
