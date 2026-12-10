-- The Bag's lines for a vitamin and an EV-lowering Berry name the stat as the battle and the item
-- descriptions do (#1283, the owner's choice B): HP, Attack, Defense, Speed, Sp. Atk and Sp. Def from
-- gStatNamesTable, not Emerald's HP, ATTACK, DEFENSE, SPEED, SP. ATK and SP. DEF.
--
-- Every use is real input: Start, Bag, the item, Use, the Pokemon in the Bag's party column, and A
-- through every box until the column or the list is back. The party is a Kangaskhan with no EVs
-- (the vitamins), a Venusaur with 252 HP EVs (HP Up has no effect) and a second Kangaskhan with 50
-- EVs in every stat (the Berries). Each use must print
-- the line the item gives with the stat's battle name, change that stat's EVs the right way and
-- spend one item; HP Up on the Venusaur must say "It won't have any effect." and spend nothing.
-- Each box is shot.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BagVitaminStatNames")

local HUB = 100
local MON = S.Pokemon.size
local USM_ICO_BAG = 2
local CONTEXT_RUNNING = 0
local POCKET_ITEMS, POCKET_BERRIES = 0, 3
local SPECIES_VENUSAUR, SPECIES_KANGASKHAN = 3, 115
local MOVE_TACKLE = 33
local NAME = "Kangaskhan"

-- item, pocket, EV slot (HP, Attack, Defense, Speed, Sp. Atk, Sp. Def), stat name.
local VITAMINS = {
  { "HP Up", 65, 1, "HP" }, { "Protein", 66, 2, "Attack" }, { "Iron", 67, 3, "Defense" },
  { "Carbos", 70, 4, "Speed" }, { "Calcium", 68, 5, "Sp. Atk" }, { "Zinc", 69, 6, "Sp. Def" },
}
local BERRIES = {
  { "Pomeg Berry", 534, 1, "HP" }, { "Kelpsy Berry", 535, 2, "Attack" }, { "Qualot Berry", 536, 3, "Defense" },
  { "Tamato Berry", 539, 4, "Speed" }, { "Hondew Berry", 537, 5, "Sp. Atk" }, { "Grepa Berry", 538, 6, "Sp. Def" },
}

local function inBag() return F.cb2() == (S.CB2_BagMenuRun & ~1) end
local function freeOnField()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function qtyKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function slot(p, s) local ptr = pocketPtr(p); return F.r16(ptr + s * 4), F.r16(ptr + s * 4 + 2) ~ qtyKey() end
local function count(p, item)
  for s = 0, F.pocketCap(p) - 1 do
    local id, q = slot(p, s)
    if id == 0 then break end
    if id == item then return q end
  end
  return 0
end
local function indexOf(p, item)
  for s = 0, F.pocketCap(p) - 1 do
    local id = slot(p, s)
    if id == 0 then break end
    if id == item then return s end
  end
end
local function listIndex(p) return F.r16(S.gBagPosition + 8 + p * 2) + F.r16(S.gBagPosition + 18 + p * 2) end
local function pocket() return F.r8(S.gBagPosition + 5) end

-- The EVs of party slot s (the growth, attacks, EVs and misc substructs are encrypted and shuffled).
local function substructOrder(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end
local function evs(s)
  local a = S.gParties + s * MON
  local key = F.r32(a) ~ F.r32(a + 4)
  local o = substructOrder(F.r32(a))
  local w0, w1 = F.r32(a + 32 + o[2] * 4) ~ key, F.r32(a + 32 + (o[2] + 1) * 4) ~ key
  return { w0 & 0xFF, (w0 >> 8) & 0xFF, (w0 >> 16) & 0xFF, w0 >> 24, w1 & 0xFF, (w1 >> 8) & 0xFF }
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0); F.w8(S.sGlobalScriptContext + 1, 1); F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(4); if freeOnField() then break end end
  F.idle(20)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function addItem(id, n) local b = { 0x44 }; le16(b, id); le16(b, n); b[#b + 1] = 0x02; runScript(b) end
-- createmon with the EVs given, IVs 31, nature Hardy, the move Tackle.
local function createMon(species, level, ev)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  local flags = (1 << 0) | (1 << 2) | (1 << 17)
  for n = 5, 16 do flags = flags | (1 << n) end
  le32(b, flags)
  le16(b, 0); le16(b, 0)
  for i = 1, 6 do le16(b, ev[i] or 0) end
  for _ = 1, 6 do le16(b, 31) end
  le16(b, MOVE_TACKLE)
  b[#b + 1] = 0x02
  runScript(b)
end

local function fading() return (F.r32(S.gPaletteFade + S.PaletteFade.activeWord) & 0x80000000) ~= 0 end
local function onList() return F.taskLive(S.Task_BagMenu_HandleInput) and not fading() end
local function onMenu() return F.taskLive(S.Task_ItemContext_MultipleRows) or F.taskLive(S.Task_ItemContext_SingleRow) end
local function onColumn() return F.taskLive(S.Task_BagMenu_PartyInput) end
local function waitFor(pred, n)
  for _ = 1, n or 300 do
    if pred() then F.idle(12); return true end
    F.idle(2)
  end
  return false
end
local function k(btn, n, gap) for _ = 1, (n or 1) do F.press(btn, 2); F.idle(gap or 18) end end

local DECODE = { [0x00] = " ", [0xAD] = ".", [0xB8] = ",", [0xAB] = "!", [0xAC] = "?", [0xB4] = "'",
  [0xAE] = "-", [0xFE] = " / ", [0xFA] = " | ", [0xFB] = " || " }
for i = 0, 25 do DECODE[0xBB + i] = string.char(65 + i); DECODE[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do DECODE[0xA1 + i] = string.char(48 + i) end
-- The printed text: control codes ({PAUSE_UNTIL_PRESS} and the like) are left out.
local function text(a)
  local o, i = {}, 0
  while i < 200 do
    local c = F.r8(a + i)
    if c == 0xFF then break end
    if c == 0xFC then i = i + 2 else o[#o + 1] = DECODE[c] or string.format("<%02X>", c); i = i + 1 end
  end
  return table.concat(o)
end

local function openBag()
  for _ = 1, 60 do if freeOnField() then break end; F.idle(5) end
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_BAG) then return false end
  F.press("A", 2)
  for _ = 1, 200 do if inBag() then break end; F.idle(2) end
  return inBag() and waitFor(onList)
end
local function closeBag()
  for _ = 1, 30 do
    if not inBag() and freeOnField() then return true end
    F.press("B", 2); F.idle(30)
  end
  return freeOnField()
end

-- Use `item` from pocket `pk` on party slot `target` by real input. Returns the line the use printed
-- (gStringVar4 is cleared first) and whether the field came back.
local function useOn(item, pk, target, tag)
  if not openBag() then return nil, "the Bag did not open" end
  for _ = 1, 5 do
    if pocket() == pk then break end
    k("Left", 1, 40); waitFor(onList)
  end
  local idx = indexOf(pk, item)
  if not idx then closeBag(); return nil, "not in the pocket" end
  for _ = 1, 80 do
    local at = listIndex(pk)
    if at == idx then break end
    k(at < idx and "Down" or "Up", 1, 14)
  end
  waitFor(onList)
  if listIndex(pk) ~= idx then closeBag(); return nil, "the cursor did not reach it" end
  k("A", 1, 4)
  if not waitFor(onMenu) then closeBag(); return nil, "no item menu" end
  F.idle(20)
  k("A", 1, 4)
  if not waitFor(onColumn) then F.shot(tag .. "_nocolumn"); closeBag(); return nil, "no party column" end
  for _ = 1, target do k("Down", 1, 24) end
  F.w8(S.gStringVar4, 0xFF)
  k("A", 1, 20)
  -- The Bag reuses gStringVar4 for the quantity window, so the line is caught while its box is up.
  -- Once it is caught, A waits until the printer has stood still for 20 frames, and the box is shot.
  local line, seen, waiting, lastPtr, still = nil, "", false, nil, 0
  for i = 1, 6000 do
    F.idle(1)
    if i > 30 and (onColumn() or onList()) then break end
    local t = text(S.gStringVar4)
    if t ~= seen then
      seen = t
      if t:find("stat was raised") or t:find("fell!") or t:find("can't fall") or t:find("won't have") then
        line = line and (line .. " + " .. t) or t; waiting = true; still = 0
      end
    end
    if waiting then
      local p = F.r32(S.sFirstTextPrinter)
      local ptr = (p >= 0x02000000 and p < 0x02040000) and F.r32(p) or 0
      if ptr == lastPtr then still = still + 1 else still = 0 end
      lastPtr = ptr
      if still == 20 then F.shot(tag); waiting = false end
    elseif i % 60 == 0 then
      F.press("A", 2)
    end
  end
  F.L(string.format("  %s: %s", tag, tostring(line)))
  return line, closeBag() and "the field is back" or "the field did not come back"
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  for _ = 1, 10 do F.press("B", 3); F.idle(20) end
  for off = 0, 6 * MON - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
  createMon(SPECIES_KANGASKHAN, 50, {})
  createMon(SPECIES_VENUSAUR, 100, { 252, 0, 0, 0, 0, 0 })
  createMon(SPECIES_KANGASKHAN, 50, { 50, 50, 50, 50, 50, 50 })
  for _, v in ipairs(VITAMINS) do addItem(v[2], 5) end
  for _, b in ipairs(BERRIES) do addItem(b[2], 5) end
  F.check("setup: three Pokemon, five of each vitamin and Berry", F.r8(S.gPartiesCount) == 3
    and count(POCKET_ITEMS, 70) == 5 and count(POCKET_BERRIES, 534) == 5,
    string.format("party %d, Carbos %d, Pomeg %d", F.r8(S.gPartiesCount), count(POCKET_ITEMS, 70), count(POCKET_BERRIES, 534)))

  for _, v in ipairs(VITAMINS) do
    local name, id, stat, label = v[1], v[2], v[3], v[4]
    local before, n = evs(0)[stat], count(POCKET_ITEMS, id)
    local line, back = useOn(id, POCKET_ITEMS, 0, "vitamin_" .. name:gsub("%W", ""))
    local want = NAME .. "'s base " .. label .. " / stat was raised."
    F.check(name .. ": the line names the stat as the battle does", line == want,
      string.format("%q, want %q", tostring(line), want))
    F.check(name .. ": the " .. label .. " EVs rose, one was spent and the field is back",
      evs(0)[stat] > before and count(POCKET_ITEMS, id) == n - 1 and back == "the field is back",
      string.format("EVs %d -> %d, count %d -> %d, %s", before, evs(0)[stat], n, count(POCKET_ITEMS, id), back))
  end

  local n = count(POCKET_ITEMS, 65)
  local line, back = useOn(65, POCKET_ITEMS, 1, "vitamin_HPUp_noeffect")
  F.check("HP Up on 252 HP EVs: it won't have any effect", line == "It won't have any effect.", tostring(line))
  F.check("HP Up on 252 HP EVs: nothing was spent and the field is back",
    count(POCKET_ITEMS, 65) == n and evs(1)[1] == 252 and back == "the field is back",
    string.format("count %d -> %d, EVs %d, %s", n, count(POCKET_ITEMS, 65), evs(1)[1], back))

  for _, b in ipairs(BERRIES) do
    local name, id, stat, label = b[1], b[2], b[3], b[4]
    local before, n2 = evs(2)[stat], count(POCKET_BERRIES, id)
    local l2, back2 = useOn(id, POCKET_BERRIES, 2, "berry_" .. name:gsub("%W", ""))
    local want = NAME .. " turned friendly. / The base " .. label .. " fell!"
    F.check(name .. ": the line names the stat as the battle does", l2 == want,
      string.format("%q, want %q", tostring(l2), want))
    F.check(name .. ": the " .. label .. " EVs fell, one was spent and the field is back",
      evs(2)[stat] < before and count(POCKET_BERRIES, id) == n2 - 1 and back2 == "the field is back",
      string.format("EVs %d -> %d, count %d -> %d, %s", before, evs(2)[stat], n2, count(POCKET_BERRIES, id), back2))
  end
  F.check("no crash screen", not F.reportCrash("end"))
  F.finish()
end)
