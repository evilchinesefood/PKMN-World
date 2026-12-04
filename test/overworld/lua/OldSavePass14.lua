-- Saves from the ROM before stress pass 14 (2bf503afeb), continued on this ROM at the places pass
-- 14 changed. Pass 14 moved no map data and kept the save format, so what has to hold is that each
-- fix reaches a save that already exists, played with real input after Continue:
--
--   v15_p14_hoenn_feebas: Petalburg City, a Feebas and two Prism Scales. The Prism Scale is used
--     from the Bag (#1065): Feebas becomes Milotic and one scale is spent.
--   v15_p14_johto_fly: Cherrygrove City with five Johto badges, HM02 and no SKY CHARM, every Gen
--     1-3 species caught. REGION DEX lists Johto's 100 natives (#1068), then the hub's Sky Charm
--     keeper hands over the charm at the Storm Badge (#1072).
--   v15_p14_kanto_dex: Pallet Town with the PokeNav. The PokeNav map zoomed on a Kanto town shows
--     no Hoenn city key over an empty panel (#1067).
--
-- Each fixture is a new game on the older ROM given that state, warped in, stepped off the door and
-- saved from the Start wheel. Every case also checks the map, tile and party after Continue, control,
-- a walkable field and no crash screen. PW_OLD14_CASE=<text> runs matching fixtures.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/OldSavePass14.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "OldSavePass14")

local ONLY = os.getenv("PW_OLD14_CASE")
local OUT = os.getenv("PW_OUT") or "./"
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local USM_ICO_POKEDEX, USM_ICO_BAG, USM_ICO_POKENAV = 0, 2, 3
local POCKET_ITEMS = 0
local MON = S.Pokemon.size
local ITEM_PRISM_SCALE, ITEM_SKY_CHARM = 234, 891
local SPECIES_FEEBAS, SPECIES_MILOTIC = 349, 350
local NATIONAL_DEX_COUNT = 1025
local DEX_ITEM, DEX_COUNT_AT = 8, (1025 + 1) * 8

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function awaitControl(budget)
  for i = 1, budget or 900 do
    if hasControl() then F.idle(10); if hasControl() then return true end end
    if i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end
local function walkable()
  for _, dir in ipairs({ "Down", "Up", "Left", "Right" }) do if F.step(dir) then return true end end
  return false
end

local function order(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end
local function species(slot)
  local a = S.gParties + slot * MON
  local pers, otid = F.r32(a), F.r32(a + 4)
  return (F.r32(a + 32 + order(pers)[0] * 4) ~ (pers ~ otid)) & 0x7FF
end
local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function qtyKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function countItem(id)
  local n, ptr = 0, pocketPtr(POCKET_ITEMS)
  for s = 0, F.pocketCap(POCKET_ITEMS) - 1 do
    if F.r16(ptr + s * 4) == id then n = n + (F.r16(ptr + s * 4 + 2) ~ qtyKey()) end
  end
  return n
end
local function backToField(tag)
  for _ = 1, 40 do
    if F.reportCrash(tag) then return false end
    if hasControl() then return true end
    F.press("B", 2); F.idle(30)
  end
  return hasControl()
end

-- Put a real save from the older ROM in the cart and Continue it.
local function continueFixture(name, g, m)
  local f = io.open(here .. "fixtures/" .. name .. ".srm", "rb")
  if not f then return false, "no fixture" end
  local img = f:read("a"); f:close()
  local p = OUT .. name .. ".sav"
  f = assert(io.open(p, "wb")); f:write(img:sub(1, 0x20000)); f:close()
  client.loadsave(p)
  client.reboot_core()
  F.idle(60)
  if not F.boot(nil, true) then return false, "no boot" end
  awaitControl(900)
  F.idle(30)
  return F.grp() == g and F.mapn() == m, where()
end

local function common(tag, g, m, x, y, n)
  local ok, why = continueFixture(tag, g, m)
  if not F.check(tag .. ": the older ROM's save continues on its map", ok, why) then return false end
  local px, py = F.pos()
  F.check(tag .. ": on the saved tile", px == x and py == y, where())
  F.check(tag .. ": the saved party", F.r8(S.gPartiesCount) == n, "count " .. F.r8(S.gPartiesCount))
  F.check(tag .. ": control after Continue", hasControl())
  F.check(tag .. ": no crash screen after Continue", not F.reportCrash(tag))
  F.shot(tag .. "_continued")
  return true
end

-- ---------------------------------------------------------------- Feebas and the Prism Scale
local function feebas()
  local tag = "v15_p14_hoenn_feebas"
  if not common(tag, 0, 0, 20, 18, 1) then return end
  F.check(tag .. ": Feebas leads", species(0) == SPECIES_FEEBAS, "species " .. species(0))
  F.check(tag .. ": two Prism Scales", countItem(ITEM_PRISM_SCALE) == 2, "count " .. countItem(ITEM_PRISM_SCALE))
  F.w8(S.gBagPosition + 5, POCKET_ITEMS)
  F.w16(S.gBagPosition + 8 + POCKET_ITEMS * 2, 0)
  F.w16(S.gBagPosition + 18 + POCKET_ITEMS * 2, 0)
  F.press("Start", 2); F.idle(60)
  if not F.check(tag .. ": the Start wheel offers the Bag", F.selectStartIcon(USM_ICO_BAG)) then return end
  F.press("A", 2)
  for _ = 1, 150 do if F.cb2() == (S.CB2_BagMenuRun & ~1) then break end F.idle(2) end
  F.idle(30)
  F.press("A", 2); F.idle(40)
  F.press("A", 2); F.idle(60)
  F.shot(tag .. "_use")
  F.check(tag .. ": Use opens the party to evolve", (F.r32(S.gItemUseCB) & ~1) == (S.ItemUseCB_EvolutionStone & ~1),
    string.format("cb=%08X", F.r32(S.gItemUseCB)))
  local evolved = false
  for i = 1, 2400 do
    if i % 8 == 0 and F.reportCrash(tag) then break end
    if F.r32(S.sEvoStructPtr) ~= 0 then evolved = true
    elseif evolved and F.cb2() == (S.CB2_BagMenuRun & ~1) then break end
    joypad.set((i % 20 < 2) and { A = true } or {})
    emu.frameadvance()
  end
  joypad.set({})
  F.check(tag .. ": the evolution scene ran", evolved)
  F.check(tag .. ": Feebas became Milotic", species(0) == SPECIES_MILOTIC, "species " .. species(0))
  F.check(tag .. ": one Prism Scale was spent", countItem(ITEM_PRISM_SCALE) == 1, "count " .. countItem(ITEM_PRISM_SCALE))
  F.check(tag .. ": back on the field", backToField(tag))
  F.check(tag .. ": the field is walkable", walkable(), where())
end

-- ---------------------------------------------------------------- Johto dex and the Sky Charm keeper
local function dexView() return F.r32(S.sPokedexView) end
local function inDex() return F.cb2() == (S.CB2_Pokedex & ~1) end
local function johto()
  local tag = "v15_p14_johto_fly"
  if not common(tag, 75, 1, 41, 9, 1) then return end
  F.check(tag .. ": no SKY CHARM yet", F.keyItemSlot(ITEM_SKY_CHARM) < 0)

  -- The Pokedex in REGION DEX mode, picked through the search menu (SHIFT, MODE, REGION DEX, OK).
  F.press("Start", 2); F.idle(60)
  if F.check(tag .. ": the Start wheel offers the Pokedex", F.selectStartIcon(USM_ICO_POKEDEX)) then
    F.press("A", 2)
    for _ = 1, 300 do F.idle(1); if inDex() then break end end
    F.idle(150)
    F.press("Select", 2); F.idle(120)
    F.press("Right", 2); F.idle(40)
    F.press("A", 2); F.idle(60)
    F.press("Down", 2); F.idle(30)
    F.press("A", 2); F.idle(60)
    F.press("Up", 2); F.idle(30)
    F.press("A", 2); F.idle(60)
    F.press("Down", 2); F.idle(30)
    F.press("A", 2); F.idle(300)
    F.shot(tag .. "_regiondex")
    local v = dexView()
    local count = inDex() and F.r16(v + DEX_COUNT_AT) or -1
    local first = count > 0 and F.r16(v) or -1
    local last = count > 0 and F.r16(v + (count - 1) * DEX_ITEM) or -1
    F.L(string.format("  %s: REGION DEX rows=%d first=%d last=%d", tag, count, first, last))
    F.check(tag .. ": REGION DEX lists CHIKORITA to CELEBI", count == 100 and first == 152 and last == 251,
      string.format("rows=%d first=%d last=%d", count, first, last))
    for _ = 1, 10 do if not inDex() then break end F.press("B", 2); F.idle(80) end
  end
  F.check(tag .. ": back on the field after the dex", backToField(tag .. "_dex"))

  -- The hub keeper, walked to and talked to.
  if not F.check(tag .. ": warp to the hub", F.warpTo(1, 0, 0, 0, 0, 0, 0, 0, 0, 100, 0, "hub")) then return end
  awaitControl(900)
  if not F.check(tag .. ": walk to the Sky Charm keeper", F.route({ { 10, 4 }, { 10, 6 } }, "keeper"), where()) then return end
  F.face("Down")
  F.press("A", 2)
  for i = 1, 1500 do
    if i > 60 and hasControl() then break end
    if i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  F.shot(tag .. "_keeper")
  F.check(tag .. ": the keeper hands over the SKY CHARM", F.keyItemSlot(ITEM_SKY_CHARM) >= 0)
  F.check(tag .. ": control after the keeper", awaitControl(600))
  F.check(tag .. ": no crash screen", not F.reportCrash(tag))
end

-- ---------------------------------------------------------------- PokeNav zoom in Kanto
local RM_SEC_TYPE, RM_ZOOMED = 0x02, 0x78
local BG1_MAP = 0x06000000 + 0x1F * 0x800
local KEY_X = { 152, 184, 216 }
local function rmap()
  local p = F.r32(S.sRegionMap)
  if p < 0x02000000 or p >= 0x02040000 then return nil end
  return p
end
local function panelHasPicture()
  local lowest = 0x3FF
  for y = 0, 9 do
    for x = 0, 9 do
      local v = F.r16(BG1_MAP + ((6 + y) * 32 + 18 + x) * 2) & 0x3FF
      if v < lowest then lowest = v end
    end
  end
  return lowest < 0x041
end
local function keyShown()
  local shown = 0
  for i = 0, S.Sprite.count - 1 do
    local a = S.gSprites + i * S.Sprite.stride
    local fl = F.r8(a + S.Sprite.inUse)
    if (fl & 1) ~= 0 then
      local x = F.rs16(a + 0x20)
      for _, kx in ipairs(KEY_X) do if x == kx and (fl & 0x04) == 0 then shown = shown + 1 end end
    end
  end
  return shown
end
local function kanto()
  local tag = "v15_p14_kanto_dex"
  if not common(tag, 37, 0, 6, 9, 1) then return end
  F.press("Start", 2); F.idle(60)
  if not F.check(tag .. ": the Start wheel offers the PokeNav", F.selectStartIcon(USM_ICO_POKENAV)) then return end
  F.press("A", 2); F.idle(240)
  F.press("A", 2); F.idle(180)
  local zoomed = false
  for _ = 1, 14 do
    local p = rmap()
    if p and F.r8(p + RM_ZOOMED) == 1 then zoomed = true; F.idle(90); break end
    F.press("A", 2); F.idle(90)
  end
  if F.check(tag .. ": the PokeNav map zooms", zoomed) then
    local p = rmap()
    local city = F.r8(p + RM_SEC_TYPE) == 2
    local pic, shown = panelHasPicture(), keyShown()
    F.shot(tag .. "_zoom")
    F.L(string.format("  %s: city=%s picture=%s key=%d", tag, tostring(city), tostring(pic), shown))
    F.check(tag .. ": Pallet Town is the zoomed city", city)
    F.check(tag .. ": no city picture and no Hoenn key over the empty panel", not pic and shown == 0,
      string.format("picture=%s key=%d", tostring(pic), shown))
  end
  F.check(tag .. ": back on the field", backToField(tag))
  F.check(tag .. ": the field is walkable", walkable(), where())
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  for _, c in ipairs({ { "feebas", feebas }, { "johto", johto }, { "kanto", kanto } }) do
    if not ONLY or c[1]:find(ONLY, 1, true) then
      F.L("== " .. c[1])
      local ok, err = pcall(c[2])
      if not ok then F.check(c[1] .. ": ran without a Lua error", false, tostring(err)) end
    end
  end
  F.finish()
end)
