-- A random Match Call must not ring inside a Safari Zone. MapAllowsMatchCall (src/match_call.c)
-- refuses on one map section, MAPSEC_SAFARI_ZONE, which is Hoenn's zone only. This game has three
-- Safari Zones: Hoenn's (MAPSEC_SAFARI_ZONE), Kanto's FRLG zone (MAPSEC_KANTO_SAFARI_ZONE) and
-- Johto's HGSS zone (MAPSEC_SAFARI_ZONE_GATE). All three are MAP_TYPE_ROUTE, so
-- Overworld_MapTypeAllowsTeleportAndFly lets a call through, and only Hoenn's is named in the
-- refusal. The Bug-Catching Contest was closed off the other way round, inside
-- Overworld_MapTypeAllowsTeleportAndFly, so the two ported zones are the only step-limited
-- minigames a Hoenn trainer can phone into.
--
-- No suite had rung a call in any Safari Zone. PhoneMatchCallRegions paces cities.
--
-- The trigger is the real one: TryStartMatchCall on the player's own tenth step. Only the clock
-- gate is stood down -- sMatchCallState.minutes is held above the local time so
-- UpdateMatchCallMinutesCounter answers yes on every tenth step instead of once per ten RTC
-- minutes, which is what a player walking for ten minutes gets. The 30%/60% roll, the map test and
-- the trainer selection all run untouched, and a Lightning Rod lead (Rhyhorn) doubles the roll, so
-- a zone that allows calls rings inside a few dozen steps. VAR_REPEL_STEP_COUNT is topped up so
-- grass encounters do not interrupt the pacing.
--
-- Segment A (Mossdeep City) is the control that proves the lever and the no-regression half: a call
-- must ring where the shipped game allows one. Segment B is Hoenn's zone, where the shipped refusal
-- must hold. Segments C and D are Kanto's and Johto's zones.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/MatchCallSafariZonesRefuse.lua <rom>
--      --out <dir> --timeout 1800 [--env PW_SAFARI_CALL_SEED=<n>]

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(require("symbols"), "MatchCallSafariZonesRefuse")

local HUB = 100
local MOSSDEEP, MOSSDEEP_CENTER_DOOR = { 0, 6 }, 2
local SAFARI_HOENN, SAFARI_HOENN_WARP = { 26, 3 }, 0          -- SafariZone_South
local SAFARI_KANTO, SAFARI_KANTO_WARP = { 35, 63 }, 0         -- SafariZone_Center_Frlg
local SAFARI_JOHTO, SAFARI_JOHTO_WARP = { 96, 4 }, 0          -- SafariZone_Enterance
local FLAG_HAS_MATCH_CALL = 0x12F
local FLAG_ADDED_MATCH_CALL_TO_POKENAV = 0x130
local TRAINER_REGISTERED_FLAGS_START = 0x15C
local FLAG_SYS_POKENAV_GET = 0x94A
local FLAG_BADGE01_GET = 0x94F
local VAR_REPEL_STEP_COUNT = 0x4021
local REGISTERED = { 0, 1, 2, 3, 4 }
local CONTEXT_RUNNING = 0
local PACE_STEPS = tonumber(os.getenv("PW_SAFARI_CALL_STEPS") or "") or 400
local seed = tonumber(os.getenv("PW_SAFARI_CALL_SEED") or "") or 2618

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function varAddr(id)
  if id >= 0xA000 then return F.sb3() + S.SaveBlock3.regionVars + (id - 0xA000) * 2 end
  return F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2
end
local function setVar(id, v) F.w16(varAddr(id), v) end
local function flagAddr(id) return F.sb1() + S.SaveBlock1.flags + id // 8, id % 8 end
local function flagGet(id) local a, b = flagAddr(id); return (F.r8(a) >> b) & 1 == 1 end
local function flagSet(id) local a, b = flagAddr(id); F.w8(a, F.r8(a) | (1 << b)) end
local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function warp(m, w, tag)
  local gh, gt, go = d(m[1]); local mh, mt, mo = d(m[2]); local wh, wt, wo = d(w)
  return F.warpTo(gh, gt, go, mh, mt, mo, wh, wt, wo, m[1], m[2], tag)
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
-- A ring is StartMatchCall's own task, which is what IsMatchCallTaskActive looks for. "The field
-- controls are locked" is NOT the test: a stale lock left by something else reads the same way, and
-- a first draft of this suite scored a ring on the frame it entered the Kanto zone having walked no
-- steps at all. Task.func holds a Thumb pointer, so mask the low bit before comparing.
local function ringing()
  for i = 0, S.Task.count - 1 do
    local t = S.gTasks + i * S.Task.stride
    if F.r8(t + S.Task.isActive) ~= 0 and (F.r32(t + S.Task.func) & ~1) == (S.ExecuteMatchCall & ~1) then
      return true
    end
  end
  return false
end

-- Stand the ten-minute clock gate down (see the header). Written every poll because
-- UpdateMatchCallMinutesCounter overwrites it with the local time each time it answers yes.
local function openClockGate() F.w32(S.sMatchCallState, 0x7FFFFF00) end
local function topRepel() setVar(VAR_REPEL_STEP_COUNT, 250) end

local rng = seed
local function rand(n) rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF; return rng % n end
local MASH = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }

-- Pace a named row with no warp on it, so a 400-step walk cannot leave the map (PhoneMatchCallRegions
-- paces the same way, and for the same reason).
local function pace(tag, maxSteps, row, mash)
  local g, m = F.grp(), F.mapn()
  local x0, x1, ry = row[1], row[2], row[3]
  local dir, steps = "Left", 0
  for _ = 1, maxSteps * 4 do
    if steps >= maxSteps then break end
    openClockGate(); topRepel()
    if F.reportCrash(tag) then return steps, "crash" end
    if ringing() then
      F.idle(90)                              -- let the window and its spinning icon draw
      F.shot(tag .. "_ringing")
      F.L(string.format("  %s: RANG after %d steps at %s", tag, steps, where()))
      local pressed = 0
      for _ = 1, 400 do
        if hasControl() then break end
        if F.reportCrash(tag .. "_call") then return steps, "crash" end
        if mash then F.press(MASH[rand(#MASH) + 1], 1 + rand(3)); F.idle(rand(6))
        else F.press("A", 2); F.idle(20) end
        pressed = pressed + 1
      end
      for _ = 1, 60 do
        if hasControl() then break end
        F.press("B", 2); F.idle(16)
      end
      F.L(string.format("    answered with %d presses, control=%s", pressed, tostring(hasControl())))
      return steps, "rang"
    end
    if not F.ow() then                      -- a wild battle slipped past the Repel: fight it off
      for _ = 1, 400 do
        if F.ow() then break end
        F.press("B", 2); F.idle(12)
      end
      F.idle(60)
    end
    if F.grp() ~= g or F.mapn() ~= m then return steps, "left-map" end
    if not hasControl() then F.press("B", 2); F.idle(20) end
    local x, y = F.pos()
    -- Get onto the row BEFORE stepping sideways. Every zone's arrival warp sits on the row the
    -- player lands on, and the row below is where its neighbouring warp tiles are, so a sideways
    -- step taken first can warp straight back out of the map.
    if y ~= ry then
      if F.step(y > ry and "Up" or "Down") then steps = steps + 1
      elseif F.step(dir) then steps = steps + 1
      else dir = (dir == "Left") and "Right" or "Left" end
    else
      if x <= x0 then dir = "Right" elseif x >= x1 then dir = "Left" end
      if F.step(dir) then steps = steps + 1 else dir = (dir == "Left") and "Right" or "Left" end
    end
  end
  return steps, "silent"
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  F.idle(20)
end
local function createMon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for _ = 1, 4 do le16(b, 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function registrations()
  local t = {}
  for _, i in ipairs(REGISTERED) do t[#t + 1] = flagGet(TRAINER_REGISTERED_FLAGS_START + i) and "1" or "0" end
  return table.concat(t)
end

local function zone(tag, map, warpId, wantRing, row, mash)
  F.check(tag .. ": warped in", warp(map, warpId, tag), where())
  for _ = 1, 40 do if hasControl() then break end; F.press("B", 2); F.idle(16) end
  F.check(tag .. ": control before pacing", hasControl(), where())
  local money, regs = F.money(), registrations()
  local steps, verdict = pace(tag, PACE_STEPS, row, mash)
  F.L(string.format("  %s: %d steps, verdict %s at %s", tag, steps, verdict, where()))
  F.check(tag .. ": the walk was not cut short", verdict ~= "crash" and verdict ~= "left-map",
    verdict .. " after " .. steps .. " steps at " .. where())
  F.check(tag .. ": " .. steps .. " steps walked", steps >= PACE_STEPS or verdict == "rang",
    "steps=" .. steps)
  if wantRing then
    F.check(tag .. ": a Match Call rang where the game allows one", verdict == "rang", verdict)
  else
    F.check(tag .. ": no Match Call rang in a Safari Zone", verdict ~= "rang",
      verdict .. " at " .. where())
  end
  F.check(tag .. ": control on the field", hasControl(), where())
  F.check(tag .. ": the field is walkable", F.ensureFree(), where())
  F.check(tag .. ": money unchanged", F.money() == money, F.money() .. " vs " .. money)
  F.check(tag .. ": registrations unchanged", registrations() == regs, registrations())
  F.shot(tag .. "_after")
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  F.L("  seed=" .. seed .. " steps=" .. PACE_STEPS)
  createMon(111, 50)                               -- Rhyhorn: Lightning Rod doubles the call roll
  for i = 0, 4 do flagSet(FLAG_BADGE01_GET + i) end
  for _, f in ipairs({ FLAG_SYS_POKENAV_GET, FLAG_HAS_MATCH_CALL, FLAG_ADDED_MATCH_CALL_TO_POKENAV }) do flagSet(f) end
  for _, i in ipairs(REGISTERED) do flagSet(TRAINER_REGISTERED_FLAGS_START + i) end

  -- Each row is clear of warps in the layout's blockdata, and lies away from the arrival warp so
  -- the pacer's first move is off it. Mossdeep repeats PhoneMatchCallRegions' proven warp and row.
  zone("mossdeep", MOSSDEEP, MOSSDEEP_CENTER_DOOR, true, { 20, 34, 17 }, false)
  zone("safari_hoenn", SAFARI_HOENN, SAFARI_HOENN_WARP, false, { 18, 31, 36 }, false)
  zone("safari_kanto", SAFARI_KANTO, SAFARI_KANTO_WARP, false, { 12, 38, 28 }, true)
  zone("safari_johto", SAFARI_JOHTO, SAFARI_JOHTO_WARP, false, { 12, 16, 5 }, false)
  F.finish()
end)
