-- Moving the party menu's cursor must not show the last Pokemon's picture in the next one's colours.
--
-- The party menu draws the chosen Pokemon's picture (a 64x64 sprite and its shadow) on the right.
-- On every cursor move UpdatePartyMonSprite destroyed the old sprites, decompressed the new picture
-- for the shadow, loaded the new palette, then decompressed the same picture again for the sprite.
-- The two decompressions run past VBlank, and that VBlank loaded the new palette while the old
-- sprites' OAM and tiles were still on screen: for one frame the last Pokemon's shape showed in the
-- new Pokemon's colours (a Bulbasaur in Pikachu's yellow, a Pikachu in Bulbasaur's teal).
--
-- Setup builds a party of six species; the party opens from the Start menu and the cursor walks down
-- and back up by real input. After each press the suite reads the hardware itself for six frames:
-- the picture sprite's OAM entry (the one 64x64 sprite drawn normally at priority 1; the shadow is
-- the blended one), a hash of its tiles in OBJ VRAM and a hash of its palette in palette RAM. A frame
-- whose palette changed while the OAM tile and the VRAM tiles did not is a frame of the old picture
-- in the new colours. Every step must also really change
-- the picture, so the check cannot pass on a screen that never redraws.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/PartyMenuPictureSwapFrames.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "PartyMenuPictureSwapFrames")

local HUB_GROUP = 100
local MON = S.Pokemon.size
local USM_ICO_PARTY = 1
local FLAG_SYS_POKEMON_GET = 0x948
local MOVE_TACKLE = 33
-- Six shapes and six palettes, none with a palette-flash animation (Pikachu's yellow flash changes
-- its palette on purpose and would read as a stale frame): Bulbasaur, Charmander, Kangaskhan,
-- Gyarados, Blissey, Eevee.
local SPECIES = { 1, 4, 115, 130, 242, 133 }
local OAM, OBJ_VRAM, OBJ_PLTT = 0x07000000, 0x06010000, 0x05000200

local function slot(i) return S.gParties + i * MON end
local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  F.idle(20)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, 1 << 17)
  le16(b, MOVE_TACKLE)
  b[#b + 1] = 0x02
  runScript(b)
end

local function inParty() return F.cb2() == (S.CB2_UpdatePartyMenu & ~1) end

-- The picture sprite as the hardware shows it this frame: OAM tile, tile hash, palette hash.
local function picture()
  for o = 0, 127 do
    local a0, a1, a2 = F.r16(OAM + o * 8), F.r16(OAM + o * 8 + 2), F.r16(OAM + o * 8 + 4)
    local hidden = (a0 & 0x300) == 0x200
    local normal = ((a0 >> 10) & 3) == 0
    if not hidden and normal and (a0 >> 14) == 0 and (a1 >> 14) == 3 and ((a2 >> 10) & 3) == 1 then
      local tile, pal = a2 & 0x3FF, a2 >> 12
      local vh, ph = 0, 0
      for b = 0, 2047, 4 do vh = (vh * 31 + F.r32(OBJ_VRAM + tile * 32 + b)) & 0xFFFFFFFF end
      for c = 0, 15 do ph = (ph * 31 + F.r16(OBJ_PLTT + pal * 32 + c * 2)) & 0xFFFFFFFF end
      return { tile = tile, vram = vh, pltt = ph }
    end
  end
  return nil
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  do local b = { 0x29 }; le16(b, FLAG_SYS_POKEMON_GET); b[#b + 1] = 0x02; runScript(b) end
  for i = 0, 5 do for o = 0, MON - 4, 4 do F.w32(slot(i) + o, 0) end end
  F.w8(S.gPartiesCount, 0)
  for _, sp in ipairs(SPECIES) do createMon(sp, 50) end
  F.check("setup: six in the party", F.r8(S.gPartiesCount) == 6, tostring(F.r8(S.gPartiesCount)))
  F.idle(30); F.ensureFree()

  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_PARTY) then F.check("the Start menu offers the party", false); F.finish(); return end
  F.press("A", 2)
  for _ = 1, 200 do F.idle(3); if inParty() then break end end
  F.idle(90)
  F.check("the party menu opened", inParty(), string.format("cb2=%08X", F.cb2()))
  F.check("the picture sprite is on screen", picture() ~= nil)

  local stale, unchanged, steps = {}, {}, 0
  local moves = { "Down", "Down", "Down", "Down", "Down", "Up", "Up", "Up", "Up", "Up" }
  for k, dir in ipairs(moves) do
    local before = picture()
    F.press(dir, 1)
    joypad.set({})
    local prev = before
    local trace = {}
    for f = 0, 5 do
      local now = picture()
      trace[#trace + 1] = now and string.format("%d/%08X/%08X", now.tile, now.vram, now.pltt) or "none"
      if prev and now and now.pltt ~= prev.pltt and now.tile == prev.tile and now.vram == prev.vram then
        stale[#stale + 1] = string.format("%d%s f%d", k, dir, f)
        if #stale <= 2 then F.shot(string.format("stale_%d_%s_f%d", k, dir, f)) end
      end
      prev = now or prev
      emu.frameadvance()
    end
    F.idle(40)
    local after = picture()
    if os.getenv("PW_PMPS_TRACE") then F.L(string.format("  step %d %s: %s -> after %s", k, dir, table.concat(trace, " "),
      after and string.format("%d/%08X/%08X", after.tile, after.vram, after.pltt) or "none")) end
    steps = steps + 1
    if not (before and after and after.vram ~= before.vram and after.pltt ~= before.pltt) then
      unchanged[#unchanged + 1] = k .. dir
    end
  end
  F.L(string.format("  %d steps, stale frames: %s", steps, #stale > 0 and table.concat(stale, ", ") or "none"))
  F.check("every cursor move redraws the picture in new tiles and colours", #unchanged == 0, table.concat(unchanged, ","))
  F.check("no frame shows the last picture in the next Pokemon's colours", #stale == 0, table.concat(stale, ", "))

  for _ = 1, 20 do
    if F.ow() then break end
    F.press("B", 2); F.idle(30)
  end
  F.check("back on the field", F.ow())
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
