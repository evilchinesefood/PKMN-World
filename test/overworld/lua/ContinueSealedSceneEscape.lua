-- Save, soft reset, Continue inside a scene the player cannot simply walk out of.
--
-- The lane-1 saves suites cut the power (client.reboot_core) in a handful of places. This one uses
-- the player's own soft reset (A+B+Start+Select held in the overworld) and aims it at the rooms this
-- hack added or ported where the way out is a script, a trainer or one warp tile: each League's
-- first Elite Four room (Hoenn Sidney, Kanto Lorelei, Johto Will), Mt. Silver's summit before Red,
-- the S.S. Aqua's deck, Trainer Tower 1F and Trainer Hill 1F.
--
-- A fresh warp into the same room is the control for every scene, so the suite compares a resumed
-- room against a room entered normally rather than against a hand-written expectation: the live
-- object table, the walkability of the four neighbouring tiles and the player's own tile must match,
-- control must come back, a step must land, and the party, money and play time must survive.
--
-- PW_SEALED_ONLY=<text> (runner --env) runs only matching scenes.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/ContinueSealedSceneEscape.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "ContinueSealedSceneEscape")

local HUB_GROUP = 100
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local SAVE_STATUS_OK = 1
local CONTEXT_RUNNING = 0
local PARTY_SIZE = 6
local ONLY = os.getenv("PW_SEALED_ONLY")

-- group, map num, a warp id that lands in the room, and the directions to try to get off the warp
-- tile the debug warp lands on (the save, the object read and the walkability probe all happen on
-- the tile the first landed step reaches, so the control and resumed reads share one tile).
-- Each warp 0 and its away order were picked from the layout's own blockdata, so the first step
-- lands on an open interior tile and never back onto a warp (see the suite's MANIFEST entry).
local SCENES = {
  { tag = "Hoenn Sidney's room",  grp = 16, map = 0,  warp = 0, away = { "Up", "Left", "Right", "Down" } },
  { tag = "Kanto Lance's room",   grp = 35, map = 78, warp = 0, away = { "Up", "Left", "Right", "Down" } },
  { tag = "Johto Will's room",    grp = 99, map = 5,  warp = 0, away = { "Up", "Left", "Right", "Down" } },
  { tag = "Mt. Silver summit",    grp = 97, map = 8,  warp = 0, away = { "Up", "Left", "Right", "Down" } },
  { tag = "Trainer Tower 1F",     grp = 36, map = 1,  warp = 0, away = { "Down", "Right", "Up", "Left" } },
  { tag = "Trainer Hill 1F",      grp = 26, map = 61, warp = 0, away = { "Down", "Left", "Right", "Up" } },
  { tag = "S.S. Aqua cabin",      grp = 95, map = 3,  warp = 0, away = { "Down", "Left", "Right", "Up" } },
  { tag = "S.S. Aqua lower deck", grp = 95, map = 1,  warp = 0, away = { "Up", "Down", "Left", "Right" } },
}

local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function warp(g, m, w, tag)
  local gh, gt, go = d(g)
  local mh, mt, mo = d(m)
  local wh, wt, wo = d(w)
  return F.warpTo(gh, gt, go, mh, mt, mo, wh, wt, wo, g, m, tag)
end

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
local MOVE_TACKLE = 33
local function createMon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, MOVE_TACKLE)
  for _ = 1, 3 do le16(b, 0) end
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
  return F.r8(S.gPartiesCount)
end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function awaitControl(budget)
  for i = 1, budget or 900 do
    if hasControl() then return true end
    if i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end

local function partyHash()
  local n = F.r8(S.gPartiesCount)
  local h = n
  for i = 0, n * S.Pokemon.size - 1, 4 do h = (h * 31 + F.r32(S.gParties + i)) & 0xFFFFFFFF end
  return h
end

-- Every live object event, keyed by local id so a resumed room can be compared with a freshly
-- entered one without depending on slot order. `active` is not `visible`
-- (test/overworld/README.md section 9), so read invisible from flags1 bit 5 rather than treating an
-- active-but-pocketed object as present.
local function objectTable()
  local t = {}
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) ~= 0 then
      t[F.r8(b + S.ObjectEvent.localId)] = {
        x = F.rs16(b + S.ObjectEvent.x) - 7,
        y = F.rs16(b + S.ObjectEvent.y) - 7,
        hidden = ((F.r8(b + S.ObjectEvent.flags1) >> 5) & 1) == 1,
      }
    end
  end
  return t
end

-- The roster: which objects are live and whether each is shown. No amount of NPC walking changes
-- it, so a resumed room must reproduce it exactly.
local function roster(t)
  local ids = {}
  for id in pairs(t) do ids[#ids + 1] = id end
  table.sort(ids)
  local out = {}
  for _, id in ipairs(ids) do
    out[#out + 1] = string.format("%d=%s", id, t[id].hidden and "hidden" or "shown")
  end
  return table.concat(out, " ")
end

-- Tiles of the objects `keep` selects, sorted by local id.
local function tiles(t, keep)
  local ids = {}
  for id in pairs(t) do if keep == nil or keep[id] then ids[#ids + 1] = id end end
  table.sort(ids)
  local out = {}
  for _, id in ipairs(ids) do out[#out + 1] = string.format("%d@(%d,%d)", id, t[id].x, t[id].y) end
  return table.concat(out, " ")
end

-- Objects read twice, 60 frames apart, so an NPC that walks on its own can be told from one the
-- game placed. SSAqua_B1F's sailor is MOVEMENT_TYPE_WALK_SEQUENCE_UP_RIGHT_LEFT_DOWN and roams a
-- 4x4 range, so its tile differs between any two observations and says nothing about the save.
-- `still` holds only the objects that did not move between the two reads.
local function objectsSettled()
  local a = objectTable()
  F.idle(60)
  local b = objectTable()
  local still = {}
  for id, o in pairs(b) do
    if a[id] and a[id].x == o.x and a[id].y == o.y then still[id] = true end
  end
  return b, still
end

-- Which of the four neighbours a real step can enter, probed by stepping and stepping back. Run
-- only once control is back; it moves the player, so both the control and the resumed read do the
-- same thing in the same order.
local BACK = { Up = "Down", Down = "Up", Left = "Right", Right = "Left" }
local function neighbours()
  local out = {}
  for _, dir in ipairs({ "Up", "Down", "Left", "Right" }) do
    local x0, y0 = F.pos()
    local moved = F.step(dir)
    if moved then
      F.step(BACK[dir])
      local x1, y1 = F.pos()
      -- Only count the probe when the walk back restored the tile; a one-way tile (a ledge, a
      -- warp) would otherwise desync the rest of the probe.
      out[#out + 1] = dir .. "=" .. ((x1 == x0 and y1 == y0) and "open" or "oneway")
    else
      out[#out + 1] = dir .. "=wall"
    end
  end
  return table.concat(out, " ")
end

local function snapshot()
  local x, y = F.pos()
  local objs, still = objectsSettled()
  return {
    grp = F.grp(), map = F.mapn(), x = x, y = y,
    party = partyHash(), n = F.r8(S.gPartiesCount), money = F.money(),
    region = F.r8(F.sb2() + S.SaveBlock2.currentRegion),
    objects = objs, still = still, roster = roster(objs),
  }
end

local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  if not awaitControl(600) then return "nocontrol" end
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == SAVE_STATUS_OK and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end

-- The player's own soft reset: A+B+Start+Select held in the overworld.
local function softReset()
  for _ = 1, 10 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
end

local function scene(sc)
  if ONLY and not sc.tag:find(ONLY, 1, true) then return end
  F.L("== " .. sc.tag .. " ==")

  -- Control: enter the room the normal way and read it with control in hand.
  if not warp(sc.grp, sc.map, sc.warp, sc.tag .. " control") then
    F.check(sc.tag .. ": warped in for the control read", false, where()); return
  end
  F.check(sc.tag .. ": control returns on a fresh entry", awaitControl(900), where())
  F.idle(30)
  if F.reportCrash(sc.tag .. " fresh") then F.check(sc.tag .. ": no crash on a fresh entry", false); return end

  -- Step off the warp tile the debug warp lands on.
  local stepped
  for _, dir in ipairs(sc.away) do
    if F.step(dir) then stepped = dir; break end
  end
  F.check(sc.tag .. ": stepped off the arrival warp tile", stepped ~= nil, where())
  if not stepped then return end
  F.L("  stepped " .. stepped .. " to " .. where())
  F.check(sc.tag .. ": the step stayed on the room's map",
    F.grp() == sc.grp and F.mapn() == sc.map, where())
  if F.grp() ~= sc.grp or F.mapn() ~= sc.map then return end

  F.shot(sc.tag:gsub("[^%w]", "_") .. "_fresh")
  local freshNb = neighbours()
  -- Read the objects AFTER the walkability probe in both phases: a step runs the camera update's
  -- TrySpawnObjectEvents, so a table read before any step would not compare with one read after.
  local fresh = snapshot()
  F.L("  fresh  " .. string.format("%d/%d (%d,%d) roster=%s tiles=%s", fresh.grp, fresh.map, fresh.x, fresh.y,
    fresh.roster, tiles(fresh.objects)))
  F.L("  fresh  neighbours " .. freshNb)

  -- Save on the tile the control read ended on, then soft reset and Continue.
  local before = fresh
  local status = driveSave()
  F.check(sc.tag .. ": the room offers Save and it lands", status == "done", status)
  if status ~= "done" then return end

  softReset()
  F.idle(90)
  local booted = F.boot(nil, true)
  F.check(sc.tag .. ": Continue after the soft reset reached the field", booted, where())
  if not booted then F.shot(sc.tag:gsub("[^%w]", "_") .. "_stuck"); return end
  F.idle(30)
  if F.reportCrash(sc.tag .. " continue") then F.check(sc.tag .. ": no crash on Continue", false); return end

  local x, y = F.pos()
  F.check(sc.tag .. ": same map and tile", F.grp() == before.grp and F.mapn() == before.map
    and x == before.x and y == before.y, where())
  F.check(sc.tag .. ": control returns", awaitControl(900), where())
  F.shot(sc.tag:gsub("[^%w]", "_") .. "_resumed")

  local nb = neighbours()
  local after = snapshot()
  F.L("  after  " .. string.format("%d/%d (%d,%d) roster=%s tiles=%s", after.grp, after.map, after.x, after.y,
    after.roster, tiles(after.objects)))
  F.L("  after  neighbours " .. nb)
  F.check(sc.tag .. ": same party", after.party == before.party and after.n == before.n,
    string.format("%08X/%d vs %08X/%d", after.party, after.n, before.party, before.n))
  F.check(sc.tag .. ": same money", after.money == before.money, after.money .. " vs " .. before.money)
  F.check(sc.tag .. ": same campaign region", after.region == before.region,
    after.region .. " vs " .. before.region)
  F.check(sc.tag .. ": the same objects are live and shown as on a fresh entry",
    after.roster == fresh.roster, after.roster .. " vs " .. fresh.roster)
  local keep = {}
  for id in pairs(fresh.still) do if after.still[id] then keep[id] = true end end
  local tAfter, tFresh = tiles(after.objects, keep), tiles(fresh.objects, keep)
  F.check(sc.tag .. ": every object that holds still comes back on its own tile",
    tAfter == tFresh, tAfter .. " vs " .. tFresh)
  F.check(sc.tag .. ": the same tiles are walkable as on a fresh entry", nb == freshNb,
    nb .. " vs " .. freshNb)
  F.check(sc.tag .. ": at least one neighbour is walkable", nb:find("open") ~= nil, nb)
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  -- Instant text, so the save dialog and every message page at one speed.
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3)
  F.check("a Pokemon leads the party", createMon(25, 50) == 1, "n=" .. F.r8(S.gPartiesCount))

  for _, sc in ipairs(SCENES) do
    local ok, err = pcall(scene, sc)
    if not ok then F.check(sc.tag .. ": ran without a Lua error", false, tostring(err)) end
  end
  F.finish()
end)
