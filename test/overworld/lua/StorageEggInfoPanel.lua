-- The PC's START info panel on an Egg: its name reads "Egg", as the party menu and the summary
-- title print it (#1292, the owner's choice B), and no level is left over from the Pokemon the
-- cursor showed before it.
--
-- The panel printed gText_EggNickname, "EGG". PrintDisplayMonLevel skips an Egg without clearing
-- the level window, so moving from Lapras to an Egg left "Lv 40" beside the Egg's name.
--
-- Setup gives a party of Lapras, an Egg and Marill and copies the Egg and Lapras into box 1. The
-- Violet City PC is then used with real input: MOVE POKEMON with START for the panel on the boxed
-- Egg, on Lapras beside it (the control: its name must be found the same way), on the Egg again,
-- on the party's Egg, and on the Egg held by the cursor; WITHDRAW and MOVE ITEMS on the boxed Egg;
-- DEPOSIT on the party's Egg after passing Marill. On each Egg the screen is searched for the name
-- drawn from the ROM's own font: "Egg" must be there and "EGG" must not. Except while the Egg is
-- held (that panel has no level window), the header right of the name, where a level is printed,
-- must be one flat colour.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/StorageEggInfoPanel.lua <rom>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "StorageEggInfoPanel")
local G = require("glyphtext").new(F, S)

local HUB = 100
local MON = S.Pokemon.size
local BOXMON = S.BoxPokemon.size
local PARTY_SIZE = 6
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local REGION_JOHTO = 2
local FLAG_SYS_POKEMON_GET = 0x948
local SPECIES_TOGEPI, SPECIES_LAPRAS, SPECIES_MARILL = 175, 131, 183
local VIOLET_PC = { 78, 4, 11, 2 }
-- The storage menu in its Gen 7 order (OW_PC_MOVE_ORDER).
local PC_MOVE_POKEMON, PC_DEPOSIT, PC_WITHDRAW, PC_MOVE_ITEMS = 0, 1, 2, 3
-- The panel's name window sits right of the box grid; the search covers the right half of the
-- screen's upper part.
local PANEL = { x0 = 112, y0 = 0, x1 = 236, y1 = 80 }
-- The header row right of an Egg's name, where the level window prints "Lv" and the level.
local LEVEL_BAND = { x0 = 178, y0 = 25, x1 = 235, y1 = 38 }

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function partyCount() return F.r8(S.gPartiesCount) end
local function slot(i) return S.gParties + i * MON end
local function boxSlot(i) return F.r32(S.gPokemonStoragePtr) + 4 + i * BOXMON end
local function setRegion(r) F.w8(F.sb2() + S.SaveBlock2.currentRegion, r); F.w32(S.gCurrentRegion, r) end
local function instantText() local a = F.sb2() + S.SaveBlock2.optionsU16; F.w16(a, (F.r16(a) & ~7) | 3) end
local function scriptLive() return F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN end
local function hasControl() return F.ow() and F.r8(S.sLockFieldControls) == 0 and not scriptLive() end
local function storageUp() return F.taskLive(S.Task_PokeStorageMain) end

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0); F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 300 do F.idle(1); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then break end end
end
local function setflag(id) local b = { 0x29 }; le16(b, id); b[#b + 1] = 0x02; runScript(b) end
local function giveEgg(species) local b = { 0x7A }; le16(b, species); b[#b + 1] = 0x02; runScript(b) end
local function createmon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function clearParty()
  for i = 0, PARTY_SIZE - 1 do for o = 0, MON - 4, 4 do F.w32(slot(i) + o, 0) end end
  F.w8(S.gPartiesCount, 0)
end
local function isEgg(a) return (F.r8(a + 19) & 0x04) ~= 0 end
local function warp(p)
  local b = { 0x39, p[1], p[2], 0xFF }; le16(b, p[3]); le16(b, p[4]); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == p[1] and F.mapn() == p[2] and px == p[3] and py == p[4] and hasControl() then F.idle(30); return true end
  end
  return false
end
local function tap(btn, n) F.press(btn, 2); F.idle(n or 40) end
local function toField() for _ = 1, 40 do if hasControl() then return true end; tap("B", 30) end; return hasControl() end

-- Party: Lapras, an Egg, Marill. Box 1: the Egg in slot 0, Lapras in slot 1, the rest empty.
local function buildParty()
  clearParty()
  createmon(SPECIES_LAPRAS, 40, { 57, 58 })
  giveEgg(SPECIES_TOGEPI)
  createmon(SPECIES_MARILL, 20, { 33 })
  F.w8(F.r32(S.gPokemonStoragePtr), 0)
  for i = 0, 29 do for o = 0, BOXMON - 4, 4 do F.w32(boxSlot(i) + o, 0) end end
  for i, src in ipairs({ 1, 0 }) do
    for o = 0, BOXMON - 4, 4 do F.w32(boxSlot(i - 1) + o, F.r32(slot(src) + o)) end
  end
  return partyCount() == 3 and isEgg(slot(1)) and isEgg(boxSlot(0)) and not isEgg(boxSlot(1))
end

-- Where `text` is drawn in the panel area in FONT_SHORT_NARROW, the panel's name font, with one
-- blank column on each side: "x,y", or nil.
local function findLabel(img, text)
  local w, h = G.width("short_narrow", text) + 2, G.height("short_narrow")
  local x, y = G.find(img, PANEL.x0, PANEL.y0, PANEL.x1 - w, PANEL.y1 - h, w, h,
    { { font = "short_narrow", x = 1, y = 0, text = text } })
  return x and string.format("%d,%d", x, y) or nil
end

-- The header band where a level would be: "" when it is one flat colour, else what it holds.
local function levelBandMarks(img)
  local flat = img:getPixel(LEVEL_BAND.x0, LEVEL_BAND.y0) & 0xFFFFFF
  local odd = 0
  for y = LEVEL_BAND.y0, LEVEL_BAND.y1 do
    for x = LEVEL_BAND.x0, LEVEL_BAND.x1 do
      if (img:getPixel(x, y) & 0xFFFFFF) ~= flat then odd = odd + 1 end
    end
  end
  return odd == 0 and "" or string.format("%d pixels differ from %06X", odd, flat)
end

-- The panel must name the Pokemon under the cursor `want`. For an Egg (`never` = "EGG") it must not
-- read "EGG", and unless `held` the level band must be blank.
local function panelNames(tag, want, never, held)
  F.idle(30)
  local img = client.screenshotImage()
  F.shot(tag)
  local at = findLabel(img, want)
  F.check(tag .. ": the info panel reads " .. want, at ~= nil, at or ("no " .. want .. " in the panel"))
  if never then
    local bad = findLabel(img, never)
    F.check(tag .. ": the info panel does not read " .. never, bad == nil, bad or "absent")
    if not held then
      local marks = levelBandMarks(img)
      F.check(tag .. ": no level beside the Egg's name", marks == "", marks)
    end
  end
end

-- Open the PC at the Violet City Center and pick `row` of its storage menu.
local function openStorage(tag, row)
  if not F.check(tag .. ": Violet PC", warp(VIOLET_PC), where()) then return false end
  F.face("Up")
  F.w8(S.sMenu + S.Menu.maxCursorPos, 0)
  for _ = 1, 100 do
    tap("A", 15)
    if F.rs8(S.sMenu + S.Menu.maxCursorPos) == 4 and F.mcur() == 0 then
      for _ = 1, row do tap("Down", 24) end
      tap("A", 160)
      break
    end
  end
  F.idle(60)
  return F.check(tag .. ": storage up", storageUp(), where())
end

F.run(function()
  if not F.boot(HUB) then F.check("fresh boot", false); F.finish(); return end
  setflag(FLAG_SYS_POKEMON_GET)
  instantText()
  setRegion(REGION_JOHTO)
  if not F.check("setup: Violet PC", warp(VIOLET_PC), where()) then F.finish(); return end
  F.check("setup: party and box 1", buildParty())

  if openStorage("move", PC_MOVE_POKEMON) then
    F.shot("move_plain")
    tap("Start", 60)
    panelNames("box_egg", "Egg", "EGG")
    tap("Right", 40)
    panelNames("box_lapras", "Lapras")
    tap("Left", 40)
    panelNames("box_egg_after_lapras", "Egg", "EGG")
    tap("Left", 40)
    panelNames("party_egg", "Egg", "EGG")
    tap("A", 40)
    F.shot("party_egg_menu")
    tap("A", 40)
    panelNames("held_egg", "Egg", "EGG")
    F.idle(90)
    F.shot("held_egg_later")
    -- Put it down in the party's empty third slot (A, then Place): Lapras, Marill, the Egg.
    tap("Down", 40)
    tap("A", 40)
    tap("A", 60)
    F.shot("held_egg_put_down")
    F.check("move: the Egg was put down third", isEgg(slot(2)) and not isEgg(slot(1)) and partyCount() == 3)
    F.check("move: back to the field", toField(), where())
  end
  if openStorage("withdraw", PC_WITHDRAW) then
    tap("Start", 60)
    panelNames("withdraw_egg", "Egg", "EGG")
    F.check("withdraw: back to the field", toField(), where())
  end
  if openStorage("deposit", PC_DEPOSIT) then
    tap("Start", 60)
    tap("Down", 40)
    tap("Down", 40)
    panelNames("deposit_egg", "Egg", "EGG")
    F.check("deposit: back to the field", toField(), where())
  end
  if openStorage("items", PC_MOVE_ITEMS) then
    tap("Start", 60)
    panelNames("items_egg", "Egg", "EGG")
    F.check("items: back to the field", toField(), where())
  end
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
