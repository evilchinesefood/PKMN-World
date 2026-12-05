-- The Pokedex count on the Trainer Card, in the save window and on the Continue screen must be
-- the player's count, in every region, and it must not change when nothing was caught.
--
-- Those three screens print GetRegionalPokedexCount(FLAG_GET_CAUGHT) while the National Dex is
-- off and GetNationalPokedexCount(FLAG_GET_CAUGHT) once it is on. GetRegionalPokedexCount is the
-- HOENN dex in every region (src/pokedex.c), so for a Kanto or Johto player the first branch
-- counts a dex that is not theirs. That branch is live for exactly one scene: the Pokedex arrives
-- from Oak (PalletTown_ProfessorOaksLab) or from Mr. Pokemon (Route30_MrPokemonsHouse) with a
-- `setflag FLAG_SYS_POKEDEX_GET` and a `release`, and ResyncCurrentRegionFromMap only runs
-- EnableNationalPokedex on the NEXT field load. Inside that scene a Kanto player who has caught
-- eight Kanto species is told "Pokédex 0" on all three screens, beside a Pokedex whose own KANTO
-- CAUGHT readout says 8; stepping through the door makes the same three screens say 8.
--
-- Each region is played the same way: cross the hub gate with real input, take the Pokedex the
-- way the grant scripts do, then read the three screens through the Start menu, save, soft reset
-- and read the Continue screen. Then repeat with the National Dex on and require the drawn count
-- to be the same pixels. Hoenn is the control: its regional dex IS the Hoenn dex, so it passes
-- either way. The counts the game computes are read back through the two script specials that
-- expose them, so the log says what each screen was asked for.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/RegionDexCountScreens.lua <rom.gba>
-- PW_DEXSCREEN_ONLY=<tag> (runner --env) runs one region.

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "RegionDexCountScreens")

local HUB = 100
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local SYSTEM_FLAGS = 0x948
local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKEDEX_GET = SYSTEM_FLAGS, SYSTEM_FLAGS + 1
local FLAG_SYS_NATIONAL_DEX = SYSTEM_FLAGS + 0x36
local USM_ICO_POKEDEX, USM_ICO_TRAINER, USM_ICO_SAVE = 0, 5, 7
local NATIONAL_DEX_COUNT = 1025
local DEX_BYTES = (NATIONAL_DEX_COUNT + 7) // 8
local LIST_ITEM = 8
local LIST_COUNT_AT = (NATIONAL_DEX_COUNT + 1) * LIST_ITEM
local SPECIES_ZIGZAGOON, MOVE_TACKLE = 288, 33
local SENTINEL = 0xFFFF
local ONLY = os.getenv("PW_DEXSCREEN_ONLY")

-- The drawn count, as a rectangle of screen pixels: the Pokedex row's digits and nothing else
-- that moves. The clock is the thing to keep out, and it is the row below on the Trainer Card
-- (text bands at y67-76 MONEY, 83-92 Pokedex, 100-108 TIME, 112-120 BADGES) and on the save
-- window (Pokedex y60-69, TIME y76-84), and the row above on the Continue screen (TIME y45-51,
-- Pokedex y61-67). A rectangle that drifted onto the clock would report a passing minute as a
-- changed count, so each one is proved to be on the digits by the tamper check below.
local RECT_CARD     = { 100, 80, 145, 96 }
local RECT_SAVE     = { 106, 54, 126, 70 }
local RECT_CONTINUE = { 96, 56, 122, 72 }

-- Caught sets chosen so the region's own dex and the Hoenn dex cannot agree: none of the Kanto
-- or Johto species below is in the Hoenn dex, so a Hoenn-order count of them is 0.
local REGIONS = {
  { tag = "kanto", id = 1, x = 11, first = 1,   last = 151, set = { 1, 4, 7, 10, 16, 23, 50, 52 } },
  { tag = "johto", id = 2, x = 16, first = 152, last = 251, set = { 152, 155, 158, 161, 163 } },
  { tag = "hoenn", id = 3, x = 21, first = 252, last = 386, set = { 252, 255, 258, 261, 263, 265 } },
}

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function runScript(bytes)
  local buf = S.gStringVar4 + 960
  for i, b in ipairs(bytes) do F.w8(buf + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, buf)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(20)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function callnative(fn)
  local b = { 0x23 }; le32(b, fn | 1); b[#b + 1] = 0x02
  runScript(b)
end
local function createMon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, MOVE_TACKLE); le16(b, 0); le16(b, 0); le16(b, 0)
  b[#b + 1] = 0x02
  runScript(b)
end

local function flagAddr(n) return F.sb1() + S.SaveBlock1.flags + n // 8 end
local function flagGet(n) return (F.r8(flagAddr(n)) >> (n % 8)) & 1 end
local function setFlag(n) F.w8(flagAddr(n), F.r8(flagAddr(n)) | (1 << (n % 8))) end
local function clearFlag(n) F.w8(flagAddr(n), F.r8(flagAddr(n)) & ~(1 << (n % 8))) end
local function clearDex()
  for i = 0, DEX_BYTES - 1 do
    F.w8(F.sb1() + S.SaveBlock1.dexSeen + i, 0)
    F.w8(F.sb1() + S.SaveBlock1.dexCaught + i, 0)
  end
end
local function setDex(list)
  for _, n in ipairs(list) do
    for _, base in ipairs({ S.SaveBlock1.dexSeen, S.SaveBlock1.dexCaught }) do
      local a = F.sb1() + base + (n - 1) // 8
      F.w8(a, F.r8(a) | (1 << ((n - 1) % 8)))
    end
  end
end
local function unCatch(n)
  local a = F.sb1() + S.SaveBlock1.dexCaught + (n - 1) // 8
  F.w8(a, F.r8(a) & ~(1 << ((n - 1) % 8)))
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function campaign() return F.r8(F.sb2() + S.SaveBlock2.currentRegion) end

-- ScriptGetPokedexInfo / GetFrlgPokedexCount take 0x8004 (0 regional, 1 national) and leave SEEN
-- in 0x8005 and CAUGHT in 0x8006. GetCaughtMonsCount, BufferSaveMenuText and
-- MainMenu_FormatSavegamePokedex ask the same two counters, so the log shows what they were told.
local function askCounts(fn, mode)
  F.w16(S.gSpecialVar_0x8004, mode)
  F.w16(S.gSpecialVar_0x8005, SENTINEL); F.w16(S.gSpecialVar_0x8006, SENTINEL)
  callnative(fn)
  return F.r16(S.gSpecialVar_0x8005), F.r16(S.gSpecialVar_0x8006)
end

local function rectHash(r)
  local img = client.screenshotImage()
  local h = 5381
  for y = r[2], r[4] do
    for x = r[1], r[3] do
      h = ((h * 33) ~ img:getPixel(x, y)) & 0xFFFFFFFF
    end
  end
  return h
end

local function awaitControl(tag, budget)
  local calm = 0
  for i = 1, budget or 3000 do
    calm = hasControl() and calm + 1 or 0
    if calm >= 20 then return true end
    if calm == 0 and i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  F.shot(tag .. "_nocontrol")
  return hasControl()
end
local function backToField(tag)
  for _ = 1, 20 do
    if hasControl() then return true end
    F.press("B", 2); F.idle(60)
  end
  return awaitControl(tag)
end

local function inDex() return F.cb2() == (S.CB2_Pokedex & ~1) end
local function dexView() return F.r32(S.sPokedexView) end
local function dexRows() return F.r16(dexView() + LIST_COUNT_AT) end
local function dexRow(i) return F.r16(dexView() + i * LIST_ITEM) end

-- The Pokedex, through the Start menu. With the National Dex off the dex is forced to its
-- REGION DEX list, which is what this reads.
local function regionDexRows(tag)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_POKEDEX) then backToField(tag); return nil end
  F.press("A", 2)
  local up = false
  for _ = 1, 400 do F.idle(1); if inDex() then up = true; break end end
  if not up then backToField(tag); return nil end
  F.idle(180)
  F.shot(tag)
  local rows = {}
  for i = 0, dexRows() - 1 do rows[#rows + 1] = dexRow(i) end
  for _ = 1, 12 do if not inDex() then break end; F.press("B", 2); F.idle(80) end
  backToField(tag)
  return rows
end

local function cardCount(tag)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_TRAINER) then backToField(tag); return nil end
  F.press("A", 2)
  for _ = 1, 400 do F.idle(1); if not F.ow() then break end end
  F.idle(180)
  F.shot(tag)
  local h = rectHash(RECT_CARD)
  backToField(tag)
  return h
end

-- The save window, then the save itself. The window is read before YES is answered.
local function saveCount(tag)
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then backToField(tag); return nil end
  F.press("A", 2); F.idle(150)
  F.shot(tag)
  local h = rectHash(RECT_SAVE)
  for i = 1, 2000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then break end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  F.idle(30)
  local ok = F.r16(S.gSaveAttemptStatus) == 1
  backToField(tag)
  return h, ok
end

local function softReset()
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
end

-- Soft reset, read the Continue box, then take it.
local function continueCount(tag)
  softReset()
  F.idle(60)
  local up = false
  for i = 1, 4000 do
    if F.taskLive(S.Task_HandleMainMenuInput) then up = true; break end
    if i % 40 == 0 then F.press("A", 2) else F.idle(1) end
  end
  if not up then F.shot(tag .. "_nomenu"); return nil end
  F.idle(90)
  F.shot(tag)
  local h = rectHash(RECT_CONTINUE)
  F.press("A", 2)
  local booted = F.boot(nil, true)
  awaitControl(tag .. "_after", 3000)
  return h, booted
end

local function toHub(tag)
  if F.grp() == HUB and F.mapn() == 0 then return true end
  return F.warpTo(1, 0, 0, 0, 0, 0, 0, 0, 0, HUB, 0, tag)
end

-- Talk to the hub attendant and board with YES. This is what sets the campaign region.
local function cross(r)
  if not toHub(r.tag .. "_hub") then return false end
  awaitControl(r.tag .. "_hub")
  if not F.check(r.tag .. ": walked to the attendant", F.leg(r.x, 3)) then return false end
  F.face("Up")
  F.press("A", 2)
  local asked = false
  for i = 1, 1200 do
    if F.grp() ~= HUB then break end
    if not asked and F.taskLive(S.Task_HandleYesNoInput) then
      asked = true; F.idle(10); F.press("A", 2)
    elseif i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  F.check(r.tag .. ": the attendant asked to board", asked)
  for _ = 1, 600 do if F.grp() ~= HUB then break end; F.idle(5) end
  if not F.check(r.tag .. ": the attendant sent the player across", F.grp() ~= HUB) then return false end
  awaitControl(r.tag .. "_arrive", 6000)
  return F.check(r.tag .. ": the crossing set the campaign region", campaign() == r.id,
    "currentRegion=" .. campaign())
end

local function region(r)
  F.L("== " .. r.tag)
  clearDex()
  setDex(r.set)
  -- Arrive without a Pokedex, so the crossing's field load cannot grant the National Dex.
  clearFlag(FLAG_SYS_POKEDEX_GET); clearFlag(FLAG_SYS_NATIONAL_DEX)
  if not cross(r) then return end

  -- The grant scene: FLAG_SYS_POKEDEX_GET is set on the map the player is standing on, exactly
  -- as Oak's and Mr. Pokemon's scripts do, and no field load has run since.
  setFlag(FLAG_SYS_POKEDEX_GET)
  F.check(r.tag .. ": the Pokedex arrives before the National Dex", flagGet(FLAG_SYS_NATIONAL_DEX) == 0)

  local gs, gc = askCounts(S.ScriptGetPokedexInfo, 0)
  local ns, nc = askCounts(S.ScriptGetPokedexInfo, 1)
  F.L(string.format("  %s: %d caught; regional readout %d/%d, national readout %d/%d",
    r.tag, #r.set, gs, gc, ns, nc))
  F.check(r.tag .. ": the player holds the caught set", nc == #r.set, "national caught " .. nc)

  local rows = regionDexRows(r.tag .. "_regiondex")
  if rows then
    local owned, lo, hi = 0, 99999, -1
    for _, v in ipairs(rows) do
      if v < lo then lo = v end
      if v > hi then hi = v end
      for _, want in ipairs(r.set) do if v == want then owned = owned + 1 end end
    end
    F.L(string.format("  %s: REGION DEX rows=%d lo=%d hi=%d holding %d of the caught set",
      r.tag, #rows, lo, hi, owned))
    F.check(r.tag .. ": REGION DEX is the region's own dex", lo >= r.first and hi <= r.last,
      string.format("rows %d..%d", lo, hi))
    F.check(r.tag .. ": REGION DEX lists every caught species", owned == #r.set, owned .. " of " .. #r.set)
  else
    F.check(r.tag .. ": the Pokedex opens", false)
  end

  local card1 = cardCount(r.tag .. "_card_grant")
  local save1, saved1 = saveCount(r.tag .. "_save_grant")
  F.check(r.tag .. ": the game saves in the grant scene", saved1 == true)
  local cont1 = continueCount(r.tag .. "_continue_grant")

  F.check(r.tag .. ": the National Dex is on after the next load", flagGet(FLAG_SYS_NATIONAL_DEX) == 1)
  local ns2, nc2 = askCounts(S.ScriptGetPokedexInfo, 1)
  F.check(r.tag .. ": nothing was caught in between", nc2 == #r.set, "national caught " .. nc2)
  F.L(string.format("  %s: after the load, national readout %d/%d", r.tag, ns2, nc2))

  local card2 = cardCount(r.tag .. "_card_national")
  local save2, saved2 = saveCount(r.tag .. "_save_national")
  F.check(r.tag .. ": the game saves after the load", saved2 == true)
  local cont2 = continueCount(r.tag .. "_continue_national")

  F.check(r.tag .. ": the Trainer Card's Pokedex count is the player's in both states",
    card1 ~= nil and card1 == card2, string.format("%s vs %s", tostring(card1), tostring(card2)))
  F.check(r.tag .. ": the save window's Pokedex count is the player's in both states",
    save1 ~= nil and save1 == save2, string.format("%s vs %s", tostring(save1), tostring(save2)))
  F.check(r.tag .. ": the Continue screen's Pokedex count is the player's in both states",
    cont1 ~= nil and cont1 == cont2, string.format("%s vs %s", tostring(cont1), tostring(cont2)))

  -- Tamper control: drop one caught species and the three rectangles must all change. Without
  -- it a rectangle that had slipped off the digits would make the three checks above pass on
  -- any build, and a rectangle that had slipped onto the clock would fail them on every build.
  unCatch(r.set[1])
  local _, nc3 = askCounts(S.ScriptGetPokedexInfo, 1)
  F.check(r.tag .. ": the tamper removes one caught species", nc3 == #r.set - 1, "national caught " .. nc3)
  local card3 = cardCount(r.tag .. "_card_tamper")
  local save3 = saveCount(r.tag .. "_save_tamper")
  local cont3 = continueCount(r.tag .. "_continue_tamper")
  F.check(r.tag .. ": the Trainer Card rectangle is on the count", card3 ~= nil and card3 ~= card2)
  F.check(r.tag .. ": the save window rectangle is on the count", save3 ~= nil and save3 ~= save2)
  F.check(r.tag .. ": the Continue screen rectangle is on the count", cont3 ~= nil and cont3 ~= cont2)
end

F.run(function()
  if not F.check("boots to the hub", F.boot(HUB)) then F.finish(); return end
  instantText()
  setFlag(FLAG_SYS_POKEMON_GET)
  createMon(SPECIES_ZIGZAGOON, 30)
  awaitControl("setup")

  for _, r in ipairs(REGIONS) do
    if not ONLY or r.tag:find(ONLY, 1, true) then
      local ok, err = pcall(region, r)
      if not ok then F.check(r.tag .. ": ran without a Lua error", false, tostring(err)) end
    end
  end

  F.check("the field is walkable at the end", F.ensureFree())
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
