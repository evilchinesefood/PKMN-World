-- There is no BERRY POUCH in this game. FRLG kept Berries in a separate key item (its own
-- ITEM_BERRY_POUCH screen, berry_pouch.c), and this port dropped it: nothing in the tree gives
-- ITEM_BERRY_POUCH, its fieldUseFunc is ItemUseOutOfBattle_CannotUse, and Berries live in the
-- BAG's BERRIES POCKET like Emerald's -- which is what the hack's own berry-tree scripts call it
-- ("The BAG's BERRIES POCKET is full.", data/scripts/berry_tree.inc). Two ported FRLG scripts were
-- left naming the dropped pouch at the player. One of them is live: rescue LOSTELLE in the Berry
-- Forest with no room for her IAPAPA BERRY and she says "Your BERRY POUCH is full.", about a
-- container no save can hold. (The other, CeruleanCity_House4's Wonder News man, is dead code --
-- WonderNews_GetRewardInfo returns NEWS_REWARD_NONE unconditionally, so his script can only ever
-- reach the "no news" line and never a giveitem.)
--
-- Same class as #1131 (the Viridian old man's TEACHY TV). No suite had read what LOSTELLE says,
-- and no suite covers the BERRY POUCH at all.
--
-- The suite plays her rescue twice on one fresh save, by real input both times, walking the
-- 145-step forest path to her and fighting the HYPNO her script starts:
--   A. Berries pocket filled to all 46 slots with distinct Berries other than IAPAPA, so the
--      script's own `giveitem ITEM_IAPAPA_BERRY` fails and takes the no-room arm. No field message
--      may name a BERRY POUCH, and the bag must not have gained an IAPAPA BERRY.
--   B. The control: the hide and rescued flags cleared and the pocket emptied, the same walk and
--      the same talk, and this time the IAPAPA BERRY must actually arrive. That proves segment A
--      read the full-pocket arm and not some other branch, and that the fix does not touch the
--      give path.
-- Pocket state is set up in RAM; the thing under test is what the game's own AddBagItem decides
-- and what its own msgbox then prints, both read from the live ROM.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/BerryForestPouchGone.lua <rom> --out <dir>
--      [--env PW_BFP_SEED=<n>] --timeout 1800

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BerryForestPouchGone")

local HUB_GROUP = 100
local BERRY_FOREST = { 35, 109 }
local BOND_BRIDGE = { 37, 48 }
local FLAG_HIDE_LOSTELLE_IN_BERRY_FOREST = 0xA40 + 0x7A
local FLAG_RESCUED_LOSTELLE = 0xA40 + 0x2A3
local VAR_REPEL_STEP_COUNT = 0x4021
local ITEM_IAPAPA_BERRY, ITEM_BERRY_POUCH = 528, 716
local FIRST_BERRY, LAST_FILLER = 514, 560
local POCKET_BERRIES = 3
local SPECIES_MEWTWO, MOVE_PSYCHIC = 150, 94
local CONTEXT_RUNNING = 0
local seed = tonumber(os.getenv("PW_BFP_SEED") or "") or 52846

-- The on-foot path from Berry Forest warp 0 (43,41) to the tile below LOSTELLE (4,8), computed
-- from the layout's own collision and elevation with ValidateReachability's rules, with the map's
-- eleven cuttable trees and three item balls treated as the obstacles they are (see
-- pw-s18/scratch/comms2/path.py). Turn points only: F.leg walks the straight stretches.
local TO_LOSTELLE = {
  { 43, 37 }, { 35, 37 }, { 35, 21 }, { 36, 21 }, { 36, 19 }, { 41, 19 }, { 41, 25 }, { 42, 25 },
  { 42, 29 }, { 41, 29 }, { 41, 33 }, { 45, 33 }, { 45, 29 }, { 47, 29 }, { 47, 5 }, { 26, 5 },
  { 26, 7 }, { 23, 7 }, { 23, 12 }, { 20, 12 }, { 20, 17 }, { 19, 17 }, { 19, 18 }, { 10, 18 },
  { 10, 23 }, { 22, 23 }, { 22, 29 }, { 8, 29 }, { 8, 28 }, { 6, 28 }, { 6, 27 }, { 5, 27 },
  { 5, 9 }, { 4, 9 },
}

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function setVar(id, v) F.w16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2, v) end
local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function warp(m, w, tag)
  local gh, gt, go = d(m[1]); local mh, mt, mo = d(m[2]); local wh, wt, wo = d(w)
  return F.warpTo(gh, gt, go, mh, mt, mo, wh, wt, wo, m[1], m[2], tag)
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end

-- ---------------------------------------------------------------------------
-- What the box says. ShowFieldMessage expands the script's string into
-- gStringVar4 (field_message_box.c). Charmap: 'A' = 0xBB, 'a' = 0xD5,
-- '0' = 0xA1, ' ' = 0x00, 0xFF = EOS (charmap.txt).
-- ---------------------------------------------------------------------------
local function decodeStr(addr, maxLen)
  local out = {}
  for i = 0, (maxLen or 400) - 1 do
    local b = F.r8(addr + i)
    if b == 0xFF then break end
    local c
    if b == 0x00 then c = " "
    elseif b >= 0xA1 and b <= 0xAA then c = string.char(48 + b - 0xA1)
    elseif b == 0xAB then c = "!"
    elseif b == 0xAC then c = "?"
    elseif b == 0xAD then c = "."
    elseif b == 0xB8 then c = ","
    elseif b == 0xBA then c = "'"
    elseif b >= 0xBB and b <= 0xD4 then c = string.char(65 + b - 0xBB)
    elseif b >= 0xD5 and b <= 0xEE then c = string.char(97 + b - 0xD5)
    elseif b == 0xFA or b == 0xFB or b == 0xFE then c = " / "
    else c = "~" end
    out[#out + 1] = c
  end
  return table.concat(out)
end

local seen, seenOrder = {}, {}
local function sampleText()
  if F.r8(S.gStringVar4) == 0xFF then return end
  local s = decodeStr(S.gStringVar4)
  if #s > 0 and not seen[s] then seen[s] = true; seenOrder[#seenOrder + 1] = s end
end
local function poisonText() F.w8(S.gStringVar4, 0xFF) end
local function sawPhrase(p)
  for _, s in ipairs(seenOrder) do if s:find(p, 1, true) then return true end end
  return false
end
local function namesPouch()
  local hits = {}
  for _, s in ipairs(seenOrder) do
    if s:find("POUCH") or s:find("Pouch") or s:find("pouch") then hits[#hits + 1] = s end
  end
  return hits
end

local rng = seed
local function rand(n) rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF; return rng % n end
local MASH = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }

-- ---------------------------------------------------------------------------
-- The berries pocket, read and written where the game keeps it. An ItemSlot is
-- {u16 id, u16 quantity} and only the QUANTITY is XORed against
-- SaveBlock2.encryptionKey (BagPocket_GetSlotDataGeneric, src/item.c).
-- ---------------------------------------------------------------------------
local function pocket(p)
  local ptr = F.r32(S.gBagPockets + p * S.BagPocket.stride)
  local cap = F.r16(S.gBagPockets + p * S.BagPocket.stride + S.BagPocket.count) & 0x3FF
  if ptr < 0x02000000 or ptr >= 0x02040000 then return nil, 0 end
  return ptr, cap
end
local function berriesHeld()
  local ptr, cap = pocket(POCKET_BERRIES)
  local ids, used = {}, 0
  for s = 0, cap - 1 do
    local id = F.r16(ptr + s * 4)
    ids[#ids + 1] = id
    if id ~= 0 then used = used + 1 end
  end
  return used, cap, ids
end
local function hasBerry(id)
  local _, _, ids = berriesHeld()
  for _, v in ipairs(ids) do if v == id then return true end end
  return false
end
local function setBerries(fill)
  local ptr, cap = pocket(POCKET_BERRIES)
  local key = F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF
  local id = FIRST_BERRY
  for s = 0, cap - 1 do
    if fill then
      if id == ITEM_IAPAPA_BERRY then id = id + 1 end
      F.w16(ptr + s * 4, id)
      F.w16(ptr + s * 4 + 2, 1 ~ key)
      id = id + 1
    else
      F.w16(ptr + s * 4, 0)
      F.w16(ptr + s * 4 + 2, 0 ~ key)
    end
  end
  return cap, id - 1
end

-- ---------------------------------------------------------------------------
-- Play LOSTELLE's rescue: one A press beside her, then page every box and win
-- the HYPNO her script starts. A pure-A driver in the battle (no directional
-- presses, move cursor pinned to slot 0); B pages the field boxes, because an A
-- press while still facing her re-opens the script's first box instead of
-- reaching the next one.
-- ---------------------------------------------------------------------------
local function playRescue(tag, mash, frameBudget)
  F.face("Up")
  poisonText()
  F.press("A", 2)
  local boxShot, sawBattle, i, used = false, false, 0, 0
  while used < (frameBudget or 60000) do
    i = i + 1
    sampleText()
    if F.reportCrash(tag .. "_" .. i) then return false, sawBattle end
    if inBattle() then
      sawBattle = true
      F.w8(S.gMoveSelectionCursor, 0)              -- pure A: no directional press ever drifts the menu
      if i % 12 == 0 then F.press("A", 2); used = used + 4 else F.idle(1); used = used + 1 end
    elseif F.ow() then
      if not boxShot and F.r8(S.gStringVar4) ~= 0xFF then
        F.idle(100); F.shot(tag .. "_box"); boxShot = true; used = used + 100
      end
      if sawBattle and hasControl() and F.r8(S.gStringVar4) == 0xFF then break end
      if mash then
        local n = 1 + rand(3); local w = 4 + rand(14)
        F.press(MASH[rand(#MASH) + 1], n); F.idle(w); used = used + n + w + 2
      else
        F.press("B", 2); F.idle(18); used = used + 22
      end
      if i % 9 == 0 then poisonText() end
    else
      if i % 20 == 0 then F.press("A", 2); used = used + 4 else F.idle(1); used = used + 1 end
    end
  end
  for _ = 1, 80 do
    if hasControl() then break end
    sampleText(); F.press("B", 2); F.idle(16)
  end
  return hasControl(), sawBattle
end

local function walkToLostelle(tag)
  for i, p in ipairs(TO_LOSTELLE) do
    setVar(VAR_REPEL_STEP_COUNT, 250)       -- re-armed per leg: the walk is longer than one Repel
    if not F.leg(p[1], p[2]) then
      F.L(string.format("  WALK %s stuck at wp%d (%d,%d), player %s", tag, i, p[1], p[2], where()))
      F.shot(tag .. "_stuck")
      return false
    end
  end
  return true
end

-- Give the lead a Lv100 Mewtwo through the debug menu, then make move 1 Psychic so the pure-A
-- driver ends the HYPNO in one turn. Taken from PokedexAreaAfterBattle.lua.
local SUB1 = { [0] = 1, 1, 2, 3, 2, 3, 0, 0, 0, 0, 0, 0, 2, 3, 1, 1, 3, 2, 2, 3, 1, 1, 3, 2 }
local function setMove1(move)
  local mon = S.gParties
  local key = F.r32(mon) ~ F.r32(mon + 4)
  local function x() for i = 0, 11 do local a = mon + 32 + i * 4; F.w32(a, F.r32(a) ~ key) end end
  x()
  local sub = mon + 32 + SUB1[F.r32(mon) % 24] * 12
  F.w16(sub, (F.r16(sub) & 0xF800) | move)
  F.w8(sub + 8, (F.r8(sub + 8) & 0x80) | 10)
  local sum = 0
  for i = 0, 11 do local w = F.r32(mon + 32 + i * 4); sum = (sum + w + (w >> 16)) & 0xFFFFFFFF end
  F.w16(mon + 28, sum & 0xFFFF)
  x()
end
local function spinDigits(n) n = n - 1; return n // 100, (n // 10) % 10, n % 10 end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.L("  seed=" .. seed)

  for off = 0, 6 * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
  F.dbg(); F.idle(30); F.bOut(4)
  F.dbg(); F.sel(3); F.sel(1); F.idle(20); F.spin(spinDigits(SPECIES_MEWTWO)); F.idle(20)
  F.spin(9, 9, 9); F.idle(60); F.bOut(4)
  F.check("setup: a Lv100 Mewtwo leads", F.r8(S.gPartiesCount) == 1 and F.r8(S.gParties + S.Pokemon.level) == 100,
    "count=" .. F.r8(S.gPartiesCount) .. " level=" .. F.r8(S.gParties + S.Pokemon.level))
  setMove1(MOVE_PSYCHIC)

  -- ---------------------------------------------------------------------
  -- A. No room for her Berry.
  -- ---------------------------------------------------------------------
  F.check("A: warped into the Berry Forest", warp(BERRY_FOREST, 0, "forestA"), where())
  F.dismiss(20)
  local cap, lastId = setBerries(true)
  local used, _, _ = berriesHeld()
  F.check("A: every Berries slot is taken by a Berry that is not an IAPAPA",
    used == cap and cap == 46 and not hasBerry(ITEM_IAPAPA_BERRY),
    string.format("used=%d cap=%d lastId=%d iapapa=%s", used, cap, lastId, tostring(hasBerry(ITEM_IAPAPA_BERRY))))
  F.check("A: LOSTELLE is still to be rescued", F.r8(F.sb1() + S.SaveBlock1.flags + (FLAG_RESCUED_LOSTELLE // 8))
    & (1 << (FLAG_RESCUED_LOSTELLE % 8)) == 0, "flag")
  F.check("A: walked the forest to LOSTELLE", walkToLostelle("A"), where())
  F.shot("A_beside_lostelle")
  local okA, battleA = playRescue("A_full", false, 60000)
  F.shot("A_after_rescue")
  F.check("A: the HYPNO her script starts was fought and won", battleA and F.outcome() == 1, "outcome=" .. F.outcome())
  F.check("A: control returned after the rescue", okA, where())
  F.check("A: the field is walkable after the rescue", F.ensureFree(), where())
  F.check("A: no IAPAPA BERRY was squeezed into a full pocket", not hasBerry(ITEM_IAPAPA_BERRY),
    "iapapa=" .. tostring(hasBerry(ITEM_IAPAPA_BERRY)))
  local boxesA = #seenOrder
  F.check("A: the reader captured LOSTELLE's own lines and the no-room line",
    sawPhrase("LOSTELLE") and sawPhrase("is full"), "boxes=" .. boxesA)

  -- ---------------------------------------------------------------------
  -- B. The control: room in the pocket, the same walk, the same talk.
  -- ---------------------------------------------------------------------
  flag(FLAG_RESCUED_LOSTELLE, false)
  flag(FLAG_HIDE_LOSTELLE_IN_BERRY_FOREST, false)
  setBerries(false)
  F.check("B: the Berries pocket is empty again", select(1, berriesHeld()) == 0, "used=" .. select(1, berriesHeld()))
  F.check("B: stepped onto Bond Bridge", warp(BOND_BRIDGE, 0, "bridgeB"), where())
  F.check("B: back in the Berry Forest", warp(BERRY_FOREST, 0, "forestB"), where())
  F.dismiss(20)
  F.check("B: walked the forest to LOSTELLE again", walkToLostelle("B"), where())
  local okB, battleB = playRescue("B_room", true, 90000)
  F.shot("B_after_rescue")
  F.check("B: the HYPNO was fought and won again", battleB and F.outcome() == 1, "outcome=" .. F.outcome())
  F.check("B: control returned after the mashed rescue", okB, where())
  F.check("B: the field is walkable after the mashed rescue", F.ensureFree(), where())
  F.check("B: with room in the pocket the IAPAPA BERRY arrives", hasBerry(ITEM_IAPAPA_BERRY),
    "used=" .. select(1, berriesHeld()))

  -- ---------------------------------------------------------------------
  -- The verdict.
  -- ---------------------------------------------------------------------
  for i, s in ipairs(seenOrder) do F.L(string.format("  box %2d: %s", i, s)) end
  local hits = namesPouch()
  F.check("no field message names a BERRY POUCH", #hits == 0, hits[1] or ("boxes=" .. #seenOrder))
  -- The scene's own "Obtained ... put away in the BERRIES POCKET" line also contains the right
  -- words, so name the refusal box itself rather than any box.
  local noRoom
  for _, s in ipairs(seenOrder) do if s:find("is full", 1, true) then noRoom = s; break end end
  F.check("the no-room line names the container the bag really has",
    noRoom ~= nil and noRoom:find("BERRIES POCKET", 1, true) ~= nil, noRoom or "no refusal box")
  F.check("the bag holds no BERRY POUCH", not (F.keyItemSlot(ITEM_BERRY_POUCH) >= 0),
    "slot=" .. F.keyItemSlot(ITEM_BERRY_POUCH))
  F.finish()
end)
