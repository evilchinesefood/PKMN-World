-- TM/HM teaching, driven through the real Bag TM/HM pocket and its in-place party select.
--
-- SWSH_ITEM_MENU_ACTION_IN_BAG is TRUE, so Using a TM never opens the party menu: the Bag draws a
-- party panel and src/swsh_item_menu.c runs its OWN teach flow (BagMenu_UseTMHM,
-- Task_BagMenu_RotomMoveReplaceYesNo, BagMenu_CB2_SummaryForMoveForget,
-- Task_BagMenu_MoveLearnAfterForget, Task_BagMenu_TMHMLearnDone) next to the party-menu one in
-- src/swsh_party_menu.c (ItemUseCB_TMHM). Everything here goes through the Bag path, which is the
-- only one a player reaches, with real input at every prompt.
--
-- Config this suite is written against: I_REUSABLE_TMS TRUE (every TM and HM has importance 1, so
-- a teach must NOT consume it), P_ASK_MOVE_CONFIRMATION FALSE (declining goes straight to "did not
-- learn"), P_CAN_FORGET_HIDDEN_MOVE TRUE (an HM move may be forgotten).
--
-- Segments:
--   pocket   a full TM/HM pocket (TM01..TM50 + HM01..HM08, the 58 the game ships; cap is 64)
--            scrolled to the bottom and back, wrapped both ways, and left scrolled while L/R
--            switches pockets and comes back.
--   teach    one TM06 (Toxic) taught to every party slot: room for a 5th move, cannot learn
--            (Magikarp), already knows, fainted, an Egg, and a full moveset (forget flow).
--   forget   the full-moveset flows: forget slot 3, decline the replace, and B at each prompt.
--   hm       HM01 (Cut) taught into a full moveset, then a TM taught over the HM move.
--   reset    soft reset on the forget-move screen and after a teach, then Continue.
--   give     the pocket's action menu: no row may answer that the item cannot be held.
--   mash     seeded mashes of every button on the Yes/No and forget-move screens at Instant text.
--   field    Cut taught from an HM, then the party menu's CUT field move in Hoenn, Kanto and
--            Johto, with and without each region's OWN badge for it. Runs last: it warps away
--            from the hub the other segments boot into.
--
-- Oracles: the field/bag message read from gStringVar4 (where the game expands it), the decoded
-- party Pokemon (species, four moves, four PP, checksum), the TM/HM pocket slot count and
-- quantity, and screenshots after the palette settles. The party menu's badge refusal is the one
-- message the game does NOT expand into gStringVar4, so `field` reads its follow-up task instead.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/TmHmTeachStress.lua <rom>
-- PW_TMHM_ONLY=<text> runs matching segments, PW_TMHM_SEED=<n> reseeds the mashes.

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "TmHmTeachStress")

local HUB = 100
local ONLY = os.getenv("PW_TMHM_ONLY")
local BASE = tonumber(os.getenv("PW_TMHM_SEED") or "") or 0x5A17
local MON = S.Pokemon.size
local USM_ICO_PARTY, USM_ICO_BAG, USM_ICO_SAVE = 1, 2, 7
local SAVE_SENTINEL = 0xFFFF
local POCKET_TMS = 2
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2

local ITEM_TM01, ITEM_TM06, ITEM_TM50 = 582, 587, 631
local ITEM_HM01, ITEM_HM08 = 682, 689
local SPECIES_BULBASAUR, SPECIES_MAGIKARP = 1, 129
local MOVE_CUT, MOVE_VINE_WHIP, MOVE_TACKLE, MOVE_GROWL = 15, 22, 33, 45
local MOVE_LEECH_SEED, MOVE_TOXIC, MOVE_SPLASH = 73, 92, 150
local PP_TOXIC, PP_CUT = 10, 30

-- Badge flags, per region bank (include/constants/region_flags.h, src/event_data.c GetBadgeFlag):
-- Hoenn SYSTEM_FLAGS 0x948 + 0x7, Kanto FLAG_KANTO_BASE 0xA40 + 0x0B, Johto FLAG_JOHTO_BASE
-- 0x6000 + FLAG_JOHTO_BADGE_OFFSET 0x3F8. Index 0..7 is the region's own gym order.
local BADGE = { hoenn = 0x94F, kanto = 0xA4B, johto = 0x63F8 }
-- The start menu only lists POKeMON once this is set, and a scripted createmon does not set it.
local FLAG_SYS_POKEMON_GET = 0x948
-- group, num, and the digits warpTo spins for each, plus the region a map there reports.
local REGION_MAP = {
  hoenn = { 0, 0, { 0, 0, 0 }, { 0, 0, 0 } },   -- MAP_PETALBURG_CITY
  kanto = { 37, 1, { 0, 3, 7 }, { 0, 0, 1 } },  -- MAP_VIRIDIAN_CITY
  johto = { 75, 0, { 0, 7, 5 }, { 0, 0, 0 } },  -- MAP_NEW_BARK_TOWN
}

local seed = BASE
local function rnd()
  seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF
  return seed >> 8
end
local function seedFor(tag)
  local h = BASE & 0x7FFFFFFF
  for i = 1, #tag do h = ((h ~ tag:byte(i)) * 16777619) & 0x7FFFFFFF end
  return h
end
local function want(tag) return (not ONLY) or tag:find(ONLY, 1, true) ~= nil end

-- ---------------------------------------------------------------- state readers

local function freeOnField()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function inBag() return F.cb2() == (S.CB2_BagMenuRun & ~1) end
local function onForgetScreen() return F.taskLive(S.Task_HandleReplaceMoveInput) end
local function waitUntil(pred, frames)
  for _ = 1, (frames or 600) // 5 do if pred() then return true end; F.idle(5) end
  return pred()
end

local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end

-- gStringVar4 as ASCII; Gen 3 A = 0xBB, a = 0xD5, 0 = 0xA1.
local function message(max)
  local s = {}
  for i = 0, (max or 300) - 1 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    if c >= 0xBB and c <= 0xD4 then s[#s + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then s[#s + 1] = string.char(65 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then s[#s + 1] = string.char(48 + c - 0xA1)
    else s[#s + 1] = " " end
  end
  return (table.concat(s):gsub("%s+", " "))
end

-- ---------------------------------------------------------------- party decode

local function order(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end
local function decode(slot)
  local a = S.gParties + slot * MON
  local key = F.r32(a) ~ F.r32(a + 4)
  local w = {}
  for i = 0, 11 do w[i] = F.r32(a + 32 + i * 4) ~ key end
  local sum = 0
  for i = 0, 11 do sum = sum + (w[i] & 0xFFFF) + (w[i] >> 16) end
  local o = order(F.r32(a))
  local s1 = o[1]
  return {
    species = w[o[0]] & 0x7FF,
    moves = { w[s1] & 0x7FF, (w[s1] >> 16) & 0x7FF, w[s1 + 1] & 0x7FF, (w[s1 + 1] >> 16) & 0x7FF },
    pp = { w[s1 + 2] & 0xFF, (w[s1 + 2] >> 8) & 0xFF, (w[s1 + 2] >> 16) & 0xFF, (w[s1 + 2] >> 24) & 0xFF },
    sum = (sum & 0xFFFF) == F.r16(a + 28),
    level = F.r8(a + S.Pokemon.level),
    hp = F.r16(a + S.Pokemon.hp),
  }
end
local function describe(m)
  return string.format("sp=%d lv=%d hp=%d moves=%d,%d,%d,%d pp=%d,%d,%d,%d sum=%s", m.species, m.level,
    m.hp, m.moves[1], m.moves[2], m.moves[3], m.moves[4], m.pp[1], m.pp[2], m.pp[3], m.pp[4],
    m.sum and "ok" or "BAD")
end
local function sameMoves(a, b)
  for i = 1, 4 do if a.moves[i] ~= b.moves[i] or a.pp[i] ~= b.pp[i] then return false end end
  return true
end
local function partySnapshot()
  local t = {}
  for i = 0, 5 do t[i] = decode(i) end
  return t
end
local function allChecksumsOk(snap)
  for i = 0, 5 do if snap[i].species ~= 0 and not snap[i].sum then return false, i end end
  return true
end

-- ---------------------------------------------------------------- script lever

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(20)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end

-- createmon side=player slot=PARTY_SIZE (first free); moves given explicitly via flag bits 17..20.
-- ALL FOUR move bits are always set: an unset bit means MOVE_DEFAULT, and
-- ScriptGiveMonParameterized fills a MOVE_DEFAULT slot from the level-up learnset — so
-- "one move" would silently come out as a full moveset. MOVE_NONE (0) ends its loop instead.
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for i = 1, 4 do le16(b, (moves and moves[i]) or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function giveEgg(species)
  local b = { 0x7A }; le16(b, species); b[#b + 1] = 0x02
  runScript(b)
end
local function setFlag(id)
  local b = { 0x29 }; le16(b, id); b[#b + 1] = 0x02
  runScript(b)
end
local function clearFlag(id)
  local b = { 0x2A }; le16(b, id); b[#b + 1] = 0x02
  runScript(b)
end

local function clearParty()
  for off = 0, 6 * MON - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end

-- ---------------------------------------------------------------- bag pockets

local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function qtyKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function wipePocket(p)
  local ptr, cap = pocketPtr(p), F.pocketCap(p)
  for s = 0, cap - 1 do F.w16(ptr + s * 4, 0); F.w16(ptr + s * 4 + 2, qtyKey()) end
end
local function setPocketList(p, ids)
  wipePocket(p)
  local ptr = pocketPtr(p)
  for i, id in ipairs(ids) do
    F.w16(ptr + (i - 1) * 4, id)
    F.w16(ptr + (i - 1) * 4 + 2, 1 ~ qtyKey())
  end
end
-- (slotIndex, quantity) of a TM/HM in the TM pocket, and how many slots are used
local function tmSlot(id)
  local ptr, cap = pocketPtr(POCKET_TMS), F.pocketCap(POCKET_TMS)
  local slot, qty, used = -1, -1, 0
  for s = 0, cap - 1 do
    local iid = F.r16(ptr + s * 4)
    if iid ~= 0 then
      used = used + 1
      if iid == id and slot < 0 then slot = s; qty = F.r16(ptr + s * 4 + 2) ~ qtyKey() end
    end
  end
  return slot, qty, used
end

local function openBag(pocket)
  F.w8(S.gBagPosition + 5, pocket)
  for p = 0, 4 do
    F.w16(S.gBagPosition + 8 + p * 2, 0)
    F.w16(S.gBagPosition + 18 + p * 2, 0)
  end
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_BAG) then return false end
  F.press("A", 2)
  for _ = 1, 150 do
    if inBag() then F.idle(40); return true end
    F.idle(2)
  end
  return false
end
local function leaveBag(tag)
  for _ = 1, 40 do
    if freeOnField() then return true end
    F.press("B", 2); F.idle(25)
  end
  if not freeOnField() then F.shot((tag or "x") .. "_stuck") end
  return freeOnField()
end

-- The bag's list cursor and scroll for the open pocket (gBagPosition, u16[5] each).
local function listCursor(p) return F.r16(S.gBagPosition + 18 + p * 2) end
local function listScroll(p) return F.r16(S.gBagPosition + 8 + p * 2) end
local function listIndex(p) return listScroll(p) + listCursor(p) end

-- Use the hovered TM/HM: A opens the action menu (Use is row 0), A runs Use, then A pages
-- "Booted up a TM!" and "It contained <move>." The Yes/No of "Teach <move> to a POKeMON?" is
-- CreateYesNoMenuWithCallbacks, i.e. Task_CallYesOrNoCallback, so press A until that is live
-- rather than counting pages (a page count that drifts would answer the Yes/No by accident).
local function yesNoUp() return F.taskLive(S.Task_CallYesOrNoCallback) end
-- The bag's own list input. During the in-place party select the same task runs
-- Task_BagMenu_PartyInput instead, so this tells the two apart.
local function onItemList() return F.taskLive(S.Task_BagMenu_HandleInput) end
-- gStringVar4 keeps the LAST message forever, so a case that printed nothing would read the
-- previous case's text as its own. Seed EOS before every press that should produce a message.
local function clearMsg() F.w8(S.gStringVar4, 0xFF) end
local function backToList(tag)
  for _ = 1, 30 do
    if onItemList() then F.idle(20); return true end
    F.press("B", 2); F.idle(25)
  end
  if not onItemList() then F.shot((tag or "x") .. "_notlist") end
  return onItemList()
end
local function useHoveredTm()
  for _ = 1, 10 do
    if yesNoUp() then return true end
    F.press("A", 2); F.idle(40)
  end
  return yesNoUp()
end

-- ---------------------------------------------------------------- setup

local BUILD = {
  { species = SPECIES_BULBASAUR, level = 20, moves = { MOVE_TACKLE, MOVE_GROWL, MOVE_VINE_WHIP, MOVE_LEECH_SEED } },
  { species = SPECIES_BULBASAUR, level = 20, moves = { MOVE_TACKLE } },
  { species = SPECIES_MAGIKARP, level = 20, moves = { MOVE_SPLASH } },
  { species = SPECIES_BULBASAUR, level = 20, moves = { MOVE_TOXIC, MOVE_TACKLE } },
  { species = SPECIES_BULBASAUR, level = 20, moves = { MOVE_TACKLE } },
}

local function buildParty()
  clearParty()
  for _, b in ipairs(BUILD) do createMon(b.species, b.level, b.moves) end
  giveEgg(SPECIES_BULBASAUR)
  F.w16(S.gParties + 4 * MON + S.Pokemon.hp, 0)          -- slot 4 faints
  local n = F.r8(S.gPartiesCount)
  for i = 0, 5 do F.L("    slot " .. i .. ": " .. describe(decode(i))) end
  return n == 6
end

-- ---------------------------------------------------------------- segments

local function segPocketScroll()
  local ids = {}
  for id = ITEM_TM01, ITEM_TM50 do ids[#ids + 1] = id end
  for id = ITEM_HM01, ITEM_HM08 do ids[#ids + 1] = id end
  setPocketList(POCKET_TMS, ids)
  local _, _, used = tmSlot(ITEM_TM01)
  F.check("setup: the TM/HM pocket holds every TM and HM the game ships", used == 58,
    string.format("slots used=%d cap=%d", used, F.pocketCap(POCKET_TMS)))

  if not openBag(POCKET_TMS) then F.check("the bag opened on a full TM pocket", false); return end
  F.check("the bag opened on a full TM pocket", inBag())
  F.shot("pocket_top")
  F.check("a full pocket opens at index 0", listIndex(POCKET_TMS) == 0,
    string.format("index=%d", listIndex(POCKET_TMS)))

  -- Down one row at a time to the last row (58 items, indices 0..57; the CLOSE BAG row is
  -- hidden). Shoot the first HM row and the last row so the HM numbering and the description
  -- panel are looked at, not assumed.
  local maxSeen = 0
  for n = 1, 57 do
    F.press("Down", 2); F.idle(6)
    local i = listIndex(POCKET_TMS)
    if i > maxSeen then maxSeen = i end
    if n == 50 then F.idle(30); F.shot("pocket_first_hm") end
  end
  F.idle(30)
  F.shot("pocket_bottom")
  F.check("every row of a full TM pocket is reachable with Down", maxSeen == 57,
    string.format("deepest index=%d", maxSeen))
  F.check("no crash screen scrolling a full TM pocket down", not F.crashScreen())

  -- One more Down wraps to the top, one more Up wraps back to the last row.
  F.press("Down", 2); F.idle(20)
  local wrapped = listIndex(POCKET_TMS)
  F.press("Up", 2); F.idle(20)
  local unwrapped = listIndex(POCKET_TMS)
  F.check("Down from the last row of a full pocket wraps to the first", wrapped == 0,
    string.format("index=%d", wrapped))
  F.check("Up from the first row of a full pocket wraps to the last", unwrapped == 57,
    string.format("index=%d", unwrapped))

  for _ = 1, 57 do F.press("Up", 2); F.idle(6) end
  F.idle(30)
  F.shot("pocket_back_top")
  F.check("Up returns a full TM pocket to the top", listIndex(POCKET_TMS) == 0,
    string.format("index=%d", listIndex(POCKET_TMS)))

  -- Leave the pocket scrolled, switch pockets with L/R and come back.
  for _ = 1, 40 do F.press("Down", 2); F.idle(6) end
  local deep = listIndex(POCKET_TMS)
  F.press("Right", 2); F.idle(40)
  F.shot("pocket_after_right")
  F.press("Left", 2); F.idle(40)
  F.shot("pocket_after_left")
  F.check("a scrolled TM pocket keeps its row across a pocket switch", listIndex(POCKET_TMS) == deep,
    string.format("before=%d after=%d", deep, listIndex(POCKET_TMS)))
  F.check("still in the bag after switching pockets", inBag(), string.format("cb2=%08X", F.cb2()))
  F.check("no crash screen switching pockets from a scrolled TM list", not F.crashScreen())

  -- Open the hovered HM's action menu from deep in the list and back out.
  F.press("A", 2); F.idle(40)
  F.shot("pocket_deep_actions")
  F.press("B", 2); F.idle(30)
  F.check("B leaves a deep row's action menu inside the bag", inBag())
  F.check("leaving the bag from a full pocket", leaveBag("pocket"))
end

-- Drive one teach of the hovered TM to party slot `slot`. Returns the message seen at the end.
local function teachTo(slot, tag)
  clearMsg()
  local up = useHoveredTm()
  local prompt = message()
  F.check(tag .. ": the TM's teach Yes/No came up", up, "msg=" .. prompt)
  F.press("A", 2); F.idle(60)                     -- Yes: the party panel opens
  for _ = 1, slot do F.press("Down", 2); F.idle(14) end
  F.shot(tag .. "_panel")
  clearMsg()
  F.press("A", 2); F.idle(70)
  return prompt
end

-- A full moveset prints "Should a move be deleted...?" over several pages before
-- CreateYesNoMenuWithCallbacks runs, so page with A until the Yes/No is actually live.
local function pageToReplaceYesNo(tag)
  for _ = 1, 10 do
    if yesNoUp() then return true end
    F.press("A", 2); F.idle(40)
  end
  if not yesNoUp() then F.shot(tag .. "_noyesno") end
  return yesNoUp()
end

local function segTeachMatrix()
  setPocketList(POCKET_TMS, { ITEM_TM06 })
  local before = partySnapshot()
  if not openBag(POCKET_TMS) then F.check("bag opened for the teach matrix", false); return end

  -- An Egg: the panel plays SE_FAILURE and refuses the A press, with no message at all.
  teachTo(5, "egg")
  F.idle(40)
  F.shot("egg_after_a")
  local eggMsg = message()
  local egg = decode(5)
  F.check("an Egg never learns a TM", not (egg.moves[1] == MOVE_TOXIC or egg.moves[2] == MOVE_TOXIC
    or egg.moves[3] == MOVE_TOXIC or egg.moves[4] == MOVE_TOXIC), describe(egg))
  F.check("the Egg keeps its own moves", sameMoves(egg, before[5]), describe(egg))
  F.check("selecting an Egg prints nothing at all", eggMsg == "", "msg=" .. eggMsg)
  F.check("the bag's party select stays open on an Egg", inBag() and not onItemList())
  F.check("backing out of the Egg case", backToList("egg"))

  -- Cannot learn: Magikarp at slot 2.
  teachTo(2, "karp")
  local karpMsg = message()
  F.shot("cannot_learn")
  F.check("a Pokemon that cannot learn the TM says so", karpMsg:find("NOT COMPATIBLE") ~= nil,
    "msg=" .. karpMsg)
  F.check("the refused Magikarp learned nothing", sameMoves(decode(2), before[2]), describe(decode(2)))
  F.check("backing out of the cannot-learn case", backToList("karp"))

  -- Already knows: slot 3.
  teachTo(3, "knows")
  local knowsMsg = message()
  F.shot("already_knows")
  F.check("a Pokemon that already knows the move says so", knowsMsg:find("ALREADY KNOWS") ~= nil,
    "msg=" .. knowsMsg)
  F.check("the already-knows Pokemon is unchanged", sameMoves(decode(3), before[3]), describe(decode(3)))
  F.check("backing out of the already-knows case", backToList("knows"))

  -- A fainted Pokemon with room: slot 4 learns.
  teachTo(4, "fainted")
  F.idle(60)
  local faintMsg = message()
  F.shot("fainted_learned")
  local m4 = decode(4)
  F.check("a fainted Pokemon can still be taught a TM", m4.moves[2] == MOVE_TOXIC, describe(m4))
  F.check("the fainted learner's message says it learned the move", faintMsg:find("LEARNED") ~= nil,
    "msg=" .. faintMsg)
  F.check("the taught move arrives at its base PP", m4.pp[2] == PP_TOXIC, describe(m4))
  F.check("teaching does not revive the fainted Pokemon", m4.hp == 0, describe(m4))
  F.check("backing out after the fainted teach", backToList("fainted"))

  -- Room for a 5th move on a healthy Pokemon: slot 1.
  teachTo(1, "room")
  F.idle(60)
  local roomMsg = message()
  F.shot("room_learned")
  local m1 = decode(1)
  F.check("a Pokemon with a free move slot learns the TM", m1.moves[2] == MOVE_TOXIC, describe(m1))
  F.check("the learn message names the move", roomMsg:find("LEARNED") ~= nil, "msg=" .. roomMsg)
  F.check("the taught move arrives at its base PP in a free slot", m1.pp[2] == PP_TOXIC, describe(m1))
  F.check("the Pokemon's first move is untouched", m1.moves[1] == before[1].moves[1]
    and m1.pp[1] == before[1].pp[1], describe(m1))
  F.check("backing out after the free-slot teach", backToList("room"))

  F.check("the bag is still open after the teach matrix", inBag(), string.format("cb2=%08X", F.cb2()))
  local slot, qty, used = tmSlot(ITEM_TM06)
  F.check("a reusable TM is still in the bag after teaching", slot >= 0 and qty == 1 and used == 1,
    string.format("slot=%d qty=%d used=%d", slot, qty, used))

  F.check("leaving the bag after the teach matrix", leaveBag("matrix"))
  local after = partySnapshot()
  local ok, bad = allChecksumsOk(after)
  F.check("every party slot still decodes with a valid checksum", ok, "slot " .. tostring(bad))
  F.check("no crash screen during the teach matrix", not F.crashScreen())
end

local function segForget()
  setPocketList(POCKET_TMS, { ITEM_TM06 })
  local before = partySnapshot()

  -- Decline the replace with No: "did not learn", nothing changes, the TM stays.
  if not openBag(POCKET_TMS) then F.check("bag opened for the decline case", false); return end
  local replaceMsg = ""
  teachTo(0, "decline")
  F.check("decline: the replace Yes/No came up", pageToReplaceYesNo("decline"))
  replaceMsg = message()
  F.shot("replace_prompt")
  F.check("a full moveset asks whether to replace a move", replaceMsg:find("ALREADY") ~= nil
    and replaceMsg:find("FOUR MOVES") ~= nil, "msg=" .. replaceMsg)
  clearMsg()
  F.press("Down", 2); F.idle(20)                  -- No
  F.press("A", 2); F.idle(90)
  local noMsg = message()
  F.shot("declined")
  F.check("declining the replace says the move was not learned", noMsg:find("DID NOT LEARN") ~= nil,
    "msg=" .. noMsg)
  F.check("declining the replace leaves the moveset alone", sameMoves(decode(0), before[0]),
    describe(decode(0)))
  local _, qty = tmSlot(ITEM_TM06)
  F.check("a declined teach does not spend the TM", qty == 1, "qty=" .. qty)
  F.check("backing out of the declined teach", backToList("decline"))

  -- B at the replace prompt is No as well.
  teachTo(0, "bprompt")
  F.check("bprompt: the replace Yes/No came up", pageToReplaceYesNo("bprompt"))
  clearMsg()
  F.press("B", 2); F.idle(90)
  local bMsg = message()
  F.shot("replace_b")
  F.check("B at the replace prompt declines it", bMsg:find("DID NOT LEARN") ~= nil, "msg=" .. bMsg)
  F.check("B at the replace prompt leaves the moveset alone", sameMoves(decode(0), before[0]),
    describe(decode(0)))
  F.check("backing out of the B-declined teach", backToList("bprompt"))

  -- B on the forget-move screen: back out and nothing is learned.
  teachTo(0, "cancelforget")
  F.check("cancelforget: the replace Yes/No came up", pageToReplaceYesNo("cancelforget"))
  F.press("A", 2); F.idle(60)                     -- Yes
  for _ = 1, 40 do
    if onForgetScreen() then break end
    F.press("A", 2); F.idle(20)
  end
  F.shot("forget_screen")
  F.check("the forget-move screen comes up", onForgetScreen(), string.format("cb2=%08X", F.cb2()))
  clearMsg()
  for _ = 1, 20 do
    if inBag() then break end
    F.press("B", 2); F.idle(30)
  end
  waitUntil(function() return message():find("DID NOT LEARN") ~= nil end, 400)
  local cancelMsg = message()
  F.shot("forget_cancelled")
  F.check("cancelling the forget screen returns to the bag", inBag(), string.format("cb2=%08X", F.cb2()))
  F.check("cancelling the forget screen says the move was not learned",
    cancelMsg:find("DID NOT LEARN") ~= nil, "msg=" .. cancelMsg)
  F.check("cancelling the forget screen leaves the moveset alone", sameMoves(decode(0), before[0]),
    describe(decode(0)))
  local _, qty2 = tmSlot(ITEM_TM06)
  F.check("a cancelled forget does not spend the TM", qty2 == 1, "qty=" .. qty2)
  F.check("backing out of the cancelled forget", backToList("cancelforget"))

  -- Now actually forget move slot 3 (the 4th).
  teachTo(0, "forget")
  F.check("forget: the replace Yes/No came up", pageToReplaceYesNo("forget"))
  F.press("A", 2); F.idle(60)                     -- Yes
  for _ = 1, 40 do
    if onForgetScreen() then break end
    F.press("A", 2); F.idle(20)
  end
  F.check("the forget-move screen comes up for the real forget", onForgetScreen())
  for _ = 1, 2 do F.press("Down", 2); F.idle(16) end
  F.shot("forget_pick")
  clearMsg()
  F.press("A", 2); F.idle(150)
  waitUntil(function() return inBag() and message():find("FORGOT") ~= nil end, 900)
  local poof = message()
  F.shot("forgot")
  F.check("forgetting a move says which move went", poof:find("FORGOT") ~= nil, "msg=" .. poof)
  local learned = ""
  for _ = 1, 12 do
    clearMsg()
    F.press("A", 2); F.idle(60)
    learned = message()
    if learned:find("LEARNED") ~= nil then break end
  end
  local m0 = decode(0)
  F.shot("forget_learned")
  F.L("    slot 0 after the forget: " .. describe(m0))
  F.check("the learn message names the taught move", learned:find("LEARNED") ~= nil
    and learned:find("TOXIC") ~= nil, "msg=" .. learned)
  -- Which slot the summary's cursor landed on is the player's choice, so assert it
  -- position-independently: exactly one slot changed, it holds the TM's move at base PP, the
  -- other three keep their move and PP, and the forget message named the move that went.
  local changedAt, changes = 0, 0
  for i = 1, 4 do
    if m0.moves[i] ~= before[0].moves[i] then changes = changes + 1; changedAt = i end
  end
  F.check("exactly one move slot changed", changes == 1, describe(m0))
  F.check("the replaced slot holds the taught move",
    changedAt > 0 and m0.moves[changedAt] == MOVE_TOXIC, describe(m0))
  F.check("the taught move arrives at its base PP",
    changedAt > 0 and m0.pp[changedAt] == PP_TOXIC, describe(m0))
  local kept = true
  for i = 1, 4 do
    if i ~= changedAt and (m0.moves[i] ~= before[0].moves[i] or m0.pp[i] ~= before[0].pp[i]) then
      kept = false
    end
  end
  F.check("the three kept moves keep their move and PP", kept, describe(m0))
  local MOVE_NAMES = { [MOVE_TACKLE] = "TACKLE", [MOVE_GROWL] = "GROWL",
                       [MOVE_VINE_WHIP] = "VINE WHIP", [MOVE_LEECH_SEED] = "LEECH SEED" }
  local gone = MOVE_NAMES[before[0].moves[changedAt]] or "?"
  F.check("the forget message names the move that went", poof:find(gone, 1, true) ~= nil,
    "gone=" .. gone .. " msg=" .. poof)
  F.check("slot 0 still decodes with a valid checksum", m0.sum, describe(m0))
  local _, qty3, used3 = tmSlot(ITEM_TM06)
  F.check("a reusable TM survives a forget-and-learn", qty3 == 1 and used3 == 1,
    string.format("qty=%d used=%d", qty3, used3))
  F.check("leaving the bag after the forget flow", leaveBag("forget"))
  F.check("no crash screen during the forget flow", not F.crashScreen())
end

-- Walk the list cursor `n` rows down from a freshly opened pocket and run the teach, checking
-- the row really is the item we meant (gSpecialVar_ItemId is set when the action menu opens).
local function teachFromRow(row, wantItem, slot, tag)
  for _ = 1, row do F.press("Down", 2); F.idle(14) end
  clearMsg()
  local up = useHoveredTm()
  F.check(tag .. ": the teach Yes/No came up on the item meant for it",
    up and F.r16(S.gSpecialVar_ItemId) == wantItem,
    string.format("item=%d want=%d msg=%s", F.r16(S.gSpecialVar_ItemId), wantItem, message()))
  F.press("A", 2); F.idle(60)
  for _ = 1, slot do F.press("Down", 2); F.idle(14) end
  clearMsg()
  F.press("A", 2); F.idle(70)
end

-- Answer Yes to "should a move be deleted", reach the forget screen, pick row `moveRow`, and
-- page to the end. Returns the poof message and the learn message.
local function doForget(moveRow, tag)
  F.check(tag .. ": the replace Yes/No came up", pageToReplaceYesNo(tag))
  F.press("A", 2); F.idle(60)
  for _ = 1, 40 do if onForgetScreen() then break end; F.press("A", 2); F.idle(20) end
  F.check(tag .. ": the forget-move screen comes up", onForgetScreen())
  for _ = 1, moveRow do F.press("Down", 2); F.idle(16) end
  F.shot(tag .. "_pick")
  -- The summary ignores input while it fades in, so a single A on the move list can vanish.
  -- Press until the screen is actually left, then sample: the pick fades the summary out,
  -- rebuilds the whole bag and only then prints the poof line, which waits on a press.
  F.idle(60)
  clearMsg()
  local poof = ""
  for _ = 1, 120 do
    if onForgetScreen() then F.press("A", 2) end
    F.idle(10)
    local m = message()
    if m:find("FORGOT") ~= nil then poof = m; break end
  end
  F.shot(tag .. "_poof")
  local learned = ""
  for _ = 1, 12 do
    clearMsg()
    F.press("A", 2); F.idle(60)
    learned = message()
    if learned:find("LEARNED") ~= nil then break end
  end
  return poof, learned
end

local function segHm()
  -- An HM is reusable too, and P_CAN_FORGET_HIDDEN_MOVE is TRUE, so an HM move may be replaced.
  -- The pocket sorts by item id, so TM06 is row 0 and HM01 row 1.
  setPocketList(POCKET_TMS, { ITEM_TM06, ITEM_HM01 })
  clearParty()
  createMon(SPECIES_BULBASAUR, 20, { MOVE_TACKLE, MOVE_GROWL, MOVE_VINE_WHIP, MOVE_LEECH_SEED })
  local before = decode(0)
  if not openBag(POCKET_TMS) then F.check("bag opened for the HM case", false); return end

  teachFromRow(1, ITEM_HM01, 0, "hm_teach")
  local poof, learned = doForget(0, "hm_teach")
  local m = decode(0)
  F.shot("hm_learned")
  F.L("    slot 0 after the HM teach: " .. describe(m) .. " poof=" .. poof)
  F.check("an HM teaches into a full moveset like a TM", m.moves[1] == MOVE_CUT, describe(m))
  F.check("the HM move arrives at its base PP", m.pp[1] == PP_CUT, describe(m))
  F.check("the HM's learn message names the move", learned:find("LEARNED") ~= nil
    and learned:find("CUT") ~= nil, "msg=" .. learned)
  F.check("the HM only replaced the chosen move", m.moves[2] == before.moves[2]
    and m.moves[3] == before.moves[3] and m.moves[4] == before.moves[4], describe(m))
  local hmSlot, hmQty, hmUsed = tmSlot(ITEM_HM01)
  F.check("the HM is still in the bag after teaching", hmSlot >= 0 and hmQty == 1 and hmUsed == 2,
    string.format("slot=%d qty=%d used=%d", hmSlot, hmQty, hmUsed))
  F.check("backing out after the HM teach", backToList("hm_teach"))
  F.check("leaving the bag between the HM cases", leaveBag("hm_mid"))

  -- P_CAN_FORGET_HIDDEN_MOVE is TRUE: the TM may replace the HM move itself.
  if not openBag(POCKET_TMS) then F.check("bag reopened for the HM forget case", false); return end
  teachFromRow(0, ITEM_TM06, 0, "hm_forget")
  local poof2, learned2 = doForget(0, "hm_forget")
  local m2 = decode(0)
  F.shot("hm_forgotten")
  F.L("    slot 0 after replacing the HM move: " .. describe(m2) .. " poof=" .. poof2)
  F.check("P_CAN_FORGET_HIDDEN_MOVE TRUE lets an HM move be forgotten",
    poof2:find("FORGOT") ~= nil and poof2:find("CUT") ~= nil, "msg=" .. poof2)
  F.check("the TM replaces the forgotten HM move", m2.moves[1] == MOVE_TOXIC, describe(m2))
  F.check("the replacement arrives at its base PP", m2.pp[1] == PP_TOXIC, describe(m2))
  F.check("the learn message follows the forgotten HM move", learned2:find("TOXIC") ~= nil,
    "msg=" .. learned2)
  F.check("slot 0 still decodes with a valid checksum", m2.sum, describe(m2))
  F.check("leaving the bag after the HM flow", leaveBag("hm"))
  F.check("no crash screen during the HM flow", not F.crashScreen())
end

-- ------------------------------------------------- the pocket's action menu

-- Every TM has importance 1 under I_REUSABLE_TMS and every HM has it outright, so ItemMenu_Give
-- answers "The <item> can't be held." for every single item this pocket can hold. A pocket whose
-- items can never be held must not offer GIVE, the way the Key Items pocket already does not.
local function segGive()
  setPocketList(POCKET_TMS, { ITEM_TM06, ITEM_HM01 })
  clearParty()
  createMon(SPECIES_BULBASAUR, 20, { MOVE_TACKLE })
  if not openBag(POCKET_TMS) then F.check("bag opened for the action-menu cases", false); return end

  for _, c in ipairs({ { row = 0, item = ITEM_TM06, tag = "give_tm" },
                       { row = 1, item = ITEM_HM01, tag = "give_hm" } }) do
    F.check(c.tag .. ": back on the item list", backToList(c.tag))
    for _ = 1, c.row do F.press("Down", 2); F.idle(14) end
    clearMsg()
    F.press("A", 2); F.idle(50)   -- open the action menu
    F.check(c.tag .. ": the action menu opened on the intended item",
      F.r16(S.gSpecialVar_ItemId) == c.item,
      string.format("item=%d want=%d", F.r16(S.gSpecialVar_ItemId), c.item))
    F.shot(c.tag .. "_menu")
    F.press("Right", 2); F.idle(20)
    clearMsg()
    F.press("A", 2); F.idle(70)
    local m = message()
    F.shot(c.tag)
    F.L("    " .. c.tag .. ": " .. m)
    F.check(c.tag .. ": no action-menu row answers that the item cannot be held",
      m:find("CAN T BE HELD") == nil, "msg=" .. m)
    -- A refusal parks on HandleErrorMessage and a Use parks on the teach prompt; either way the
    -- item list is only back once the message has been answered, so press A before backing out.
    for _ = 1, 8 do
      if onItemList() then break end
      F.press("A", 2); F.idle(30)
    end
  end
  F.check("back on the item list after the action-menu cases", backToList("give"))
  F.check("leaving the bag after the action-menu cases", leaveBag("give"))
  F.check("no crash screen during the action-menu cases", not F.crashScreen())
end

-- ------------------------------------------------- field moves after an HM teach

local function openParty()
  -- The field reads Start only from a standing player with controls unlocked, so an on-arrival
  -- scene (New Bark Town runs one) would swallow it and leave sUsmState stale. Page it out first.
  for _ = 1, 160 do
    if freeOnField() then break end
    F.press("B", 2); F.idle(15)
  end
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_PARTY) then
    F.L(string.format("    no POKeMON icon in the start menu (cb2=%08X)", F.cb2()))
    for _ = 1, 6 do F.press("B", 2); F.idle(20) end
    return false
  end
  F.press("A", 2)
  for _ = 1, 150 do
    if F.taskLive(S.Task_HandleChooseMonInput) then F.idle(40); return true end
    F.idle(2)
  end
  F.L(string.format("    the party menu never took input (cb2=%08X)", F.cb2()))
  for _ = 1, 8 do F.press("B", 2); F.idle(20) end
  return false
end

local function leaveParty(tag)
  for _ = 1, 40 do
    if freeOnField() then return true end
    F.press("B", 2); F.idle(25)
  end
  if not freeOnField() then F.shot(tag .. "_partystuck") end
  return freeOnField()
end

-- Slot 0 knows Cut and nothing else that is a field move, so the selection menu reads
-- SUMMARY, CUT, then whatever else: row 1 is the CUT field move in every case below.
-- The QOL rows for HMs the mon could still LEARN are appended after the known ones.
local CUT_ROW = 1

-- The two refusals CursorCb_FieldMove can print are read differently. The badge refusal hands
-- gText_CantUseUntilNewBadge to DisplayPartyMenuMessage RAW and parks on
-- Task_ReturnToChooseMonAfterText, so nothing lands in gStringVar4. The "nothing to CUT" refusal
-- expands into gStringVar4 first and parks on Task_CancelAfterAorBPress. Read both.
-- Open the party menu, select slot 0, step to `row` and press A. Returns the expanded message,
-- whether the badge refusal ran, and whether the field refusal ran.
local function pickFieldMoveRow(row, tag)
  if not openParty() then
    F.check(tag .. ": the party menu opened", false)
    leaveParty(tag)
    return "", false, false
  end
  F.press("A", 2); F.idle(60)
  F.check(tag .. ": the party selection menu is live", F.taskLive(S.Task_HandleSelectionMenuInput),
    string.format("cb2=%08X", F.cb2()))
  for _ = 1, row do F.press("Down", 2); F.idle(14) end
  clearMsg()
  F.press("A", 2); F.idle(80)
  local m = message()
  local gated = F.taskLive(S.Task_ReturnToChooseMonAfterText)
  local cancelled = F.taskLive(S.Task_CancelAfterAorBPress)
  F.shot(tag)
  F.L(string.format("    %s: gated=%s cancel=%s msg=%s", tag, tostring(gated), tostring(cancelled), m))
  leaveParty(tag)
  return m, gated, cancelled
end

local function clearAllBadges()
  for _, base in pairs(BADGE) do
    for i = 0, 7 do clearFlag(base + i) end
  end
end

local function warpToRegion(name)
  local m = REGION_MAP[name]
  return F.warpTo(m[3][1], m[3][2], m[3][3], m[4][1], m[4][2], m[4][3], 0, 0, 0, m[1], m[2], name)
end

local function segFieldMove()
  -- Each region gates Cut behind its OWN badge bank, at its own index. Badges are only ever
  -- ADDED below, so each case also proves the previous region's badge does not carry over.
  setPocketList(POCKET_TMS, { ITEM_HM01 })
  clearParty()
  createMon(SPECIES_BULBASAUR, 20, { MOVE_TACKLE, MOVE_GROWL, MOVE_VINE_WHIP })
  clearAllBadges()
  setFlag(FLAG_SYS_POKEMON_GET)

  -- Teach HM01 through the real bag path first: this is the "right after teaching an HM" case.
  if not openBag(POCKET_TMS) then F.check("bag opened to teach the HM", false); return end
  teachFromRow(0, ITEM_HM01, 0, "fm_teach")
  local learned = ""
  for _ = 1, 12 do
    clearMsg(); F.press("A", 2); F.idle(60)
    learned = message()
    if learned:find("LEARNED") ~= nil then break end
  end
  local m = decode(0)
  F.L("    slot 0 after the HM teach: " .. describe(m) .. " msg=" .. learned)
  F.check("the HM went into the free move slot", m.moves[4] == MOVE_CUT, describe(m))
  F.check("the HM move arrives at base PP", m.pp[4] == PP_CUT, describe(m))
  F.check("leaving the bag after the HM teach", leaveBag("fm_teach"))

  local CASES = {
    { tag = "fm_hoenn_nobadge", region = "hoenn", add = nil,                refuse = true },
    { tag = "fm_hoenn_stone",   region = nil,     add = { "hoenn", 0 },     refuse = false },
    { tag = "fm_kanto_nobadge", region = "kanto", add = nil,                refuse = true },
    { tag = "fm_kanto_boulder", region = nil,     add = { "kanto", 0 },     refuse = true },
    { tag = "fm_kanto_cascade", region = nil,     add = { "kanto", 1 },     refuse = false },
    { tag = "fm_johto_nobadge", region = "johto", add = nil,                refuse = true },
    { tag = "fm_johto_zephyr",  region = nil,     add = { "johto", 0 },     refuse = true },
    { tag = "fm_johto_hive",    region = nil,     add = { "johto", 1 },     refuse = false },
  }

  for _, c in ipairs(CASES) do
    if c.region ~= nil and not warpToRegion(c.region) then
      F.check(c.tag .. ": warped to the region", false); return
    end
    if c.add ~= nil then setFlag(BADGE[c.add[1]] + c.add[2]) end
    local msg, gated, cancelled = pickFieldMoveRow(CUT_ROW, c.tag)
    if c.refuse then
      F.check(c.tag .. ": Cut is refused for want of this region's own badge",
        gated and not cancelled and msg == "", string.format("gated=%s msg=%s", tostring(gated), msg))
    else
      F.check(c.tag .. ": this region's own badge unlocks Cut", not gated and cancelled,
        string.format("gated=%s msg=%s", tostring(gated), msg))
      F.check(c.tag .. ": the unlocked Cut reports the field, not a badge",
        msg:find("NOTHING TO CUT") ~= nil, "msg=" .. msg)
    end
    F.check(c.tag .. ": no crash screen", not F.crashScreen())
  end
  F.check("the field is walkable after the field-move cases", freeOnField())
end

local function segMash()
  setPocketList(POCKET_TMS, { ITEM_TM06 })
  local KEYS = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
  for pass = 1, 3 do
    clearParty()
    createMon(SPECIES_BULBASAUR, 20, { MOVE_TACKLE, MOVE_GROWL, MOVE_VINE_WHIP, MOVE_LEECH_SEED })
    local before = decode(0)
    local tag = "mash" .. pass
    seed = seedFor(tag)
    if not openBag(POCKET_TMS) then F.check(tag .. ": the bag opened", false); return end
    useHoveredTm()
    for _ = 1, 160 do
      F.press(KEYS[(rnd() % #KEYS) + 1], 2); F.idle(3)
      if F.crashScreen() then break end
    end
    F.shot(tag .. "_end")
    F.check(tag .. ": no crash screen under a seeded mash of the teach prompts", not F.crashScreen(),
      string.format("seed=%08X", seedFor(tag)))
    F.check(tag .. ": control comes back to the field", leaveBag(tag),
      string.format("cb2=%08X", F.cb2()))
    F.check(tag .. ": the field is walkable", F.ensureFree())
    local m = decode(0)
    F.L(string.format("    %s before=%s", tag, describe(before)))
    F.L(string.format("    %s after =%s", tag, describe(m)))
    F.check(tag .. ": slot 0 still decodes with a valid checksum", m.sum, describe(m))
    local changed = 0
    for i = 1, 4 do if m.moves[i] ~= before.moves[i] then changed = changed + 1 end end
    F.check(tag .. ": at most one move slot changed", changed <= 1, "changed=" .. changed)
    for i = 1, 4 do
      if m.moves[i] ~= before.moves[i] then
        F.check(tag .. ": a changed slot holds the TM's move at base PP",
          m.moves[i] == MOVE_TOXIC and m.pp[i] == PP_TOXIC, describe(m))
      end
    end
    local _, qty, used = tmSlot(ITEM_TM06)
    F.check(tag .. ": the reusable TM is still in the bag", qty == 1 and used == 1,
      string.format("qty=%d used=%d", qty, used))
  end
end

local function segReset()
  setPocketList(POCKET_TMS, { ITEM_TM06 })
  clearParty()
  createMon(SPECIES_BULBASAUR, 20, { MOVE_TACKLE, MOVE_GROWL, MOVE_VINE_WHIP, MOVE_LEECH_SEED })
  -- Save, so Continue has something to load (SaveResetStress.lua's drive).
  F.w16(S.gSaveAttemptStatus, SAVE_SENTINEL)
  F.press("Start", 2); F.idle(60)
  local savedOk = false
  if F.selectStartIcon(USM_ICO_SAVE) then
    for i = 1, 3000 do
      if F.r16(S.gSaveAttemptStatus) ~= SAVE_SENTINEL then
        F.idle(30)
        for _ = 1, 6 do F.press("B", 2); F.idle(20) end
        savedOk = F.r16(S.gSaveAttemptStatus) == 1
        break
      end
      if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
      emu.frameadvance()
    end
  end
  F.check("setup: the game saved before the reset case", savedOk)
  if not savedOk then return end
  local saved = decode(0)

  if not openBag(POCKET_TMS) then F.check("bag opened for the reset case", false); return end
  teachTo(0, "reset")
  F.press("A", 2); F.idle(60)                     -- Yes to replace
  for _ = 1, 40 do if onForgetScreen() then break end; F.press("A", 2); F.idle(20) end
  F.check("the forget screen came up before the soft reset", onForgetScreen())
  -- A+B+Start+Select soft reset.
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  F.idle(120)
  local booted = F.boot(HUB)
  F.check("Continue works after a soft reset on the forget-move screen", booted)
  if not booted then return end
  instantText()
  local m = decode(0)
  F.L("    saved  : " .. describe(saved))
  F.L("    loaded : " .. describe(m))
  F.check("the loaded party matches the save, not the abandoned teach",
    m.species == saved.species and sameMoves(m, saved), describe(m))
  F.check("the loaded party slot decodes with a valid checksum", m.sum, describe(m))
  F.check("the field is walkable after the reset", F.ensureFree())
  F.check("no crash screen around the soft reset", not F.crashScreen())
end

local SEGMENTS = {
  { tag = "pocket", fn = segPocketScroll, party = true },
  { tag = "teach", fn = segTeachMatrix, party = true },
  { tag = "forget", fn = segForget, party = true },
  { tag = "hm", fn = segHm, party = false },
  { tag = "give", fn = segGive, party = false },
  { tag = "mash", fn = segMash, party = false },
  { tag = "reset", fn = segReset, party = false },
  -- last: it warps out of the hub, which the segments above boot into.
  { tag = "field", fn = segFieldMove, party = false },
}

F.run(function()
  if not F.boot(HUB) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  if not buildParty() then F.check("setup: the debug party has six members", false); F.finish(); return end

  for _, seg in ipairs(SEGMENTS) do
    if want(seg.tag) then
      F.L("== segment " .. seg.tag)
      if seg.party and F.r8(S.gPartiesCount) ~= 6 then buildParty() end
      if not freeOnField() then leaveBag(seg.tag) end
      seg.fn()
    end
  end
  F.check("no crash screen during the run", not F.crashScreen())
  F.finish()
end)
