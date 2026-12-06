-- Live-map walking and talking helpers for suites that play by real input (stress pass 19).
--
-- go() plans on the loaded map grid with the game's movement rules (collision bits, the elevation
-- mismatch test, ledges, Surf on and off) and walks it one coordinate-verified tile at a time,
-- replanning after anything that stops a step. through() walks onto a warp tile (holding `push` for
-- an arrow warp) and waits for the next map; legs() chains those across rooms. talk() reads every
-- text page from gStringVar4 and can answer the first Yes/No. Also: flags, vars, the clock
-- (SaveBlock2.localTimeOffset), Items pocket writes and quantities, script injection for setup, the
-- Start-menu save and a soft reset.
--
-- local W = require("livewalk").new(S, F, seed)

local M = {}

function M.new(S, F, seed)
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local POCKET_ITEMS = 0
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local AVATAR_SURFING = 1 << 3
local OBJ_FOLLOWER, OBJ_PLAYER = 0xFE, 0xFF
local rng = seed or 1
local function rand(n)
  rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF
  return (rng >> 8) % n
end

local SURFABLE = {}
for _, b in ipairs({ 16, 17, 18, 19, 20, 21, 25, 34, 42, 44, 45, 80, 81, 82, 83, 108, 109, 111 }) do SURFABLE[b] = true end
local JUMP = { [56] = { 1, 0 }, [57] = { -1, 0 }, [58] = { 0, -1 }, [59] = { 0, 1 } }
-- MB_CRACKED_FLOOR_HOLE and MB_CRACKED_FLOOR drop a walking player to the floor below.
local AVOID = { [102] = true, [210] = true }
local DIRS = { { "Right", 1, 0 }, { "Left", -1, 0 }, { "Down", 0, 1 }, { "Up", 0, -1 } }

-- ---- state -------------------------------------------------------------------------------------
local function flagGet(id) return (F.r8(F.sb1() + S.SaveBlock1.flags + (id // 8)) & (1 << (id % 8))) ~= 0 end
local function flagSet(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function varGet(id) return F.r16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2) end
local function varSet(id, v) F.w16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2, v) end
local function mapIs(t) return F.grp() == t.g and F.mapn() == t.m end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function surfing() return (F.r8(S.gPlayerAvatar) & AVATAR_SURFING) ~= 0 end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function awaitControl(budget)
  local calm = 0
  for i = 1, budget or 600 do
    calm = hasControl() and calm + 1 or 0
    if calm >= 10 then return true end
    if calm == 0 and i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end

-- clock: gLocalTime = RTC - localTimeOffset
local function clock()
  return F.rs16(S.gLocalTime + S.Time.days), F.rs8(S.gLocalTime + S.Time.hours), F.rs8(S.gLocalTime + S.Time.minutes)
end
local function clockText() local d, h, m = clock(); return string.format("day %d %02d:%02d", d, h, m) end
local function tick() F.w16(S.gTimeUpdateCounter, 0); F.idle(8) end
local function advance(minutes)
  local off = F.sb2() + S.SaveBlock2.localTimeOffset
  local total = F.rs16(off + S.Time.days) * 1440 + F.rs8(off + S.Time.hours) * 60 + F.rs8(off + S.Time.minutes) - minutes
  local d = total // 1440
  local r = total - d * 1440
  F.w16(off + S.Time.days, d & 0xFFFF); F.w8(off + S.Time.hours, r // 60); F.w8(off + S.Time.minutes, r % 60)
  tick()
end
local function setTime(h, m)
  tick()
  local _, ch, cm = clock()
  advance(((h * 60 + m) - (ch * 60 + cm)) % 1440)
end

-- ---- live map ----------------------------------------------------------------------------------
local function tile(x, y)
  local L = S.gBackupMapLayout
  local w, hgt = F.r32(L + S.BackupMapLayout.width), F.r32(L + S.BackupMapLayout.height)
  if x + 7 < 0 or y + 7 < 0 or x + 7 >= w or y + 7 >= hgt then return nil end
  local v = F.r16(F.r32(L + S.BackupMapLayout.map) + 2 * ((x + 7) + (y + 7) * w))
  local mid = v & S.Metatiles.idMask
  -- MAPGRID_UNDEFINED padding reads as the border block, which the game ORs with collision.
  if mid == S.Metatiles.idMask then return { id = mid, col = 1, elev = 0, behavior = 0, surfable = false } end
  local layout = F.r32(S.gMapHeader + S.MapHeader.mapLayout)
  local ts, idx = F.r32(layout + S.MapLayout.primaryTileset), mid
  if mid >= S.Metatiles.inPrimary then ts, idx = F.r32(layout + S.MapLayout.secondaryTileset), mid - S.Metatiles.inPrimary end
  local b = F.r16(F.r32(ts + S.Tileset.metatileAttributes) + idx * 2) & S.Metatiles.behaviorMask
  return { id = mid, col = (v >> 10) & 3, elev = v >> 12, behavior = b, surfable = SURFABLE[b] == true }
end
local function tileText(t) return t and string.format("mt=%d col=%d elev=%d mb=%d", t.id, t.col, t.elev, t.behavior) or "off map" end

local function warpTiles()
  local ev = F.r32(S.gMapHeader + S.MapHeader.events)
  local n, base, t = F.r8(ev + S.MapEvents.warpCount), F.r32(ev + S.MapEvents.warps), {}
  for i = 0, n - 1 do
    local w = base + i * S.WarpEvent.size
    t[F.rs16(w + S.WarpEvent.x) .. "," .. F.rs16(w + S.WarpEvent.y)] = true
  end
  return t
end
local function objTiles()
  local t = {}
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    local id = F.r8(o + S.ObjectEvent.localId)
    if (F.r8(o) & 1) ~= 0 and id ~= OBJ_FOLLOWER and id ~= OBJ_PLAYER and (F.r8(o + S.ObjectEvent.flags1) & 0x20) == 0 then
      t[(F.rs16(o + 0x10) - 7) .. "," .. (F.rs16(o + 0x12) - 7)] = true
    end
  end
  return t
end
local function playerElevation()
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 and F.r8(o + S.ObjectEvent.localId) == OBJ_PLAYER then return F.r8(o + 0x0B) & 0x0F end
  end
  return 3
end

-- Breadth-first search over (x, y, elevation, surfing) on the game's movement rules: collision bits,
-- the elevation mismatch test, ledges (jump two tiles), Surf on from elevation 3 onto water and off
-- onto elevation 3 ground. Warp tiles (doors even with their collision bit) and cracked floors are
-- entered only as the goal. Returns a list of moves.
local function plan(gx, gy, goalFn)
  local x0, y0 = F.pos()
  local warps, objs = warpTiles(), objTiles()
  local s0 = { x = x0, y = y0, e = playerElevation(), s = surfing() }
  local function key(s) return s.x .. "," .. s.y .. "," .. s.e .. "," .. (s.s and 1 or 0) end
  local prev, q, head = { [key(s0)] = false }, { s0 }, 1
  while head <= #q do
    local c = q[head]; head = head + 1
    local done = goalFn and goalFn(c) or (c.x == gx and c.y == gy)
    if done then
      local moves, k = {}, key(c)
      while prev[k] do moves[#moves + 1] = prev[k].move; k = prev[k].from end
      local out = {}
      for i = #moves, 1, -1 do out[#out + 1] = moves[i] end
      return out
    end
    for _, d in ipairs(DIRS) do
      local nx, ny = c.x + d[2], c.y + d[3]
      local t = tile(nx, ny)
      local n, kind
      local tk = nx .. "," .. ny
      if t and not objs[tk] then
        if JUMP[t.behavior] and (c.s or JUMP[t.behavior][1] ~= d[2] or JUMP[t.behavior][2] ~= d[3]) then
          n = nil
        elseif not c.s and JUMP[t.behavior] then
          local lx, ly = nx + d[2], ny + d[3]
          local lt = tile(lx, ly)
          if lt and lt.col == 0 and not objs[lx .. "," .. ly] then
            n = { x = lx, y = ly, e = (lt.elev == 15) and c.e or lt.elev, s = false }; kind = "jump"
          end
        elseif (t.col == 0 or (warps[tk] and nx == gx and ny == gy))
          and ((not warps[tk] and not AVOID[t.behavior]) or (nx == gx and ny == gy)) then
          if c.s then
            if t.surfable and (t.elev == 1 or t.elev == 0 or t.elev == 15) then
              n = { x = nx, y = ny, e = 1, s = true }; kind = "walk"
            elseif not t.surfable and t.elev == 3 then
              n = { x = nx, y = ny, e = 3, s = false }; kind = "walk"
            end
          elseif t.surfable then
            if c.e == 3 and t.elev == 1 then n = { x = nx, y = ny, e = 1, s = true }; kind = "surf" end
          elseif c.e == 0 or t.elev == 0 or t.elev == 15 or t.elev == c.e then
            n = { x = nx, y = ny, e = (t.elev == 15) and c.e or t.elev, s = false }; kind = "walk"
          end
        end
      end
      if n and prev[key(n)] == nil then
        prev[key(n)] = { from = key(c), move = { dir = d[1], kind = kind, x = n.x, y = n.y } }
        q[#q + 1] = n
      end
    end
  end
  return nil
end

local function menuMax() return F.rs8(S.sMenu + S.Menu.maxCursorPos) end
local function clearMenu() F.w8(S.sMenu + S.Menu.cursorPos, 0); F.w8(S.sMenu + S.Menu.maxCursorPos, 0) end

-- One tile: hold until the coordinates change, then release and let the step (or jump) finish.
local function stepOne(dir)
  local x0, y0 = F.pos()
  local g0, m0 = F.grp(), F.mapn()
  for _ = 1, 40 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 or F.grp() ~= g0 or F.mapn() ~= m0 then
      for _ = 1, 90 do
        joypad.set({}); emu.frameadvance()
        if F.r8(S.gPlayerAvatar + S.PlayerAvatar.tileTransitionState) == 0 then break end
      end
      F.idle(4)
      return true
    end
  end
  joypad.set({}); F.idle(4)
  return false
end

local function surfOn(dir, tag)
  F.face(dir)
  clearMenu()
  F.press("A", 2); F.idle(20)
  for _ = 1, 80 do
    if menuMax() == 1 then
      if F.mcur() ~= 0 then F.press("Up", 2); F.idle(8) end
      F.press("A", 2); F.idle(30)
      for _ = 1, 90 do
        if surfing() and hasControl() then F.idle(10); return true end
        F.idle(4)
      end
      return surfing()
    end
    if hasControl() and _ > 4 then break end
    F.press("A", 2); F.idle(20)
  end
  F.L("  " .. tag .. ": no Surf prompt at " .. where())
  return false
end

-- Walk to (gx, gy) by real input, replanning after anything that stops a step (a wild battle).
local function go(gx, gy, tag, goalFn)
  for attempt = 1, 6 do
    awaitControl(600)
    local moves = plan(gx, gy, goalFn)
    if not moves then
      F.L(string.format("  %s: no path from %s to (%d,%d)", tag, where(), gx, gy))
      F.shot(tag .. "_nopath")
      return false
    end
    if #moves == 0 then return true end
    local g0, m0 = F.grp(), F.mapn()
    local broke = false
    for _, mv in ipairs(moves) do
      local ok
      if mv.kind == "surf" then ok = surfOn(mv.dir, tag) else ok = stepOne(mv.dir) end
      if F.reportCrash(tag) then return false end
      if F.grp() ~= g0 or F.mapn() ~= m0 then return true end   -- a warp took the player on
      for _ = 1, 30 do
        local x, y = F.pos()
        if x == mv.x and y == mv.y then break end
        F.idle(2)
      end
      local x, y = F.pos()
      if not ok or x ~= mv.x or y ~= mv.y then broke = true; break end
    end
    if not broke then
      if goalFn then return true end
      local x, y = F.pos()
      if x == gx and y == gy then return true end
    end
    F.L(string.format("  %s: replanning at %s (attempt %d)", tag, where(), attempt))
  end
  F.shot(tag .. "_stuck")
  return false
end

-- Control proof: some step and its way back must both land, on the same map.
local function walkable(tag)
  local x0, y0 = F.pos()
  for _, pair in ipairs({ { "Left", "Right" }, { "Right", "Left" }, { "Down", "Up" }, { "Up", "Down" } }) do
    local g, m = F.grp(), F.mapn()
    if stepOne(pair[1]) then
      local moved = F.grp() == g and F.mapn() == m
      stepOne(pair[2])
      local x, y = F.pos()
      if moved and x == x0 and y == y0 then return true end
    end
  end
  F.shot(tag .. "_stuck")
  return false
end

-- Walk onto a warp tile (then hold `push`, for an arrow warp) and wait for the next map.
local function through(x, y, dest, tag, push)
  local ok = go(x, y, tag)
  for i = 1, 600 do
    if mapIs(dest) and F.ow() then break end
    if push and i <= 60 and not mapIs(dest) then joypad.set({ [push] = true }); emu.frameadvance()
    else F.idle(2) end
  end
  joypad.set({})
  local arrived = mapIs(dest) and awaitControl(900)
  if not arrived then F.L("  " .. tag .. ": did not reach " .. dest.g .. "/" .. dest.m .. " (" .. tostring(ok) .. ") at " .. where()) end
  return arrived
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
  for _ = 1, 200 do F.idle(2); if hasControl() then break end end
  F.idle(6)
end
local function warpScript(t, x, y)
  local b = { 0x39, t.g, t.m, 0xFF }
  le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  awaitControl(300)
  runScript(b)
  for _ = 1, 400 do
    F.idle(4)
    if F.reportCrash("warp") then return false end
    if mapIs(t) and F.ow() then return awaitControl(900) end
  end
  F.L(string.format("  warp to %d.%d failed: at %s", t.g, t.m, where()))
  return false
end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function addItem(id, qty) local b = { 0x44 }; le16(b, id); le16(b, qty); b[#b + 1] = 0x02; runScript(b) end

local function qtyKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
-- Write the Items pocket outright: { {id, qty}, ... }, the rest empty.
local function setPocket(slots)
  local ptr = pocketPtr(POCKET_ITEMS)
  for s = 0, F.pocketCap(POCKET_ITEMS) - 1 do
    local e = slots[s + 1]
    F.w16(ptr + s * 4, e and e[1] or 0)
    F.w16(ptr + s * 4 + 2, (e and e[2] or 0) ~ qtyKey())
  end
end
local function pocketFree()
  local ptr, n = pocketPtr(POCKET_ITEMS), 0
  for s = 0, F.pocketCap(POCKET_ITEMS) - 1 do if F.r16(ptr + s * 4) == 0 then n = n + 1 end end
  return n
end
-- Total quantity of an item across the pockets (F.itemCount counts slots).
local function qty(id)
  local n = 0
  for p = 0, 4 do
    local ptr, cap = pocketPtr(p), F.pocketCap(p)
    if ptr >= 0x02000000 and ptr < 0x02040000 and cap > 0 and cap < 200 then
      for s = 0, cap - 1 do
        if F.r16(ptr + s * 4) == id then n = n + ((F.r16(ptr + s * 4 + 2) ~ qtyKey()) & 0xFFFF) end
      end
    end
  end
  return n
end
local function decode(addr, max)
  local out = {}
  for i = 0, (max or 240) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 or c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xB8 then out[#out + 1] = ","
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0xAC then out[#out + 1] = "?"
    elseif c == 0xB0 then out[#out + 1] = "..."
    elseif c == 0xF0 then out[#out + 1] = ":"
    else out[#out + 1] = "~" end
  end
  return (table.concat(out):gsub("%s+", " "))
end
local function said(list, s) for _, t in ipairs(list) do if t:find(s, 1, true) then return true end end return false end

-- Walk to (x, y), face `face` and press A (x == nil talks from where the player stands). answer:
-- nil pages everything with A; "yes"/"no" picks the first Yes/No; "mash" answers YES and then mashes
-- A/B (seeded) to the end. Returns the text pages seen.
local function talk(x, y, face, tag, answer)
  if x and not go(x, y, tag .. "_walk") then F.check(tag .. ": reaches the speaker", false, where()); return {} end
  if face then F.face(face) end
  clearMenu()
  F.w8(S.gStringVar4, 0xFF)
  local pages, last, answered = {}, "", false
  F.press("A", 2)
  local calm = 0
  for i = 1, 3000 do
    local t = decode(S.gStringVar4)
    if t ~= "" and t ~= last then pages[#pages + 1] = t; last = t end
    if not answered and answer and menuMax() == 1 then
      answered = true
      F.idle(6)
      local want = (answer == "no") and 1 or 0
      for _ = 1, 4 do if F.mcur() == want then break end; F.press(F.mcur() < want and "Down" or "Up", 2); F.idle(8) end
      F.shot(tag .. "_yesno")
      F.press("A", 2)
    elseif hasControl() and i > 20 then
      calm = calm + 1
      if calm > 20 then break end
    else
      calm = 0
      if answer == "mash" and answered then
        if i % 3 == 0 then F.press(rand(2) == 0 and "A" or "B", 1 + rand(2)) end
      elseif i % 20 == 0 then
        F.press("A", 2)
      end
    end
    joypad.set({}); emu.frameadvance()
    if i % 60 == 0 and F.reportCrash(tag) then break end
  end
  F.L("  " .. tag .. ": " .. table.concat(pages, " // "))
  return pages
end

-- Read a sign-like event (a salt pile) the player faces; returns the pages.
local function readFacing(tag)
  F.w8(S.gStringVar4, 0xFF)
  local pages, last, calm = {}, "", 0
  F.press("A", 2)
  for i = 1, 1500 do
    local t = decode(S.gStringVar4)
    if t ~= "" and t ~= last then pages[#pages + 1] = t; last = t end
    if hasControl() and i > 20 then calm = calm + 1; if calm > 20 then break end
    else calm = 0; if i % 20 == 0 then F.press("A", 2) end end
    joypad.set({}); emu.frameadvance()
  end
  F.L("  " .. tag .. ": " .. table.concat(pages, " // "))
  return pages
end

-- ---- save and reset ----------------------------------------------------------------------------
local function driveSave()
  awaitControl(300)
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return false end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return false
end
local function softReset()
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
end

-- Room-to-room legs: { x, y, destMap, push } each, walked in order.
local function legs(list, tag)
  for i, l in ipairs(list) do
    if not through(l[1], l[2], l[3], tag .. "_leg" .. i, l[4]) then
      F.L(string.format("  %s: leg %d to %d/%d failed at %s", tag, i, l[3].g, l[3].m, where()))
      return false
    end
  end
  return true
end

return {
  flagGet = flagGet,
  flagSet = flagSet,
  varGet = varGet,
  varSet = varSet,
  mapIs = mapIs,
  where = where,
  surfing = surfing,
  hasControl = hasControl,
  awaitControl = awaitControl,
  clock = clock,
  clockText = clockText,
  tick = tick,
  advance = advance,
  setTime = setTime,
  tile = tile,
  tileText = tileText,
  warpTiles = warpTiles,
  objTiles = objTiles,
  playerElevation = playerElevation,
  plan = plan,
  menuMax = menuMax,
  clearMenu = clearMenu,
  stepOne = stepOne,
  surfOn = surfOn,
  go = go,
  walkable = walkable,
  through = through,
  le16 = le16,
  le32 = le32,
  runScript = runScript,
  warpScript = warpScript,
  createMon = createMon,
  addItem = addItem,
  qtyKey = qtyKey,
  pocketPtr = pocketPtr,
  setPocket = setPocket,
  pocketFree = pocketFree,
  qty = qty,
  decode = decode,
  said = said,
  talk = talk,
  readFacing = readFacing,
  driveSave = driveSave,
  softReset = softReset,
  legs = legs,
  rand = rand,
  SURFABLE = SURFABLE,
}
end

return M
