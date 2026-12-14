-- An overworld Unown on Ruins of Alph B1F must stay the same letter in battle and in the Pokedex.
--
-- An overworld wild Pokemon carries its species in its graphics id, and an Unown's letter is its
-- species (SPECIES_UNOWN for A, SPECIES_UNOWN_B.. for the rest). When it touches the player the
-- battle builds a fresh personality, and an Unown's letter also lives in its personality: the
-- Pokedex keeps the first Unown's personality as its picture, and an A (SPECIES_UNOWN) is drawn
-- from it in battle. So the personality must carry the overworld letter.
--
-- The player stands still on B1F with a Lapras until a wandering Unown walks into them, so no
-- step can start a grass-style encounter and every battle comes from an overworld Unown. For each
-- of two such battles the opponent must be the species of the Unown that touched the player and
-- its personality must hold that letter; after the first, the Pokedex must hold the same letter.
-- The Pokedex is then opened from the Start menu on Unown's entry for a screenshot, and the player
-- runs from each battle and must get control back.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/AlphOverworldUnownLetter.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "AlphOverworldUnownLetter")

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local G, B1F = 79, 4
local SPECIES_UNOWN, SPECIES_UNOWN_B, SPECIES_UNOWN_QUESTION = 201, 1024, 1050
local OBJ_EVENT_MON, OBJ_EVENT_ID_FOLLOWER = 0x4000, 0xFE
local FLAG_SYS_POKEDEX_GET = 0x949
local USM_ICO_POKEDEX = 0
local POKEDEX_UNOWN_PERSONALITY = 0x18 + 0x04   -- SaveBlock2.pokedex.unownPersonality
local BATTLES = 2
local BUF = S.gStringVar4 + 900
local MON = S.Pokemon.size

-- A battle started by an overworld wild Pokemon ends with the script context waiting, not shut down.
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function runScript(bytes)
  for i, v in ipairs(bytes) do F.w8(BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
end
local function settle() for _ = 1, 300 do F.idle(1); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then return end end end
local function setflag(id) runScript({ 0x29, id & 0xFF, id >> 8, 0x02 }); settle() end
local function warp(g, n, x, y)
  runScript({ 0x39, g, n, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and hasControl() then F.idle(30); return true end
  end
  return false
end
local function awaitControl(tries)
  for _ = 1, tries or 60 do
    if hasControl() then F.idle(10); return true end
    F.press("B", 2); F.idle(20)
  end
  return hasControl()
end
local function givePokemon(sh, st, so, lh, lt, lo)
  F.dbg(); F.idle(60)
  for _ = 1, 3 do F.press("Down", 3); F.idle(16) end
  F.press("A", 3); F.idle(60)
  F.press("Down", 3); F.idle(16)
  F.press("A", 3); F.idle(60)
  F.spin(sh, st, so)
  F.spin(lh, lt, lo)
  F.idle(90)
  F.bOut(4); F.idle(60)
end

local function order(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end
local function species(a)
  local key = F.r32(a) ~ F.r32(a + 4)
  return (F.r32(a + 32 + order(F.r32(a))[0] * 4) ~ key) & 0x7FF
end
local LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ!?"
local function personalityLetter(p)
  local n = (((p & 0x03000000) >> 18) | ((p & 0x00030000) >> 12) | ((p & 0x00000300) >> 6) | (p & 0x3)) % 28
  return LETTERS:sub(n + 1, n + 1)
end
local function speciesLetter(sp)
  if sp == SPECIES_UNOWN then return "A" end
  if sp >= SPECIES_UNOWN_B and sp <= SPECIES_UNOWN_QUESTION then
    local n = sp - SPECIES_UNOWN_B + 1
    return LETTERS:sub(n + 1, n + 1)
  end
  return nil  -- "?" is itself a valid Unown form.
end
local function isUnown(sp) return speciesLetter(sp) ~= nil end

-- Overworld wild Pokemon next to the player (the follower excluded).
local function touching()
  local px, py = F.pos()
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    local gid = F.r16(b + S.ObjectEvent.graphicsId)
    if (F.r8(b) & 1) == 1 and (gid & OBJ_EVENT_MON) ~= 0 and F.r8(b + S.ObjectEvent.localId) ~= OBJ_EVENT_ID_FOLLOWER then
      local x, y = F.rs16(b + S.ObjectEvent.x) - 7, F.rs16(b + S.ObjectEvent.y) - 7
      if math.abs(x - px) + math.abs(y - py) == 1 then return gid & 0x0FFF end
    end
  end
end

-- Runs from the battle once the action menu is up (the cursor is read, not counted).
local ACTION_RUN = 3
local function ctrl(b) return F.r32(S.gBattlerControllerFuncs + b * 4) & ~1 end
local function isAction()
  for _, fn in ipairs(S.ActionInputFunctions) do if ctrl(0) == (fn & ~1) then return true end end
  return false
end
local function run()
  for i = 1, 600 do
    if isAction() then F.idle(10); break end
    if i % 10 == 0 then F.press("B", 2) end
    F.idle(4)
  end
  for _ = 1, 8 do
    local cur = F.r8(S.gActionSelectionCursor)
    if cur == ACTION_RUN then break end
    local key
    if (cur & 1) ~= (ACTION_RUN & 1) then key = (cur & 1) < (ACTION_RUN & 1) and "Right" or "Left"
    else key = (cur & 2) < (ACTION_RUN & 2) and "Down" or "Up" end
    F.press(key, 2); F.idle(10)
  end
  F.press("A", 2)
  for i = 1, 300 do
    F.idle(5)
    if i % 6 == 0 then F.press("B", 2) end
    if hasControl() then F.idle(30); return true end
  end
  return false
end

local function inDex() return F.cb2() == (S.CB2_Pokedex & ~1) end
local NATIONAL_DEX_COUNT, ITEM = 1025, 8
local function view() return F.r32(S.sPokedexView) end
local function count() return F.r16(view() + (NATIONAL_DEX_COUNT + 1) * ITEM) end
local function selected() return F.r16(view() + (NATIONAL_DEX_COUNT + 1) * ITEM + 2) end
local function openUnownEntry()
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_POKEDEX) then return false end
  F.press("A", 2)
  local open = false
  for _ = 1, 300 do F.idle(1); if inDex() then F.idle(150); open = true; break end end
  if not open then return false end
  local row
  for i = 0, count() - 1 do if F.r16(view() + i * ITEM) == SPECIES_UNOWN then row = i; break end end
  if not row then return false end
  for _ = 1, 400 do
    if selected() == row then break end
    F.press(selected() < row and "Down" or "Up", 2); F.idle(6)
  end
  if selected() ~= row then return false end
  F.idle(30); F.press("A", 2); F.idle(240)
  return inDex()
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  givePokemon(1, 3, 0, 0, 9, 9)
  setflag(FLAG_SYS_POKEDEX_GET)
  F.check("setup: no Unown seen yet", F.r32(F.sb2() + POKEDEX_UNOWN_PERSONALITY) == 0)
  if not F.check("setup: stand in B1F's south room", warp(G, B1F, 14, 28)) then F.finish(); return end

  local met = 0
  for _ = 1, BATTLES do
    local toucher
    local waited = 0
    -- A wandering second form can take over 26,000 frames to reach
    -- the player. Stay still so only a visible contact can start a battle.
    while F.ow() and waited < 36000 do
      toucher = touching() or toucher
      F.idle(1); waited = waited + 1
      if not touching() and F.ow() then toucher = nil end
    end
    if F.ow() then break end
    met = met + 1
    local tag = "battle " .. met
    F.idle(20)
    local opp = S.gParties + 6 * MON
    local sp, p = species(opp), F.r32(opp)
    F.idle(380)
    F.shot("battle_" .. met)
    F.check(tag .. ": a wandering Unown started it", isUnown(sp) and toucher ~= nil,
      string.format("species=%d toucher=%s", sp, tostring(toucher)))
    F.check(tag .. ": the opponent is the Unown that touched the player", sp == toucher,
      string.format("%s vs %s", speciesLetter(sp), toucher and speciesLetter(toucher) or "-"))
    F.check(tag .. ": its personality holds the same letter", personalityLetter(p) == speciesLetter(sp),
      string.format("species %s personality %s (%08X)", speciesLetter(sp), personalityLetter(p), p))
    F.check(tag .. ": running away returns control", run(), string.format("cb2=%08X", F.cb2()))
    if met == 1 then
      local dexP = F.r32(F.sb2() + POKEDEX_UNOWN_PERSONALITY)
      F.check(tag .. ": the Pokedex keeps the letter met", dexP ~= 0 and personalityLetter(dexP) == speciesLetter(sp),
        string.format("Pokedex %s (%08X), met %s", personalityLetter(dexP), dexP, speciesLetter(sp)))
      if F.check("dex: Unown's Pokedex entry opens", openUnownEntry()) then F.shot("dex_unown") end
      for _ = 1, 8 do if hasControl() then break end F.press("B", 2); F.idle(60) end
      F.check("dex: control returns from the Pokedex", awaitControl(30))
    end
  end
  F.check("two wandering Unown met", met == BATTLES, tostring(met))
  F.finish()
end)
