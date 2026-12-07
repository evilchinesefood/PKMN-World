-- A catch with a full party, "Add <name> to your party?" Yes: the party Pokemon sent to the PC in its
-- place gets a line naming the PC's owner, in every region before and after its owner is known
-- (stress pass 21, lane battlehud2).
--
-- The owner follows the map's region (src/field_specials.c GetPcCreator): Hoenn LANETTE'S PC after
-- FLAG_SYS_PC_LANETTE, Kanto BILL'S PC after FLAG_GOT_SS_TICKET, Johto BILL'S PC after
-- FLAG_SYS_PC_BILL, SOMEONE'S PC before. Every other line writes the owner that way: the PC menu, the
-- "accessed" lines and the line a declined catch prints ("<name> was transferred to SOMEONE'S PC.
-- It was placed in BOX "BOX1.""). The swap line must match it word for word: "<name> was sent to
-- SOMEONE'S PC. It was placed in BOX "<box>."", naming the Pokemon really boxed and the box it is in.
--
-- Setup gives six Bulbasaur through the debug menu, warps to Littleroot, Pallet or New Bark Town,
-- sets the region's owner flag, adds one Master Ball with `additem` and starts a wild Pidgey with
-- `setwildbattle` + `dowildbattle`. The throw (the last-used-ball R shortcut), the nickname prompt
-- and naming screen, "add to party?", the party pick of the second Bulbasaur and "send to the PC?"
-- are real input. The line is read from the battle text buffer as it prints.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/CatchSwapPcLine.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "CatchSwapPcLine")

local PARTY_SIZE, MON = 6, S.Pokemon.size
local BOXES, PER_BOX, BOX_MON = 14, 30, S.BoxPokemon.size
local BULBASAUR, SPECIES_PIDGEY = 1, 16
local ITEM_MASTER_BALL = 4
local PARTY_MENU_SLOT = 9   -- struct PartyMenu.slotId

local function party(slot) return S.gParties + slot * MON end
local function boxSlot(box, slot) return F.r32(S.gPokemonStoragePtr) + 4 + (box * PER_BOX + slot) * BOX_MON end

local function order(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end
local function words(a)
  local key = F.r32(a) ~ F.r32(a + 4)
  local w = {}
  for i = 0, 11 do w[i] = F.r32(a + 32 + i * 4) ~ key end
  return w, order(F.r32(a))
end
local function species(a) local w, o = words(a); return w[o[0]] & 0x7FF end
local function checksumOk(a)
  local w = words(a)
  local sum = 0
  for i = 0, 11 do sum = sum + (w[i] & 0xFFFF) + (w[i] >> 16) end
  return (sum & 0xFFFF) == F.r16(a + 28)
end

local function digits(n) n = n - 1; return n // 100, (n // 10) % 10, n % 10 end
local function giveParty(n, sp, level)
  for _ = 1, 3 do
    for off = 0, PARTY_SIZE * MON - 4, 4 do F.w32(S.gParties + off, 0) end
    F.w8(S.gPartiesCount, 0)
    F.dbg(); F.idle(30); F.bOut(4)
    for _ = 1, n do
      F.dbg(); F.sel(3); F.sel(1); F.idle(20)
      F.spin(digits(sp)); F.idle(20)
      F.spin(digits(level)); F.idle(60); F.bOut(4)
    end
    local ok = F.r8(S.gPartiesCount) == n
    for i = 0, n - 1 do ok = ok and checksumOk(party(i)) end
    if ok then return true end
    F.idle(60)
  end
  return false
end

-- Script bytes run from the tail of gStringVar4, which no message reaches.
local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function runScript(b)
  for i, v in ipairs(b) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
end

local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function inPartyMenu() return F.cb2() == (S.CB2_UpdatePartyMenu & ~1) end
local function ctrl(b) return F.r32(S.gBattlerControllerFuncs + b * 4) & ~1 end
local function actionMenu()
  for _, p in ipairs(S.ActionInputFunctions) do if ctrl(0) == (p & ~1) then return true end end
  return false
end
local function partySlotOf(pid)
  for i = 0, PARTY_SIZE - 1 do if pid ~= 0 and F.r32(party(i)) == pid then return i end end
  return nil
end
local function boxSlotOf(pid)
  for b = 0, BOXES - 1 do
    for s = 0, PER_BOX - 1 do if F.r32(boxSlot(b, s)) == pid then return b * PER_BOX + s end end
  end
  return nil
end
local function pickSlot(slot, tag)
  for _ = 1, 12 do
    local s = F.rs8(S.gPartyMenu + PARTY_MENU_SLOT)
    if s == slot then break end
    F.press(s < slot and "Down" or "Up", 2); F.idle(16)
  end
  F.check(tag .. ": the party cursor is on slot " .. slot, F.rs8(S.gPartyMenu + PARTY_MENU_SLOT) == slot)
  F.press("A", 2); F.idle(40)
  F.shot(tag:gsub("%W", "_") .. "_picked")
  F.press("A", 2); F.idle(60)
  F.shot(tag:gsub("%W", "_") .. "_confirmed")
end


local CHARS = { [0x00] = " ", [0x1B] = "e", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xAE] = "-", [0xB0] = "...",
                [0xB1] = '"', [0xB2] = '"', [0xB3] = "'", [0xB4] = "'", [0xB8] = ",", [0xBA] = "/", [0xF0] = ":",
                [0xFE] = " ", [0xFA] = " ", [0xFB] = " " }
local function decode(addr, max)
  local t = {}
  for i = 0, (max or 300) - 1 do
    local b = F.r8(addr + i)
    if b == 255 then break end
    if b >= 161 and b <= 170 then t[#t + 1] = string.char(48 + b - 161)
    elseif b >= 187 and b <= 212 then t[#t + 1] = string.char(65 + b - 187)
    elseif b >= 213 and b <= 238 then t[#t + 1] = string.char(97 + b - 213)
    elseif CHARS[b] then t[#t + 1] = CHARS[b]
    else t[#t + 1] = string.format("<%02X>", b) end
  end
  return (table.concat(t):gsub("%s+", " "))
end
local function flagAddr(id)
  if id >= 0x6000 then return F.sb3() + S.SaveBlock3.johtoFlags + ((id - 0x6000) // 8) end
  return F.sb1() + S.SaveBlock1.flags + (id // 8)
end
local function flagSet(id, on)
  local a, m = flagAddr(id), 1 << (id % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function hasControl() return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= 0 end
local function waitControl(n) for _ = 1, n or 1200 do if hasControl() then F.idle(8); if hasControl() then return true end end F.idle(1) end return false end
local function warp(group, num)
  local b = { 0x39, group, num, 0 }; le16(b, 0xFFFF); le16(b, 0xFFFF); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 900 do F.idle(1); if F.ow() and F.grp() == group and F.mapn() == num and F.r8(S.sGlobalScriptContextStatus) ~= 0 then break end end
  F.idle(60); waitControl(600)
  return F.grp() == group and F.mapn() == num
end
local FLAG_SYS_PC_LANETTE, FLAG_GOT_SS_TICKET, FLAG_SYS_PC_BILL = 0x993, 0xC74, 0x60E8
local TOWN = { kanto = { 37, 0 }, johto = { 75, 0 }, hoenn = { 0, 9 } }
local CASES = {
  { "hoenn_someone", "hoenn", FLAG_SYS_PC_LANETTE, false, "SOMEONE'S" },
  { "hoenn_lanette", "hoenn", FLAG_SYS_PC_LANETTE, true, "LANETTE'S" },
  { "kanto_someone", "kanto", FLAG_GOT_SS_TICKET, false, "SOMEONE'S" },
  { "kanto_bill", "kanto", FLAG_GOT_SS_TICKET, true, "BILL'S" },
  { "johto_someone", "johto", FLAG_SYS_PC_BILL, false, "SOMEONE'S" },
  { "johto_bill", "johto", FLAG_SYS_PC_BILL, true, "BILL'S" },
}
local function boxName(box)
  local a = F.r32(S.gPokemonStoragePtr) + 4 + BOXES * PER_BOX * BOX_MON + box * 9
  return decode(a, 9)
end

local function swapCatch(tag)
  local b = { 0x44 }; le16(b, ITEM_MASTER_BALL); le16(b, 1); b[#b + 1] = 0x02
  runScript(b); F.idle(30)
  local w = { 0xB6 }
  le16(w, SPECIES_PIDGEY); w[#w + 1] = 3; le16(w, 0); le16(w, 0); w[#w + 1] = 0; le16(w, 0)
  w[#w + 1] = 0xB7; w[#w + 1] = 0x02
  runScript(w)
  for _ = 1, 1500 do F.idle(1); if inBattle() and F.battlers() >= 2 then break end end
  local threw, picked, last, line, shot = false, false, "", nil, false
  for _ = 1, 6000 do
    local t = inBattle() and decode(S.gDisplayedStringBattle, 400) or last
    if t ~= last then
      last = t; F.L("    " .. tag .. " text: " .. t)
      if t:find("sent to", 1, true) then line = t:gsub("%s+$", "") end
    end
    if line and not shot then F.idle(50); F.shot(tag .. "_sent_line"); shot = true end
    if inPartyMenu() then
      F.idle(40)
      if not picked then pickSlot(1, tag); picked = true else F.press("B", 2); F.idle(20) end
    elseif inBattle() then
      if actionMenu() and not threw then F.idle(10); F.press("R", 2); F.idle(30); threw = true
      else F.press("A", 2); F.idle(10) end
    elseif F.ow() and threw then break
    else F.press("Start", 2); F.idle(20); F.press("A", 2); F.idle(40) end
  end
  waitControl(600)
  return line
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 2)
  for _, c in ipairs(CASES) do
    local tag, owner = c[1], c[5]
    F.L("== " .. tag)
    F.check(tag .. ": six Bulbasaur in the party", giveParty(6, BULBASAUR, 10), "count=" .. F.r8(S.gPartiesCount))
    flagSet(FLAG_SYS_PC_LANETTE, false); flagSet(FLAG_GOT_SS_TICKET, false); flagSet(FLAG_SYS_PC_BILL, false)
    local t = TOWN[c[2]]
    F.check(tag .. ": warped to the region's town", warp(t[1], t[2]), string.format("%d/%d", F.grp(), F.mapn()))
    flagSet(c[3], c[4])
    local sentPid = F.r32(party(1))
    local line = swapCatch(tag)
    F.L(string.format("  %s line: %s", tag, tostring(line)))
    local box = boxSlotOf(sentPid)
    local pidgey = false
    for i = 0, PARTY_SIZE - 1 do if species(party(i)) == SPECIES_PIDGEY then pidgey = true end end
    F.check(tag .. ": the second Bulbasaur went to the PC and Pidgey joined the party",
      box ~= nil and partySlotOf(sentPid) == nil and pidgey, string.format("box=%s pidgey=%s", tostring(box), tostring(pidgey)))
    local want = string.format('Bulbasaur was sent to %s PC. It was placed in BOX "%s."', owner, box and boxName(box // PER_BOX) or "?")
    F.check(tag .. ": the line names " .. owner .. " PC and the box as every other PC line does", line == want,
      string.format("line=%s want=%s", tostring(line), want))
  end
  F.check("no crash", not F.reportCrash("end"))
  F.finish()
end)
