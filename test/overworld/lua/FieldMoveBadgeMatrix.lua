-- The per-region badge gate on every HM field move, played from the party menu.
--
-- src/field_move.c holds one table, sFieldMoveBadges[region][fieldMove], and every field move
-- asks HasFieldMoveBadge(GetActiveRegion(), move) before it does anything. The active region is
-- the persisted campaign region (SaveBlock2.currentRegion, mirrored in gCurrentRegion), and every
-- cross-region entry goes through SetCurrentRegion or ResyncCurrentRegionFromMap, so a player
-- standing in Kanto is measured against KANTO's eight badges, never Hoenn's. This suite plays
-- that table cell by cell, in the region the case names:
--
--   iso    the other two regions fully badged and this one empty: every HM is still refused, so
--          no region's badges carry into another's gate.
--   edge   the exact boundary of each HM's own index: badges 0..idx-1 refuse, one more allows.
--          The indexes are the ones the source games' own text gives (FireRed for Kanto, Emerald
--          for Hoenn, pokemonHnS for Johto), not the ones the table happens to hold.
--   cfg    ROCK CLIMB and DEFOG. OW_ROCK_CLIMB_FIELD_MOVE and OW_DEFOG_FIELD_MOVE are both FALSE,
--          so these two are switched off at compile time and no badge can ever unlock them. With
--          all eight badges the refusal must not blame a missing badge.
--   flash  FLASH in the region's own Flash-dark cave: refused one badge short, and with the badge
--          it really lights the cave (FLAG_SYS_USE_FLASH).
--
-- The party menu's two refusals read differently, as TmHmTeachStress found: the badge refusal
-- hands gText_CantUseUntilNewBadge to DisplayPartyMenuMessage RAW and parks on
-- Task_ReturnToChooseMonAfterText, so nothing reaches gStringVar4, while a field refusal
-- ("NOTHING TO CUT") expands into gStringVar4 and parks on Task_CancelAfterAorBPress. SURF and
-- FLASH are a third shape: their own refusals are also raw, so they park on
-- Task_CancelAfterAorBPress with an empty gStringVar4. The task is therefore the oracle for
-- "was this a badge refusal", and gStringVar4 for which field refusal printed.
--
-- Every case runs inside that region's Flash-dark cave: the badge test happens before
-- SetUpFieldMove, so the cave is a place where exactly one of the ten moves can succeed and the
-- other nine print their own refusal, which keeps each cell to one party-menu round trip.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/FieldMoveBadgeMatrix.lua <rom>
-- Cases: FieldMoveBadgeMatrix (Hoenn), ...Kanto, ...Johto play the party menu;
-- FieldMoveBadgeMatrixFacing, ...FacingKanto, ...FacingJohto play A on the field targets per
-- campaign; FieldMoveBadgeMatrixMash mashes through each use. PW_FMBM_ONLY=<text>[,<text>] runs
-- matching segments or sites.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local REGION = PW_FMBM_REGION or "hoenn"
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "FieldMoveBadgeMatrix")

local HUB = 100
local ONLY = os.getenv("PW_FMBM_ONLY")
local MON = S.Pokemon.size
local USM_ICO_PARTY = 1
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local SPECIES_MEW = 151

local MOVE = {
  cut = 15, fly = 19, surf = 57, strength = 70, waterfall = 127, flash = 148,
  rocksmash = 249, dive = 291, rockclimb = 431, defog = 432,
}

-- Badge flags per region bank (include/constants/region_flags.h, src/event_data.c GetBadgeFlag).
local BADGE = { hoenn = 0x94F, kanto = 0xA4B, johto = 0x63F8 }
local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_SYS_USE_FLASH = 0x948 + 0x28
local REGION_ID = { kanto = 1, johto = 2, hoenn = 3 }

-- The badge index (0..7 in that region's gym order) each HM waits for, from each region's own
-- source game: Kanto = FireRed (Flash/Boulder, Cut/Cascade, Fly/Thunder, Strength/Rainbow,
-- Surf/Soul, Rock Smash/Marsh, Waterfall/Volcano), Hoenn = Emerald (Cut/Stone, Flash/Knuckle,
-- Rock Smash/Dynamo, Strength/Heat, Surf/Balance, Fly/Feather, Dive/Mind, Waterfall/Rain),
-- Johto = pokemonHnS (Flash and Rock Smash/Zephyr, Cut/Hive, Strength/Plain, Surf/Fog, Fly/Storm,
-- Waterfall/Rising). Johto and Kanto have no Dive site; the gate still has to answer.
local GATE = {
  hoenn = { cut = 0, flash = 1, rocksmash = 2, strength = 3, surf = 4, fly = 5, dive = 6, waterfall = 7 },
  kanto = { flash = 0, cut = 1, fly = 2, strength = 3, surf = 4, rocksmash = 5, dive = 6, waterfall = 6 },
  johto = { flash = 0, rocksmash = 0, cut = 1, strength = 2, surf = 3, fly = 4, dive = 6, waterfall = 7 },
}

-- The region's own Flash-dark cave (data/maps/*/map.json "requires_flash"), and its warp 0.
local CAVE = {
  hoenn = { g = 24, m = 8, name = "Granite Cave B1F" },
  kanto = { g = 35, m = 81, name = "Rock Tunnel 1F" },
  johto = { g = 94, m = 16, name = "Dark Cave (south)" },
}

local function want(tag)
  if not ONLY then return true end
  for part in ONLY:gmatch("[^,]+") do if tag:find(part, 1, true) then return true end end
  return false
end

-- ---------------------------------------------------------------- state readers

local function freeOnField()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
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
local function clearMsg() F.w8(S.gStringVar4, 0xFF) end
-- Hoenn's and Kanto's banks are ordinary SaveBlock1 flags; Johto's live in SaveBlock3.
local function flagOn(n)
  local a
  if n >= 0x6000 then a = F.sb3() + S.SaveBlock3.johtoFlags + (n - 0x6000) // 8
  else a = F.sb1() + S.SaveBlock1.flags + n // 8 end
  return (F.r8(a) & (1 << (n % 8))) ~= 0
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

-- createmon side=player slot=PARTY_SIZE (first free), all four move bits set so a MOVE_NONE slot
-- ends the loop instead of being filled from the level-up learnset.
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for i = 1, 4 do le16(b, (moves and moves[i]) or 0) end
  b[#b + 1] = 0x02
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

-- Exactly `n` badges of `region`, nothing in the other two unless `keepOthers`.
local function setBadges(region, n, keepOthers)
  for name, base in pairs(BADGE) do
    if name == region then
      for i = 0, 7 do if i < n then setFlag(base + i) else clearFlag(base + i) end end
    elseif not keepOthers then
      for i = 0, 7 do clearFlag(base + i) end
    end
  end
end
local function fillOtherRegions(region)
  for name, base in pairs(BADGE) do
    if name ~= region then for i = 0, 7 do setFlag(base + i) end end
  end
end

-- ---------------------------------------------------------------- party menu

-- F.selectStartIcon steps Left and Right up to a dozen times each. If a Start press is ever
-- swallowed those land on the player instead, and a step inside a cave is a wild encounter that
-- eats the rest of the run. A standing Repel blocks every encounter weaker than the Lv50 lead, so
-- re-arm it before each cell rather than hunting the swallowed press.
local VAR_REPEL_STEP_COUNT = 0x4021
local function repel()
  F.w16(F.sb1() + S.SaveBlock1.vars + (VAR_REPEL_STEP_COUNT - 0x4000) * 2, 250)
end

-- Last resort if one lands anyway: RUN is the bottom-right of the battle menu.
local function fleeBattle(tag)
  if F.battlers() == 0 then return true end
  F.L("    " .. tag .. ": a wild battle started, running")
  for _ = 1, 60 do
    if F.battlers() == 0 and F.ow() then break end
    F.press("Down", 2); F.idle(10); F.press("Right", 2); F.idle(10); F.press("A", 2); F.idle(40)
  end
  F.idle(60)
  return F.battlers() == 0
end

local function openParty()
  fleeBattle("openParty")
  repel()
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

-- Slot 0 knows four field moves and nothing else, which fills the action buffer (SUMMARY + 4),
-- so the QOL_FIELD_MOVES_NO_TEACH rows for HMs it could still learn are never appended and
-- row N is move slot N for every case below.
--
-- Returns gStringVar4, whether the badge refusal ran, whether a field refusal ran, and whether
-- the party menu closed (a field move that actually started).
local function pickRow(row, tag, shotRows)
  if not openParty() then
    F.check(tag .. ": the party menu opened", false)
    leaveParty(tag)
    return "", false, false, false
  end
  F.press("A", 2); F.idle(60)
  F.check(tag .. ": the party selection menu is live", F.taskLive(S.Task_HandleSelectionMenuInput),
    string.format("cb2=%08X", F.cb2()))
  for _ = 1, row do F.press("Down", 2); F.idle(14) end
  if shotRows then F.shot(tag .. "_rows") end
  clearMsg()
  F.press("A", 2); F.idle(90)
  local msg = message()
  local gated = F.taskLive(S.Task_ReturnToChooseMonAfterText)
  local refused = F.taskLive(S.Task_CancelAfterAorBPress)
  local left = freeOnField()
  F.shot(tag)
  F.L(string.format("    %s: badge=%s refusal=%s field=%s msg=%s", tag, tostring(gated),
    tostring(refused), tostring(left), msg))
  if F.reportCrash(tag) then return msg, gated, refused, left end
  leaveParty(tag)
  return msg, gated, refused, left
end

local function d3(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function goCave()
  local c = CAVE[REGION]
  local gh, gt, go = d3(c.g)
  local mh, mt, mo = d3(c.m)
  local ok = F.warpTo(gh, gt, go, mh, mt, mo, 0, 0, 0, c.g, c.m, REGION .. "cave")
  F.idle(40)
  instantText()
  repel()
  return ok
end

-- ---------------------------------------------------------------- segments

local SETS = {
  a = { MOVE.cut, MOVE.flash, MOVE.rocksmash, MOVE.strength },
  b = { MOVE.surf, MOVE.fly, MOVE.dive, MOVE.waterfall },
  c = { MOVE.rockclimb, MOVE.defog, MOVE.cut, MOVE.surf },
}
local ROW = {
  a = { cut = 1, flash = 2, rocksmash = 3, strength = 4 },
  b = { surf = 1, fly = 2, dive = 3, waterfall = 4 },
  c = { rockclimb = 1, defog = 2, cut = 3, surf = 4 },
}

local function giveSet(key)
  clearParty()
  createMon(SPECIES_MEW, 50, SETS[key])
  setFlag(FLAG_SYS_POKEMON_GET)
  return F.r8(S.gPartiesCount) == 1
end

-- The nine moves the party-menu matrix walks, in the order each set holds them.
local ORDER = {
  a = { "cut", "flash", "rocksmash", "strength" },
  b = { "surf", "fly", "dive", "waterfall" },
}

local function segIso()
  -- Every other region's badge, none of this one's: no HM may open.
  for _, key in ipairs({ "a", "b" }) do
    F.check("iso: slot 0 holds set " .. key, giveSet(key), "count " .. F.r8(S.gPartiesCount))
    setBadges(REGION, 0)
    fillOtherRegions(REGION)
    clearFlag(FLAG_SYS_USE_FLASH)
    for _, move in ipairs(ORDER[key]) do
      local tag = "iso_" .. move
      local msg, gated, refused, left = pickRow(ROW[key][move], tag)
      F.check(string.format("iso: %s is refused in %s with only the other regions' badges", move, REGION),
        gated and not refused and not left and msg == "",
        string.format("badge=%s refusal=%s field=%s msg=%s", tostring(gated), tostring(refused),
          tostring(left), msg))
      if move == "flash" then
        F.check("iso: the cave stays dark when FLASH is refused", not flagOn(FLAG_SYS_USE_FLASH),
          tostring(flagOn(FLAG_SYS_USE_FLASH)))
      end
    end
  end
end

local function segEdge()
  for _, key in ipairs({ "a", "b" }) do
    F.check("edge: slot 0 holds set " .. key, giveSet(key), "count " .. F.r8(S.gPartiesCount))
    for _, move in ipairs(ORDER[key]) do
      local idx = GATE[REGION][move]
      if idx ~= nil then
        clearFlag(FLAG_SYS_USE_FLASH)
        setBadges(REGION, idx)
        local tag = string.format("edge_%s_%d", move, idx)
        local msg, gated, refused, left = pickRow(ROW[key][move], tag)
        F.check(string.format("edge: %s is refused with %d of %s's badges", move, idx, REGION),
          gated and not refused and not left and msg == "",
          string.format("badge=%s refusal=%s field=%s msg=%s", tostring(gated), tostring(refused),
            tostring(left), msg))

        clearFlag(FLAG_SYS_USE_FLASH)
        setBadges(REGION, idx + 1)
        tag = string.format("edge_%s_%d", move, idx + 1)
        msg, gated, refused, left = pickRow(ROW[key][move], tag)
        if move == "flash" then
          -- The one move this cave lets through: it closes the menu and lights the cave.
          F.check(string.format("edge: badge %d of %s lets FLASH light the cave", idx + 1, REGION),
            not gated and flagOn(FLAG_SYS_USE_FLASH),
            string.format("badge=%s flash=%s", tostring(gated), tostring(flagOn(FLAG_SYS_USE_FLASH))))
        else
          F.check(string.format("edge: badge %d of %s opens the %s gate", idx + 1, REGION, move),
            not gated and refused,
            string.format("badge=%s refusal=%s field=%s msg=%s", tostring(gated), tostring(refused),
              tostring(left), msg))
        end
      end
    end
  end
end

local function segCfg()
  -- OW_ROCK_CLIMB_FIELD_MOVE and OW_DEFOG_FIELD_MOVE are FALSE, so these two rows can never be
  -- used. With every badge in the bank the refusal must not name a badge.
  F.check("cfg: slot 0 holds set c", giveSet("c"), "count " .. F.r8(S.gPartiesCount))
  setBadges(REGION, 8)
  fillOtherRegions(REGION)
  for _, move in ipairs({ "rockclimb", "defog" }) do
    local tag = "cfg_" .. move
    local msg, gated, refused, left = pickRow(ROW.c[move], tag, true)
    F.check(string.format("cfg: %s with all 24 badges does not blame a missing badge", move),
      not gated and refused and not left,
      string.format("badge=%s refusal=%s field=%s msg=%s", tostring(gated), tostring(refused),
        tostring(left), msg))
    F.check(string.format("cfg: %s says it cannot be used here", move),
      msg:find("CAN T USE THAT HERE", 1, true) ~= nil, "msg=" .. msg)
  end
end

-- ---------------------------------------------------------------- facing-tile half
--
-- The same table read the other way: A on the obstacle in front of the player runs the map's
-- own object script (EventScript_CutTree, EventScript_RockSmash, EventScript_StrengthBoulder),
-- whose `checkfieldmove FIELD_MOVE_x, TRUE` asks IsFieldMoveUnlocked (the tool item, else
-- HasFieldMoveBadge(GetActiveRegion(), x)) and then for a party Pokemon that knows the move or
-- can learn it (QOL_FIELD_MOVES_NO_TEACH). REGION is the CAMPAIGN here; each case stands at one
-- tree, one rock and one boulder in each of the three regions, so a Kanto campaign is also
-- measured standing in Hoenn and in Johto. Play reaches another region's maps only through the
-- hub gate, which sets the campaign, so those cells stage it by hand; the Battle Frontier shore in
-- the water half is the one cross-campaign spot play reaches. Every refusal must print the obstacle's plain
-- description and leave it standing; every offer must print the question; YES must clear a tree
-- or a rock and let the player step on to its tile, and must let the boulder be pushed.

local SPECIES_MAGIKARP = 129
local MOVE_POUND, MOVE_SPLASH = 1, 150
local FLAG_SYS_USE_STRENGTH = 0x948 + 0x29
local TOOL = { cut = 875, rocksmash = 877, strength = 878 }
local OBSTACLE = { cut = "tree", rocksmash = "rock", strength = "boulder" }
local REGIONS = { "hoenn", "kanto", "johto" }
local KINDS = { "cut", "rocksmash", "strength" }

-- One reachable obstacle per region and kind: the map, the warp the suite arrives by, the walk
-- from there, the way to face, the obstacle's tile and, for a boulder, the free tile it is
-- pushed on to.
local SITES = {
  hoenn = {
    cut = { name = "Route 118", g = 0, m = 33, w = 0, path = { { 42, 7 }, { 38, 7 } }, face = "Down", obj = { 38, 8 } },
    rocksmash = { name = "Route 114", g = 0, m = 29, w = 0, path = { { 8, 64 }, { 10, 64 } }, face = "Right", obj = { 11, 64 } },
    strength = { name = "Seafloor Cavern", g = 24, m = 28, w = 0, path = { { 5, 17 }, { 4, 17 }, { 4, 11 } }, face = "Right",
      obj = { 5, 11 }, push = { 6, 11 } },
  },
  kanto = {
    cut = { name = "Route 10", g = 37, m = 28, w = 0, path = { { 8, 20 }, { 9, 20 } }, face = "Right", obj = { 10, 20 } },
    rocksmash = { name = "Rock Tunnel B1F", g = 35, m = 82, w = 0, path = { { 39, 28 }, { 39, 27 } }, face = "Up", obj = { 39, 26 } },
    strength = { name = "Victory Road 2F", g = 35, m = 40, w = 8, path = {}, face = "Left", obj = { 33, 19 }, push = { 32, 19 } },
  },
  johto = {
    cut = { name = "Violet City", g = 75, m = 6, w = 6, path = { { 39, 38 }, { 42, 38 } }, face = "Right", obj = { 43, 38 } },
    rocksmash = { name = "Cianwood City", g = 89, m = 0, w = 0, path = { { 11, 26 } }, face = "Left", obj = { 10, 26 } },
    strength = { name = "Union Cave B1F", g = 82, m = 3, w = 3, path = { { 3, 11 }, { 10, 11 } }, face = "Right",
      obj = { 11, 11 }, push = { 12, 11 } },
  },
}
local DIR_OF = { Down = 1, Up = 2, Left = 3, Right = 4 }

-- The exact texts (data/scripts/field_move_scripts.inc), newlines and page breaks read as spaces.
-- The move in "used" comes from buffermovename, so it is the expansion's own mixed-case move name,
-- as in every other "used" line in this game.
local TEXT = {
  cut = { cant = "This tree looks like it can be CUT down!",
          ask = "This tree looks like it can be CUT down! Would you like to CUT it?",
          used = "%s used Cut!" },
  rocksmash = { cant = "It's a rugged rock, but a POKeMON may be able to smash it.",
                ask = "This rock appears to be breakable. Would you like to use ROCK SMASH?",
                used = "%s used Rock Smash!" },
  strength = { cant = "It's a big boulder, but a POKeMON may be able to push it aside.",
               ask = "It's a big boulder, but a POKeMON may be able to push it aside. Would you like to use STRENGTH?",
               used = "%s used STRENGTH! %s's STRENGTH made it possible to move boulders around!" },
}

local CHARS = { [0x00] = " ", [0x1B] = "e", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xAE] = "-", [0xB0] = "...",
                [0xB4] = "'", [0xB3] = "'", [0xB8] = ",", [0xFE] = " ", [0xFA] = " ", [0xFB] = " " }
local function decode(addr, max)
  local t = {}
  for i = 0, (max or 300) - 1 do
    local b = F.r8(addr + i)
    if b == 0xFF then break end
    if b >= 0xA1 and b <= 0xAA then t[#t + 1] = string.char(48 + b - 0xA1)
    elseif b >= 0xBB and b <= 0xD4 then t[#t + 1] = string.char(65 + b - 0xBB)
    elseif b >= 0xD5 and b <= 0xEE then t[#t + 1] = string.char(97 + b - 0xD5)
    elseif CHARS[b] then t[#t + 1] = CHARS[b]
    else t[#t + 1] = "~" end
  end
  return (table.concat(t):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end
local function leadNick() return decode(S.gParties + 8, 10) end

-- Flags are setup, not the subject: write the badge banks straight into the save blocks.
local function flagAddr(n)
  if n >= 0x6000 then return F.sb3() + S.SaveBlock3.johtoFlags + (n - 0x6000) // 8 end
  return F.sb1() + S.SaveBlock1.flags + n // 8
end
local function putFlag(n, on)
  local a, m = flagAddr(n), 1 << (n % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
-- Badges: `own` is a set of this campaign's badge indexes, `others` fills the other two banks.
local function putBadges(own, others)
  for name, base in pairs(BADGE) do
    for i = 0, 7 do
      if name == REGION then putFlag(base + i, own[i] == true) else putFlag(base + i, others) end
    end
  end
end
local function addItem(id, on)
  local b = { on and 0x44 or 0x45 }; le16(b, id); le16(b, 1); b[#b + 1] = 0x02
  runScript(b)
end
local function setCampaign()
  F.w32(S.gCurrentRegion, REGION_ID[REGION])
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_ID[REGION])
end

local function objectAt(x, y, localId)
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 and F.rs16(b + S.ObjectEvent.x) == x + 7 and F.rs16(b + S.ObjectEvent.y) == y + 7
      and (not localId or F.r8(b + S.ObjectEvent.localId) == localId) then
      return true
    end
  end
  return false
end
local function playerFacing()
  return F.r16(S.gObjectEvents + F.r8(S.gPlayerAvatar + 5) * S.ObjectEvent.stride + S.ObjectEvent.facing) & 0xF
end

-- A on the obstacle, then B through every message box. B never says YES and never talks to the
-- obstacle again; the one YES/NO box is answered with `answer`. A box is pressed through only
-- once its text has stood for 30 frames, so a press can never land on the frame the YES/NO opens.
local function interact(tag, answer)
  clearMsg()
  F.press("A", 2)
  local texts, last, asked, free, stood = {}, nil, false, 0, 0
  for i = 1, 2400 do
    local t = decode(S.gStringVar4)
    if t ~= "" and t ~= last then texts[#texts + 1] = t; last = t; stood = 0 else stood = stood + 1 end
    if F.taskLive(S.Task_HandleYesNoInput) then
      if not asked then
        asked = true
        F.idle(8)
        F.shot(tag .. "_ask")
        F.press(answer == "yes" and "A" or "B", 2)
        stood = 0
      end
    elseif i > 20 and freeOnField() then
      free = free + 1
      if free > 12 then break end
    else
      free = 0
      if stood >= 30 and last ~= nil then F.press("B", 2); stood = 0 end
    end
    if i % 40 == 0 and F.reportCrash(tag) then break end
    F.idle(1)
  end
  F.L(string.format("    %s: asked=%s texts=[%s]", tag, tostring(asked), table.concat(texts, " | ")))
  return texts, asked
end

local party
local function goSite(site, tag)
  -- Arrive with a Pokemon, as a player always does, so the follower is on the map too.
  party("knows")
  local gh, gt, go = d3(site.g)
  local mh, mt, mo = d3(site.m)
  local wh, wt, wo = d3(site.w)
  if not F.warpTo(gh, gt, go, mh, mt, mo, wh, wt, wo, site.g, site.m, tag) then return false end
  F.idle(40)
  setCampaign()
  instantText()
  repel()
  for _, p in ipairs(site.path) do
    if not F.leg(p[1], p[2]) then F.shot(tag .. "_walk"); return false end
  end
  F.face(site.face)
  return true
end

function party(kind)
  clearParty()
  if kind == "nomon" then createMon(SPECIES_MAGIKARP, 50, { MOVE_SPLASH })
  elseif kind == "learn" then createMon(SPECIES_MEW, 50, { MOVE_POUND })
  else createMon(SPECIES_MEW, 50, { MOVE.cut, MOVE.rocksmash, MOVE.strength, MOVE_POUND }) end
  setFlag(FLAG_SYS_POKEMON_GET)
  return F.r8(S.gPartiesCount) == 1
end

-- Each cell: the party, this campaign's badges, the other banks, the tool item, and what the
-- obstacle must say. The order keeps the obstacle standing until the last cell.
local function cells(gate)
  local right, gap, all = { [gate] = true }, {}, {}
  for i = 0, 7 do all[i] = true; if i ~= gate then gap[i] = true end end
  return {
    { id = "nomon_right", party = "nomon", own = right, others = false, tool = false, want = "cant" },
    { id = "nomon_tool", party = "nomon", own = {}, others = false, tool = true, want = "cant" },
    { id = "none", party = "learn", own = {}, others = false, tool = false, want = "cant" },
    { id = "other_only", party = "learn", own = {}, others = true, tool = false, want = "cant" },
    { id = "own_but_gate", party = "learn", own = gap, others = true, tool = false, want = "cant" },
    { id = "tool_only", party = "learn", own = {}, others = false, tool = true, want = "ask" },
    { id = "learn_right", party = "learn", own = right, others = false, tool = false, want = "ask" },
    { id = "knows_right", party = "knows", own = right, others = false, tool = false, want = "use" },
  }
end

local function facingSite(where, kind)
  local site = SITES[where][kind]
  local gate = GATE[REGION][kind]
  local base = string.format("%s@%s %s", REGION, where, kind)
  local tagb = string.format("face_%s_%s", where, kind)
  if not F.check(base .. ": reached the " .. OBSTACLE[kind] .. " at " .. site.name, goSite(site, tagb),
      string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), F.pos())) then
    return
  end
  local px, py = F.pos()
  local obj = site.obj
  F.check(base .. ": the " .. OBSTACLE[kind] .. " stands in front of the player",
    objectAt(obj[1], obj[2]) and playerFacing() == DIR_OF[site.face],
    string.format("player (%d,%d) facing %d, object=%s", px, py, playerFacing(), tostring(objectAt(obj[1], obj[2]))))
  local partyKind
  for _, c in ipairs(cells(gate)) do
    local tag = tagb .. "_" .. c.id
    if c.party ~= partyKind then
      F.check(base .. ": party " .. c.party, party(c.party), "count " .. F.r8(S.gPartiesCount))
      partyKind = c.party
    end
    putBadges(c.own, c.others)
    addItem(TOOL[kind], c.tool)
    putFlag(FLAG_SYS_USE_STRENGTH, false)
    setCampaign()
    repel()
    F.face(site.face)
    local texts, asked = interact(tag, c.want == "use" and "yes" or "no")
    local first = texts[1] or ""
    local name = string.format("%s [%s]", base, c.id)
    if c.want == "cant" then
      F.check(name .. ": only described", first == TEXT[kind].cant and #texts == 1 and not asked,
        string.format("asked=%s texts=%s", tostring(asked), table.concat(texts, " | ")))
      F.check(name .. ": the " .. OBSTACLE[kind] .. " still stands", objectAt(obj[1], obj[2]))
    elseif c.want == "ask" then
      F.check(name .. ": offered, and NO leaves it", first == TEXT[kind].ask and asked and #texts == 1,
        string.format("asked=%s texts=%s", tostring(asked), table.concat(texts, " | ")))
      F.check(name .. ": the " .. OBSTACLE[kind] .. " still stands after NO", objectAt(obj[1], obj[2]))
    else
      local nick = leadNick()
      local used = string.format(TEXT[kind].used, nick, nick)
      F.check(name .. ": offered, and YES uses it", first == TEXT[kind].ask and asked and texts[2] == used,
        string.format("asked=%s texts=%s want=%s", tostring(asked), table.concat(texts, " | "), used))
      if kind == "strength" then
        F.check(name .. ": STRENGTH is on", flagOn(FLAG_SYS_USE_STRENGTH))
        for _ = 1, 24 do joypad.set({ [site.face] = true }); emu.frameadvance() end
        F.idle(60)
        F.check(name .. ": the boulder moved on to the next tile",
          objectAt(site.push[1], site.push[2]) and not objectAt(obj[1], obj[2]),
          string.format("at obj=%s at push=%s", tostring(objectAt(obj[1], obj[2])), tostring(objectAt(site.push[1], site.push[2]))))
      else
        F.check(name .. ": the " .. OBSTACLE[kind] .. " is gone", not objectAt(obj[1], obj[2]))
        -- A follower that used the move has swapped places with the player first, so the
        -- player may now stand a tile further back, behind it.
        F.leg(obj[1], obj[2])
        local x, y = F.pos()
        F.check(name .. ": the player walks on to its tile", x == obj[1] and y == obj[2], string.format("(%d,%d)", x, y))
      end
      F.shot(tag .. "_after")
    end
    F.check(name .. ": control returns", freeOnField(), string.format("cb2=%08X", F.cb2()))
    if F.reportCrash(tag) then return end
  end
  addItem(TOOL[kind], false)
end

-- ---------------------------------------------------------------- water
--
-- Surf, Waterfall and Dive are not object scripts: field_control_avatar.c picks the script from the
-- tile. A at a surfable edge runs EventScript_UseSurf only when Surf is unlocked AND a party
-- Pokemon knows or can learn it; otherwise nothing runs at all, as in Emerald and FireRed. A at a
-- waterfall while surfing north runs EventScript_UseWaterfall when Waterfall is unlocked and
-- EventScript_CannotUseWaterfall when it is not. A on deep water with an underwater map below runs
-- EventScript_UseDive when Dive is unlocked, and nothing when it is not; B underwater runs
-- EventScript_UseDiveUnderwater the same way. Each of those scripts then asks for a Pokemon.

local AVATAR_SURFING, AVATAR_UNDERWATER = 1 << 3, 1 << 4
local MOVE_SURF, MOVE_WATERFALL, MOVE_DIVE = 57, 127, 291
local WATER_TOOL = { surf = 876, waterfall = 879, dive = 880, surface = 880 }
local WATER_GATE = { surf = "surf", waterfall = "waterfall", dive = "dive", surface = "dive" }

-- Shores from FishingAcrossRegions (the Battle Frontier one is a region-agnostic Hoenn map every
-- campaign reaches through the hub), pools below the falls and Route 124's deep water from
-- WaterFieldMoves.
local WATER = {
  surf = {
    hoenn = { name = "Route 104", g = 0, m = 19, x = 24, y = 22, face = "Up" },
    kanto = { name = "Vermilion City", g = 37, m = 5, x = 22, y = 31, face = "Left" },
    johto = { name = "New Bark Town", g = 75, m = 0, x = 24, y = 12, face = "Right" },
    frontier = { name = "Battle Frontier", g = 26, m = 4, x = 39, y = 58, face = "Down" },
  },
  waterfall = {
    hoenn = { name = "Route 119", g = 0, m = 34, x = 17, y = 29 },
    kanto = { name = "Cape Brink", g = 37, m = 47, x = 11, y = 26 },
    johto = { name = "Route 47", g = 89, m = 1, x = 50, y = 35 },
  },
  dive = {
    hoenn = { name = "Route 124", g = 0, m = 39, x = 10, y = 5 },
  },
}

local WTEXT = {
  surf = { ask = "The water is dyed a deep blue... Would you like to SURF?", used = "%s used SURF!" },
  waterfall = { cant = "A wall of water is crashing down with a mighty roar.",
                ask = "It's a large waterfall. Would you like to use WATERFALL?", used = "%s used WATERFALL." },
  dive = { cant = "The sea is deep here. A POKeMON may be able to go underwater.",
           ask = "The sea is deep here. Would you like to use DIVE?", used = "%s used DIVE." },
  surface = { cant = "Light is filtering down from above. A POKeMON may be able to surface.",
              ask = "Light is filtering down from above. Would you like to use DIVE?", used = "%s used DIVE." },
}

local function avatar() return F.r8(S.gPlayerAvatar) end
-- Holding Up while already facing the falls steps onto them, and the current pushes the surfer back
-- facing Down (ForcedMovement_PushedSouthByCurrent, as in Emerald). Turn only when not facing Up.
local function faceFalls()
  if playerFacing() ~= DIR_OF.Up then F.face("Up") end
end
local function surfing() return (avatar() & AVATAR_SURFING) ~= 0 end
local function underwater() return (avatar() & AVATAR_UNDERWATER) ~= 0 end

-- The debug warp to a map, with the destination rewritten to a tile: a water tile lands surfing.
local function warpToCoords(g, m, x, y, tag)
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d3(g)); F.spin(d3(m))
    F.press("A", 2)
    for _ = 1, 400 do
      F.w8(S.sWarpDestination + 2, 0xFF)
      F.w16(S.sWarpDestination + 4, x)
      F.w16(S.sWarpDestination + 6, y)
      F.idle(1)
      local px, py = F.pos()
      if F.ow() and F.grp() == g and F.mapn() == m and px == x and py == y then
        F.idle(120)
        for i = 1, 900 do
          if freeOnField() then break end
          if i % 20 == 0 then F.press("B", 2) else F.idle(1) end
        end
        return true
      end
    end
    F.bOut(5)
  end
  F.shot(tag .. "_warpfail")
  return false
end

-- One tile at surfing speed; F.step's tail would carry a surfer a second tile.
local function move(dir)
  local x0, y0 = F.pos()
  for _ = 1, 40 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 then F.idle(24); return true end
  end
  F.idle(10)
  return false
end

-- `key` on the tile, then the same message handling as interact(). Also reports whether any script
-- ran at all, for the cells where the engine must not start one.
local function press(tag, key, answer)
  clearMsg()
  local ran = false
  F.press(key, 2)
  local texts, last, asked, free, stood = {}, nil, false, 0, 0
  for i = 1, 2400 do
    if F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN or F.r8(S.sLockFieldControls) ~= 0 then ran = true end
    local t = decode(S.gStringVar4)
    if t ~= "" and t ~= last then texts[#texts + 1] = t; last = t; stood = 0 else stood = stood + 1 end
    if F.taskLive(S.Task_HandleYesNoInput) then
      if not asked then
        asked = true
        F.idle(8)
        F.shot(tag .. "_ask")
        F.press(answer == "yes" and "A" or "B", 2)
        stood = 0
      end
    elseif i > 30 and freeOnField() then
      free = free + 1
      if free > 20 then break end
    else
      free = 0
      if stood >= 30 and last ~= nil then F.press("B", 2); stood = 0 end
    end
    if i % 40 == 0 and F.reportCrash(tag) then break end
    F.idle(1)
  end
  F.L(string.format("    %s: ran=%s asked=%s texts=[%s] avatar=%02X", tag, tostring(ran), tostring(asked),
    table.concat(texts, " | "), avatar()))
  return texts, asked, ran
end

local function waterParty(kind, move)
  clearParty()
  if kind == "nomon" then createMon(SPECIES_MAGIKARP, 50, { MOVE_SPLASH })
  elseif kind == "learn" then createMon(SPECIES_MEW, 50, { MOVE_POUND })
  else createMon(SPECIES_MEW, 50, { MOVE_SURF, MOVE_WATERFALL, MOVE_DIVE, MOVE_POUND }) end
  setFlag(FLAG_SYS_POKEMON_GET)
  return F.r8(S.gPartiesCount) == 1
end

-- What each cell must do, per tile kind. "none" is no script at all; "cant" is the tile's own
-- refusal line; "ask" is the question answered NO; "use" is YES.
local function waterCells(kind, gate)
  local right, gap = { [gate] = true }, {}
  for i = 0, 7 do if i ~= gate then gap[i] = true end end
  local locked = (kind == "waterfall") and "cant" or "none"
  local nomon = (kind == "surf") and "none" or "cant"
  return {
    { id = "nomon_right", party = "nomon", own = right, others = false, tool = false, want = nomon },
    { id = "nomon_tool", party = "nomon", own = {}, others = false, tool = true, want = nomon },
    { id = "none", party = "learn", own = {}, others = false, tool = false, want = locked },
    { id = "other_only", party = "learn", own = {}, others = true, tool = false, want = locked },
    { id = "own_but_gate", party = "learn", own = gap, others = true, tool = false, want = locked },
    { id = "tool_only", party = "learn", own = {}, others = false, tool = true, want = "ask" },
    { id = "learn_right", party = "learn", own = right, others = false, tool = false, want = "ask" },
    { id = "knows_right", party = "knows", own = right, others = false, tool = false, want = "use" },
  }
end

local function waterPlace(kind, site, tag)
  waterParty("knows")
  if not warpToCoords(site.g, site.m, site.x, site.y, tag) then return false end
  setCampaign(); instantText(); repel()
  if kind == "waterfall" then
    for _ = 1, 10 do if not move("Up") then break end end
    faceFalls()
  elseif kind == "surf" then
    F.face(site.face)
  end
  return true
end

local function waterRun(kind, where, site, base, tagb)
  local gate = GATE[REGION][WATER_GATE[kind]]
  local key = (kind == "surface") and "B" or "A"
  local partyKind
  local x0, y0, g0, m0 = F.pos(), select(2, F.pos()), F.grp(), F.mapn()
  for _, c in ipairs(waterCells(kind, gate)) do
    local tag = tagb .. "_" .. c.id
    if c.party ~= partyKind then
      F.check(base .. ": party " .. c.party, waterParty(c.party), "count " .. F.r8(S.gPartiesCount))
      partyKind = c.party
    end
    putBadges(c.own, c.others)
    addItem(WATER_TOOL[kind], c.tool)
    setCampaign()
    repel()
    if kind == "surf" then F.face(site.face) elseif kind == "waterfall" then faceFalls() end
    local wasSurf, wasUnder = surfing(), underwater()
    local texts, asked, ran = press(tag, key, c.want == "use" and "yes" or "no")
    local first = texts[1] or ""
    local name = string.format("%s [%s]", base, c.id)
    local x, y = F.pos()
    local still = x == x0 and y == y0 and F.grp() == g0 and F.mapn() == m0 and surfing() == wasSurf
      and underwater() == wasUnder
    if c.want == "none" then
      F.check(name .. ": nothing happens", not ran and #texts == 0 and still,
        string.format("ran=%s texts=%s at %d/%d (%d,%d) avatar=%02X", tostring(ran), table.concat(texts, " | "),
          F.grp(), F.mapn(), x, y, avatar()))
    elseif c.want == "cant" then
      F.check(name .. ": refused with the tile's own line", first == WTEXT[kind].cant and #texts == 1 and not asked and still,
        string.format("asked=%s texts=%s at (%d,%d) avatar=%02X", tostring(asked), table.concat(texts, " | "), x, y, avatar()))
    elseif c.want == "ask" then
      F.check(name .. ": offered, and NO stays put", first == WTEXT[kind].ask and asked and #texts == 1 and still,
        string.format("asked=%s texts=%s at (%d,%d) avatar=%02X", tostring(asked), table.concat(texts, " | "), x, y, avatar()))
    else
      local who = (kind == "surf") and leadNick() or leadNick()
      local used = string.format(WTEXT[kind].used, who)
      F.check(name .. ": offered, and YES uses it", first == WTEXT[kind].ask and asked and texts[2] == used,
        string.format("asked=%s texts=%s want=%s", tostring(asked), table.concat(texts, " | "), used))
      F.shot(tag .. "_after")
    end
    F.check(name .. ": control returns", freeOnField(), string.format("cb2=%08X", F.cb2()))
    if F.reportCrash(tag) then return false end
  end
  addItem(WATER_TOOL[kind], false)
  return true
end

local function waterSite(kind, where)
  local site = WATER[kind][where]
  local base = string.format("%s@%s %s", REGION, where, kind)
  local tagb = string.format("water_%s_%s", where, kind)
  local placed = waterPlace(kind, site, tagb)
  local px, py = F.pos()
  if not F.check(base .. ": placed at " .. site.name, placed,
      string.format("%d/%d (%d,%d) avatar=%02X", F.grp(), F.mapn(), px, py, avatar())) then
    return
  end
  if kind ~= "surf" then F.check(base .. ": surfing", surfing(), string.format("avatar=%02X", avatar())) end
  local yb = select(2, F.pos())
  if not waterRun(kind, where, site, base, tagb) then return end
  if kind == "surf" then
    F.check(base .. ": surfing after YES", surfing(), string.format("avatar=%02X", avatar()))
  elseif kind == "waterfall" then
    local _, y = F.pos()
    F.check(base .. ": rode up the falls", surfing() and y < yb - 1, string.format("y %d from %d avatar=%02X", y, yb, avatar()))
  elseif kind == "dive" then
    F.check(base .. ": underwater after YES", underwater() and F.r8(S.gMapHeader + 0x18) == 5,
      string.format("avatar=%02X at %d/%d", avatar(), F.grp(), F.mapn()))
    if underwater() then
      F.idle(30)
      local ok = waterRun("surface", where, site, string.format("%s@%s surface", REGION, where),
        string.format("water_%s_surface", where))
      if ok then
        local x, y = F.pos()
        F.check(base .. ": surfaced on Route 124", surfing() and not underwater() and F.grp() == site.g and F.mapn() == site.m,
          string.format("avatar=%02X at %d/%d (%d,%d)", avatar(), F.grp(), F.mapn(), x, y))
      end
    end
  end
end

-- ---------------------------------------------------------------- Whirlpool, Headbutt, Flash
-- Whirlpool is no field move here or in pokemonHnS: each whirlpool's object script checks the
-- Johto Glacier Badge (FLAG_JOHTO_BADGE_7) whatever the campaign, asks for no Pokemon, and slides
-- the surfer three tiles over the blocker quad. A Headbutt tree checks the Ilex Forest tutor flag
-- and a Pokemon that knows or can learn Headbutt, and no badge. Flash has no facing or map prompt:
-- a dark cave only darkens. Rock Climb and Defog are off (OW_*_FIELD_MOVE) and no tileset has a
-- Rock Climb tile, so neither has anything to press A on.
local FLAG_GET_HEADBUTT, MOVE_HEADBUTT, FLASH_LEVEL = 0x608A, 29, 0x30
local WHIRL = { name = "Route 41", g = 87, m = 2, x = 26, y = 66, over = 29,
  cant = "The water is swirling and spinning around with a mighty roar." }
local TREE = { name = "Route 29", g = 75, m = 2, x = 18, y = 10, face = "Right", tree = { 19, 10 },
  cant = "It's a small tree, but a wild POKeMON may be living within.", used = "%s used Headbutt!" }
local DARK = {
  hoenn = { name = "Granite Cave B1F", g = 24, m = 8, w = 0 },
  kanto = { name = "Rock Tunnel 1F", g = 35, m = 81, w = 0 },
  johto = { name = "Dark Cave", g = 94, m = 16, w = 0 },
}

-- `johto` is a set of Johto badge indexes; `others` fills the Hoenn and Kanto banks.
local function putBanks(johto, others)
  for name, base in pairs(BADGE) do
    for i = 0, 7 do putFlag(base + i, name == "johto" and johto[i] == true or name ~= "johto" and others) end
  end
end

local function check3(name, want, texts, asked, ran, extra)
  local first = texts[1] or ""
  if want.cant then
    return F.check(name .. ": refused", ran and first == want.cant and #texts == 1 and not asked,
      string.format("ran=%s texts=%s %s", tostring(ran), table.concat(texts, " | "), extra))
  end
  return F.check(name .. ": " .. want.label, ran and not asked and #texts == want.count and (want.count == 0 or first == want.text),
    string.format("ran=%s texts=%s %s", tostring(ran), table.concat(texts, " | "), extra))
end

local function whirlpoolSite()
  local base = string.format("%s@johto whirlpool", REGION)
  waterParty("knows")
  local placed = warpToCoords(WHIRL.g, WHIRL.m, WHIRL.x, WHIRL.y, "whirl")
  if not F.check(base .. ": surfing beside a " .. WHIRL.name .. " whirlpool", placed and surfing(),
      string.format("%d/%d avatar=%02X", F.grp(), F.mapn(), avatar())) then return end
  setCampaign(); instantText(); repel()
  local gap = {}
  for i = 0, 7 do if i ~= 6 then gap[i] = true end end
  local cells = {
    { id = "none", party = "knows", johto = {}, others = false },
    { id = "other_only", party = "knows", johto = {}, others = true },
    { id = "johto_but_gate", party = "knows", johto = gap, others = true },
    { id = "gate_nomon", party = "nomon", johto = { [6] = true }, others = false, go = "Right", to = WHIRL.over },
    { id = "gate_back", party = "knows", johto = { [6] = true }, others = false, go = "Left", to = WHIRL.x },
  }
  local face = "Right"
  for _, c in ipairs(cells) do
    local name = string.format("%s [%s]", base, c.id)
    waterParty(c.party)
    putBanks(c.johto, c.others)
    setCampaign(); repel()
    face = c.go or face
    if playerFacing() ~= DIR_OF[face] then F.face(face) end
    local x0, y0 = F.pos()
    local texts, asked, ran = press("whirl_" .. c.id, "A", "no")
    local x, y = F.pos()
    local at = string.format("(%d,%d)->(%d,%d) avatar=%02X", x0, y0, x, y, avatar())
    if c.to then
      check3(name, { label = "slides over without a word", count = 0 }, texts, asked, ran, at)
      F.check(name .. ": lands past the quad, still surfing", x == c.to and y == y0 and surfing(), at)
    else
      check3(name, { cant = WHIRL.cant }, texts, asked, ran, at)
      F.check(name .. ": stays put", x == x0 and y == y0 and surfing(), at)
    end
    F.check(name .. ": control returns", freeOnField(), string.format("cb2=%08X", F.cb2()))
    if F.reportCrash("whirl_" .. c.id) then return end
  end
end

local function headbuttParty(kind)
  clearParty()
  if kind == "nomon" then createMon(SPECIES_MAGIKARP, 50, { MOVE_SPLASH })
  elseif kind == "learn" then createMon(SPECIES_MEW, 50, { MOVE_POUND })
  else createMon(SPECIES_MEW, 50, { MOVE_HEADBUTT, MOVE_POUND }) end
  setFlag(FLAG_SYS_POKEMON_GET)
  return F.r8(S.gPartiesCount) == 1
end

local function headbuttSite()
  local base = string.format("%s@johto headbutt", REGION)
  headbuttParty("knows")
  local placed = warpToCoords(TREE.g, TREE.m, TREE.x, TREE.y, "tree")
  if not F.check(base .. ": beside a " .. TREE.name .. " Headbutt tree", placed,
      string.format("%d/%d", F.grp(), F.mapn())) then return end
  setCampaign(); instantText(); repel()
  local cells = {
    { id = "no_tutor", party = "knows", tutor = false, badges = true },
    { id = "nomon", party = "nomon", tutor = true, badges = true },
    { id = "learn_no_badge", party = "learn", tutor = true, badges = false },
    { id = "knows_no_badge", party = "knows", tutor = true, badges = false },
  }
  for _, c in ipairs(cells) do
    local name = string.format("%s [%s]", base, c.id)
    F.check(name .. ": party", headbuttParty(c.party))
    putFlag(FLAG_GET_HEADBUTT, c.tutor)
    putBanks(c.badges and { true, true, true, true, true, true, true, [0] = true } or {}, c.badges)
    setCampaign(); repel()
    F.face(TREE.face)
    local texts, asked, ran = press("tree_" .. c.id, "A", "no")
    local x, y = F.pos()
    local at = string.format("at (%d,%d) cb2=%08X", x, y, F.cb2())
    if c.tutor and c.party ~= "nomon" then
      check3(name, { label = "headbutts", count = 1, text = string.format(TREE.used, leadNick()) }, texts, asked, ran, at)
    else
      check3(name, { cant = TREE.cant }, texts, asked, ran, at)
    end
    F.check(name .. ": control returns on the field", freeOnField() and x == TREE.x and y == TREE.y, at)
    if F.reportCrash("tree_" .. c.id) then return end
  end
  -- The Goldenrod Department Store rooftop's floor beside the stairs is no tree, though pokemonHnS
  -- tagged its metatile as one.
  local name = base .. " [rooftop floor]"
  F.check(name .. ": party", headbuttParty("knows"))
  if F.check(name .. ": on the Goldenrod Department Store rooftop", warpToCoords(84, 10, 23, 7, "roof")) then
    putFlag(FLAG_GET_HEADBUTT, true)
    setCampaign(); instantText(); repel()
    F.face("Up")
    local texts, asked, ran = press("roof_floor", "A", "no")
    F.check(name .. ": A on the floor does nothing", not ran and #texts == 0,
      string.format("ran=%s texts=%s", tostring(ran), table.concat(texts, " | ")))
  end
  putFlag(FLAG_GET_HEADBUTT, false)
end

local function flashSite(where)
  local site = DARK[where]
  local base = string.format("%s@%s flash", REGION, where)
  waterParty("knows")
  local gh, gt, go = d3(site.g)
  local mh, mt, mo = d3(site.m)
  local wh, wt, wo = d3(site.w)
  putBanks({}, false)
  for i = 0, 7 do putFlag(BADGE[REGION] + i, true) end
  setCampaign()
  local ok = F.warpTo(gh, gt, go, mh, mt, mo, wh, wt, wo, site.g, site.m, "dark_" .. where)
  local ran = false
  for _ = 1, 180 do
    if F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN or F.r8(S.sLockFieldControls) ~= 0 then ran = true end
    F.idle(1)
  end
  local level = F.r8(F.sb1() + FLASH_LEVEL)
  F.shot("dark_" .. where)
  F.check(base .. ": " .. site.name .. " is dark and runs no script", ok and level > 0 and not ran,
    string.format("%d/%d flashLevel=%d ran=%s", F.grp(), F.mapn(), level, tostring(ran)))
end

-- Start on Route 15's upper path, reachable with the Sky Charm, and walk east to the tree.
-- Swapping with a follower still on Route 15 changes maps before removeobject runs.
local function borderCut()
  local tag = "kanto_cut_border"
  party("knows")
  if not F.check("border Cut: start west of the tree", warpToCoords(37, 33, 63, 7, tag)) then return end
  setCampaign()
  putBadges({ [GATE.kanto.cut] = true }, false)
  instantText()
  repel()
  if not F.check("border Cut: cross to Route 14", F.leg(71, 7) and F.step("Right") and F.mapn() == 32) then return end
  F.idle(40)
  F.check("border Cut: tree ahead and follower on Route 15", objectAt(1, 47) and objectAt(-1, 47, 0xFE))
  local texts, asked = interact(tag, "yes")
  F.check("border Cut: lead used Cut", asked and texts[2] == string.format(TEXT.cut.used, leadNick()))
  F.shot(tag .. "_after")
  F.check("border Cut: tree removed on Route 14", F.mapn() == 32 and not objectAt(1, 47) and freeOnField())
  F.check("border Cut: walk onto the cleared tile", F.mapn() == 32 and F.leg(1, 47))
end

local function runFacing()
  F.check("the case names a campaign this suite knows", GATE[REGION] ~= nil, REGION)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_ID[REGION])
  for _, where in ipairs(REGIONS) do
    for _, kind in ipairs(KINDS) do
      if want(where .. "_" .. kind) then facingSite(where, kind) end
    end
  end
  for _, kind in ipairs({ "surf", "waterfall", "dive" }) do
    for _, where in ipairs({ "hoenn", "kanto", "johto", "frontier" }) do
      if WATER[kind][where] and want(where .. "_" .. kind) then waterSite(kind, where) end
    end
  end
  if want("johto_whirlpool") then whirlpoolSite() end
  if want("johto_headbutt") then headbuttSite() end
  for _, where in ipairs(REGIONS) do
    if want(where .. "_flash") then flashSite(where) end
  end
  if REGION == "kanto" and want("kanto_cut_border") then borderCut() end
  F.L(string.format("  frames used: %d", emu.framecount()))
  F.check("the field is walkable after the matrix", freeOnField())
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end

-- ---------------------------------------------------------------- mashes
-- Seeded mashes of every button through the uses the matrix proves, from the YES to control.
-- PW_FMBM_SEED picks the sequence (default 19).
local function campaignOf(r)
  F.w32(S.gCurrentRegion, REGION_ID[r])
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_ID[r])
end
local function allBadgesOf(r)
  for name, base in pairs(BADGE) do for i = 0, 7 do putFlag(base + i, name == r) end end
end
local SEED = tonumber(os.getenv("PW_FMBM_SEED") or "19")
local function rng()
  SEED = (SEED * 1103515245 + 12345) % 2147483648
  return SEED
end
local MASH = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
local function mash(frames)
  local i = 0
  while i < frames do
    local k = MASH[rng() % #MASH + 1]
    local hold = 1 + rng() % 4
    for _ = 1, hold do joypad.set({ [k] = true }); emu.frameadvance() end
    local gap = rng() % 6
    for _ = 1, gap do joypad.set({}); emu.frameadvance() end
    i = i + hold + gap
  end
end
-- Control is back once the field has stood free for 30 frames. B closes whatever the mash opened,
-- except a bag message: its callback (HandleErrorMessage, as in Emerald) reads only A, and it runs
-- from Task_ContinueTaskAfterMessagePrints.
local function settle()
  local free = 0
  for _ = 1, 2400 do
    if freeOnField() then free = free + 1 else free = 0 end
    if free >= 30 then return true end
    if free == 0 and emu.framecount() % 20 == 0 then
      F.press(F.taskLive(S.Task_ContinueTaskAfterMessagePrints) and "A" or "B", 2)
    else
      F.idle(1)
    end
  end
  return false
end
-- The question's first page ends in \p, which waits for a press even at Instant speed.
local function toYesNo()
  for i = 1, 400 do
    if F.taskLive(S.Task_HandleYesNoInput) then return true end
    if i % 30 == 0 then F.press("B", 2) end
    F.idle(1)
  end
  return false
end
local function settled(tag, extra)
  local ok = settle()
  F.shot(tag)
  F.check(tag .. ": control returns", ok, string.format("cb2=%08X %s", F.cb2(), extra or ""))
  F.check(tag .. ": no crash", not F.reportCrash(tag))
  return ok
end

local function runMash()
  -- Out of Cianwood House 1's door, where the follower is still hidden on the player's tile, A on
  -- the rock right below without a step.
  if want("door") then
    party("knows")
    F.check("door: warp to Cianwood House 1's door", F.warpTo(0, 8, 9, 0, 0, 0, 0, 0, 0, 89, 0, "door"))
    F.idle(60)
    campaignOf("johto"); allBadgesOf("johto"); instantText(); repel()
    local texts = interact("door_smash", "yes")
    F.check("door: rock (11,27) smashed", not objectAt(11, 27), table.concat(texts, " | "))
    settled("door", string.format("%d/%d", F.grp(), F.mapn()))
  end
  -- Each region's Cut tree.
  for _, where in ipairs(REGIONS) do
    local tag = "mash_" .. where .. "_cut"
    if want(tag) then
      local site = SITES[where].cut
      F.check(tag .. ": reach " .. site.name, goSite(site, tag))
      campaignOf(where); allBadgesOf(where); repel()
      F.face(site.face)
      clearMsg(); F.press("A", 2)
      F.check(tag .. ": asked", toYesNo())
      F.idle(6); F.press("A", 2)
      mash(600)
      settled(tag)
      F.check(tag .. ": tree gone", not objectAt(site.obj[1], site.obj[2]))
    end
  end
  -- Each water move. A mash may well surf back to land or climb out, so the end state is any
  -- legal avatar with the party intact.
  for _, kind in ipairs({ "surf", "waterfall", "dive" }) do
    for _, where in ipairs({ "hoenn", "kanto", "johto", "frontier" }) do
      local site = WATER[kind][where]
      local tag = "mash_" .. where .. "_" .. kind
      if site and want(tag) then
        F.check(tag .. ": placed", waterPlace(kind, site, tag))
        campaignOf(REGION); allBadgesOf(REGION); repel()
        if kind == "surf" then F.face(site.face) elseif kind == "waterfall" then faceFalls() end
        clearMsg(); F.press("A", 2)
        F.check(tag .. ": asked", toYesNo())
        F.idle(6); F.press("A", 2)
        mash(600)
        settled(tag, string.format("seed=%s", os.getenv("PW_FMBM_SEED") or "19"))
        F.check(tag .. ": party intact", F.r8(S.gPartiesCount) == 1 and leadNick() == "Mew", leadNick())
        F.check(tag .. ": on foot, surfing or underwater", (avatar() & 0x19) ~= 0, string.format("avatar=%02X", avatar()))
      end
    end
  end
  -- A whirlpool slide, then a mash through the slide back, then a north slide in Dragon's Den.
  if want("mash_whirlpool") then
    waterParty("knows")
    F.check("whirlpool: placed", warpToCoords(WHIRL.g, WHIRL.m, WHIRL.x, WHIRL.y, "whirlpool"))
    campaignOf("johto"); allBadgesOf("johto"); instantText(); repel()
    F.face("Right")
    F.press("A", 2)
    F.idle(8); F.shot("whirlpool_mid")
    settle()
    local x, y = F.pos()
    F.check("whirlpool: over", x == WHIRL.over and y == WHIRL.y, string.format("(%d,%d)", x, y))
    F.face("Left")
    F.press("A", 2)
    mash(300)
    settled("mash_whirlpool")
    F.check("whirlpool: on foot or surfing", (avatar() & 0x09) ~= 0, string.format("avatar=%02X", avatar()))
    F.check("whirlpool: Dragon's Den placed", warpToCoords(94, 12, 24, 23, "whirlpool_den"))
    campaignOf("johto"); allBadgesOf("johto"); repel()
    F.face("Up")
    F.press("A", 2)
    settle()
    x, y = F.pos()
    F.check("whirlpool: Dragon's Den north slide lands at (24,20)", x == 24 and y == 20 and surfing(),
      string.format("(%d,%d) avatar=%02X", x, y, avatar()))
  end
  -- Headbutt with no Repel until a wild Pokemon falls out, then run.
  if want("mash_headbutt") then
    clearParty(); createMon(SPECIES_MEW, 5, { MOVE_HEADBUTT }); setFlag(FLAG_SYS_POKEMON_GET)
    F.check("headbutt: placed", warpToCoords(TREE.g, TREE.m, TREE.x, TREE.y, "headbutt"))
    campaignOf(REGION); putFlag(FLAG_GET_HEADBUTT, true); instantText()
    F.w16(F.sb1() + S.SaveBlock1.vars + (VAR_REPEL_STEP_COUNT - 0x4000) * 2, 0)
    local battle = false
    for _ = 1, 40 do
      F.face(TREE.face)
      F.press("A", 2)
      for i = 1, 400 do
        if (F.cb2() & ~1) == (S.BattleMainCB2 & ~1) then battle = true; break end
        if i > 30 and freeOnField() then break end
        if i % 30 == 0 then F.press("B", 2) else F.idle(1) end
      end
      if battle then break end
    end
    F.check("headbutt: a wild Pokemon fell out of the tree", battle)
    if battle then
      for i = 1, 6000 do
        if freeOnField() then break end
        if (F.cb2() & ~1) == (S.BattleMainCB2 & ~1) then F.w8(S.gActionSelectionCursor, 3) end
        if i % 10 == 0 then F.press("A", 2) else F.idle(1) end
      end
      local x, y = F.pos()
      settled("mash_headbutt")
      F.check("headbutt: back beside the tree", x == TREE.x and y == TREE.y, string.format("(%d,%d)", x, y))
    end
    putFlag(FLAG_GET_HEADBUTT, false)
  end
  F.L(string.format("  frames used: %d", emu.framecount()))
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end

F.run(function()
  if not F.boot(HUB) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  local half = os.getenv("PW_FMBM_HALF") or PW_FMBM_HALF
  if half == "facing" then runFacing(); return end
  if half == "mash" then runMash(); return end
  F.check("the case names a region this suite knows", GATE[REGION] ~= nil, REGION)
  F.check("warp into " .. CAVE[REGION].name, goCave(), string.format("%d/%d", F.grp(), F.mapn()))
  F.check("the active region is " .. REGION .. " on its own map", F.r32(S.gCurrentRegion) == REGION_ID[REGION],
    string.format("gCurrentRegion=%d want=%d", F.r32(S.gCurrentRegion), REGION_ID[REGION]))
  if want("iso") then segIso() end
  if want("edge") then segEdge() end
  if want("cfg") then segCfg() end
  F.check("the field is walkable after the matrix", freeOnField())
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
