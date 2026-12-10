-- The decoration shops with real input: Lilycove Department Store 5F's doll clerk (the "You wanted
-- ...?" shop) and Fortree's desk clerk (the "... is it?" shop). At each, with one dollar short of the
-- first item the clerk must refuse with "You don't have enough money." and charge nothing; with the
-- exact price she must quote it and sell it into the PC (one more in the category, money 0); with that
-- category's PC space full (40 dolls, 10 desks) she must say the space is full and charge nothing.
-- Every step must end back in the field with control and a walkable map.
--
-- Setup (money, the PC's decoration lists, the warp to the counter) is by RAM or script; every talk,
-- menu choice, list pick and Yes is real input.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/DecorShopStress.lua <rom> [--env PW_DS_SHOP=<lilycove|fortree>]
-- With no PW_DS_SHOP the case name (PW_CASE_NAME, e.g. DecorShopFortree) picks the shop; with
-- neither, both run.

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "DecorShopStress"
local F = require("lib").new(S, CASE)

local HUB_GROUP = 100
local CONTEXT_SHUTDOWN = 2
local FLAG_SYS_POKEMON_GET, FLAG_SYS_B_DASH = 0x948, 0x9A8

-- ---- RAM ------------------------------------------------------------------------------------
local function key32() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ key32()) end
local function flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  if on == nil then return (F.r8(a) & m) ~= 0 end
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function findTask(fn)
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (fn & ~1) then return a end
  end
  return nil
end
local function scriptLive()
  local p = F.r32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr)
  return F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN and p >= 0x08000000 and p < 0x0A000000
end
local function fieldFree() return F.ow() and not scriptLive() and F.r8(S.sLockFieldControls) == 0 end
local function yesNoUp() return findTask(S.Task_HandleYesNoInput) ~= nil end
local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes, frames)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  for _ = 1, 300 do F.idle(2); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then break end end
  F.idle(frames or 6)
end
-- createmon 0, slot, species, level with gender, ability number and four moves.
local function warpXY(g, m, x, y, tag)
  for _ = 1, 3 do
    runScript({ 0x39, g, m, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 }, 2)
    for _ = 1, 600 do
      F.idle(2)
      local px, py = F.pos()
      if F.ow() and F.grp() == g and F.mapn() == m and px == x and py == y and fieldFree() then F.idle(30); return true end
    end
  end
  F.shot(tag .. "_warpfail")
  return false
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end

-- gStringVar4 as text.
local CH = {}
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
CH[0x00] = " "; CH[0xAB] = "!"; CH[0xAC] = "?"; CH[0xAD] = "."; CH[0xAE] = "-"; CH[0xB0] = "..."
CH[0xB4] = "'"; CH[0xB8] = ","; CH[0x1B] = "e"; CH[0xF0] = ":"; CH[0xB7] = "$"
CH[0xFE] = " "; CH[0xFA] = " "; CH[0xFB] = " "
local function text(base)
  base = base or S.gStringVar4
  local s, i = {}, 0
  while i < 400 do
    local c = F.r8(base + i)
    if c == 0xFF then break end
    if c == 0xFC then
      local k = F.r8(base + i + 1)
      i = i + ((k == 0x04) and 4 or (k == 0x0B or k == 0x10) and 3 or (k == 0x07 or k == 0x09 or k == 0x0A or k == 0x0F or k >= 0x15) and 1 or 2)
    else
      s[#s + 1] = CH[c] or "?"
    end
    i = i + 1
  end
  return (table.concat(s):gsub("%s+", " "))
end


-- gDecorationInventories[category]: { u8 *items; u8 size; }
local function inv(cat) local a = S.gDecorationInventories + cat * 8; return F.r32(a), F.r8(a + 4) end
local function decorCount(cat, id)
  local items, size = inv(cat)
  local n = 0
  for i = 0, size - 1 do local v = F.r8(items + i); if v ~= 0 and (id == nil or v == id) then n = n + 1 end end
  return n
end
local function fillDecor(cat, id)
  local items, size = inv(cat)
  for i = 0, size - 1 do F.w8(items + i, id) end
end
local function clearDecor(cat)
  local items, size = inv(cat)
  for i = 0, size - 1 do F.w8(items + i, 0) end
end

local function buyListUp() return F.cb2() == S.CB2_BuyMenu and findTask(S.Task_BuyMenu) ~= nil end

-- Talk to the clerk, BUY, pick the first row and answer YES to whatever she asks, then leave the
-- list and the shop menu. Returns everything she said.
local function shopOnce(sh, tag)
  local seen, last = {}, nil
  local function note()
    local s = text()
    if s ~= last then last = s; if #s > 0 then seen[#seen + 1] = s end end
  end
  F.w8(S.gStringVar4, 0xFF)
  if not warpXY(sh.map[1], sh.map[2], sh.talk[1], sh.talk[2], tag) then return nil end
  F.face("Up"); F.idle(10)
  F.press("A", 2)
  -- "How may I serve you?" waits for A, then the BUY / QUIT menu (BUY is the first row).
  for i = 1, 300 do
    note()
    if findTask(S.Task_ShopMenu) then break end
    if i % 10 == 0 then F.press("A", 2) else F.idle(4) end
  end
  F.idle(20)
  F.press("A", 2)
  for _ = 1, 600 do if buyListUp() then break end; F.idle(2) end
  F.idle(30)
  F.shot(tag .. "_list")
  if not buyListUp() then F.L("  " .. tag .. ": the buy list never opened, cb2=" .. string.format("%08X", F.cb2())); return table.concat(seen, " | ") end
  F.press("A", 2); F.idle(20)
  local yes = 0
  for i = 1, 900 do
    note()
    if F.reportCrash(tag) then break end
    if i > 10 and buyListUp() then break end
    if yesNoUp() then
      yes = yes + 1
      F.idle(10); F.shot(tag .. "_confirm")
      F.press("A", 2); F.idle(20)
    elseif i % 20 == 0 then
      F.press("A", 2)
    else
      F.idle(1)
    end
  end
  note()
  F.shot(tag .. "_after")
  F.L(string.format("  %s: %d yes/no prompt(s)", tag, yes))
  -- Leave: B out of the list, then B on the shop menu.
  for _ = 1, 40 do
    note()
    if fieldFree() then F.idle(20); if fieldFree() then break end end
    F.press("B", 2); F.idle(30)
  end
  return table.concat(seen, " | ")
end
local function has(s, w) return s ~= nil and s:upper():find(w:upper(), 1, true) ~= nil end

local SHOPS = {
  lilycove = { tag = "lilycove", map = { 13, 20 }, talk = { 7, 3 }, cat = 6, id = 76, other = 77, name = "PICHU DOLL", price = 3000,
    ask = "You wanted PICHU DOLL?" },
  fortree = { tag = "fortree", map = { 12, 3 }, talk = { 1, 3 }, cat = 0, id = 1, other = 2, name = "SMALL DESK", price = 3000,
    ask = "SMALL DESK, is it?" },
}

local function shopCase(sh)
  local tag = sh.tag
  clearDecor(sh.cat)

  setMoney(sh.price - 1)
  local said = shopOnce(sh, tag .. "_short")
  F.L("  " .. tag .. " short said: " .. tostring(said))
  F.check(tag .. ": one dollar short is refused and nothing is charged or sent",
    has(said, "enough money") and F.money() == sh.price - 1 and decorCount(sh.cat) == 0,
    string.format("money=%d count=%d", F.money(), decorCount(sh.cat)))
  F.check(tag .. ": control after the refusal", fieldFree(), where())

  setMoney(sh.price)
  said = shopOnce(sh, tag .. "_exact")
  F.L("  " .. tag .. " exact said: " .. tostring(said))
  F.check(tag .. ": the clerk asks about the " .. sh.name .. " and its price", has(said, sh.ask) and has(said, "That'll be $3,000."), tostring(said))
  F.check(tag .. ": the exact price buys it, sends it to the PC and leaves $0",
    F.money() == 0 and decorCount(sh.cat, sh.id) == 1 and decorCount(sh.cat) == 1,
    string.format("money=%d count=%d", F.money(), decorCount(sh.cat, sh.id)))
  F.check(tag .. ": control after the purchase", fieldFree(), where())

  fillDecor(sh.cat, sh.other)
  local _, size = inv(sh.cat)
  setMoney(100000)
  said = shopOnce(sh, tag .. "_full")
  F.L("  " .. tag .. " full said: " .. tostring(said))
  F.check(tag .. ": with " .. size .. " in the PC the space is full and nothing is charged",
    has(said, "space for") and has(said, "full") and F.money() == 100000 and decorCount(sh.cat, sh.id) == 0 and decorCount(sh.cat) == size,
    string.format("money=%d count=%d/%d", F.money(), decorCount(sh.cat), size))
  F.check(tag .. ": control after the full refusal", fieldFree(), where())
  local ok = F.step("Down") or F.step("Left") or F.step("Right")
  F.check(tag .. ": the field is walkable afterwards", ok, where())
  F.check(tag .. ": no crash", not F.crashScreen())
end

local want = os.getenv("PW_DS_SHOP")
if not want or want == "" then
  want = nil
  for _, r in ipairs({ "lilycove", "fortree" }) do
    if CASE:lower():find(r, 1, true) then want = r end
  end
end
if not F.boot(HUB_GROUP) then F.finish() return end
flag(FLAG_SYS_POKEMON_GET, true)
flag(FLAG_SYS_B_DASH, true)
instantText()
for _, name in ipairs({ "lilycove", "fortree" }) do
  if not want or want == name then
    F.L("== " .. name)
    shopCase(SHOPS[name])
    if F.reportCrash(name .. " end") then break end
  end
end
F.L(string.format("  frames used: %d", emu.framecount()))
F.finish()
