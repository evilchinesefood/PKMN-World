-- The Battle Pyramid's HELD ITEM list names the held item in whole lines, whatever the Pokemon's name.
--
-- Choosing a Pokemon in the list prints "<mon> is already holding / one <item>." (#1263) in a
-- 20-tile window, sAlreadyHoldingOneMsgWindowTemplate, with the Take/Toss window right after it.
-- The line break was laid out for Emerald's 10-character names, but the naming screen takes 12
-- (POKEMON_NAME_LENGTH): on master a twelve-W nickname cuts the first line to "... is already
-- holdir", and the species Dudunsparce loses the last column of its "g" (#1312).
--
-- Setup: a party of a Bulbasaur, a Dudunsparce and a Bulbasaur nicknamed WWWWWWWWWWWW (the box
-- mon's ten nickname bytes and the 11th and 12th characters in substruct 0), each holding a Hyper
-- Potion, and Instant text; the list is opened by `special BattlePyramidChooseMonHeldItems`, as the
-- Pyramid lobby's won-challenge script does. By real input: A on each Pokemon, then B and Down.
-- Oracle: each line of the message, as the game expanded it into gStringVar4, is drawn from the
-- ROM's font (glyphtext.lua) at the window's text origin, line height 16, and must show exactly so
-- on the screen; a line wider than the window runs into its frame and cannot. Control: Bulbasaur's
-- lines fit either way, so they prove the origin and line height.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/PyramidHeldItemLongName.lua <rom.gba>
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "PyramidHeldItemLongName")
local G = require("glyphtext").new(F, S)

local CONTEXT_SHUTDOWN = 2
local SCRIPT_BUF = S.gStringVar4 + 960
local SPECIAL_CHOOSE_HELD = 0x1CA -- SPECIAL_BattlePyramidChooseMonHeldItems
local ITEM_HYPER_POTION = 30
local MOVE_TACKLE = 33
local SPECIES_BULBASAUR, SPECIES_DUDUNSPARCE = 1, 1373
local CHAR_W = 0xD1
local WINDOWS_MAX = 32
local TEXT_X, TEXT_Y, LINE_H = 8, 121, 16 -- window at tile (1,15), text printed at (0,1)
local PARTY = {
  { species = SPECIES_BULBASAUR, name = "Bulbasaur" },
  { species = SPECIES_DUDUNSPARCE, name = "Dudunsparce" },
  { species = SPECIES_BULBASAUR, name = "WWWWWWWWWWWW", twelveW = true },
}

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(b, waitControl)
  for i, v in ipairs(b) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0); F.w8(S.sGlobalScriptContext + 1, 1); F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  if waitControl then for _ = 1, 200 do F.idle(4); if hasControl() then break end end end
end
-- createmon with a held item (flag bit 0) and Tackle.
local function createMon(species)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, 50)
  le32(b, 1 | (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, ITEM_HYPER_POTION)
  le16(b, MOVE_TACKLE); le16(b, 0); le16(b, 0); le16(b, 0)
  b[#b + 1] = 0x02
  runScript(b, true)
end
-- Rewrites one word of a substruct, re-encrypts it and recomputes the checksum.
local function editSubstruct(mon, sub, off, fn)
  local pid = F.r32(mon)
  local key = pid ~ F.r32(mon + 4)
  local idx = F.r8(S.sSubstructOffsets + sub * 24 + pid % 24)
  local word = mon + 32 + idx * 12 + (off & ~3)
  F.w32(word, fn(F.r32(word) ~ key) ~ key)
  local sum = 0
  for o = 32, 76, 4 do
    local w = F.r32(mon + o) ~ key
    sum = sum + (w & 0xFFFF) + (w >> 16)
  end
  F.w16(mon + 28, sum & 0xFFFF)
end
-- Ten W's in the box mon's nickname, the 11th (bits 21-28 of word 4) and 12th (bits 22-29 of
-- word 8) in substruct 0 (include/pokemon.h).
local function nameTwelveW(mon)
  for i = 0, 9 do F.w8(mon + 8 + i, CHAR_W) end
  editSubstruct(mon, 0, 4, function(v) return (v & ~(0xFF << 21)) | (CHAR_W << 21) end)
  editSubstruct(mon, 0, 8, function(v) return (v & ~(0xFF << 22)) | (CHAR_W << 22) end)
end

local DECODE = { [0x00] = " ", [0xAD] = ".", [0xB8] = ",", [0xAB] = "!", [0xAC] = "?", [0xB4] = "'", [0xAE] = "-" }
for i = 0, 25 do DECODE[0xBB + i] = string.char(65 + i); DECODE[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do DECODE[0xA1 + i] = string.char(48 + i) end
-- The message's lines, split at each newline.
local function messageLines()
  local lines, cur = {}, {}
  for i = 0, 199 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    if c == 0xFE then lines[#lines + 1] = table.concat(cur); cur = {}
    else cur[#cur + 1] = DECODE[c] or string.format("<%02X>", c) end
  end
  lines[#lines + 1] = table.concat(cur)
  return lines
end

local function inPartyMenu()
  local c = F.cb2()
  return c == (S.CB2_UpdatePartyMenu & ~1) or c == (S.CB2_InitPartyMenu & ~1)
end
local function holdingWindowUp()
  for i = 0, WINDOWS_MAX - 1 do
    local w = S.gWindows + i * S.Window.stride
    if F.r8(w + S.Window.bg) == 0 and F.r8(w + S.Window.tilemapLeft) == 1 and F.r8(w + S.Window.tilemapTop) == 15
      and F.r8(w + S.Window.width) == 20 and F.r8(w + S.Window.height) == 4 and F.r32(w + S.Window.tileData) ~= 0 then
      return true
    end
  end
  return false
end
local function waitFor(pred, n) for _ = 1, n or 600 do if pred() then return true end F.idle(1) end return pred() end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  for _ = 1, 10 do F.press("B", 3); F.idle(20) end
  local opt = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(opt, (F.r16(opt) & ~7) | 3)
  for off = 0, 6 * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
  for i, m in ipairs(PARTY) do
    createMon(m.species)
    if m.twelveW then nameTwelveW(S.gParties + (i - 1) * S.Pokemon.size) end
  end
  if not F.check("setup: three Pokemon holding Hyper Potions", F.r8(S.gPartiesCount) == 3,
    "party " .. F.r8(S.gPartiesCount)) then F.finish(); return end

  runScript({ 0x25, SPECIAL_CHOOSE_HELD & 0xFF, SPECIAL_CHOOSE_HELD >> 8, 0x27, 0x02 }, false)
  if not F.check("the HELD ITEM list opens",
    waitFor(function() return inPartyMenu() and F.taskLive(S.Task_HandleChooseMonInput) end, 900)) then
    F.finish(); return
  end
  F.idle(30)

  for i, m in ipairs(PARTY) do
    F.w8(S.gStringVar4, 0xFF)
    F.press("A", 2)
    local up = waitFor(holdingWindowUp, 300)
    F.idle(40)
    F.shot("held_" .. m.name)
    local lines = messageLines()
    F.L(string.format("  %s: %q", m.name, table.concat(lines, " / ")))
    if F.check(m.name .. ": A shows the message naming the Hyper Potion", up and #lines == 2
      and lines[1]:find(m.name, 1, true) == 1 and (lines[1] .. " " .. lines[2]):find("Hyper Potion.", 1, true) ~= nil,
      table.concat(lines, " / ")) then
      local img = client.screenshotImage()
      for l, line in ipairs(lines) do
        local w = G.width("normal", line)
        local ok, why = G.matches(img, TEXT_X, TEXT_Y + (l - 1) * LINE_H, w, 13, { { font = "normal", x = 0, y = 0, text = line } })
        F.check(string.format("%s: line %d \"%s\" (%d px) shows whole in the window", m.name, l, line, w), ok, why or "")
      end
    end
    F.press("B", 2); F.idle(40)
    if i < #PARTY then F.press("Down", 2); F.idle(30) end
  end
  for _ = 1, 10 do if hasControl() then break end F.press("B", 2); F.idle(40) end
  F.check("B leaves the list with control in the field", hasControl())
  F.check("no crash screen", not F.reportCrash("end"))
  F.L(string.format("  %d frames", emu.framecount()))
  F.finish()
end)
