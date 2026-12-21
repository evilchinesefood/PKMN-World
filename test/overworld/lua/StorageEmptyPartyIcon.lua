-- The storage screen opened with an empty party.
--
-- A hub gate boxes the carried party, so a player can stand at a PC with no Pokemon, which the
-- original games never allow. CreatePartyMonsSprites made the first party icon without looking at
-- the species: the party column showed a copy of Box 1's first Pokemon that was not there. A
-- Pokemon then moved into the party closed up to slot 0 in the data but stayed in the second row on
-- screen, so A on it did nothing, and A on the phantom opened its menu (Store, Release...).
-- Setup gives two Pokemon through the debug menu (Bulbasaur, Ivysaur), copies them to Box 1's
-- first two slots, empties the party and warps to the Oldale Pokemon Center PC. The rest is real
-- input, each case from an empty party:
--   withdraw  Withdraw Pokemon: no party icon; Withdraw Ivysaur; one icon, in the first row.
--   move      Move Pokemon: no party icon; pick Ivysaur up and place it in the party; one icon, in
--             the first row, and A on that row opens the menu.
-- Icons are read from gSprites: 32x32 sprites at the party column's x and each row's y.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/StorageEmptyPartyIcon.lua

local S = require("symbols")
local F = require("lib").new(S, "StorageEmptyPartyIcon")

local MON, BOX_MON = S.Pokemon.size, S.BoxPokemon.size
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local AREA_BOX, AREA_PARTY, AREA_TITLE = 0, 1, 2
local OLDALE_PC = { 2, 2, 10, 2 }
local ROW_MOVE, ROW_WITHDRAW = 0, 2

local function party(i) return S.gParties + i * MON end
local function boxSlot(s) return F.r32(S.gPokemonStoragePtr) + 4 + s * BOX_MON end
local function pid(a) return F.r32(a) end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function settle()
  for _ = 1, 300 do if hasControl() then return true end F.press("B", 2); F.idle(10) end
  return hasControl()
end
local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function runScript(b)
  for i, v in ipairs(b) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function warpTo(p)
  local b = { 0x39, p[1], p[2], 0xFF }
  le16(b, p[3]); le16(b, p[4]); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 400 do
    F.idle(4)
    if F.grp() == p[1] and F.mapn() == p[2] and F.ow() then return settle() end
  end
  return false
end
-- Two Pokemon in Box 1's first two slots and nobody in the party.
local saved = {}
local function emptyParty()
  for i = 0, 5 do for off = 0, MON - 4, 4 do F.w32(party(i) + off, 0) end end
  F.w8(S.gPartiesCount, 0)
  for s = 0, 29 do
    for off = 0, BOX_MON - 4, 4 do F.w32(boxSlot(s) + off, saved[s] and saved[s][off] or 0) end
  end
end
local function setup()
  for off = 0, 6 * MON - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
  for species = 1, 2 do
    F.dbg(); F.sel(3); F.sel(1); F.idle(20)
    F.spin(0, 0, species - 1); F.idle(20)
    F.spin(0, 0, 9); F.idle(60); F.bOut(4)
  end
  settle()
  if F.r8(S.gPartiesCount) ~= 2 then return false end
  for i = 0, 1 do
    saved[i] = {}
    for off = 0, BOX_MON - 4, 4 do saved[i][off] = F.r32(party(i) + off) end
  end
  emptyParty()
  return true
end

local function tap(k, n) F.press(k, 2); F.idle(n or 16) end
local function area() return F.r8(S.sCursorArea) end
local function cursor() return F.r8(S.sCursorPosition) end
local function inMain() return F.taskLive(S.Task_PokeStorageMain) end
local function waitMain(n)
  for _ = 1, n or 400 do if inMain() then F.idle(6); return true end F.idle(2) end
  return false
end
local function toParty(slot)
  for _ = 1, 30 do
    if area() == AREA_PARTY and cursor() == slot then return true end
    if area() == AREA_TITLE then tap("Down")
    elseif area() ~= AREA_PARTY then tap("Left")
    else tap(cursor() < slot and "Down" or "Up") end
  end
  return area() == AREA_PARTY and cursor() == slot
end
local function toBox(slot)
  for _ = 1, 40 do
    if area() == AREA_BOX and cursor() == slot then return true end
    if area() ~= AREA_BOX then tap("Right")
    elseif cursor() % 6 ~= slot % 6 then tap(cursor() % 6 < slot % 6 and "Right" or "Left")
    else tap(cursor() < slot and "Down" or "Up") end
  end
  return area() == AREA_BOX and cursor() == slot
end
-- A on the Pokemon, then the menu row.
local function menu(row) tap("A", 20); for _ = 1, row do tap("Down", 12) end; tap("A", 30) end
local function openStorage(row)
  F.face("Up"); F.idle(10)
  tap("A", 30); tap("A", 30); tap("A", 30); tap("A", 30); tap("A", 120)
  for _ = 1, row do tap("Down", 20) end
  tap("A", 30)
  return waitMain(400)
end
local function leaveStorage()
  for _ = 1, 40 do
    if hasControl() then return true end
    if inMain() then
      tap("B", 30)
      if inMain() then tap("Down", 10); tap("A", 40) end
    else
      tap("B", 20)
    end
  end
  return settle()
end

-- The rows of the party column that show a Pokemon icon, as "0,1".
local COLUMN_X, ROW_H, ROW_Y = 40, 24, 16
local function iconRows()
  local rows = {}
  for i = 0, 63 do
    local a = S.gSprites + i * S.Sprite.stride
    local flags = F.r8(a + S.Sprite.inUse)
    local x, y = F.r16(a + 0x20), F.r16(a + 0x22)
    if flags & 1 == 1 and flags & 4 == 0 and x == COLUMN_X and y >= ROW_Y and (y - ROW_Y) % ROW_H == 0
      and y <= ROW_Y + 5 * ROW_H then
      rows[#rows + 1] = (y - ROW_Y) // ROW_H
    end
  end
  table.sort(rows)
  return table.concat(rows, ",")
end

local function begin(tag, row)
  emptyParty()
  if not F.check(tag .. ": the storage opens", openStorage(row)) then return false end
  F.idle(60)
  F.shot(tag .. "_open")
  F.check(tag .. ": an empty party shows no icon", iconRows() == "", "rows '" .. iconRows() .. "'")
  return true
end
local function inSlot0(tag, id)
  F.check(tag .. ": Ivysaur is the party's first Pokemon", pid(party(0)) == id and pid(party(1)) == 0)
  F.check(tag .. ": its icon is the only one, in the first row", iconRows() == "0", "rows '" .. iconRows() .. "'")
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  local o = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(o, (F.r16(o) & ~7) | 3)
  if not F.check("setup: two boxed Pokemon and an empty party", setup()) then F.finish(); return end
  if not F.check("setup: at the Oldale PC", warpTo(OLDALE_PC)) then F.finish(); return end
  local id = saved[1][0]

  if begin("withdraw", ROW_WITHDRAW) then
    toBox(1); menu(0); F.idle(120); waitMain(300)
    F.shot("withdraw_done")
    inSlot0("withdraw", id)
    F.check("withdraw: the storage screen closes", leaveStorage())
  end

  if begin("move", ROW_MOVE) then
    toBox(1); menu(0); F.idle(60); waitMain(300)
    toParty(1); menu(0); F.idle(90); waitMain(300)
    F.shot("move_placed")
    inSlot0("move", id)
    toParty(0); tap("A", 30)
    F.shot("move_menu")
    F.check("move: A on the first row opens its menu", not inMain())
    tap("B", 30); waitMain(200)
    F.check("move: the storage screen closes", leaveStorage())
  end
  F.check("control back", hasControl())
  F.check("no crash", not F.reportCrash("end"))
  F.finish()
end)
