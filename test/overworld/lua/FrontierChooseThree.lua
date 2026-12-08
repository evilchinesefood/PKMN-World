-- The Battle Frontier's choose-three menu keeps a banned species, an Egg and an over-level Pokemon
-- out, and its confirm takes exactly three different Pokemon (stress pass 21).
--
-- The Tower lobby opens the menu with ChoosePartyForBattleFrontier (VAR_FRONTIER_FACILITY = Tower,
-- 0x8004 = level 50, 0x8005 = three). GetBattleEntryEligibility rules out an Egg, a Pokemon over the
-- level cap and, for a Frontier facility, a species with isFrontierBanned. ChooseHalfPartyForBattle
-- (the multi and e-Reader menu) sets FACILITY_MULTI_OR_EREADER, which bans nothing and has no level
-- cap: run with PW_FC3_SPECIAL=42 to open that menu instead and watch the eligibility checks fail.
--
-- Setup: 0 Kangaskhan "mmmmmmmmmmmm" Lv50, 1 Mewtwo Lv50 (banned), 2 a Togepi Egg, 3 Tauros Lv50,
-- 4 Lapras Lv100 (over the cap), 5 Snorlax Lv50. By real input on the menu, three times:
--   1. A, A on Mewtwo, the Egg and Lapras opens the summary (their menu has no Enter) and picks
--      nothing; B, B comes back to choosing (the summary returns to the Summary/Cancel menu, as in
--      Emerald). Then Kangaskhan, Tauros and Snorlax are entered and Start confirms: the menu closes,
--      the script gets TRUE and the order 1, 4, 6.
--   2. Kangaskhan and Tauros only: Start prints "3 POKeMON are needed." inside the message box and
--      the menu stays; B asks "Cancel the challenge?" and Yes returns FALSE with nothing picked.
--   3. Slot 5 becomes a second Tauros: Kangaskhan, Tauros, Tauros and Start leaves the menu open
--      with a message drawn inside its box; B and Yes cancel.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/FrontierChooseThree.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "FrontierChooseThree")

local HUB_GROUP, MON = 100, S.Pokemon.size
local FLAG_SYS_POKEMON_GET = 0x948
local VAR_FRONTIER_FACILITY = 0x40CF
local SPECIAL = tonumber(os.getenv("PW_FC3_SPECIAL") or "") or 248   -- ChoosePartyForBattleFrontier
local SPECIES_KANGASKHAN, SPECIES_MEWTWO, SPECIES_TOGEPI = 115, 150, 175
local SPECIES_TAUROS, SPECIES_LAPRAS, SPECIES_SNORLAX = 128, 131, 143
local MOVE_TACKLE = 33
local CONTEXT_RUNNING = 1

local function slot(i) return S.gParties + i * MON end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes, frames)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  F.idle(frames or 20)
end
local function createmon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, MOVE_TACKLE); le16(b, 0); le16(b, 0); le16(b, 0)
  b[#b + 1] = 0x02
  runScript(b)
end
local function giveEgg(species) local b = { 0x7A }; le16(b, species); b[#b + 1] = 0x02; runScript(b) end
local function order(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end
local function setNickname(i, name)
  local a = slot(i)
  local t = {}
  for k = 1, #name do t[k] = 0xD5 + name:byte(k) - 97 end
  for k = 0, 9 do F.w8(a + 8 + k, t[k + 1] or 0xFF) end
  local key = F.r32(a) ~ F.r32(a + 4)
  local w = {}
  for k = 0, 11 do w[k] = F.r32(a + 32 + k * 4) ~ key end
  local o = order(F.r32(a))
  w[o[0] + 1] = (w[o[0] + 1] & ~(0xFF << 21)) | ((t[11] or 0xFF) << 21)
  w[o[0] + 2] = (w[o[0] + 2] & ~(0xFF << 22)) | ((t[12] or 0xFF) << 22)
  local sum = 0
  for k = 0, 11 do F.w32(a + 32 + k * 4, w[k] ~ key); sum = sum + (w[k] & 0xFFFF) + (w[k] >> 16) end
  F.w16(a + 28, sum & 0xFFFF)
end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function inParty() return F.cb2() == (S.CB2_UpdatePartyMenu & ~1) end
local function choosing() return inParty() and F.taskLive(S.Task_HandleChooseMonInput) end
local function waitFor(pred, frames) for _ = 1, frames do if pred() then return true end F.idle(2) end return false end
local function tap(b, n) F.press(b, 2); F.idle(n or 40) end
local function picked() local t = {}; for i = 0, 5 do t[#t + 1] = F.r8(S.gSelectedOrderFromParty + i) end; return table.concat(t, ",") end
local function cursor() return F.r8(S.gPartyMenu + 9) end
local function moveTo(p)
  for _ = 1, 12 do
    local c = cursor()
    if c == p then return true end
    tap((c > p and c < 6) and "Up" or "Down", 30)
  end
  return cursor() == p
end
local CH = { [0] = " ", [0xAD] = ".", [0x1B] = "e" }
local function decode(a)
  local t = {}
  for i = 0, 60 do
    local b = F.r8(a + i)
    if b == 0xFF then break end
    if b >= 0xA1 and b <= 0xAA then t[#t + 1] = string.char(48 + b - 0xA1)
    elseif b >= 0xBB and b <= 0xD4 then t[#t + 1] = string.char(65 + b - 0xBB)
    elseif b >= 0xD5 and b <= 0xEE then t[#t + 1] = string.char(97 + b - 0xD5)
    elseif CH[b] then t[#t + 1] = CH[b] else t[#t + 1] = "#" end
  end
  return table.concat(t)
end
-- The party menu's message box (bg 0, x 1, y 15, 28x4 tiles): the rightmost column that is not the
-- box's fill, or nil when the window is not up.
local function messageInk()
  for i = 0, 31 do
    local w = S.gWindows + i * S.Window.stride
    if F.r8(w) == 0 and F.r8(w + 1) == 1 and F.r8(w + 2) == 15 and F.r8(w + 3) == 28 and F.r8(w + 4) == 4 then
      local data = F.r32(w + 8)
      if data == 0 then return nil end
      local function px(x, y)
        local b = F.r8(data + ((x // 8) + (y // 8) * 28) * 32 + (y % 8) * 4 + (x % 8) // 2)
        return (x % 2 == 0) and (b & 0xF) or (b >> 4)
      end
      local fill, right = px(0, 0), -1
      for y = 0, 31 do for x = 0, 223 do if px(x, y) ~= fill and x > right then right = x end end end
      return right
    end
  end
  return nil
end

local function openMenu(tag)
  local b = { 0x16 }; le16(b, VAR_FRONTIER_FACILITY); le16(b, 0)   -- FRONTIER_FACILITY_TOWER
  b[#b + 1] = 0x16; le16(b, 0x8004); le16(b, 0)                     -- FRONTIER_LVL_50
  b[#b + 1] = 0x16; le16(b, 0x8005); le16(b, 3)
  b[#b + 1] = 0x25; le16(b, SPECIAL); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b, 20)
  local ok = waitFor(choosing, 400)
  F.idle(40)
  F.shot(tag .. "_open")
  return F.check(tag .. ": the choose-three menu is up", ok)
end
local function enter(tag, p)
  if not F.check(string.format("%s: the cursor reaches slot %d", tag, p), moveTo(p)) then return end
  tap("A", 50); tap("A", 60)
  F.shot(string.format("%s_entered_%d", tag, p))
end
-- Leave by B and Yes; the script must get FALSE and nothing picked.
local function cancel(tag)
  tap("B", 60)
  for _ = 1, 60 do if decode(S.gStringVar4):find("Cancel the challenge", 1, true) or not inParty() then break end F.idle(4) end
  F.idle(60); F.shot(tag .. "_cancel")
  tap("A", 60)
  local back = waitFor(hasControl, 600)
  F.check(tag .. ": B and Yes cancel back to the field", back)
  F.check(tag .. ": the script gets FALSE and nothing picked", F.r16(S.gSpecialVar_Result) == 0 and picked() == "0,0,0,0,0,0",
    string.format("result=%d picked=%s", F.r16(S.gSpecialVar_Result), picked()))
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  do local b = { 0x29 }; le16(b, FLAG_SYS_POKEMON_GET); b[#b + 1] = 0x02; runScript(b) end
  for i = 0, 5 do for o = 0, MON - 4, 4 do F.w32(slot(i) + o, 0) end end
  F.w8(S.gPartiesCount, 0)
  createmon(SPECIES_KANGASKHAN, 50); setNickname(0, "mmmmmmmmmmmm")
  createmon(SPECIES_MEWTWO, 50); giveEgg(SPECIES_TOGEPI)
  createmon(SPECIES_TAUROS, 50); createmon(SPECIES_LAPRAS, 100); createmon(SPECIES_SNORLAX, 50)
  F.check("setup: six in the party with the Egg third", F.r8(S.gPartiesCount) == 6 and (F.r8(slot(2) + 19) & 4) ~= 0,
    "count=" .. F.r8(S.gPartiesCount))
  F.idle(30); F.ensureFree()

  -- 1. The ineligible three open only their summary; three eligible ones confirm.
  if openMenu("three") then
    for _, e in ipairs({ { 1, "Mewtwo (banned)" }, { 2, "the Egg" }, { 4, "Lapras Lv100 (over the cap)" } }) do
      local p, name = e[1], e[2]
      if F.check(string.format("three: the cursor reaches %s", name), moveTo(p)) then
        tap("A", 50); F.shot("three_menu_" .. p)
        F.press("A", 2)
        local left = waitFor(function() return not inParty() end, 120)
        F.check("three: A, A on " .. name .. " opens the summary, not Enter", left and picked() == "0,0,0,0,0,0",
          string.format("left=%s picked=%s", tostring(left), picked()))
        if left then
          -- As in Emerald, the summary returns to the Pokemon's Summary/Cancel menu; B closes it.
          F.idle(60); F.press("B", 2)
          waitFor(inParty, 300); F.idle(60); F.shot("three_back_" .. p)
          tap("B", 40)
          F.check("three: B, B returns to choosing", waitFor(choosing, 200))
          F.idle(20)
        else
          tap("B", 40)
        end
      end
    end
    for _, p in ipairs({ 0, 3, 5 }) do enter("three", p) end
    F.check("three: Kangaskhan, Tauros and Snorlax are picked", picked() == "1,4,6,0,0,0", "picked=" .. picked())
    tap("Start", 10)
    local back = waitFor(hasControl, 600)
    F.check("three: Start confirms back to the field", back)
    F.check("three: the script gets TRUE and the order 1, 4, 6",
      F.r16(S.gSpecialVar_Result) == 1 and picked() == "1,4,6,0,0,0",
      string.format("result=%d picked=%s", F.r16(S.gSpecialVar_Result), picked()))
  end

  -- 2. Two picked: Start says three are needed and keeps the menu.
  F.idle(30)
  if openMenu("two") then
    for _, p in ipairs({ 0, 3 }) do enter("two", p) end
    tap("Start", 90); F.shot("two_start")
    local msg = decode(S.gStringVar4)
    F.check('two: Start prints "3 POKeMON are needed."', msg == "3 POKeMON are needed.", "msg=" .. msg)
    local ink = messageInk()
    F.check("two: the message is drawn inside its box", ink ~= nil and ink > 40 and ink < 208, "ink=" .. tostring(ink))
    F.check("two: the menu stays with two picked", inParty() and picked() == "1,4,0,0,0,0", "picked=" .. picked())
    tap("A", 60)
    cancel("two")
  end

  -- 3. Two of one species: Start keeps the menu with a message.
  F.idle(30)
  for o = 0, MON - 4, 4 do F.w32(slot(5) + o, F.r32(slot(3) + o)) end
  if openMenu("dup") then
    for _, p in ipairs({ 0, 3, 5 }) do enter("dup", p) end
    F.check("dup: three are picked", picked() == "1,4,6,0,0,0", "picked=" .. picked())
    tap("Start", 90); F.shot("dup_start")
    local ink = messageInk()
    F.check("dup: Start answers with a message inside its box", ink ~= nil and ink > 40 and ink < 208, "ink=" .. tostring(ink))
    F.check("dup: the menu stays open", inParty())
    tap("A", 60)
    cancel("dup")
  end
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
