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
-- Cases: FieldMoveBadgeMatrix (Hoenn), ...Kanto, ...Johto. PW_FMBM_ONLY=<text> runs matching
-- segments.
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

local function want(tag) return (not ONLY) or tag:find(ONLY, 1, true) ~= nil end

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

F.run(function()
  if not F.boot(HUB) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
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
