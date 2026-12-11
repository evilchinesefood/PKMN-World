-- A candy that raises several levels from the Bag must show the forget-move screen at the
-- Pokemon's new level.
--
-- An Exp. Candy, or several Rare Candies used at once, raise the level first ("<name> gained 30000
-- Exp. Points and was elevated to Lv. 33!", then the stat box at that level) and only then walk the
-- learnset one level at a time (BagMenu_RareCandyDoLearnMoveStep, src/swsh_item_menu.c). A move that
-- needs room opens the summary's forget-move screen, whose header prints the Pokemon's level. The
-- battle engine walks the same learnset with MonTryLearningNewMoveAtLevel and leaves the level alone,
-- so its forget-move screen reads the level the Pokemon is at.
--
-- Two cases, each set up with createmon and played by real input from the Bag: `expcandy` (one Exp.
-- Candy XL on a level 5 Bulbasaur that knows four moves: it reaches 33, is offered every move from
-- Growth at 6 to Double-Edge at 33, and evolves) and `rarecandy` (three Rare Candies at once on the
-- same Bulbasaur: 5 to 8, Growth at 6). Every forget-move screen is cancelled with B, so the moveset
-- must come out unchanged.
-- Oracles: on each forget-move screen the Pokemon's level (what the screen's header prints) is the
-- level the candy announced; the screen opened more than once for the Exp. Candy; afterwards the level,
-- species and moves are right, the candies are spent, the party decodes and control returns.
--
-- Cases (PW_BCFL_ONLY=<name> runs one; default runs both).
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BagCandyForgetLevel")

local HUB_GROUP, MON = 100, S.Pokemon.size
local USM_ICO_BAG = 2
local POCKET_ITEMS = 0
local ITEM_RARE_CANDY, ITEM_EXP_CANDY_XL = 102, 107
local SPECIES_BULBASAUR, SPECIES_IVYSAUR = 1, 2
local MOVE_TACKLE, MOVE_GROWL, MOVE_SPLASH, MOVE_CELEBRATE = 33, 45, 150, 606
local FOUR = { MOVE_TACKLE, MOVE_GROWL, MOVE_SPLASH, MOVE_CELEBRATE }
local FLAG_SYS_POKEMON_GET = 0x948
local CONTEXT_SHUTDOWN = 2
local ONLY = os.getenv("PW_BCFL_ONLY")

local function slot(i) return S.gParties + i * MON end

-- ---------------------------------------------------------------- party data

local function order(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end
local function words(a)
  local key = F.r32(a) ~ F.r32(a + 4)
  local w = {}
  for i = 0, 11 do w[i] = F.r32(a + 32 + i * 4) ~ key end
  return w, order(F.r32(a))
end
local function checksumOk(i)
  local a = slot(i)
  local w = words(a)
  local sum = 0
  for k = 0, 11 do sum = sum + (w[k] & 0xFFFF) + (w[k] >> 16) end
  return (sum & 0xFFFF) == F.r16(a + 28)
end
local function species(i)
  local w, o = words(slot(i))
  return w[o[0]] & 0x7FF
end
local function moves(i)
  local w, o = words(slot(i))
  local s1 = o[1]
  return { w[s1] & 0x7FF, (w[s1] >> 16) & 0x7FF, w[s1 + 1] & 0x7FF, (w[s1 + 1] >> 16) & 0x7FF }
end
local function level(i) return F.r8(slot(i) + S.Pokemon.level) end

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
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end

-- createmon into the first free party slot with four moves, never shiny.
local function createMon(sp, lv, mv)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, sp); le16(b, lv)
  local flags = (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20) | (1 << 21)
  le32(b, flags)
  for k = 1, 4 do le16(b, mv[k]) end
  le16(b, 2)
  b[#b + 1] = 0x02
  runScript(b)
end
local function clearParty()
  for i = 0, 5 do for o = 0, MON - 4, 4 do F.w32(slot(i) + o, 0) end end
  F.w8(S.gPartiesCount, 0)
end

-- ---------------------------------------------------------------- screens

local function freeOnField()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function onForgetScreen() return F.taskLive(S.Task_HandleReplaceMoveInput) end
local function onItemList() return F.taskLive(S.Task_BagMenu_HandleInput) end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function qtyKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function setPocket(p, id, qty)
  local ptr = F.r32(S.gBagPockets + p * S.BagPocket.stride)
  for s = 0, F.pocketCap(p) - 1 do F.w16(ptr + s * 4, 0); F.w16(ptr + s * 4 + 2, qtyKey()) end
  F.w16(ptr, id); F.w16(ptr + 2, qty ~ qtyKey())
end
local function countItem(id)
  local n, ptr = 0, F.r32(S.gBagPockets + POCKET_ITEMS * S.BagPocket.stride)
  for s = 0, F.pocketCap(POCKET_ITEMS) - 1 do
    if F.r16(ptr + s * 4) == id then n = n + (F.r16(ptr + s * 4 + 2) ~ qtyKey()) end
  end
  return n
end
local function openBag()
  F.w8(S.gBagPosition + 5, POCKET_ITEMS)
  for p = 0, 4 do F.w16(S.gBagPosition + 8 + p * 2, 0); F.w16(S.gBagPosition + 18 + p * 2, 0) end
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_BAG) then return false end
  F.press("A", 2)
  for _ = 1, 150 do if onItemList() then F.idle(40); return true end F.idle(2) end
  return false
end
local function backToField(tag)
  for i = 1, 4000 do
    if i % 30 == 0 and freeOnField() then return true end
    if F.reportCrash(tag) then return false end
    joypad.set((i % 24 < 2) and { B = true } or {})
    emu.frameadvance()
  end
  return freeOnField()
end

-- From "Use" on the candy: Use, the first party slot, then `ups` presses on "How many?" (if asked).
local function useOnFirst(ups)
  F.press("A", 2); F.idle(40)                  -- the item's action menu
  F.press("A", 2); F.idle(60)                  -- Use: the party panel, cursor on slot 0
  F.press("A", 2); F.idle(60)                  -- slot 0
  if ups then
    for _ = 1, ups do F.press("Up", 2); F.idle(12) end
    F.shot("how_many")
    F.press("A", 2)
  end
end

-- Tap A through the messages, Yes/No boxes and the evolution scene; on each forget-move screen
-- record what it shows and cancel with B. Ends once the item list has kept the input for 90 frames.
local function drive(tag, frames)
  local visits = {}
  local i, still = 0, 0
  while i < frames do
    if i % 8 == 0 and F.reportCrash(tag) then break end
    if onForgetScreen() then
      F.idle(30)
      local v = { level = level(0), move = F.r16(S.gMoveToLearn) }
      visits[#visits + 1] = v
      F.shot(string.format("%s_forget_%02d", tag, #visits))
      F.L(string.format("  %s: forget screen %d for move %d at level %d", tag, #visits, v.move, v.level))
      F.press("B", 2)
      for _ = 1, 300 do F.idle(1); if not onForgetScreen() then break end end
      i = i + 62
    elseif onItemList() then
      still = still + 1
      if still >= 90 then break end
      joypad.set({}); emu.frameadvance(); i = i + 1
    else
      still = 0
      joypad.set((i % 20 < 2) and { A = true } or {})
      emu.frameadvance(); i = i + 1
    end
  end
  joypad.set({})
  F.L(string.format("  %s: %d frames, %d forget screens", tag, i, #visits))
  return visits
end

local function checkVisits(tag, visits, want, atLeast)
  F.check(string.format("%s: the forget-move screen opened at least %d times", tag, atLeast), #visits >= atLeast,
    "opened " .. #visits)
  for k, v in ipairs(visits) do
    F.check(string.format("%s: forget-move screen %d (move %d) shows Lv. %d", tag, k, v.move, want),
      v.level == want, "level " .. v.level)
  end
end
local function checkAfter(tag, wantSpecies, wantLevel, item)
  local m = moves(0)
  F.check(tag .. ": level " .. wantLevel .. " after the flow", level(0) == wantLevel, "level " .. level(0))
  F.check(tag .. ": species " .. wantSpecies .. " after the flow", species(0) == wantSpecies, "species " .. species(0))
  F.check(tag .. ": every forget-move screen was cancelled, the moves are unchanged",
    m[1] == FOUR[1] and m[2] == FOUR[2] and m[3] == FOUR[3] and m[4] == FOUR[4], table.concat(m, ","))
  F.check(tag .. ": the candies were spent", countItem(item) == 0, "left " .. countItem(item))
  F.check(tag .. ": the party still decodes", checksumOk(0))
end

-- ---------------------------------------------------------------- cases

local CASES = {}

-- One Exp. Candy XL (30000 Exp.) takes a level 5 Bulbasaur to 33 and on into Ivysaur.
CASES.expcandy = function()
  clearParty(); createMon(SPECIES_BULBASAUR, 5, FOUR); F.idle(30)
  setPocket(POCKET_ITEMS, ITEM_EXP_CANDY_XL, 1)
  F.ensureFree()
  F.check("expcandy: the bag opened", openBag())
  useOnFirst(0)
  local visits = drive("expcandy", 60000)
  checkVisits("expcandy", visits, 33, 2)
  checkAfter("expcandy", SPECIES_IVYSAUR, 33, ITEM_EXP_CANDY_XL)
  F.check("expcandy: control returns", backToField("expcandy"))
end

-- Three Rare Candies at once take the same Bulbasaur from 5 to 8; Growth (level 6) needs room.
CASES.rarecandy = function()
  clearParty(); createMon(SPECIES_BULBASAUR, 5, FOUR); F.idle(30)
  setPocket(POCKET_ITEMS, ITEM_RARE_CANDY, 3)
  F.ensureFree()
  F.check("rarecandy: the bag opened", openBag())
  useOnFirst(2)
  local visits = drive("rarecandy", 20000)
  checkVisits("rarecandy", visits, 8, 1)
  checkAfter("rarecandy", SPECIES_BULBASAUR, 8, ITEM_RARE_CANDY)
  F.check("rarecandy: control returns", backToField("rarecandy"))
end

local ORDER = { "expcandy", "rarecandy" }

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  do local b = { 0x29 }; le16(b, FLAG_SYS_POKEMON_GET); b[#b + 1] = 0x02; runScript(b) end   -- setflag: the party icon
  for _, name in ipairs(ORDER) do
    if not ONLY or ONLY == name then
      F.L("  case " .. name)
      instantText()
      CASES[name]()
    end
  end
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
