-- An Egg's summary prints "?????" beside Trainer and Nature, like the Name row (#1198).
--
-- The Info page printed "?????" beside Name and left Trainer and Nature empty for an Egg. The owner
-- chose to fill both with the Name row's "?????" in its colour. EggSummaryEntryPoints checks the rows
-- on the party menu, a PC box and both Day Care pickers; this suite adds the two ways it does not
-- reach: a bad Egg (the summary treats one as an Egg) and the party menu inside a battle.
--
-- Setup: Lapras, a Togepi Egg from `giveegg` and a second Egg marked bad (BoxPokemon.isBadEgg). The
-- field party menu opens the Egg's summary, Down shows the bad Egg; a wild battle's POKEMON menu
-- opens the Egg's summary again. On each the suite reads the Info page's text window: the Trainer
-- and Nature rows must hold exactly the Name row's pixels (same string, same colour). It also checks
-- which Pokemon the summary shows from its own copy on the heap, that the party is unchanged, and
-- that the battle is left by running and control returns.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "EggSummaryInfoRows")

local HUB_GROUP, MON = 100, S.Pokemon.size
local USM_ICO_PARTY = 1
local FLAG_SYS_POKEMON_GET = 0x948
local SPECIES_LAPRAS, SPECIES_TOGEPI, SPECIES_PICHU, SPECIES_RATTATA = 131, 175, 172, 19
local CONTEXT_RUNNING = 1
local ACTION_POKEMON, ACTION_RUN = 2, 3
local INFO_NAME_Y, INFO_TRAINER_Y, INFO_NATURE_Y = 5, 37, 53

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
local function createmon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function giveEgg(species) local b = { 0x7A }; le16(b, species); b[#b + 1] = 0x02; runScript(b) end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function inParty() return F.cb2() == (S.CB2_UpdatePartyMenu & ~1) end
local function tap(b, n) F.press(b, 2); F.idle(n or 40) end
-- The stored part of each Pokemon (the battle recalculates a bad Egg's stats on the way out).
local function snapshot()
  local t = {}
  for i = 0, 2 do
    for o = 0, S.BoxPokemon.size - 4, 4 do t[#t + 1] = string.format("%08X", F.r32(slot(i) + o)) end
  end
  return table.concat(t)
end

-- The summary keeps its own copy of the Pokemon it shows at the start of a heap block.
local function shownPid(pid, otid)
  for a = S.gHeap, S.gHeap + 0x1C000 - 8, 4 do
    if F.r32(a) == pid and F.r32(a + 4) == otid then return true end
  end
  return false
end
local function infoRow(y0)
  for i = 0, 31 do
    local w = S.gWindows + i * S.Window.stride
    if F.r8(w) == 0 and F.r8(w + 1) == 7 and F.r8(w + 2) == 3 and F.r8(w + 3) == 12 and F.r16(w + 6) == 277 then
      local data = F.r32(w + 8)
      if data == 0 then return nil, 0 end
      local t, ink = {}, 0
      for y = y0, y0 + 15 do
        for x = 0, 47 do
          local b = F.r8(data + ((x // 8) + (y // 8) * 12) * 32 + (y % 8) * 4 + (x % 8) // 2)
          local v = (x % 2 == 0) and (b & 0xF) or (b >> 4)
          if v ~= 0 then ink = ink + 1 end
          t[#t + 1] = string.format("%X", v)
        end
      end
      return table.concat(t), ink
    end
  end
  return nil, 0
end
local function infoUp() return (infoRow(INFO_NAME_Y)) ~= nil and not F.ow() and not inParty() end
local function awaitInfo(i)
  for _ = 1, 600 do
    F.idle(2)
    if infoUp() and shownPid(F.r32(slot(i)), F.r32(slot(i) + 4)) then F.idle(60); return true end
  end
  return false
end
local function eggInfoRows(tag)
  local name, nameInk = infoRow(INFO_NAME_Y)
  local trainer, trainerInk = infoRow(INFO_TRAINER_Y)
  local nature, natureInk = infoRow(INFO_NATURE_Y)
  F.check(tag .. ": the Name row shows ?????", name ~= nil and nameInk > 20, "ink=" .. nameInk)
  F.check(tag .. ": Trainer shows the Name row's ????? in its colour", name ~= nil and trainer == name, "ink=" .. trainerInk)
  F.check(tag .. ": Nature shows the Name row's ????? in its colour", name ~= nil and nature == name, "ink=" .. natureInk)
end

local function ctl() return F.r32(S.gBattlerControllerFuncs) & ~1 end
local function actionReady()
  local fn = ctl()
  for _, p in ipairs(S.ActionInputFunctions) do if fn == (p & ~1) then return true end end
  return false
end
local function steer(want)
  for _ = 1, 8 do
    local cur = F.r8(S.gActionSelectionCursor)
    if cur == want then return true end
    local key
    if (cur & 1) ~= (want & 1) then key = (cur & 1) < (want & 1) and "Right" or "Left"
    else key = (cur & 2) < (want & 2) and "Down" or "Up" end
    F.press(key, 2); F.idle(10)
  end
  return F.r8(S.gActionSelectionCursor) == want
end
local function waitAction(frames)
  for i = 1, frames do
    if actionReady() then F.idle(20); return true end
    if i % 30 == 0 then F.press("B", 2) end
    F.idle(1)
  end
  return false
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  do local b = { 0x29 }; le16(b, FLAG_SYS_POKEMON_GET); b[#b + 1] = 0x02; runScript(b) end
  for i = 0, 5 do for o = 0, MON - 4, 4 do F.w32(slot(i) + o, 0) end end
  F.w8(S.gPartiesCount, 0)
  createmon(SPECIES_LAPRAS, 40, { 57, 58 })
  giveEgg(SPECIES_TOGEPI)
  giveEgg(SPECIES_PICHU)
  F.w8(slot(2) + 19, F.r8(slot(2) + 19) | 1)          -- BoxPokemon.isBadEgg
  F.check("setup: Lapras, an Egg and a bad Egg", F.r8(S.gPartiesCount) == 3
    and (F.r8(slot(1) + 19) & 4) ~= 0 and (F.r8(slot(2) + 19) & 5) == 5, string.format("count=%d", F.r8(S.gPartiesCount)))
  local before = snapshot()
  F.idle(30); F.ensureFree()

  -- The field party menu: the Egg's summary, then Down to the bad Egg.
  tap("Start", 60)
  if not F.check("the Start menu offers the party", F.selectStartIcon(USM_ICO_PARTY)) then F.finish(); return end
  tap("A", 150)
  tap("Down", 30); tap("A", 40)
  F.shot("field_egg_actions")
  tap("A", 10)
  if F.check("field: SUMMARY opens on the Egg", awaitInfo(1)) then
    F.shot("field_egg_info")
    eggInfoRows("field Egg")
    tap("Down", 120)
    F.check("field: Down shows the bad Egg", awaitInfo(2))
    F.shot("field_bad_egg_info")
    eggInfoRows("field bad Egg")
  end
  for _ = 1, 30 do if hasControl() then break end; tap("B", 40) end
  F.check("field: B and B again reach the field", hasControl())

  -- A wild battle: POKEMON, the Egg, SUMMARY.
  local b = { 0xB6 }; le16(b, SPECIES_RATTATA); b[#b + 1] = 2; le16(b, 0); le16(b, 0); b[#b + 1] = 0; le16(b, 0)
  b[#b + 1] = 0xB7; b[#b + 1] = 0x02
  runScript(b, 60)
  if F.check("battle: the action menu is up", waitAction(3000)) then
    F.check("battle: the cursor is on POKEMON", steer(ACTION_POKEMON))
    tap("A", 10)
    for _ = 1, 300 do F.idle(2); if inParty() then break end end
    F.idle(90)
    tap("Down", 30); tap("A", 40)
    F.shot("battle_egg_actions")
    tap("A", 10)
    if F.check("battle: SUMMARY opens on the Egg", awaitInfo(1)) then
      F.shot("battle_egg_info")
      eggInfoRows("battle Egg")
    end
    for _ = 1, 10 do if actionReady() then break end; tap("B", 60) end
    F.check("battle: B returns to the action menu", waitAction(600))
    F.check("battle: the cursor is on RUN", steer(ACTION_RUN))
    tap("A", 10)
  end
  for i = 1, 3000 do
    if i % 30 == 0 and hasControl() then break end
    joypad.set((i % 24 < 2) and { B = true } or {}); emu.frameadvance()
  end
  F.check("battle: ran and control returns", hasControl())
  local after = snapshot()
  local diff = {}
  for k = 1, #after, 8 do
    if after:sub(k, k + 7) ~= before:sub(k, k + 7) then
      diff[#diff + 1] = string.format("slot%d+%d %s>%s", ((k - 1) // 8 * 4) // S.BoxPokemon.size, ((k - 1) // 8 * 4) % S.BoxPokemon.size,
        before:sub(k, k + 7), after:sub(k, k + 7))
    end
  end
  F.check("the party is unchanged", #diff == 0, table.concat(diff, " "))
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
