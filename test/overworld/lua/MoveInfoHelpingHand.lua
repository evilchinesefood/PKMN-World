-- The battle move menu's info box (L on a move) and the summary's move page, for Helping Hand.
--
-- The move's description read "Boosts the power of ally / recipient's moves.", which drops the
-- article pokeemerald's line has ("Boosts the power of the / recipient's moves.",
-- src/data/text/move_descriptions.h). The suite fights a wild battle by real input with a lead whose
-- first move is Helping Hand, opens FIGHT, presses L on the move and reads the box's text from
-- gDisplayedStringBattle once it has printed: its last two lines must be pokeemerald's. Then it
-- closes the box, runs, and checks control comes back. Tackle's box is read as the control (its text
-- is unchanged), so a check that passes on any text fails.
--
-- Setup is the party (createmon, then the moves written into the Pokemon's attack substruct) and the
-- wild battle script; FIGHT, L, B and RUN are real presses.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "MoveInfoHelpingHand")

local MON = S.Pokemon.size
local SCRIPT_BUF = S.gStringVar4 + 960
local EOS = 0xFF
local SPECIES_LAPRAS, SPECIES_RATTATA = 131, 19
local MOVE_HELPING_HAND, MOVE_TACKLE = 270, 33
local WANT = {
  [MOVE_HELPING_HAND] = "Boosts the power of the/recipient's moves.",
  [MOVE_TACKLE] = "Charges the foe with a full-/body tackle.",
}

local DECODE = { [0x00] = " ", [0xAD] = ".", [0xB8] = ",", [0xAB] = "!", [0xAC] = "?", [0xB4] = "'", [0xAE] = "-",
  [0xFE] = "/", [0xBA] = "/", [0xF0] = ":" }
for i = 0, 25 do DECODE[0xBB + i] = string.char(65 + i); DECODE[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do DECODE[0xA1 + i] = string.char(48 + i) end
-- Battle text: control codes (0xFC and its argument bytes) are skipped.
local CTRL_ARGS = { [0x01] = 1, [0x02] = 1, [0x03] = 1, [0x04] = 3, [0x05] = 1, [0x06] = 1, [0x08] = 1, [0x0B] = 2,
  [0x0C] = 1, [0x0D] = 1, [0x10] = 2, [0x11] = 2, [0x12] = 1, [0x13] = 1, [0x14] = 1 }
local function text(a, n)
  local o, i = {}, 0
  while i < (n or 300) do
    local c = F.r8(a + i)
    if c == EOS then break end
    if c == 0xFC then
      i = i + 2 + (CTRL_ARGS[F.r8(a + i + 1)] or 0)
    else
      o[#o + 1] = DECODE[c] or string.format("<%02X>", c)
      i = i + 1
    end
  end
  return table.concat(o)
end

local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
end
local function createMon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, 0)
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
end
local function hasControl() return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= 0 end

-- The lead's moves: Helping Hand, Tackle, none, none, with PP.
local function setMoves(i, m1, m2)
  local a = S.gParties + i * MON
  local key = F.r32(a) ~ F.r32(a + 4)
  local w = {}
  for k = 0, 11 do w[k] = F.r32(a + 32 + k * 4) ~ key end
  local att = F.r8(S.sSubstructOffsets + 1 * 24 + F.r32(a) % 24) * 3
  w[att] = m1 | (m2 << 16)
  w[att + 1] = 0
  w[att + 2] = 20 | (35 << 8)
  local sum = 0
  for k = 0, 11 do F.w32(a + 32 + k * 4, w[k] ~ key); sum = sum + (w[k] & 0xFFFF) + (w[k] >> 16) end
  F.w16(a + 28, sum & 0xFFFF)
end

local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function controller() return F.r32(S.gBattlerControllerFuncs) & ~1 end
local function atAction()
  local cb = controller()
  for _, fn in ipairs(S.ActionInputFunctions) do if cb == (fn & ~1) then return true end end
  return false
end
local function atMove() return controller() == (S.HandleInputChooseMove & ~1) end
local function waitFor(pred, n) for _ = 1, n or 900 do if pred() then F.idle(10); return pred() end; F.idle(1) end; return false end
local function tap(b, gap) F.press(b, 2); F.idle(gap or 20) end

-- Open the info box on move slot `slot` (0 top left, 1 top right) and return the text it shows.
local function readInfo(slot, tag)
  for _ = 1, 8 do if F.r8(S.gMoveSelectionCursor) == slot then break end; tap(slot == 0 and "Left" or "Right", 16) end
  F.w8(S.gDisplayedStringBattle, EOS)
  tap("L", 90)
  local t = text(S.gDisplayedStringBattle, 300)
  F.shot(tag .. "_info")
  tap("B", 30)
  F.L(string.format("  %s box: %s", tag, t))
  return t
end

F.run(function()
  if not F.boot(100) then F.finish(); return end
  for off = 0, 6 * MON - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
  createMon(SPECIES_LAPRAS, 100)
  setMoves(0, MOVE_HELPING_HAND, MOVE_TACKLE)
  F.check("the lead is a Lapras", F.r8(S.gPartiesCount) == 1, tostring(F.r8(S.gPartiesCount)))

  runScript({ 0xB6, SPECIES_RATTATA & 255, SPECIES_RATTATA >> 8, 2, 0, 0, 0, 0, 0, 0, 0, 0xB7, 0x02 })
  local up = false
  for _ = 1, 3000 do
    if inBattle() and atAction() then up = true; break end
    if F.reportCrash("battle") then break end
    if inBattle() then F.press("B", 2); F.idle(14) else F.idle(2) end
  end
  if not F.check("the wild battle reaches the action menu", up) then F.finish(); return end
  F.idle(30)
  for _ = 1, 4 do if F.r8(S.gActionSelectionCursor) == 0 then break end; tap("Up"); tap("Left") end
  tap("A", 40)
  if not F.check("FIGHT opens the move menu", waitFor(atMove, 300)) then F.finish(); return end

  local hh = readInfo(0, "helping_hand")
  local tackle = readInfo(1, "tackle")
  local function tail(t, want) return t:sub(-#want) == want end
  F.check("Tackle's box ends with its description (control)", tail(tackle, WANT[MOVE_TACKLE]), tackle)
  F.check("Helping Hand's box ends with \"the recipient's moves\"", tail(hh, WANT[MOVE_HELPING_HAND]), hh)
  F.check("the move menu is back after B", waitFor(atMove, 120))

  -- Leave: B to the action menu, then RUN (slot 3), which a level 100 lead always wins.
  tap("B", 40)
  waitFor(atAction, 300)
  for _ = 1, 6 do if F.r8(S.gActionSelectionCursor) == 3 then break end; tap("Down"); tap("Right") end
  tap("A", 40)
  local back = false
  for _ = 1, 3000 do
    if hasControl() then F.idle(30); back = hasControl(); if back then break end end
    if F.reportCrash("run") then break end
    if not F.ow() and inBattle() then F.press("B", 2); F.idle(14) else F.idle(2) end
  end
  F.check("the field comes back after RUN", back)
  F.check("no crash screen", not F.reportCrash("end"))
  F.finish()
end)
