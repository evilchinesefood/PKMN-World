-- The battle party menu shows nothing of an Egg's moves (stress pass 21).
--
-- In battle the party menu lists the highlighted Pokemon's four moves (name, type icon, PP) and its
-- Ability in a panel on the right. For an Egg the Ability box stayed blank, but the move slots showed
-- the moves the Egg will hatch with, with their type icons and PP. The summary shows an Egg's Info
-- page only, so this was the one screen that told the player an Egg's moves.
--
-- Setup: Lapras (Surf, Ice Beam), a Togepi Egg from `giveegg` and Kangaskhan with four moves. By real
-- input in a wild single, a wild double and a trainer single: POKEMON, the cursor on Lapras, then on
-- the Egg. On the Egg every move slot must hold exactly the pixels of Lapras's empty third slot and
-- no type icon may show; Lapras and Kangaskhan are the controls (two and four icons). A on the Egg
-- offers Summary first (A, A opens the Egg's summary, never a switch), B returns to the battle's
-- action menu with Lapras still out. The wild battles are left by RUN, the trainer battle by RUN's
-- forfeit; control must return to the field each time and the party keep its three members.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BattlePartyEggMoves")

local HUB_GROUP, MON = 100, S.Pokemon.size
local FLAG_SYS_POKEMON_GET = 0x948
local SPECIES_LAPRAS, SPECIES_TOGEPI, SPECIES_KANGASKHAN, SPECIES_RATTATA = 131, 175, 115, 19
local TRAINER_SAWYER_1 = 1
local CONTEXT_RUNNING = 1
local ACTION_POKEMON, ACTION_RUN = 2, 3
local MOVE_COL_X = 204          -- DisplayPartyPokemonMoves: type icon at (204, 24 + 16 * slot)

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
local function decode(addr, max)
  local t = {}
  for i = 0, (max or 300) - 1 do
    local b = F.r8(addr + i)
    if b == 255 then break end
    if b >= 187 and b <= 212 then t[#t + 1] = string.char(65 + b - 187)
    elseif b >= 213 and b <= 238 then t[#t + 1] = string.char(97 + b - 213)
    elseif b == 0 or b == 254 or b == 250 or b == 251 then t[#t + 1] = " " end
  end
  return table.concat(t)
end

-- The party menu's highlighted entry. In battle the menu reorders gParties itself (battle order), so
-- the menu id is the party slot while the menu is open.
local function cursorPid() return F.r32(slot(F.rs8(S.gPartyMenu + 9))) end

-- Each move slot is its own window on BG1 (sMoveInfoWindowTemplate_SwSh: x 16, y 2 + 2 * slot, 14 x 2).
local function moveSlotPixels(m)
  for i = 0, 31 do
    local w = S.gWindows + i * S.Window.stride
    if F.r8(w) == 1 and F.r8(w + 1) == 16 and F.r8(w + 2) == 2 + 2 * m and F.r8(w + 3) == 14 and F.r8(w + 4) == 2 then
      local data = F.r32(w + 8)
      if data == 0 then return nil end
      local t = {}
      for k = 0, 14 * 2 * 32 - 4, 4 do t[#t + 1] = string.format("%08X", F.r32(data + k)) end
      return table.concat(t)
    end
  end
  return nil
end
local function typeIcons()
  local n = 0
  for i = 0, S.Sprite.count - 1 do
    local s = S.gSprites + i * S.Sprite.stride
    local fl = F.r16(s + S.Sprite.inUse)
    if (fl & 1) ~= 0 and (fl & 4) == 0 and F.rs16(s + 0x20) == MOVE_COL_X then
      local y = F.rs16(s + 0x22)
      if y >= 24 and y <= 72 then n = n + 1 end
    end
  end
  return n
end

-- The summary keeps its own copy of the Pokemon it shows at the start of a heap block.
local function summaryShows(pid, otid)
  for a = S.gHeap, S.gHeap + 0x1C000 - 8, 4 do
    if F.r32(a) == pid and F.r32(a + 4) == otid then return true end
  end
  return false
end

local function ctl(b) return F.r32(S.gBattlerControllerFuncs + 4 * b) & ~1 end
local function actionReady()
  for b = 0, F.r8(S.gBattlersCount) - 1, 2 do
    local fn = ctl(b)
    for _, p in ipairs(S.ActionInputFunctions) do if fn == (p & ~1) then return true end end
  end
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
local function moveCursorTo(pid)
  for _ = 1, 7 do
    if cursorPid() == pid then F.idle(40); return true end
    tap("Down", 30)
  end
  return cursorPid() == pid
end

local lapras, egg, kanga, eggOtid
local function partyIntact(tag)
  F.check(tag .. ": the party still holds Lapras, the Egg and Kangaskhan", F.r8(S.gPartiesCount) == 3
    and F.r32(slot(0)) == lapras and F.r32(slot(1)) == egg and F.r32(slot(2)) == kanga
    and (F.r8(slot(1) + 19) & 4) ~= 0, string.format("count=%d", F.r8(S.gPartiesCount)))
end

local function checkMenu(tag)
  F.check(tag .. ": the cursor is on POKEMON", steer(ACTION_POKEMON))
  tap("A", 10)
  for _ = 1, 300 do F.idle(2); if inParty() then break end end
  F.idle(90)
  if not F.check(tag .. ": the party menu opens", inParty()) then return false end

  if not F.check(tag .. ": the cursor reaches Lapras", moveCursorTo(lapras)) then return false end
  local empty = moveSlotPixels(3)
  F.check(tag .. ": Lapras shows two moves, two type icons", empty ~= nil and moveSlotPixels(0) ~= empty
    and moveSlotPixels(1) ~= empty and moveSlotPixels(2) == empty and typeIcons() == 2, "icons=" .. typeIcons())
  F.shot(tag .. "_lapras")

  if F.check(tag .. ": the cursor reaches Kangaskhan", moveCursorTo(kanga)) then
    local filled = 0
    for m = 0, 3 do if moveSlotPixels(m) ~= empty then filled = filled + 1 end end
    F.check(tag .. ": Kangaskhan shows four moves, four type icons", filled == 4 and typeIcons() == 4,
      string.format("filled=%d icons=%d", filled, typeIcons()))
  end

  if not F.check(tag .. ": the cursor reaches the Egg", moveCursorTo(egg)) then return false end
  F.shot(tag .. "_egg")
  local shown = {}
  for m = 0, 3 do
    local px = moveSlotPixels(m)
    if px == nil or px ~= empty then shown[#shown + 1] = tostring(m + 1) end
  end
  F.check(tag .. ": every move slot on the Egg is empty", #shown == 0, "slots with a move: " .. table.concat(shown, ","))
  F.check(tag .. ": no type icon shows on the Egg", typeIcons() == 0, "icons=" .. typeIcons())

  -- A on the Egg: the menu leads with Summary, so A, A opens the Egg's summary and switches nobody.
  local out = F.r16(S.gBattlerPartyIndexes)
  tap("A", 60)
  F.shot(tag .. "_egg_actions")
  tap("A", 10)
  local opened = false
  for _ = 1, 400 do
    F.idle(2)
    if not inParty() and summaryShows(egg, eggOtid) then opened = true; break end
  end
  F.check(tag .. ": A, A on the Egg opens its summary", opened)
  F.idle(60)
  for _ = 1, 12 do if actionReady() then break end; tap("B", 60) end
  F.check(tag .. ": B returns to the action menu", waitAction(600))
  F.check(tag .. ": Lapras is still the one out", F.r16(S.gBattlerPartyIndexes) == out and out == 0, "out=" .. F.r16(S.gBattlerPartyIndexes))
  return true
end

local function leave(tag, forfeit)
  F.check(tag .. ": the cursor is on RUN", steer(ACTION_RUN))
  tap("A", 30)
  if forfeit then
    for i = 1, 600 do
      if decode(S.gDisplayedStringBattle, 120):find("give up on this battle", 1, true) then break end
      F.idle(2)
    end
    for i = 1, 900 do
      if ctl(0) == (S.PlayerHandleYesNoInput & ~1) then break end
      if i % 20 == 0 then F.press("B", 2) end
      F.idle(2)
    end
    F.idle(20)
    F.shot(tag .. "_give_up")
    F.check(tag .. ": the give-up Yes/No is up", ctl(0) == (S.PlayerHandleYesNoInput & ~1))
    F.check(tag .. ": RUN asks to give up", decode(S.gDisplayedStringBattle, 120):find("give up on this battle", 1, true) ~= nil)
    tap("Up", 20); tap("A", 20)
  end
  for i = 1, 6000 do
    if i % 30 == 0 and hasControl() then break end
    joypad.set((i % 24 < 2) and { B = true } or {}); emu.frameadvance()
  end
  F.check(tag .. ": control returns on the field", hasControl())
  F.check(tag .. ": no crash screen", not F.crashScreen())
  partyIntact(tag)
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  do local b = { 0x29 }; le16(b, FLAG_SYS_POKEMON_GET); b[#b + 1] = 0x02; runScript(b) end
  for i = 0, 5 do for o = 0, MON - 4, 4 do F.w32(slot(i) + o, 0) end end
  F.w8(S.gPartiesCount, 0)
  createmon(SPECIES_LAPRAS, 40, { 57, 58 })
  giveEgg(SPECIES_TOGEPI)
  createmon(SPECIES_KANGASKHAN, 40, { 33, 44, 99, 252 })
  lapras, egg, kanga = F.r32(slot(0)), F.r32(slot(1)), F.r32(slot(2))
  eggOtid = F.r32(slot(1) + 4)
  F.check("setup: Lapras, an Egg and Kangaskhan", F.r8(S.gPartiesCount) == 3 and (F.r8(slot(1) + 19) & 4) ~= 0,
    string.format("count=%d", F.r8(S.gPartiesCount)))
  F.idle(30); F.ensureFree()

  -- 1. A wild single.
  local b = { 0xB6 }; le16(b, SPECIES_RATTATA); b[#b + 1] = 2; le16(b, 0); le16(b, 0); b[#b + 1] = 0; le16(b, 0)
  b[#b + 1] = 0xB7; b[#b + 1] = 0x02
  runScript(b, 60)
  if F.check("wild: the action menu is up", waitAction(4000)) then
    if checkMenu("wild") then leave("wild") end
  end

  -- 2. A wild double: Lapras and Kangaskhan go out, the Egg is third on the menu.
  F.idle(60)
  b = { 0xB6 }; le16(b, SPECIES_RATTATA); b[#b + 1] = 2; le16(b, 0); le16(b, SPECIES_RATTATA); b[#b + 1] = 2; le16(b, 0)
  b[#b + 1] = 0xB7; b[#b + 1] = 0x02
  runScript(b, 60)
  if F.check("double: the action menu is up", waitAction(4000)) then
    F.check("double: two battlers a side", F.r8(S.gBattlersCount) == 4, "battlers=" .. F.r8(S.gBattlersCount))
    if checkMenu("double") then leave("double") end
  end

  -- 3. A trainer single (trainerbattle_no_intro_no_reveal TRAINER_SAWYER_1), left by forfeit.
  F.idle(60)
  b = { 0x5C, (15 << 4) | (1 << 2), 0 }; le16(b, TRAINER_SAWYER_1)
  le32(b, 0); le32(b, SCRIPT_BUF + 60); le32(b, 0)
  b[#b + 1] = 0; le16(b, 0); le32(b, 0); le32(b, 0); le32(b, 0)
  le32(b, 0); le32(b, 0); b[#b + 1] = 0
  b[#b + 1] = 0x02
  while #b < 60 do b[#b + 1] = 0x02 end
  b[#b + 1] = 0xFF
  runScript(b, 60)
  if F.check("trainer: the action menu is up", waitAction(4000)) then
    F.check("trainer: a trainer battle", (F.battleFlags() & 8) ~= 0, string.format("flags=%08X", F.battleFlags()))
    if checkMenu("trainer") then leave("trainer", true) end
  end
  F.finish()
end)
