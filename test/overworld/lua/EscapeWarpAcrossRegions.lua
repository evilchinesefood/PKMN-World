-- The escape warp across a World Transit crossing.
--
-- Escape Rope and Dig carry the player to SaveBlock1.escapeWarp, which the game refreshes only when
-- the player walks through a door from outdoors (UpdateEscapeWarp) or a map script sets it. The
-- gate's arrivals (a remembered Center, a start-town house, a harbour) never touch it, so after a
-- crossing it still names the last door walked into in the region the player left. An escape map
-- the player then reaches without an outdoor door must set its own warp, or the rope and Dig carry
-- the player into the other region with the saved region unchanged.
--
-- Marine Cave is the one escape map a player reaches with no outdoor door and no warp of its own:
-- the dive spot's underwater route sets it on resume (AbnormalWeather_Underwater_SetupEscapeWarp).
--
-- Marine half: the player walks into the Mossdeep Center (the gate remembers it), crosses to Kanto
-- and walks into the Vermilion Mart (the escape warp now names Vermilion), crosses back to Hoenn
-- resuming at Mossdeep, walks out, and dives into Marine Cave at Route 127's abnormal-weather spot.
-- An Escape Rope from the Bag and Dig from the party menu must land on Route 127 with Hoenn still
-- the saved region, the party and PC untouched and the Fly map opening on Route 127; a save and
-- Continue, on the landing and inside the cave, must keep all of it. Last, the weather runs out while
-- the player is in the cave and the rope lands, under a seeded mash, on the spot the cleanup clears.
--
-- Return half: with the escape warp still naming Vermilion, the player crosses to Johto and uses
-- Teleport, whites out and is inducted into the Hall of Fame. Each must land in Johto and leave the
-- warp alone, and the first Johto cave door must replace it, so the rope stays in Johto.
--
-- The default case plays both halves; PW_CASE_NAME EscapeWarpAcrossRegions_Marine or _Return plays
-- one. PW_ESCAPE_SEED replays the mash.
--
-- The gate, the Hub Pass, every door, the Dive and emerge prompts, the Bag, the party menu, the Fly
-- map, Teleport and the save are real input. Debug setup only seeds badges, the abnormal weather and
-- the party, puts the player on the outdoor tile of a door or in the Hall of Fame room, places the
-- player on the dive spot with a script warp, and loses a wild battle by writing the outcome.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/EscapeWarpAcrossRegions.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "EscapeWarpAcrossRegions"
local F = require("lib").new(S, CASE)
local W = require("livewalk").new(S, F, 1)
-- Count every frame, resets included, against the sweep's 300,000-frame budget.
local frames, advance = 0, emu.frameadvance
emu.frameadvance = function() frames = frames + 1; return advance() end

local HUB = { 100, 0 }
local SLOTS = 14 * 30
local KANTO, JOHTO, HOENN = 1, 2, 3
local USM_ICO_PARTY, USM_ICO_BAG = 1, 2
local POCKET_ITEMS = 0
local CONTEXT_RUNNING = 0
local SPECIES_WAILMER, SPECIES_ABRA = 320, 63
local MOVE_DIG, MOVE_FLY, MOVE_SURF, MOVE_DIVE, MOVE_TELEPORT = 91, 19, 57, 291, 100
local ROW_DIG, ROW_FLY = 1, 2
local ITEM_ESCAPE_ROPE, ITEM_HUB_PASS = 120, 893
local VAR_ABNORMAL_WEATHER_LOCATION, ABNORMAL_WEATHER_ROUTE_127_NORTH = 0x4037, 13
local VAR_SHOULD_END_ABNORMAL_WEATHER = 0x4039
local MASH_SEED = tonumber(os.getenv("PW_ESCAPE_SEED") or "") or 20127
local MAPSEC_ROUTE_127 = 42
local MOSSDEEP_CENTER_ID = 7

local gates = {
  [KANTO] = { attendant = 11 },
  [JOHTO] = { attendant = 16 },
  [HOENN] = { attendant = 21 },
}
local SLATEPORT_HARBOR = { g = 9, m = 9 }
local MOSSDEEP = { g = 0, m = 6, door = 2 }
local MOSSDEEP_CENTER = { g = 14, m = 3 }
local VERMILION = { g = 37, m = 5, door = 7 }
local VERMILION_MART = { g = 43, m = 5 }
local ROUTE127 = { g = 0, m = 42 }
local UNDERWATER127 = { g = 0, m = 52 }
local UNDERWATER_MARINE = { g = 24, m = 101 }
local MARINE_CAVE = { g = 24, m = 102 }
local DIVE_SPOT = { x = 58, y = 11 }      -- RoughDeepWater placed by Route127_OnLoad
local CAVE_DOOR = { x = 57, y = 5 }       -- Underwater_Route127 warp 0

local where, mapIs = W.where, W.mapIs
local function count() return F.r8(S.gPartiesCount) end
local function party(slot) return S.gParties + (slot or 0) * S.Pokemon.size end
local function box(slot) return F.r32(S.gPokemonStoragePtr) + 4 + slot * 80 end
local function present(address) return (F.r8(address + 19) & 2) ~= 0 end
local function region() return F.r8(F.sb2() + S.SaveBlock2.currentRegion) end
local function travelBank() return F.sb3() + S.SaveBlock3.regionalTravel end
local function rememberedCenter(r) return F.r16(travelBank() + 160 + (r - 1) * 2) end
local function warpData(off)
  local a = F.sb1() + off
  return string.format("%d/%d(%d,%d)", F.rs8(a), F.rs8(a + 1), F.rs16(a + 4), F.rs16(a + 6))
end
local function heal() return warpData(S.SaveBlock1.lastHealLocation) end
local function escape() return warpData(S.SaveBlock1.lastHealLocation + 8) end
local function escapeXY()
  local a = F.sb1() + S.SaveBlock1.lastHealLocation + 8
  return F.rs8(a), F.rs8(a + 1), F.rs16(a + 4), F.rs16(a + 6)
end

-- ---- control ------------------------------------------------------------------------------------
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function awaitControl(budget)
  for i = 1, budget or 600 do
    if hasControl() then return true end
    if i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end
local function drain()
  for _ = 1, 30 do
    F.press("B", 2); F.idle(16)
    if F.ensureFree() then return true end
  end
  return false
end

-- ---- hashes -------------------------------------------------------------------------------------
local function hashRange(base, size, h)
  for i = 0, size - 4, 4 do h = (h * 31 + F.r32(base + i)) & 0xFFFFFFFF end
  return h
end
local function partyHash() return hashRange(S.gParties, count() * S.Pokemon.size, count()) end
local function pcHash()
  local h = 7
  for i = 0, SLOTS - 1 do
    if present(box(i)) then h = hashRange(box(i), 80, (h * 131 + i) & 0xFFFFFFFF) end
  end
  return h
end
local function snapshot()
  local x, y = F.pos()
  return { grp = F.grp(), map = F.mapn(), x = x, y = y, region = region(), heal = heal(), escape = escape(),
           party = partyHash(), pc = pcHash(), money = F.money(), mons = count() }
end
local function fmt(s)
  return string.format("%d/%d (%d,%d) region=%d heal=%s escape=%s party=%08X pc=%08X money=%d mons=%d",
    s.grp, s.map, s.x, s.y, s.region, s.heal, s.escape, s.party, s.pc, s.money, s.mons)
end

-- ---- setup scripts ------------------------------------------------------------------------------
local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
  return count()
end
local function flag(id, value)
  local base, offset
  if id >= 0x6000 and id < 0x6400 then base = F.sb3() + S.SaveBlock3.johtoFlags; offset = id - 0x6000
  else base = F.sb1() + S.SaveBlock1.flags; offset = id end
  local a = base + offset // 8
  local bit = 1 << (offset % 8)
  F.w8(a, value and (F.r8(a) | bit) or (F.r8(a) & (~bit & 255)))
end

-- ---- the World Transit gate and the Hub Pass (as MtSilverEscape) ---------------------------------
local function scriptMenuActive()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    local fn = F.r32(a + S.Task.func) & 0xFFFFFFFE
    if F.r8(a + S.Task.isActive) ~= 0 and (fn == S.Task_HandleYesNoInput or fn == S.Task_HandleMultichoiceInput
       or fn == S.Task_CallYesOrNoCallback) then return true end
  end
  return false
end
local function menu(want, tag)
  for _ = 1, 65 do
    if F.reportCrash(tag) then return false end
    if scriptMenuActive() then
      F.idle(12)
      for _ = 1, 10 do
        local c = F.mcur()
        if c == want then
          F.shot(tag)
          for _ = 1, 4 do
            F.press("A", 2)
            for _ = 1, 30 do
              if not scriptMenuActive() then F.idle(30); return true end
              F.idle(1)
            end
          end
          return false
        end
        F.press(c > want and "Up" or "Down", 2); F.idle(12)
      end
      return false
    end
    F.press("A", 2); F.idle(25)
  end
  F.shot(tag .. "_nomenu")
  return false
end
local function awaitMap(t, tag)
  for _ = 1, 220 do
    if mapIs(t) then F.idle(100); return true end
    if F.reportCrash(tag) then return false end
    F.press("A", 2); F.idle(14)
  end
  F.shot(tag .. "_failed")
  return false
end
-- arrival: 0 resumes at the remembered Center, 1 is the standard arrival.
local function cross(r, arrival, dest, tag)
  local x = gates[r].attendant
  drain()
  if not F.route({ { 16, 4 }, { x, 4 }, { x, 3 } }, tag .. "_walk") then return false end
  F.face("Up"); F.press("A", 3); F.idle(60)
  if not menu(1, tag .. "_team") then return false end
  if not menu(arrival, tag .. "_arrival") then return false end
  if not menu(0, tag .. "_confirm") then return false end
  return awaitMap(dest, tag) and awaitControl(600)
end
local function passToHub(tag)
  for attempt = 1, 3 do
    drain()
    F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_HUB_PASS)
    F.press("Select", 2); F.idle(90)
    if menu(0, tag .. "_confirm" .. attempt) then return awaitMap({ g = HUB[1], m = HUB[2] }, tag) and awaitControl(600) end
  end
  return false
end

-- ---- doors --------------------------------------------------------------------------------------
local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function warp(t, w, tag)
  local gh, gt, go = d(t.g)
  local mh, mt, mo = d(t.m)
  local wh, wt, wo = d(w)
  return F.warpTo(gh, gt, go, mh, mt, mo, wh, wt, wo, t.g, t.m, tag)
end
-- Step off the door tile the debug warp landed on, then walk back up into the door.
local function walkInto(dest, tag)
  F.step("Down")
  for _ = 1, 4 do
    F.press("Up", 16); F.idle(20)
    for _ = 1, 120 do
      if mapIs(dest) and hasControl() then return true end
      F.idle(2)
    end
  end
  F.shot(tag .. "_nodoor")
  return false
end
local function walkOutDown(tag)
  local g0, m0 = F.grp(), F.mapn()
  for _ = 1, 6 do
    F.press("Down", 16)
    for _ = 1, 100 do
      -- A Pokegear call can ring on the doorstep; B hangs it up.
      if not (F.grp() == g0 and F.mapn() == m0) and F.ow() then return awaitControl(900) end
      F.idle(2)
    end
  end
  F.shot(tag .. "_noexit")
  return false
end

-- ---- Dive, down and up ----------------------------------------------------------------------------
-- Press the key that asks (A on deep water, B underwater), then YES, and wait for the next map.
local function dive(key, dest, tag)
  awaitControl(300)
  local asked = false
  for _ = 1, 40 do
    if F.reportCrash(tag) then return false end
    if scriptMenuActive() then
      F.idle(10)
      if F.mcur() ~= 0 then F.press("Up", 2); F.idle(8) end
      F.shot(tag .. "_yesno")
      F.press("A", 2); F.idle(20)
      asked = true
      break
    end
    F.press(hasControl() and key or "A", 2); F.idle(20)
  end
  if not asked then F.shot(tag .. "_noprompt"); return false end
  -- "<mon> used DIVE." waits for a key; B pages it and is never read as a new question.
  for i = 1, 600 do
    if mapIs(dest) and hasControl() then F.idle(30); return true end
    if F.reportCrash(tag) then return false end
    if i % 8 == 0 and not hasControl() then F.press("B", 2) else F.idle(4) end
  end
  F.shot(tag .. "_nodive")
  return false
end
-- From Mossdeep's side of Route 127: the dive spot, down, the cave door, up into Marine Cave.
local function reachMarineCave(tag)
  if not W.warpScript(ROUTE127, DIVE_SPOT.x, DIVE_SPOT.y) then return false end
  F.L(string.format("  %s: on the dive spot %s surfing=%s escape=%s", tag, where(), tostring(W.surfing()), escape()))
  if not dive("A", UNDERWATER127, tag .. "_down") then return false end
  F.L(string.format("  %s: underwater %s escape=%s", tag, where(), escape()))
  F.route({ { CAVE_DOOR.x, DIVE_SPOT.y }, { CAVE_DOOR.x, CAVE_DOOR.y + 1 } }, tag .. "_swim")
  for _ = 1, 4 do
    if mapIs(UNDERWATER_MARINE) then break end
    F.press("Up", 16)
    for _ = 1, 120 do
      if mapIs(UNDERWATER_MARINE) and hasControl() then break end
      F.idle(2)
    end
  end
  if not (mapIs(UNDERWATER_MARINE) and awaitControl(300)) then F.shot(tag .. "_nocave"); return false end
  if not dive("B", MARINE_CAVE, tag .. "_up") then return false end
  F.L(string.format("  %s: in Marine Cave %s escape=%s", tag, where(), escape()))
  return true
end

-- ---- Bag and party menu ---------------------------------------------------------------------------
local function inBag() return F.cb2() == (S.CB2_BagMenuRun & ~1) end
local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function qtyKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function ropeCount()
  local n, ptr = 0, pocketPtr(POCKET_ITEMS)
  for s = 0, F.pocketCap(POCKET_ITEMS) - 1 do
    if F.r16(ptr + s * 4) == ITEM_ESCAPE_ROPE then n = n + (F.r16(ptr + s * 4 + 2) ~ qtyKey()) end
  end
  return n
end
local function ropeFirst(qty)
  local ptr = pocketPtr(POCKET_ITEMS)
  for s = 0, F.pocketCap(POCKET_ITEMS) - 1 do F.w16(ptr + s * 4, 0); F.w16(ptr + s * 4 + 2, qtyKey()) end
  F.w16(ptr, ITEM_ESCAPE_ROPE); F.w16(ptr + 2, qty ~ qtyKey())
end
local function awaitLeft(g0, m0, tag)
  for t = 1, 1200 do
    F.idle(2)
    if t % 40 == 0 and F.reportCrash(tag) then return false end
    if F.ow() and not (F.grp() == g0 and F.mapn() == m0) and hasControl() then F.idle(30); return true end
    if t % 30 == 0 and not hasControl() then F.press("B", 1) end
  end
  F.shot(tag .. "_noleave")
  return false
end
-- Bag, Escape Rope, Use; returns once the player has left the map.
local function escapeRope(tag)
  local g0, m0 = F.grp(), F.mapn()
  F.w8(S.gBagPosition + 5, POCKET_ITEMS)
  F.w16(S.gBagPosition + 8 + POCKET_ITEMS * 2, 0)
  F.w16(S.gBagPosition + 18 + POCKET_ITEMS * 2, 0)
  awaitControl(300)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_BAG) then F.shot(tag .. "_nobag"); return false end
  F.press("A", 2)
  for _ = 1, 150 do if inBag() then break end; F.idle(2) end
  F.idle(40)
  F.press("A", 2); F.idle(40)
  F.shot(tag .. "_actions")
  F.press("A", 2); F.idle(20)
  return awaitLeft(g0, m0, tag)
end
local function inPartyMenu()
  local c = F.cb2()
  return c == S.CB2_UpdatePartyMenu or c == S.CB2_InitPartyMenu or c == S.CB2_PartyMenuFromStartMenu
end
local function inFlyMap()
  local c = F.cb2()
  return c == S.CB2_FlyMap or c == S.CB2_OpenFlyMap
end
local function openParty(tag)
  for _ = 1, 3 do
    awaitControl(300)
    F.press("Start", 2); F.idle(60)
    if F.selectStartIcon(USM_ICO_PARTY) then
      F.press("A", 3)
      for _ = 1, 240 do
        F.idle(4)
        if inPartyMenu() then F.idle(40); return true end
      end
    end
    for _ = 1, 8 do F.press("B", 3); F.idle(20) end
  end
  F.shot(tag .. "_noparty")
  return false
end
local function dig(tag)
  local g0, m0 = F.grp(), F.mapn()
  if not openParty(tag) then return false end
  F.press("A", 3); F.idle(50)
  for _ = 1, ROW_DIG do F.press("Down", 2); F.idle(12) end
  F.shot(tag .. "_actions")
  F.press("A", 3); F.idle(40)
  F.shot(tag .. "_ask")
  for _ = 1, 20 do
    if not inPartyMenu() then break end
    F.press("Up", 2); F.idle(6); F.press("A", 2); F.idle(30)
  end
  return awaitLeft(g0, m0, tag)
end
-- Open the Fly map from the party menu, read the section its cursor opens on, and back out.
local function flyMapSection(tag)
  if not openParty(tag) then return -1 end
  F.press("A", 3); F.idle(50)
  for _ = 1, ROW_FLY do F.press("Down", 2); F.idle(12) end
  F.press("A", 3); F.idle(40)
  local sec = -1
  for t = 1, 400 do
    F.idle(4)
    if inFlyMap() then
      F.idle(60)
      local p = F.r32(S.sRegionMap)
      if p >= 0x02000000 and p < 0x02040000 then sec = F.r16(p) end
      F.shot(tag .. "_flymap")
      break
    end
    if t % 20 == 0 then F.press("A", 2) end
  end
  for _ = 1, 40 do
    if hasControl() then break end
    F.press("B", 2); F.idle(30)
  end
  awaitControl(600)
  return sec
end

-- ---- save, reset, Continue -------------------------------------------------------------------------
local function reboot(tag)
  F.idle(60)
  local ok = F.boot(nil, true)
  F.idle(30)
  if F.reportCrash(tag) then return false end
  return ok
end
local function saveContinue(tag)
  awaitControl(300)
  local before = snapshot()
  F.check(tag .. ": saved", W.driveSave())
  W.softReset()
  local booted = reboot(tag)
  F.check(tag .. ": continued to the field", booted)
  if not booted then return false end
  local after = snapshot()
  F.L("  saved     " .. fmt(before))
  F.L("  continued " .. fmt(after))
  F.check(tag .. ": the Continue restores the map, tile, region, whiteout point, escape warp, party, PC and money",
    fmt(after) == fmt(before), fmt(after))
  F.check(tag .. ": control returns", awaitControl(600))
  return true
end

-- ---- checks -------------------------------------------------------------------------------------
local base
local function checkLanding(tag, how)
  local s = snapshot()
  F.L(string.format("  %s: %s landed at %s", tag, how, fmt(s)))
  F.shot(tag .. "_landed")
  F.check(tag .. ": " .. how .. " lands on Route 127, not in another region", mapIs(ROUTE127), where())
  F.check(tag .. ": the saved region is still Hoenn", s.region == HOENN, "region=" .. s.region)
  F.check(tag .. ": party, PC and money untouched", s.party == base.party and s.pc == base.pc
    and s.money == base.money and s.mons == base.mons, fmt(s))
  F.check(tag .. ": the whiteout point is still Mossdeep's", s.heal == base.heal, s.heal .. " vs " .. base.heal)
  F.check(tag .. ": the field is walkable", W.walkable(tag))
  F.check(tag .. ": the Fly map opens on Route 127", flyMapSection(tag .. "_fly") == MAPSEC_ROUTE_127)
end

local function setup()
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3)
  -- MtSilverEscape's openings and first badges, every Hoenn badge and a visited Mossdeep.
  for _, id in ipairs({ 0xDCF, 0x51, 0xA4B, 0x63F8, 0x94F, 0x95F, 0x63FC, 0x63FD, 0x948, 0x61E5,
                        0x950, 0x951, 0x952, 0x953, 0x954, 0x955, 0x956, 0x964 }) do flag(id, true) end
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, 7)
  W.varSet(VAR_ABNORMAL_WEATHER_LOCATION, ABNORMAL_WEATHER_ROUTE_127_NORTH)
  createMon(SPECIES_WAILMER, 40, { MOVE_DIG, MOVE_FLY, MOVE_SURF, MOVE_DIVE })
  createMon(SPECIES_ABRA, 30, { MOVE_TELEPORT })
  ropeFirst(9)
  drain()
  F.check("setup: two Pokemon and Escape Ropes", count() == 2 and ropeCount() == 9, "party=" .. count())
end

-- Leave a Kanto door in the escape warp, then resume Hoenn at the Mossdeep Center and walk out.
local function staleKantoWarp()
  F.check("cross to Hoenn", cross(HOENN, 1, SLATEPORT_HARBOR, "hoenn"), where())
  local visited = warp(MOSSDEEP, MOSSDEEP.door, "mossdeep_door") and walkInto(MOSSDEEP_CENTER, "mossdeep_center")
  F.check("walked into the Mossdeep Center; the gate remembers it",
    visited and rememberedCenter(HOENN) == MOSSDEEP_CENTER_ID, where() .. " center=" .. rememberedCenter(HOENN))
  F.check("Hub Pass out of Hoenn", passToHub("hoenn_pass"), where())
  F.check("cross to Kanto", cross(KANTO, 1, VERMILION, "kanto"), where())
  local shopped = warp(VERMILION, VERMILION.door, "vermilion_door") and walkInto(VERMILION_MART, "mart")
  local eg, em = escapeXY()
  F.check("walked into the Vermilion Mart; the escape warp names Vermilion",
    shopped and eg == VERMILION.g and em == VERMILION.m, escape())
  F.check("walked back out", walkOutDown("mart_out") and mapIs(VERMILION), where())
  F.check("Hub Pass out of Kanto", passToHub("kanto_pass"), where())
  F.check("Hoenn gate resumes at the Mossdeep Center", cross(HOENN, 0, MOSSDEEP_CENTER, "resume"), where())
  F.check("walked out into Mossdeep", walkOutDown("center_out") and mapIs(MOSSDEEP), where())
  F.L(string.format("  Mossdeep: escape warp %s region %d heal %s", escape(), region(), heal()))
end

-- A D-pad tap on Route 127 can start an ordinary Surf encounter. B alone
-- cannot close the battle menu. After the mash, pick Run with the controller
-- and still require both a successful escape and control back on the field.
local function afterMash()
  local choseRun = false
  for i = 1, 3600 do
    if hasControl() then break end
    if i % 30 == 0 then
      local key = F.wildRunKey()
      if key == "A" and not choseRun then
        F.shot("ending_run")
        choseRun = true
      end
      F.press(key or "B", 2)
    else F.idle(1) end
  end
  if choseRun then F.check("ending: ran from the Surf encounter", F.outcome() == 4, "outcome=" .. F.outcome()) end
  return hasControl()
end

local function marineCase()
  staleKantoWarp()
  base = snapshot()
  F.check("rope: reached Marine Cave by Dive", reachMarineCave("rope"), where())
  if mapIs(MARINE_CAVE) then
    local ropes = ropeCount()
    F.check("rope: the Escape Rope took the player out", escapeRope("rope"), where())
    checkLanding("rope", "the Escape Rope")
    F.check("rope: one Escape Rope used", ropeCount() == ropes - 1, ropes .. "->" .. ropeCount())
    saveContinue("rope")
  end
  if not mapIs(ROUTE127) then
    -- Unfixed: the rope left Hoenn. Come back the same way for the Dig check.
    passToHub("back_pass")
    cross(HOENN, 0, MOSSDEEP_CENTER, "resume2")
    walkOutDown("center_out2")
  end
  base = snapshot()
  F.check("dig: reached Marine Cave by Dive", reachMarineCave("dig"), where())
  if mapIs(MARINE_CAVE) then
    -- A save inside the cave and a Continue keep the warp the dive set.
    saveContinue("cave")
    F.check("dig: Dig took the player out", dig("dig"), where())
    checkLanding("dig", "Dig")
    saveContinue("dig")
  end
  -- The weather's 999 steps run out while the player is in the cave (the game then sets
  -- VAR_SHOULD_END_ABNORMAL_WEATHER), and the rope lands on the spot Route 127's ON_FRAME cleanup
  -- is about to clear, under a seeded mash of A, B and the D-pad.
  if not mapIs(ROUTE127) then return end
  F.check("ending: reached Marine Cave by Dive", reachMarineCave("ending"), where())
  if not mapIs(MARINE_CAVE) then return end
  W.varSet(VAR_SHOULD_END_ABNORMAL_WEATHER, 1)
  local g0, m0 = F.grp(), F.mapn()
  local ropes = ropeCount()
  F.w8(S.gBagPosition + 5, POCKET_ITEMS)
  F.w16(S.gBagPosition + 8 + POCKET_ITEMS * 2, 0)
  F.w16(S.gBagPosition + 18 + POCKET_ITEMS * 2, 0)
  awaitControl(300)
  F.press("Start", 2); F.idle(60)
  local opened = F.selectStartIcon(USM_ICO_BAG)
  if opened then
    F.press("A", 2)
    for _ = 1, 150 do if inBag() then break end; F.idle(2) end
    F.idle(40); F.press("A", 2); F.idle(40); F.press("A", 2)
  end
  local keys = { "A", "B", "Up", "Down", "Left", "Right" }
  local seed = MASH_SEED
  for i = 1, 900 do
    seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF
    if i % 6 == 0 then joypad.set({ [keys[(seed >> 8) % #keys + 1]] = true }) else joypad.set({}) end
    emu.frameadvance()
    if i % 60 == 0 and F.reportCrash("ending") then break end
  end
  joypad.set({})
  F.check("ending: the Escape Rope was used", opened and ropeCount() == ropes - 1, ropes .. "->" .. ropeCount())
  F.check("ending: no crash screen", not F.crashScreen(), "seed " .. MASH_SEED)
  F.check("ending: control returns on Route 127", afterMash() and mapIs(ROUTE127)
    and not (F.grp() == g0 and F.mapn() == m0), where() .. " seed " .. MASH_SEED)
  F.check("ending: the weather ended and its spot was cleared",
    W.varGet(VAR_ABNORMAL_WEATHER_LOCATION) == 0 and W.varGet(VAR_SHOULD_END_ABNORMAL_WEATHER) == 0,
    W.varGet(VAR_ABNORMAL_WEATHER_LOCATION) .. "/" .. W.varGet(VAR_SHOULD_END_ABNORMAL_WEATHER))
  F.check("ending: the saved region is still Hoenn", region() == HOENN, "region=" .. region())
  F.check("ending: the field is walkable", W.walkable("ending"))
  F.idle(300)
  F.shot("ending_settled")
end

-- ---- case _Return: Teleport, a whiteout and the Hall of Fame with a warp from another region ----
local GOLDENROD_STATION = { g = 84, m = 23 }
local NEW_BARK = { g = 75, m = 0 }
local NEW_BARK_HOUSE = { g = 76, m = 3 }
local JOHTO_HOF = { g = 99, m = 10 }
local ROUTE33 = { g = 80, m = 1, door = 0 }
local UNION_CAVE = { g = 82, m = 2 }
local VAR_LEAGUE_STATE, REGION_VARS_START = 0xA080 + 0x3B, 0xA000
local B_OUTCOME_LOST = 2

local function teleport(tag)
  local g0, m0 = F.grp(), F.mapn()
  if not openParty(tag) then return false end
  F.press("Down", 2); F.idle(20)                     -- Abra, the second slot
  F.press("A", 3); F.idle(50)
  F.press("Down", 2); F.idle(12)                     -- TELEPORT, its only field move
  F.shot(tag .. "_actions")
  F.press("A", 3); F.idle(40)
  F.shot(tag .. "_ask")
  for _ = 1, 20 do
    if not inPartyMenu() then break end
    F.press("Up", 2); F.idle(6); F.press("A", 2); F.idle(30)
  end
  return awaitLeft(g0, m0, tag)
end
-- A wild battle (setwildbattle + dowildbattle) lost on purpose: the subject is the respawn after it.
-- The debug menu's battle would swap in its own one-Pokemon party.
local SPECIES_PIDGEY = 16
local function whiteOut(tag)
  awaitControl(300)
  local b = { 0xB6 }; le16(b, SPECIES_PIDGEY); b[#b + 1] = 5
  le16(b, 0); le16(b, 0); b[#b + 1] = 0; le16(b, 0)
  b[#b + 1] = 0xB7; b[#b + 1] = 0x02
  runScript(b)
  local left = false
  for _ = 1, 800 do F.idle(8); if not F.ow() then left = true; break end end
  if not left then F.shot(tag .. "_nobattle"); return false end
  for _ = 1, 400 do if F.battlers() > 0 then break end F.idle(4) end
  for t = 1, 4000 do
    F.w8(S.gBattleOutcome, B_OUTCOME_LOST)
    for i = 0, 5 do
      local b = S.gParties + i * S.Pokemon.size
      if F.r16(b + S.Pokemon.maxHP) ~= 0 then F.w16(b + S.Pokemon.hp, 0) end
    end
    for i = 0, math.min(F.battlers(), 4) - 1 do
      F.w16(S.gBattleMons + i * S.BattlePokemon.size + S.BattlePokemon.hp, 0)
    end
    F.press("A", t % 3 == 0 and 2 or 1); F.idle(1)
    if t % 60 == 0 and F.reportCrash(tag) then return false end
    if F.ow() then return awaitControl(4000) end
  end
  return false
end
-- The Johto induction ridden with A to the front end, then Continue.
local function hallOfFame(tag)
  F.w16(F.sb3() + S.SaveBlock3.regionVars + (VAR_LEAGUE_STATE - REGION_VARS_START) * 2, 6)
  if not warp(JOHTO_HOF, 0, tag .. "_room") then return false end
  local reached = false
  for i = 1, 60000 do
    local c = F.cb2()
    if c == S.MainCB2_Intro or c == S.CB2_InitCopyrightScreenAfterBootup or c == S.MainCB2_WorldTitleScreen
      or c == S.CB2_InitMainMenu or c == S.CB2_MainMenu or c == S.CB2_InitTitleScreen then reached = true; break end
    if i % 600 == 0 and F.noteCrash(tag .. i) then break end
    if i % 12 < 2 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  joypad.set({})
  if not reached then F.shot(tag .. "_stuck"); return false end
  if not F.boot(nil, true) then return false end
  F.idle(40)
  return true
end

local function returnCase()
  F.check("cross to Kanto", cross(KANTO, 1, VERMILION, "kanto"), where())
  local shopped = warp(VERMILION, VERMILION.door, "vermilion_door") and walkInto(VERMILION_MART, "mart")
  local stale = escape()
  local eg, em = escapeXY()
  F.check("walked into the Vermilion Mart; the escape warp names Vermilion",
    shopped and eg == VERMILION.g and em == VERMILION.m, stale)
  F.check("walked back out", walkOutDown("mart_out") and mapIs(VERMILION), where())
  F.check("Hub Pass out of Kanto", passToHub("kanto_pass"), where())
  F.check("cross to Johto", cross(JOHTO, 1, GOLDENROD_STATION, "johto"), where())
  F.check("walked out of the station", walkOutDown("station_out"), where())
  base = snapshot()
  local function after(tag, how, want)
    local s = snapshot()
    F.L(string.format("  %s: after %s %s", tag, how, fmt(s)))
    F.shot(tag .. "_after")
    F.check(tag .. ": " .. how .. " lands in Johto", mapIs(want), where())
    F.check(tag .. ": the saved region is still Johto", s.region == JOHTO, "region=" .. s.region)
    F.check(tag .. ": the escape warp is untouched", s.escape == stale, s.escape .. " vs " .. stale)
    F.check(tag .. ": nobody lost or added", s.mons == base.mons and s.pc == base.pc, fmt(s))
  end

  F.check("teleport: Teleport from the party menu", teleport("teleport"), where())
  after("teleport", "Teleport", NEW_BARK)
  F.check("teleport: the field is walkable", W.walkable("teleport"))

  F.check("whiteout: the lost battle returns to the field", whiteOut("whiteout"), where())
  after("whiteout", "the whiteout", NEW_BARK_HOUSE)

  F.check("hof: the Johto induction reaches the front end and Continues", hallOfFame("hof"), where())
  awaitControl(1200)
  after("hof", "the Hall of Fame", NEW_BARK)

  -- The first cave door in Johto replaces the warp, so the rope stays in Johto.
  local caved = warp(ROUTE33, ROUTE33.door, "route33_door") and walkInto(UNION_CAVE, "union")
  eg, em = escapeXY()
  F.check("cave: walked into Union Cave; the escape warp names Route 33",
    caved and eg == ROUTE33.g and em == ROUTE33.m, escape())
  if caved then
    F.check("cave: the Escape Rope took the player out", escapeRope("cave_rope"), where())
    F.check("cave: the Escape Rope lands on Route 33", mapIs(ROUTE33), where())
    F.check("cave: the saved region is still Johto", region() == JOHTO, "region=" .. region())
  end
end

-- One run plays both within the sweep's frame budget; PW_CASE_NAME picks one half to debug it.
local CASES = {
  EscapeWarpAcrossRegions = function()
    marineCase()
    F.check("Hub Pass out of Hoenn before the return case", passToHub("between_pass"), where())
    returnCase()
  end,
  EscapeWarpAcrossRegions_Marine = marineCase,
  EscapeWarpAcrossRegions_Return = returnCase,
}

F.run(function()
  local body = CASES[CASE]
  if not body then F.check("known case " .. CASE, false); F.finish(); return end
  if not F.boot(HUB[1]) then F.check("boot to the hub", false); F.finish(); return end
  setup()
  body()
  F.L(string.format("  frames used: %d", frames))
  F.finish()
end)
