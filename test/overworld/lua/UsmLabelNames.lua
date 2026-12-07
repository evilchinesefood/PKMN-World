-- The graphical Start menu's icon labels name each entry the way the rest of the game does.
--
-- Every icon is selected with real D-pad presses and the label the menu prints for it
-- (sUsmMenuItems[icon].label, the string Usm_PrintIconLabel draws) is compared byte for byte with
-- the classic Start menu's name for the same entry (gText_MenuPokedex and the rest in
-- src/strings.c). Party and Trainer are the graphical menu's own words for "Pokemon" and the
-- player's name, and Story has no classic row, so those three are logged, not compared.
-- The DexNav label read "Dexnav" beside "PokéNav", where the classic menu says "DexNav".
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/UsmLabelNames.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "UsmLabelNames")

local SYS = 0x948
local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKEDEX_GET, FLAG_SYS_POKENAV_GET = SYS, SYS + 1, SYS + 2
local FLAG_SYS_DEXNAV_GET = SYS + 0xBE
local MENU_ITEM_SIZE, LABEL_OFFSET = 16, 8   -- struct Usm_MenuItem { template, sheet, label, callback }
local ICONS = { [0] = "Pokedex", "Party", "Bag", "PokeNav", "DexNav", "Trainer", "Story", "Save", "Rest",
  "Options", "Retire", "Debug" }
local CLASSIC = {
  Pokedex = S.gText_MenuPokedex, Bag = S.gText_MenuBag, PokeNav = S.gText_MenuPokenav,
  DexNav = S.gText_MenuDexNav, Save = S.gText_MenuSave, Options = S.gText_MenuOption,
}
local GLYPH = { [0x00] = " ", [0x1B] = "é" }
for i = 0, 9 do GLYPH[0xA1 + i] = string.char(48 + i) end
for i = 0, 25 do GLYPH[0xBB + i] = string.char(65 + i); GLYPH[0xD5 + i] = string.char(97 + i) end

local function flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function bytes(addr)
  local t = {}
  for i = 0, 31 do
    local b = F.r8(addr + i)
    if b == 0xFF then break end
    t[#t + 1] = b
  end
  return t
end
local function text(t)
  local out = {}
  for _, b in ipairs(t) do out[#out + 1] = GLYPH[b] or string.format("<%02X>", b) end
  return table.concat(out)
end
local function same(a, b)
  if #a ~= #b then return false end
  for i = 1, #a do if a[i] ~= b[i] then return false end end
  return true
end
local function state()
  local p = F.r32(S.sUsmState)
  if p < 0x02000000 or p >= 0x02040000 then return nil end
  local st = { idx = F.r8(p + 5), offset = F.r8(p + 10), count = F.r8(p + 23), items = {} }
  for i = 0, math.min(st.count, 12) - 1 do st.items[i] = F.r8(p + 11 + i) end
  return st
end
local function menuOpen() return F.r32(S.sUsmMemory) ~= 0 and state() ~= nil end
local function giveParty()
  F.dbg(); F.idle(40); F.sel(2); F.idle(40)
  for _ = 1, 9 do F.press("Down", 2); F.idle(12) end
  F.press("A", 2); F.idle(180); F.bOut(6); F.idle(60)
end

F.run(function()
  if not F.boot(100) then F.finish(); return end
  giveParty()
  flag(FLAG_SYS_POKEMON_GET, true); flag(FLAG_SYS_POKEDEX_GET, true)
  flag(FLAG_SYS_POKENAV_GET, true); flag(FLAG_SYS_DEXNAV_GET, true)
  F.ensureFree()

  F.press("Start", 2)
  for _ = 1, 90 do F.idle(2); if menuOpen() then break end end
  F.idle(40)
  if not F.check("the Start menu opens", menuOpen()) then F.finish(); return end
  for _ = 1, 12 do F.press("Left", 2); F.idle(14) end

  local seen, compared = {}, 0
  local st = state()
  for _ = 1, st.count do
    local s = state()
    local icon = s.items[s.offset + s.idx]
    local name = ICONS[icon] or tostring(icon)
    if not seen[name] then
      seen[name] = true
      local label = bytes(F.r32(S.sUsmMenuItems + icon * MENU_ITEM_SIZE + LABEL_OFFSET))
      local classic = CLASSIC[name]
      if classic then
        local want = bytes(classic)
        compared = compared + 1
        F.check(string.format("%s: the label matches the classic menu's name", name), same(label, want),
          string.format("label \"%s\", classic \"%s\"", text(label), text(want)))
      else
        F.L(string.format("  %s: label \"%s\" (the graphical menu's own word)", name, text(label)))
      end
      if name == "DexNav" then F.idle(20); F.shot("dexnav_label") end
    end
    F.press("Right", 2); F.idle(14)
  end
  F.check("every icon with a classic name was compared", compared == 6, "compared=" .. compared)

  F.press("B", 2)
  for _ = 1, 90 do F.idle(2); if not menuOpen() then break end end
  F.idle(30)
  F.check("the Start menu closes and control returns", not menuOpen() and F.ensureFree())
  F.finish()
end)
