-- Back-and-forth walkers next to one-cell pockets: the player always keeps a way out.
--
-- Route 39's Derek (object 4, WALK_LEFT_AND_RIGHT, range 6) walks from his home (29,40) to (23,40)
-- and back. (29,40) is walled above and to the right; below it a ledge drops onto (29,42), where the
-- night Magnemite (object 13) stands. A night world campaign stood on (29,40) when Derek came home
-- and gave up there, because its path finder treats an object on a ledge landing as a wall. The
-- game does not: GetLedgeJumpDirection (ShouldJumpLedge) never looks at objects, as in pokeemerald,
-- so the hop lands on the Magnemite's cell and the player walks off it. The cases ride the Acro
-- Bike, so no follower takes Derek's bump: beaten, Derek walks in place against the player;
-- unbeaten, he battles them and then stands on (28,40) for good. Each case hops the ledge.
--
-- Eugene's home (22,42) on Route 39 is played the same way (a way out to the west). The Bug Contest
-- Pinsir (object 15, WALK_UP_AND_DOWN, range 5) walks from (35,46) into the one-cell pocket (35,42)
-- and walks in place there for good against the wall above, four steps after it spawns. The
-- contest case enters at the gate with real input, finds the pocket held, walks out of view so the
-- Pinsir despawns, and comes back while it respawns at home: it holds the pocket again before the
-- player gets there, so the player is never pinned inside. ValidatePinTraps.py checks every walker
-- from the map data.
--
-- Setup is debug only: warps, the clock (22:30 on Route 39), trainer flags, the Acro Bike, the region.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "WalkerPocketTraps")

local CONTEXT_RUNNING = 0
local TRAINER_FLAGS_START, JOHTO_EXT_TRAINER_ID_OFFSET = 0x500, 1727
local TRAINER_EUGENE, TRAINER_RUTH, TRAINER_DEREK_JT = 930, 946, 1749
local NIGHT_HOUR, DAY_HOUR = 22, 14
local ITEM_ACRO_BIKE = 708
local AVATAR_BIKES = 0x06
local FOLLOWER = 0xFE

local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end

-- Trainer defeat flags, as TrainerIdToDefeatFlag files them: the alias block in SaveBlock1, the
-- Johto route block in SaveBlock3.johtoTrainerFlags.
local function trainerFlag(id, on)
  local a, bit
  if id >= JOHTO_EXT_TRAINER_ID_OFFSET then
    local n = id - JOHTO_EXT_TRAINER_ID_OFFSET
    a, bit = F.sb3() + S.SaveBlock3.johtoTrainerFlags + n // 8, n % 8
  else
    local n = TRAINER_FLAGS_START + id
    a, bit = F.sb1() + S.SaveBlock1.flags + n // 8, n % 8
  end
  local v = F.r8(a)
  F.w8(a, on and (v | (1 << bit)) or (v & ~(1 << bit)))
end

-- gLocalTime = sRtc - localTimeOffset, so winding the offset forward winds the clock back. Lands
-- on :30 and zeroes gTimeUpdateCounter so the next frame's tick applies it (JohtoDayNightLive).
local function setHour(hour)
  local off = F.sb2() + S.SaveBlock2.localTimeOffset
  local h, m = F.rs8(S.gLocalTime + S.Time.hours), F.rs8(S.gLocalTime + S.Time.minutes)
  local delta = ((h * 60 + m) - (hour * 60 + 30)) % (24 * 60)
  local newMin, carry = F.rs8(off + S.Time.minutes) + delta % 60, 0
  if newMin >= 60 then newMin, carry = newMin - 60, 1 end
  F.w8(off + S.Time.minutes, newMin % 60)
  F.w8(off + S.Time.hours, (F.rs8(off + S.Time.hours) + delta // 60 + carry) % 24)
  F.w16(S.gTimeUpdateCounter, 0)
end
local function hour() return F.rs8(S.gLocalTime + S.Time.hours) end

local function objPos(localId)
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 and (F.r8(b + S.ObjectEvent.flags1) & 0x20) == 0
        and F.r8(b + S.ObjectEvent.localId) == localId then
      return F.rs16(b + S.ObjectEvent.x) - 7, F.rs16(b + S.ObjectEvent.y) - 7
    end
  end
end

-- Run a few bytes of event script in the global context (debug setup only).
local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  F.idle(20)
end
local function addItem(id, qty) runScript({ 0x44, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }) end

local function onBike() return (F.r8(S.gPlayerAvatar) & AVATAR_BIKES) ~= 0 end
local function followerOut() return objPos(FOLLOWER) ~= nil end

-- Select rides the registered Acro Bike; a follower goes back in its ball while the player rides.
local function mount(tag)
  for _ = 1, 3 do
    if onBike() then break end
    F.press("Select", 2); F.idle(60)
  end
  return F.check(tag .. ": riding the bike, follower in its ball", onBike() and not followerOut(),
    string.format("bike=%s follower=%s", tostring(onBike()), tostring(followerOut())))
end

local function opos(id) local x, y = objPos(id); return tostring(x) .. "," .. tostring(y) end

local function setParty()
  F.dbg(); F.idle(60)
  for _ = 1, 2 do F.press("Down", 3); F.idle(16) end
  F.press("A", 3); F.idle(60)
  for _ = 1, 9 do F.press("Down", 3); F.idle(16) end
  F.press("A", 3); F.idle(180)
  for _ = 1, 6 do F.press("B", 3); F.idle(20) end
end

-- Debug warp to the map, then pin the arrival to (x, y) through sWarpDestination.
local function warpToCoords(g, m, x, y, tag)
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(g)); F.spin(d(m))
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
          if hasControl() then break end
          if i % 20 == 0 then F.press("B", 2) else F.idle(1) end
        end
        F.L(string.format("  WARP %s ok (%d,%d)", tag, px, py))
        return true
      end
    end
    F.bOut(5)
  end
  F.shot(tag .. "_warpfail")
  return false
end

-- Wait until cond() holds, up to n frames.
local function waitFor(n, cond)
  for f = 1, n do
    if cond() then return true, f end
    F.idle(1)
  end
  return cond(), n
end

-- One tile: hold the direction until the coordinates change, then let go, so a bike stops on the
-- next tile instead of coasting past it. A ledge hop lands before the wait ends.
local function tile(dir)
  local x0, y0 = F.pos()
  for _ = 1, 30 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 then F.idle(40); return true end
  end
  F.idle(4)
  return false
end

local function leg(tx, ty)
  for _ = 1, 80 do
    local x, y = F.pos()
    if x == tx and y == ty then return true end
    local dir
    if x < tx then dir = "Right" elseif x > tx then dir = "Left" elseif y < ty then dir = "Down" else dir = "Up" end
    if not tile(dir) then return false end
  end
  return false
end

-- Walk a route, waiting out an object in the way instead of giving up on the first bump.
local function patientRoute(points, budget)
  for _, p in ipairs(points) do
    while not leg(p[1], p[2]) do
      budget = budget - 30
      if budget <= 0 then return false end
      F.idle(30)
    end
  end
  return true
end

-- Try each direction once; true if a real step took the player off (x, y).
local function tryLeave(x, y)
  for _, dir in ipairs({ "Left", "Down", "Up", "Right" }) do
    tile(dir); F.idle(20)
    local px, py = F.pos()
    if px ~= x or py ~= y then return true, dir end
  end
  return false
end

-- Page a conversation and any battle to the end. A battle is won by zeroing the foe's HP once the
-- fight is running, as other suites do; the trap is about where the trainer stands afterwards.
local function talkThrough(tag)
  local battled, outcome, calm = false, nil, 0
  for f = 1, 12000 do
    if not F.ow() and F.battlers() > 0 then
      battled = true
      F.w16(S.gParties + 6 * S.Pokemon.size + S.Pokemon.hp, 0)
      F.w16(S.gBattleMons + S.BattlePokemon.size + S.BattlePokemon.hp, 0)
      F.w8(S.gActionSelectionCursor, 0)
    end
    if battled and F.ow() and not outcome then outcome = F.outcome() end
    calm = hasControl() and calm + 1 or 0
    if f > 30 and calm >= 60 then break end
    if f % 600 == 0 and F.reportCrash(tag .. f) then break end
    if calm == 0 and f % 16 == 0 then F.press((battled and F.ow()) and "B" or "A", 2) else F.idle(1) end
  end
  return battled, outcome
end

local function noCrash(tag)
  F.check(tag .. ": no crash screen", not F.crashScreen(), where())
end

-- Route 39 at night: enter (29,40) while Derek is west and heading west, wait for him to come home.
local function derekPocket(tag, beaten)
  setHour(NIGHT_HOUR); F.idle(4)
  if not F.check(tag .. ": warp to Route 39", warpToCoords(85, 2, 28, 36, tag), where()) then return end
  -- Set once Derek is home and out of sight of the arrival cell.
  trainerFlag(TRAINER_DEREK_JT, beaten)
  trainerFlag(TRAINER_RUTH, true)
  trainerFlag(TRAINER_EUGENE, true)
  if not mount(tag) then return end
  F.check(tag .. ": it is night (" .. hour() .. ":xx) and the Magnemite is on (29,42)",
    hour() >= 20 and select(2, objPos(13)) == 42, "hour=" .. hour() .. " magnemite=" .. opos(13))
  -- Go in behind Derek: he must be on x <= 25 walking west, and Ruth off (28,38).
  local lastX, ready = nil, false
  for _ = 1, 3000 do
    local dx = objPos(4)
    local rx, ry = objPos(3)
    if dx and lastX and dx < lastX and dx <= 25 and not (rx == 28 and ry == 38) then ready = true; break end
    if dx then lastX = dx end
    F.idle(1)
  end
  local entered = ready and patientRoute({ { 28, 38 }, { 28, 40 }, { 29, 40 } }, 300)
  if not F.check(tag .. ": walk into the pocket at (29,40) while Derek is away", entered and select(1, F.pos()) == 29
      and select(2, F.pos()) == 40, where()) then return end
  local home = waitFor(900, function() local x, y = objPos(4); return x == 28 and y == 40 end)
  F.idle(60)
  F.shot(tag .. "_derek_home")
  F.check(tag .. ": Derek comes home to (28,40)", home,
    "derek " .. opos(4) .. " follower " .. opos(FOLLOWER))
  -- Unbeaten, Derek sees the player as he turns at home and walks up for his battle.
  if not hasControl() then
    local battled, outcome = talkThrough(tag .. "_approach")
    F.check(tag .. ": Derek's approach battle is won", battled and outcome == 1,
      string.format("battled=%s outcome=%s derek %s", tostring(battled), tostring(outcome), opos(4)))
    F.shot(tag .. "_after_battle")
  end
  local left, dir = tryLeave(29, 40)
  if not left then
    F.face("Left"); F.press("A", 2); talkThrough(tag .. "_talk")
    F.shot(tag .. "_after_talk")
    left, dir = tryLeave(29, 40)
  end
  if not left then
    F.press("Start", 2); F.idle(60); F.press("B", 2); F.idle(60)
    waitFor(3700, function() return false end)
    left, dir = tryLeave(29, 40)
  end
  F.L(string.format("  %s: after the try at %s, Derek %s, Magnemite %s", tag, where(), opos(4), opos(13)))
  if left and dir == "Down" then
    -- The ledge hop lands on the Magnemite's cell: GetLedgeJumpDirection never looks at objects on
    -- the landing, as in pokeemerald. The player then walks off it.
    F.check(tag .. ": the hop lands on the night Magnemite's cell", select(2, objPos(13)) == 42 and select(2, F.pos()) == 42,
      where() .. " magnemite " .. opos(13))
    tile("Left"); F.idle(20)
    F.shot(tag .. "_off_the_landing")
    F.check(tag .. ": and walks off it to (28,42)", select(1, F.pos()) == 28 and select(2, F.pos()) == 42, where())
  end
  F.shot(tag .. "_last_try")
  noCrash(tag)
  F.check(tag .. ": the player leaves the pocket at night", left,
    where() .. " derek " .. opos(4) .. " dir " .. tostring(dir))
  return left
end

-- A pocket from the first audit's list: stand on (px,py), let the walker reach (wx,wy) or sit
-- where it stops, then leave on foot.
local function candidate(c)
  local tag = c.tag
  if c.night ~= nil then setHour(c.night and NIGHT_HOUR or DAY_HOUR); F.idle(4) end
  if not F.check(tag .. ": warp in", warpToCoords(c.g, c.m, c.ax, c.ay, tag), where()) then return end
  if not mount(tag) then return end
  local ok = true
  if c.wait then ok = waitFor(3000, function() return c.wait(objPos(c.id)) end) end
  ok = ok and patientRoute(c.path, 900)
  if not F.check(tag .. string.format(": stand on (%d,%d)", c.px, c.py), ok and select(1, F.pos()) == c.px
      and select(2, F.pos()) == c.py, where() .. " walker " .. opos(c.id)) then return end
  local came = waitFor(1500, function() local x, y = objPos(c.id); return x == c.wx and y == c.wy end)
  F.shot(tag .. "_held")
  F.L(string.format("  %s: walker %s after the wait (expected %d,%d: %s)", tag, opos(c.id), c.wx, c.wy, tostring(came)))
  F.check(tag .. string.format(": the walker reaches (%d,%d)", c.wx, c.wy), came, opos(c.id))
  local left, dir = tryLeave(c.px, c.py)
  if not left then F.idle(600); left, dir = tryLeave(c.px, c.py) end
  noCrash(tag)
  F.check(tag .. ": the player leaves on foot", left, where() .. " " .. tostring(dir))
end

local CANDIDATES = {
  -- Eugene (object 5) comes home to (22,42) from the east; ledges drop south and west of it.
  { tag = "route39_eugene", g = 85, m = 2, ax = 25, ay = 44, id = 5, night = false,
    wait = function(x) return x and x >= 27 end, path = { { 25, 43 }, { 25, 42 }, { 22, 42 } },
    px = 22, py = 42, wx = 23, wy = 42 },
}

-- The Bug Contest Pinsir (object 15, WALK_UP_AND_DOWN, range 5) walks north from (35,46) and walks
-- in place for good against the wall above (35,42), the one-cell pocket off (35,43). Enter the
-- contest at the gate with real input, walk to the pocket, then walk out of view so the Pinsir
-- despawns and come back while it respawns at home.
local GATE_G, GATE_M, CONTEST_G, CONTEST_M = 83, 7, 83, 5
local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_SYS_BUG_CONTEST_MODE = 0x948 + 0x21
local REGION_JOHTO = 2
local WALK_IN_PLACE_UP = 0x1E
local function sb1Flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  if on == nil then return (F.r8(a) & m) ~= 0 end
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function setJohto()
  F.w32(S.gCurrentRegion, REGION_JOHTO)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_JOHTO)
end
local function inContest() return F.grp() == CONTEST_G and F.mapn() == CONTEST_M end
local function action(localId)
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 and F.r8(b + S.ObjectEvent.localId) == localId then return F.r8(b + 0x1C) end
  end
end

local function contestPinsir()
  local tag = "contest_pinsir"
  setHour(DAY_HOUR); F.idle(4)
  setJohto()
  sb1Flag(FLAG_SYS_POKEMON_GET, true)
  if not F.check(tag .. ": warp to the National Park gate", F.warpTo(0, 8, 3, 0, 0, 7, 0, 0, 0, GATE_G, GATE_M, "gate"), where()) then return end
  setJohto()
  F.leg(4, 2); F.face("Left"); F.press("A", 3); F.idle(40)
  for _ = 1, 400 do
    F.press("A", 2); F.idle(18)
    if inContest() and F.ow() then break end
  end
  for i = 1, 40 do F.press("B", 3); F.idle(20); if i % 5 == 0 and F.ensureFree() then break end end
  F.check(tag .. ": the attendant lets the player into the contest", inContest() and sb1Flag(FLAG_SYS_BUG_CONTEST_MODE), where())
  F.L(string.format("  %s: arrived at %s, Pinsir %s, follower %s", tag, where(), opos(15), opos(FOLLOWER)))
  local function approach(step)
    local ok = patientRoute({ { 13, 43 }, { 34, 43 }, { 35, 43 } }, 600)
    F.idle(30)
    local x, y = objPos(15)
    local seen = {}
    for _ = 1, 64 do seen[action(15) or -1] = true; F.idle(1) end
    F.check(tag .. ": " .. step .. ", the player reaches (35,43)", ok, where())
    F.check(tag .. ": " .. step .. ", the Pinsir already holds the pocket (35,42), walking in place against the wall",
      x == 35 and y == 42 and seen[WALK_IN_PLACE_UP] and select(2, objPos(15)) == 42,
      string.format("pinsir %s walk in place up %s", opos(15), tostring(seen[WALK_IN_PLACE_UP])))
    tile("Up"); F.idle(20)
    F.check(tag .. ": " .. step .. ", the pocket stays shut to the player", select(2, F.pos()) == 43, where())
  end
  approach("first walk")
  F.shot(tag .. "_pocket_held")
  -- Out of view of (35,46) and (35,42) the Pinsir despawns; it respawns at home when seen again.
  local away = patientRoute({ { 34, 43 }, { 14, 43 } }, 600)
  F.check(tag .. ": walking west out of view despawns the Pinsir", away and objPos(15) == nil,
    where() .. " pinsir " .. opos(15))
  approach("back again")
  F.press("Start", 2); F.idle(40)
  F.shot(tag .. "_start_menu")
  F.press("B", 2); F.idle(30)
  noCrash(tag)
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  setParty()
  addItem(ITEM_ACRO_BIKE, 1)
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_ACRO_BIKE)
  F.idle(60)
  derekPocket("derek_beaten", true)
  derekPocket("derek_unbeaten", false)
  for _, c in ipairs(CANDIDATES) do candidate(c) end
  contestPinsir()
  F.finish()
end)
