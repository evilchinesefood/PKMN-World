-- The storage screen's Summary, then Store or Withdraw, with an Egg, a status, a held item, Mail
-- and a twelve-letter nickname.
--
-- Pass 21 left this as a lead read but not played: the Summary opened from the PC moves its own
-- cursor (Up and Down step through the party or the box), and the storage screen must come back
-- on the Pokemon the Summary last showed, so the Store or Withdraw that follows acts on that one.
-- Setup gives four Lv. 10 Bulbasaur through the debug menu and an Egg with `giveegg`; the first
-- Bulbasaur gets a twelve-letter nickname, poison and a Potion, the second Orange Mail linked to
-- mailbox slot 0. At the Oldale Pokemon Center PC everything is real input:
--   move     Move Pokemon. Summary on the first Bulbasaur, Down to the Mail holder, B: the cursor
--            is on the Mail holder, and Store says "Please remove the mail." and keeps it. Summary
--            and Store on the first Bulbasaur: it lands in Box 1 with its nickname and Potion. The
--            Egg the same way. Summary on Box 1's first slot, Down to the Egg, B, Withdraw: the
--            Egg comes back to the party.
--   deposit  Deposit Pokemon. Summary on the party's first Pokemon, Down, B, Store: the second one
--            is stored.
-- After each: the party and Box 1 hold exactly the Pokemon they should, each once, every one
-- decrypts, the letter is still linked to the Mail holder, and the field comes back.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/StorageSummaryThenStore.lua

local S = require("symbols")
local F = require("lib").new(S, "StorageSummaryThenStore")

local MON, BOX_MON = S.Pokemon.size, S.BoxPokemon.size
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local AREA_BOX, AREA_PARTY, AREA_TITLE = 0, 1, 2
local ITEM_POTION, ITEM_ORANGE_MAIL = 28, 199
local MAIL_SIZE, MON_MAIL = 36, 85
local STATUS_POISON = 8
local W = 0xD1
local OLDALE_PC = { 2, 2, 10, 2 }
local ROW_MOVE, ROW_DEPOSIT = 0, 1

local function party(i) return S.gParties + i * MON end
local function boxSlot(s) return F.r32(S.gPokemonStoragePtr) + 4 + s * BOX_MON end
local function mail(i) return F.sb1() + S.SaveBlock1.mail + i * MAIL_SIZE end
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
local function writeWords(a, w)
  local key = F.r32(a) ~ F.r32(a + 4)
  local sum = 0
  for i = 0, 11 do
    sum = (sum + (w[i] & 0xFFFF) + (w[i] >> 16)) & 0xFFFF
    F.w32(a + 32 + i * 4, w[i] ~ key)
  end
  F.w16(a + 28, sum)
end
local function checksumOk(a)
  local w = words(a)
  local sum = 0
  for i = 0, 11 do sum = sum + (w[i] & 0xFFFF) + (w[i] >> 16) end
  return (sum & 0xFFFF) == F.r16(a + 28)
end
local function heldItem(a) local w, o = words(a); return (w[o[0]] >> 16) & 0x3FF end
local function setHeldItem(a, item)
  local w, o = words(a)
  w[o[0]] = (w[o[0]] & ~(0x3FF << 16)) | (item << 16)
  writeWords(a, w)
end
-- Ten letters in the header, the 11th and 12th in substruct 0.
local function setNick12(a, c)
  for i = 0, 9 do F.w8(a + 8 + i, c) end
  local w, o = words(a)
  w[o[0] + 1] = (w[o[0] + 1] & ~(0xFF << 21)) | (c << 21)
  w[o[0] + 2] = (w[o[0] + 2] & ~(0xFF << 22)) | (c << 22)
  writeWords(a, w)
end
local function nick12(a, c)
  for i = 0, 9 do if F.r8(a + 8 + i) ~= c then return false end end
  local w, o = words(a)
  return ((w[o[0] + 1] >> 21) & 0xFF) == c and ((w[o[0] + 2] >> 22) & 0xFF) == c
end
local function isEgg(a) return (F.r8(a + 19) & 4) ~= 0 end
local function pid(a) return F.r32(a) end
local function used(a) return F.r32(a) ~= 0 or F.r32(a + 4) ~= 0 end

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
-- Four Lv. 10 Bulbasaur through the debug menu's Give Pokemon, then an Egg.
local function setupParty()
  for _ = 1, 3 do
    for off = 0, 6 * MON - 4, 4 do F.w32(S.gParties + off, 0) end
    F.w8(S.gPartiesCount, 0)
    F.dbg(); F.idle(30); F.bOut(4)
    for _ = 1, 4 do
      F.dbg(); F.sel(3); F.sel(1); F.idle(20)
      F.spin(0, 0, 0); F.idle(20)
      F.spin(0, 0, 9); F.idle(60); F.bOut(4)
    end
    settle()
    local ok = F.r8(S.gPartiesCount) == 4
    for i = 0, 3 do ok = ok and checksumOk(party(i)) end
    if ok then break end
  end
  local b = { 0x7A }; le16(b, 1); b[#b + 1] = 0x02
  runScript(b); F.idle(30); settle()
  if F.r8(S.gPartiesCount) ~= 5 or not isEgg(party(4)) then return false end
  setNick12(party(0), W); F.w32(party(0) + 80, STATUS_POISON); setHeldItem(party(0), ITEM_POTION)
  for i = 0, 15 do for k = 0, MAIL_SIZE - 1 do F.w8(mail(i) + k, 0) end; F.w8(mail(i) + 18, 0xFF) end
  F.w16(mail(0) + 30, 1); F.w16(mail(0) + 32, ITEM_ORANGE_MAIL)
  setHeldItem(party(1), ITEM_ORANGE_MAIL); F.w8(party(1) + MON_MAIL, 0)
  for s = 0, 29 do for off = 0, BOX_MON - 4, 4 do F.w32(boxSlot(s) + off, 0) end end
  return true
end

-- GBA charset to ASCII, enough for the storage lines.
local function decode(a, n)
  local out = {}
  for i = 0, n - 1 do
    local c = F.r8(a + i)
    if c == 0xFF then break end
    if c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c == 0x00 then out[#out + 1] = " "
    elseif c == 0xAD then out[#out + 1] = "."
    end
  end
  return table.concat(out)
end
-- The line the storage screen printed, from sStorage->messageText (not exported), found by its
-- first word.
local PLEASE = { 0xCA, 0xE0, 0xD9, 0xD5, 0xE7, 0xD9 }
local function storageLine()
  local base = F.r32(S.sStorage)
  if base == 0 then return nil end
  for off = 0, 0x4000 do
    local hit = true
    for i, c in ipairs(PLEASE) do
      if F.r8(base + off + i - 1) ~= c then hit = false; break end
    end
    if hit then return decode(base + off, 40) end
  end
  return nil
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
-- Summary from the menu, `downs` presses of Down inside it, then B back to the storage screen.
local function summary(row, downs, tag)
  menu(row)
  for _ = 1, 200 do if not inMain() then break end F.idle(2) end
  F.idle(90)
  for _ = 1, downs do tap("Down", 60) end
  F.shot(tag .. "_summary")
  tap("B", 30)
  return waitMain(600)
end
-- Store from the menu: the box picker opens on the current box; A puts the Pokemon there.
local function store(row, tag)
  menu(row); F.idle(40)
  F.shot(tag .. "_picker")
  tap("A", 120)
  return waitMain(400)
end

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

-- Where a personality is: list of "p<i>" / "b<i>".
local function find(p)
  local at = {}
  for i = 0, F.r8(S.gPartiesCount) - 1 do if pid(party(i)) == p then at[#at + 1] = "p" .. i end end
  for s = 0, 29 do if used(boxSlot(s)) and pid(boxSlot(s)) == p then at[#at + 1] = "b" .. s end end
  return at
end
local function allDecrypt()
  for i = 0, F.r8(S.gPartiesCount) - 1 do if not checksumOk(party(i)) then return false end end
  for s = 0, 29 do if used(boxSlot(s)) and not checksumOk(boxSlot(s)) then return false end end
  return true
end
local function letterLinked(p)
  local at = find(p)
  if #at ~= 1 or at[1]:sub(1, 1) ~= "p" then return false end
  local a = party(tonumber(at[1]:sub(2)))
  return heldItem(a) == ITEM_ORANGE_MAIL and F.r8(a + MON_MAIL) == 0 and F.r16(mail(0) + 32) == ITEM_ORANGE_MAIL
end

local function caseMove(ids)
  if not F.check("move: the storage opens", openStorage(ROW_MOVE)) then return end
  -- Summary on the first Bulbasaur, Down to the Mail holder, back, Store.
  toParty(0)
  summary(1, 1, "move_p0")
  F.check("move: back from the Summary on the Pokemon it showed", area() == AREA_PARTY and cursor() == 1,
    string.format("area=%d pos=%d", area(), cursor()))
  menu(2); F.idle(30)
  local line = storageLine()
  F.shot("move_mail_refused")
  F.check("move: Store on the Mail holder says \"Please remove the mail.\"", line == "Please remove the mail.",
    "line '" .. tostring(line) .. "'")
  tap("A", 40); waitMain(300)
  F.check("move: the Mail holder stays in the party", #find(ids.mail) == 1 and find(ids.mail)[1] == "p1",
    table.concat(find(ids.mail), ","))
  -- Summary and Store on the first Bulbasaur (twelve letters, poisoned, Potion).
  toParty(0)
  summary(1, 0, "move_nick")
  F.check("move: back from the Summary on the same Pokemon", area() == AREA_PARTY and cursor() == 0,
    string.format("area=%d pos=%d", area(), cursor()))
  store(2, "move_nick")
  local at = find(ids.nick)
  F.check("move: the twelve-letter Bulbasaur is in Box 1's first slot", #at == 1 and at[1] == "b0", table.concat(at, ","))
  F.check("move: it keeps its twelve letters and its Potion", nick12(boxSlot(0), W) and heldItem(boxSlot(0)) == ITEM_POTION)
  -- The Egg: party slot 3 once the party closes up.
  toParty(3)
  summary(1, 0, "move_egg")
  F.check("move: back from the Egg's Summary on the Egg", area() == AREA_PARTY and cursor() == 3 and isEgg(party(3)),
    string.format("area=%d pos=%d", area(), cursor()))
  store(2, "move_egg")
  at = find(ids.egg)
  F.check("move: the Egg is in Box 1's second slot", #at == 1 and at[1] == "b1" and isEgg(boxSlot(1)), table.concat(at, ","))
  -- Box: Summary on the first slot, Down to the Egg, back, Withdraw.
  toBox(0)
  summary(1, 1, "move_box")
  F.check("move: back from the box Summary on the Egg", area() == AREA_BOX and cursor() == 1,
    string.format("area=%d pos=%d", area(), cursor()))
  menu(2); F.idle(120); waitMain(300)
  F.shot("move_withdrawn")
  F.check("move: the storage screen closes", leaveStorage())
  at = find(ids.egg)
  F.check("move: the Egg is back in the party, once", #at == 1 and at[1]:sub(1, 1) == "p", table.concat(at, ","))
  F.check("move: the party holds the Mail holder, two Bulbasaur and the Egg", F.r8(S.gPartiesCount) == 4,
    "count=" .. F.r8(S.gPartiesCount))
  at = find(ids.nick)
  F.check("move: the twelve-letter Bulbasaur stays in the box", #at == 1 and at[1] == "b0", table.concat(at, ","))
  F.check("move: the letter is still linked to the Mail holder", letterLinked(ids.mail))
  F.check("move: every Pokemon decrypts", allDecrypt())
end

local function caseDeposit(ids)
  if not F.check("deposit: the storage opens", openStorage(ROW_DEPOSIT)) then return end
  -- The party is the Mail holder, two Bulbasaur and the Egg: Down from the first is a Bulbasaur.
  local second = pid(party(1))
  toParty(0)
  summary(1, 1, "dep")
  F.check("deposit: back from the Summary on the second Pokemon", area() == AREA_PARTY and cursor() == 1,
    string.format("area=%d pos=%d", area(), cursor()))
  store(0, "dep")
  F.check("deposit: the storage screen closes", leaveStorage())
  local at = find(second)
  F.check("deposit: that Pokemon is in Box 1, once", #at == 1 and at[1]:sub(1, 1) == "b", table.concat(at, ","))
  F.check("deposit: the letter is still linked to the Mail holder", letterLinked(ids.mail))
  F.check("deposit: every Pokemon decrypts", allDecrypt())
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  local o = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(o, (F.r16(o) & ~7) | 3)
  if not F.check("setup: four Bulbasaur and an Egg", setupParty()) then F.finish(); return end
  local ids = { nick = pid(party(0)), mail = pid(party(1)), egg = pid(party(4)) }
  if not F.check("setup: at the Oldale PC", warpTo(OLDALE_PC)) then F.finish(); return end
  caseMove(ids)
  caseDeposit(ids)
  F.check("control back", hasControl())
  F.check("no crash", not F.reportCrash("end"))
  F.finish()
end)
