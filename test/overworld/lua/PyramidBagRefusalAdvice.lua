-- The Battle Pyramid bag's "you cannot use that here" refusal must give the campaign's mentor.
--
-- Each region keeps its source game's "time and place" line: FireRed's OAK, pokemonHnS's ELM,
-- Emerald's DAD. Stress pass 15 routed the field refusal through the campaign region for #1088
-- (DisplayDadsAdviceCannotUseItemMessage, src/item_use.c) and noted but left the Battle Pyramid,
-- where DisplayCannotUseItemMessage throws the chosen line away and hands the Pyramid bag's own
-- message window gText_DadsAdvice outright. battle_pyramid_bag.c's Key Item / Ball / TM / Mail
-- refusal is hardcoded the same way.
--
-- The Pyramid is a Hoenn map, so GetCurrentRegion() reads HOENN there, but the campaign --
-- GetActiveRegion(), the persisted SaveBlock2.currentRegion -- is whatever hub gate the player
-- last crossed, and the hub's Frontier attendant does not change it. A Kanto or Johto player is
-- still on their own campaign inside the Pyramid, so they must hear their own mentor.
--
-- The suite crosses into the region through its hub attendant with real input (talk, YES), which
-- is what sets the campaign; takes the real Lv. 50 Battle Pyramid challenge at the lobby
-- attendant with real input; picks up a DIRE HIT on the floor through the game's own additem,
-- which AddBagItem routes into the Pyramid bag exactly as a floor item ball does (DIRE HIT is on
-- the Pyramid's own pickup table, src/battle_pyramid.c); then opens Start > BAG and chooses USE
-- on it. DIRE HIT's field use is ItemUseOutOfBattle_CannotUse, so that is the refusal.
--
-- Oracle: gStringVar4 while the box is up. DisplayMessageAndContinueTask expands whatever string
-- it is handed into gStringVar4, so that buffer is exactly what the player reads.
--
-- The case plays the Kanto campaign, then starts a second game over the first one's save from the
-- title menu's NEW GAME and plays the Johto campaign the same way. PW_CASE_NAME (or --case-name)
-- PyramidBagRefusalAdviceKanto / ...Johto narrows a manual run to one of them.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PyramidBagRefusalAdvice.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "PyramidBagRefusalAdvice"
local F = require("lib").new(S, CASE)

local HUB = 100
local FRONTIER, LOBBY, FLOOR = 26, 25, 26
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local USM_ICO_BAG, USM_ICO_REST = 2, 8
local ITEM_DIRE_HIT = 127
local FLAG_SYS_POKEMON_GET = 0x948
local SPECIES = { 1, 4, 7, 25, 152, 258 }

local REGIONS = {
  { tag = "kanto", id = 1, x = 11, mentor = "OAK", other = "DAD" },
  { tag = "johto", id = 2, x = 16, mentor = "ELM", other = "DAD" },
}
local ONLY = CASE:match("^PyramidBagRefusalAdvice(%u%l+)$")
if ONLY then ONLY = ONLY:lower() end

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
-- The Pyramid floor is dark and walled, so a Left/Right step probe is unreliable; read the locks.
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function hubControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function campaign() return F.r8(F.sb2() + S.SaveBlock2.currentRegion) end

local function decode(addr, max)
  local out = {}
  for i = 0, (max or 220) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 or c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0xB8 then out[#out + 1] = ","
    elseif c == 0xF0 then out[#out + 1] = ":"
    else out[#out + 1] = "?" end
  end
  return (table.concat(out):gsub("%s+", " "))
end

local function awaitControl(tag, budget, fn)
  local probe = fn or hubControl
  local calm = 0
  for i = 1, budget or 3000 do
    if F.reportCrash(tag) then return false end
    calm = probe() and calm + 1 or 0
    if calm >= 20 then return true end
    if calm == 0 and i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  F.shot(tag .. "_nocontrol")
  return probe()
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
local function setFlags(first, n)
  local b = {}
  for i = 0, n - 1 do b[#b + 1] = 0x29; le16(b, first + i) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
-- additem: AddBagItem routes into the Pyramid bag on a Pyramid floor (src/item.c), which is the
-- same call a floor item ball makes.
local function additem(id, qty)
  local b = { 0x44 }; le16(b, id); le16(b, qty); b[#b + 1] = 0x02
  runScript(b)
end

local function giveMon(species)
  local h, t, o = species // 100, (species // 10) % 10, species % 10
  F.dbg(); F.sel(3); F.sel(1); F.idle(20)
  F.spin(h, t, o); F.idle(20); F.spin(0, 3, 0); F.idle(60); F.bOut(4)
end

local function scriptMenuActive()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    local fn = F.r32(a + S.Task.func) & 0xFFFFFFFE
    if F.r8(a + S.Task.isActive) ~= 0
      and (fn == S.Task_HandleYesNoInput or fn == S.Task_HandleMultichoiceInput or fn == S.Task_CallYesOrNoCallback) then
      return true
    end
  end
  return false
end

local function menu(want, tag)
  for _ = 1, 80 do
    if scriptMenuActive() then
      F.idle(12)
      for _ = 1, 10 do
        local c = F.mcur()
        if c == want then
          F.shot(tag)
          F.press("A", 2); F.idle(40)
          return true
        end
        F.press(c > want and "Up" or "Down", 2); F.idle(12)
      end
      return false
    end
    F.press("A", 2); F.idle(25)
  end
  F.L("  menu " .. tag .. ": never opened")
  return false
end

local function inPartyMenu()
  local c = F.cb2()
  return c == (S.CB2_UpdatePartyMenu & ~1) or c == (S.CB2_InitPartyMenu & ~1)
end

local function choose(n)
  for i = 1, 300 do
    if inPartyMenu() then break end
    if i % 50 == 0 then F.L(string.format("  choose: waiting, cb2=%08X at %s", F.cb2(), where())) end
    F.press("A", 2); F.idle(20)
  end
  if not inPartyMenu() then F.shot("no_party_menu"); return false end
  F.idle(60)
  for i = 1, n do
    F.press("A", 2); F.idle(30)
    F.press("A", 2); F.idle(40)
    if i < n then F.press("Down", 2); F.idle(20) end
  end
  F.press("Start", 2); F.idle(40)
  for _ = 1, 8 do
    if not inPartyMenu() then break end
    F.press("A", 2); F.idle(60)
  end
  return not inPartyMenu()
end

-- Talk to the hub attendant and board with YES; this is what sets the campaign region.
local function cross(r)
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
  if not F.check(r.tag .. ": the attendant sent the player across", F.grp() ~= HUB, where()) then return false end
  awaitControl(r.tag .. "_arrive", 6000)
  return F.check(r.tag .. ": the crossing set the campaign region", campaign() == r.id,
    "currentRegion=" .. campaign())
end

local function inPyramidBag() return F.cb2() == (S.CB2_PyramidBag & ~1) end

-- Start > BAG, pick the DIRE HIT, choose USE, and read the refusal out of gStringVar4.
-- DisplayMessageAndContinueTask expands whatever string it is handed into that buffer, so it is
-- exactly what the box draws.
local function refuse(r, tag)
  F.press("Start", 2); F.idle(60)
  if not F.check(tag .. ": the BAG icon is on the Pyramid Start menu", F.selectStartIcon(USM_ICO_BAG)) then
    awaitControl(tag .. "_nobag", 1200, hasControl); return false
  end
  F.press("A", 2)
  for _ = 1, 400 do F.idle(1); if inPyramidBag() then break end end
  if not F.check(tag .. ": Start > BAG opens the Pyramid bag", inPyramidBag(), string.format("cb2=%08X", F.cb2())) then
    return false
  end
  F.idle(90)
  F.shot(tag .. "_pyramid_bag")

  -- The challenge starts the bag with HYPER POTION and ETHER (InitPyramidBagItems), so the
  -- picked-up DIRE HIT is the third row. Walk down to it and read gSpecialVar_ItemId back.
  for _ = 1, 2 do F.press("Down", 2); F.idle(25) end
  F.press("A", 2); F.idle(60)
  F.shot(tag .. "_dire_hit_actions")
  if not F.check(tag .. ": chose the DIRE HIT in the Pyramid bag", F.r16(S.gSpecialVar_ItemId) == ITEM_DIRE_HIT,
      "gSpecialVar_ItemId=" .. F.r16(S.gSpecialVar_ItemId)) then
    return false
  end

  -- USE is row 0 of the 2x2 action grid (sMenuActionIds_Field), where the cursor opens.
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  local printed
  for _ = 1, 600 do
    F.idle(1)
    if F.r8(S.gStringVar4) ~= 0xFF then F.idle(30); printed = decode(S.gStringVar4); break end
  end
  F.idle(40)
  F.shot(tag .. "_refusal")
  local name = decode(F.sb2() + S.SaveBlock2.playerName, 8)
  F.L("  " .. tag .. ": campaign=" .. campaign() .. " player=" .. name)
  F.L("  " .. tag .. ": the Pyramid bag printed: " .. tostring(printed))

  local ok = F.check(tag .. ": the Pyramid bag refused the DIRE HIT", printed ~= nil)
  ok = F.check(tag .. ": the Pyramid bag refusal names the player",
    printed ~= nil and printed:find(name, 1, true) ~= nil, tostring(printed)) and ok
  ok = F.check(tag .. ": the Pyramid bag refusal gives " .. r.tag .. "'s mentor, not " .. r.other .. "'s",
    printed ~= nil and printed:find(r.mentor, 1, true) ~= nil and printed:find(r.other, 1, true) == nil,
    tostring(printed)) and ok

  for _ = 1, 4 do F.press("A", 2); F.idle(45) end
  for _ = 1, 20 do
    if not inPyramidBag() then break end
    F.press("B", 2); F.idle(45)
  end
  ok = F.check(tag .. ": the Pyramid bag closes back to the floor", not inPyramidBag(),
    string.format("cb2=%08X", F.cb2())) and ok
  ok = F.check(tag .. ": control returns on the Pyramid floor", awaitControl(tag .. "_after_bag", 1800, hasControl)) and ok
  ok = F.check(tag .. ": still on the Pyramid floor", F.grp() == FRONTIER and F.mapn() == FLOOR, where()) and ok
  return ok
end

local function playRegion(r)
  local p = r.tag .. " "
  instantText()
  setFlags(FLAG_SYS_POKEMON_GET, 2)
  -- The gate wants a trainer with a Pokemon; the crossing then boxes the party
  -- (DepositPartyToPC), so the challenge party is built on the far side.
  giveMon(SPECIES[1])
  awaitControl(r.tag .. "_setup")
  if not cross(r) then return false end

  for _, sp in ipairs(SPECIES) do giveMon(sp) end
  F.check(p .. "six Pokemon in the party", F.r8(S.gPartiesCount) == 6, "n=" .. F.r8(S.gPartiesCount))

  if not F.warpTo(0, 2, 6, 0, 2, 5, 0, 0, 0, FRONTIER, LOBBY, "pyramid lobby") then
    F.check(p .. "warped to the Pyramid lobby", false); return false
  end
  F.check(p .. "the Frontier keeps the campaign region", campaign() == r.id, "currentRegion=" .. campaign())
  if not F.ensureFree() then F.dismiss(10) end
  F.check(p .. "walked to the Pyramid attendant", F.route({ { 7, 14 }, { 7, 13 } }, r.tag .. "_attendant"), where())
  F.face("Up")
  F.press("A", 2); F.idle(40)
  local took = menu(0, r.tag .. "_take_challenge") and menu(0, r.tag .. "_level_50")
  F.check(p .. "took the Lv. 50 Pyramid challenge", took)
  local chose = took and choose(3)
  F.check(p .. "chose three Pokemon", chose)
  F.check(p .. "agreed to save before the challenge", chose and menu(0, r.tag .. "_save_before"))

  -- The second campaign is a new game over the first one's save, so its challenge save adds the
  -- "there is a different save file, okay to overwrite?" prompt, and THAT one opens on NO
  -- (SaveConfirmOverwriteDefaultNoCallback). A blind A there cancels the challenge and leaves the
  -- player in the lobby. Up before every A always lands on YES: the menu does not wrap, so Up is a
  -- no-op on a prompt already on YES and harmless while the player is locked.
  local arrived = false
  for i = 1, 8000 do
    if F.grp() == FRONTIER and F.mapn() == FLOOR and i % 60 == 0 and hasControl() then
      F.idle(60); arrived = true; break
    end
    local m = i % 40
    if m == 1 then joypad.set({ Up = true })
    elseif m == 11 then joypad.set({ A = true })
    else joypad.set({}) end
    emu.frameadvance()
  end
  if not arrived then F.shot(r.tag .. "_no_floor") end
  if not F.check(p .. "reached the first Pyramid floor in control", arrived, where()) then return false end
  F.check(p .. "the Pyramid floor keeps the campaign region", campaign() == r.id, "currentRegion=" .. campaign())

  additem(ITEM_DIRE_HIT, 1)
  F.check(p .. "control after the pickup", awaitControl(r.tag .. "_pickup", 1200, hasControl))

  if not F.check(p .. "the Pyramid bag refusal is the campaign's", refuse(r, r.tag .. " first")) then
    return false
  end

  -- Same challenge, saved mid-floor with Rest and resumed from the title: the campaign the
  -- Frontier was entered on has to come back with it, so the refusal must not change.
  local c0 = F.r32(S.gSaveCounter)
  F.press("Start", 2); F.idle(60)
  F.check(p .. "the REST icon is on the Pyramid Start menu", F.selectStartIcon(USM_ICO_REST))
  F.press("A", 2); F.idle(90)
  local leftField = false
  for i = 1, 3000 do
    if i % 30 == 1 and i < 600 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
    if not F.ow() then leftField = true end
    if leftField and (F.cb2() == (S.MainCB2_WorldTitleScreen & ~1) or F.cb2() == (S.MainCB2_Intro & ~1)) then break end
  end
  F.check(p .. "Rest left the field for the title", leftField, string.format("cb2=%08X", F.cb2()))

  local booted = F.boot(nil, true)
  -- gSaveCounter is only meaningful again once the reset has loaded the save back.
  F.check(p .. "Rest wrote the save Continue loaded", F.r32(S.gSaveCounter) > c0,
    string.format("saves %d -> %d", c0, F.r32(S.gSaveCounter)))
  F.idle(240)
  for _ = 1, 20 do
    if hasControl() then break end
    F.press("A", 2); F.idle(40)
  end
  F.shot(r.tag .. "_after_continue")
  F.check(p .. "Continue resumes on the Pyramid floor", booted and F.grp() == FRONTIER and F.mapn() == FLOOR, where())
  F.check(p .. "Continue keeps the campaign region", campaign() == r.id, "currentRegion=" .. campaign())
  F.check(p .. "the resumed challenge carries three Pokemon", F.r8(S.gPartiesCount) == 3, "n=" .. F.r8(S.gPartiesCount))
  refuse(r, r.tag .. " resumed")
  return true
end

-- The first campaign leaves a save behind, so the second one is started the way a player would:
-- soft reset, then NEW GAME on the title menu (NewGameOverSave.lua drives the same menu).
local function softReset()
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
end

local function mainMenuTask()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & 0xFFFFFFFE) == S.Task_HandleMainMenuInput then
      return a + S.Task.data
    end
  end
end

local function pickNewGame()
  local d
  for f = 1, 20000 do
    d = mainMenuTask()
    if d then break end
    if f % 40 == 0 then F.press("Start", 2) else F.idle(1) end
  end
  if not d then return false, "no main menu" end
  F.idle(60)
  -- NEW GAME is the second row only when the menu also offers CONTINUE; with no save behind it
  -- (the tour never saves) row 1 is OPTION, and picking it leaves the run stuck in the options.
  local want = (F.r8(S.gSaveFileStatus) == 1) and 1 or 0
  for _ = 1, 6 do
    if F.rs16(d + 2) == want then break end
    F.press("Down", 2); F.idle(20)
  end
  F.shot("main_menu_new_game")
  if F.rs16(d + 2) ~= want then return false, "cursor " .. F.rs16(d + 2) .. " want " .. want end
  F.press("A", 2); F.idle(30)
  return true, "cursor " .. want
end

F.run(function()
  local first = true
  for _, r in ipairs(REGIONS) do
    if not ONLY or ONLY == r.tag then
      F.L("== " .. r.tag)
      if not first then
        softReset(); F.idle(90)
        local picked, detail = pickNewGame()
        if not F.check(r.tag .. " the title menu starts a new game over the last save", picked, detail) then
          F.finish(); return
        end
      end
      if not F.check(r.tag .. " boots to the hub", F.boot(HUB)) then F.finish(); return end
      if not playRegion(r) then F.finish(); return end
      first = false
    end
  end
  F.check("no crash screen", not F.crashScreen())
  F.L("frames " .. emu.framecount())
  F.finish()
end)
