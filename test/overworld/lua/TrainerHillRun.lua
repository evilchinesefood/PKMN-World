-- Trainer Hill played with real input, every line read and shot.
--
--   entry    The reception counter as a new Hoenn champion: the first visit saves, INFO explains the
--            Time Attack, NO and the mode menu's B both send the player back below the counter, and
--            the third visit starts an Expert challenge.
--   timer    1F's timer sign prints the running time in the same minutes and seconds the challenge
--            timer holds.
--   leave    Mid-run, back down the stairs: the attendant says to give it your best; out of the front
--            door the challenge ends (Route 111 clears VAR_TRAINER_HILL_IS_ACTIVE).
--   climb    A fresh Expert challenge walked up all four floors to the roof: the owner's prize line
--            names the TM and its move, the item is in the bag, and the fast time is a new record.
--            The elevator takes the player back to the counter, and the Time Board shows the record.
--   slow     A Normal challenge with the timer at its largest value: the sign reads 59 min. 59.99
--            sec., the prize is the slowest one and the time is no record.
--
-- The mode menu and the Time Board write the mode names, the board's title and its "Time cleared"
-- in mixed case, like Exit and Yes / No / Info (#1285, the owner's choice B): the menu's window and
-- the board's window are compared, row by row, with the strings drawn from the ROM's font.
--
-- Setup uses the debug menu (party), flag and save writes (the champion flag; the floors' trainers
-- count as beaten so a step cannot start a tag battle; the slow run's timer) and nothing else; every
-- step, door, stair, question and sign is real input.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/TrainerHillRun.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "TrainerHillRun")
local G = require("glyphtext").new(F, S)

local HILL = 26
local ENTRANCE, ROOF, ELEVATOR = 60, 65, 54
local FLOORS = { 61, 62, 63, 64 }
local ROUTE111_GROUP, ROUTE111_MAP = 0, 26
local FLAG_HOENN_CHAMPION = 0xA4A
local VAR_TRAINER_HILL_IS_ACTIVE = 0x40D6
local HILL_TRAINER_FLAGS = 0xEE0           -- SaveBlock2.frontier.trainerFlags, one bit per trainer
local HILL_MAX_TIME = 215999                -- src/trainer_hill.c
local HILL_MODE_NORMAL, HILL_MODE_EXPERT = 0, 3
local CONTEXT_RUNNING = 0

local CH = { [0x00] = " ", [0x77] = " ", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xB4] = "'",
             [0xB8] = ",", [0xFE] = "|", [0xFA] = "/", [0xFB] = "#", [0xAE] = "-", [0x1B] = "e",
             [0xB0] = "...", [0xBA] = "/", [0xF0] = ":" }
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
local function message()
  local t = {}
  for i = 0, 400 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    if c == 0xFC then t[#t + 1] = "{FC}"; break end
    t[#t + 1] = CH[c] or string.format("<%02X>", c)
  end
  return table.concat(t)
end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function at(m, x, y) local px, py = F.pos(); return F.grp() == HILL and F.mapn() == m and px == x and py == y end
local function varAddr(id) return F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2 end
local function hillActive() return F.r16(varAddr(VAR_TRAINER_HILL_IS_ACTIVE)) end
local function setFlag(id)
  local a = F.sb1() + S.SaveBlock1.flags + (id // 8)
  F.w8(a, F.r8(a) | (1 << (id % 8)))
end
-- SaveBlock1.trainerHill, through the VBlank counter the challenge points at its timer. Every map
-- load moves the save blocks and clears the counter; a Trainer Hill map's ON_RESUME points it again,
-- so the address is read fresh each time and is only known while the timer runs.
local function hillSave() local p = F.r32(S.gTrainerHillVBlankCounter); return p ~= 0 and p or nil end
local function timer() local p = hillSave(); return p and F.r32(p) or -1 end
local function hillMode() local p = hillSave(); return p and ((F.r16(p + 10) >> 6) & 3) or -1 end

local function waitFor(pred, budget)
  for _ = 1, budget or 400 do
    if pred() then return true end
    F.idle(1)
  end
  return pred()
end
local function scriptMenuActive()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    local fn = F.r32(a + S.Task.func) & 0xFFFFFFFE
    if F.r8(a + S.Task.isActive) ~= 0
      and (fn == S.Task_HandleYesNoInput or fn == S.Task_HandleMultichoiceInput) then
      return true
    end
  end
  return false
end
local function menuMax() return F.rs8(S.sMenu + S.Menu.maxCursorPos) end

-- A window's own pixels (4bpp tiles, row-major), so text over a striped background or under a
-- sprite can be compared: getPixel gives the colour index.
local function windowImage(id)
  local w = S.gWindows + id * S.Window.stride
  local tiles, width = F.r32(w + 8), F.r8(w + S.Window.width)
  return { getPixel = function(_, x, y)
    local b = F.r8(tiles + ((y // 8) * width + x // 8) * 32 + (y % 8) * 4 + (x % 8) // 2)
    return (x % 2 == 0) and (b & 0xF) or (b >> 4)
  end }, width * 8
end
local MODE_ROWS = { "Normal Tag Match", "Variety Tag Match", "Unique Tag Match", "Expert Tag Match", "Exit" }
-- The mode menu (multichoice; Task_HandleMultichoiceInput keeps its window in data[6]): each row's
-- text from x 8 (after the cursor) at y 1 + 16 per row, nothing else to the window's edge.
local function modeMenuRows()
  local id
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (S.Task_HandleMultichoiceInput & ~1) then
      id = F.r16(a + S.Task.data + 2 * 6)
    end
  end
  if not id then return false, "no multichoice window" end
  local img, width = windowImage(id)
  for i, text in ipairs(MODE_ROWS) do
    local ok, why = G.matches(img, 8, 16 * (i - 1), width - 8, 16, { { font = "normal", x = 0, y = 1, text = text } })
    if not ok then return false, text .. ": " .. why end
  end
  return true, "every row matches"
end
-- The Time Board (window 0, PrintOnTrainerHillRecordsWindow): the title centred in 208 px at y 2;
-- each mode's name at x 0, y 18 + 32 per mode; under it the time line right-aligned, whose label is
-- checked ("MM min. SS.FF sec." is always the same width: digits and the padding are 6 px).
local BOARD_W = 0xD0
local function boardShows()
  local img = windowImage(0)
  local ok, why = G.matches(img, 0, 2, BOARD_W, 15,
    { { font = "normal", x = (BOARD_W - G.width("normal", "Time Board")) // 2, y = 0, text = "Time Board" } })
  if not ok then return false, "title: " .. why end
  local label = "Time cleared "
  local lineX = BOARD_W - G.width("normal", label) - G.width("normal", "00 min. 00.00 sec.")
  for i = 1, 4 do
    local y = 18 + 32 * (i - 1)
    ok, why = G.matches(img, 0, y, BOARD_W, 15, { { font = "normal", x = 0, y = 0, text = MODE_ROWS[i] } })
    if not ok then return false, MODE_ROWS[i] .. ": " .. why end
    ok, why = G.matches(img, lineX, y + 15, G.width("normal", label), 15, { { font = "normal", x = 0, y = 0, text = label } })
    if not ok then return false, MODE_ROWS[i] .. "'s time label: " .. why end
  end
  return true, "the title, the four names and their time labels match"
end

-- Play a script to its end. Every page is shot as its printer stops (the prize line shows only for
-- the fanfare, so the shot cannot wait for a button prompt); every menu is answered by
-- `answer(text, maxCursorPos)` (a row number or "B"). Returns the lines and the menus seen.
local function drive(tag, answer, budget)
  local lines, menus, last, ptr, still, n, free, prizeAt = {}, {}, nil, -1, 0, 0, 0, nil
  for _ = 1, budget or 6000 do
    if hasControl() then
      free = free + 1
      if free >= 20 then return lines, menus end
      F.idle(1)
    elseif scriptMenuActive() then
      free = 0
      F.idle(20)
      local t, mx = message(), menuMax()
      n = n + 1; F.shot(tag .. "_menu" .. n)
      local want = answer(t, mx)
      menus[#menus + 1] = { text = t, max = mx, want = want }
      F.L(string.format("  %s menu (max %d) after \"%s\": %s", tag, mx, t, tostring(want)))
      if want == "B" then
        F.press("B", 2)
      else
        for _ = 1, 8 do
          if F.mcur() == want then break end
          F.press(F.mcur() > want and "Up" or "Down", 2); F.idle(10)
        end
        F.press("A", 2)
      end
      F.idle(40); still = 0
    else
      free = 0
      local t = message()
      if t ~= last then
        lines[#lines + 1] = t; F.L("  " .. tag .. ": \"" .. t .. "\""); last = t
        if t:find("^Obtained") then prizeAt = 0 end
      end
      local p = F.r32(S.sFirstTextPrinter)
      local cur = p ~= 0 and F.r32(p) or 0
      if cur == ptr then still = still + 1 else ptr = cur; still = 0 end
      if prizeAt then
        prizeAt = prizeAt + 1
        -- printed to its end: the printer is gone or its next character is the terminator
        if prizeAt >= 20 and (p == 0 or F.r8(cur) == 0xFF) then prizeAt = nil; F.idle(4); n = n + 1; F.shot(tag .. "_prize" .. n) end
      end
      if still == 10 then
        n = n + 1; F.shot(tag .. "_" .. n)
      elseif still == 24 then
        F.press("A", 2)
      elseif still > 24 and still % 40 == 0 then
        F.press("A", 2)
      end
      F.idle(1)
    end
  end
  F.L("  " .. tag .. ": the script never let go at " .. where())
  return lines, menus
end
local function saw(lines, s)
  for _, l in ipairs(lines) do if l:find(s, 1, true) then return true end end
  return false
end

-- ---- walking: BFS over the live collision grid and the live objects --------------------------
local MAPGRID_COLLISION_MASK = 0x0C00
local FOLLOWER, PLAYER, CAMERA = 0xFE, 0xFF, 0x7F
local function objects()
  local out = {}
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 then
      out[#out + 1] = { localId = F.r8(b + S.ObjectEvent.localId),
        x = F.rs16(b + S.ObjectEvent.x) - 7, y = F.rs16(b + S.ObjectEvent.y) - 7,
        invisible = (F.r8(b + S.ObjectEvent.flags1) & 0x20) ~= 0 }
    end
  end
  return out
end
local function blocked(x, y)
  local w = F.r32(S.gBackupMapLayout + S.BackupMapLayout.width)
  local h = F.r32(S.gBackupMapLayout + S.BackupMapLayout.height)
  local map = F.r32(S.gBackupMapLayout + S.BackupMapLayout.map)
  if x < 0 or y < 0 or x + 14 >= w or y + 14 >= h then return true end
  return (F.r16(map + ((x + 7) + (y + 7) * w) * 2) & MAPGRID_COLLISION_MASK) ~= 0
end
-- The behavior MapGridGetMetatileBehaviorAt reads (Hoenn layouts: u16 attributes, split at 512).
local function behaviorAt(x, y)
  local w = F.r32(S.gBackupMapLayout + S.BackupMapLayout.width)
  local map = F.r32(S.gBackupMapLayout + S.BackupMapLayout.map)
  local id = F.r16(map + ((x + 7) + (y + 7) * w) * 2) & S.Metatiles.idMask
  local layout = F.r32(S.gMapHeader + S.MapHeader.mapLayout)
  local split = S.Metatiles.inPrimary
  local tileset = F.r32(layout + (id < split and S.MapLayout.primaryTileset or S.MapLayout.secondaryTileset))
  local attrs, n = F.r32(tileset + S.Tileset.metatileAttributes), id < split and id or id - split
  return F.r16(attrs + n * 2) & S.Metatiles.behaviorMask
end
-- The floors' arrow tiles move the player on (forced movement): walk and slide tiles until the player
-- is on plain floor again, spin tiles until a stop tile or a wall. The path search lands each step
-- where the game will, so it can use the arrows as the floors intend.
local MB_STOP_SPINNING = 0x58
local FORCED = { [0x40] = { 1, 0, "walk" }, [0x41] = { -1, 0, "walk" }, [0x42] = { 0, -1, "walk" }, [0x43] = { 0, 1, "walk" },
                 [0x44] = { 1, 0, "slide" }, [0x45] = { -1, 0, "slide" }, [0x46] = { 0, -1, "slide" }, [0x47] = { 0, 1, "slide" },
                 [0x54] = { 1, 0, "spin" }, [0x55] = { -1, 0, "spin" }, [0x56] = { 0, -1, "spin" }, [0x57] = { 0, 1, "spin" } }
local function occupied()
  local occ = {}
  for _, o in ipairs(objects()) do
    if o.localId ~= PLAYER and o.localId ~= CAMERA and o.localId ~= FOLLOWER and not o.invisible then occ[o.x .. "," .. o.y] = true end
  end
  return occ
end
-- Slippery floor (MB_ICE, MB_TRICK_HOUSE_PUZZLE_8_FLOOR) carries the player on in the direction of
-- the step until plain floor or a wall.
local SLIPPERY = { [0x20] = true, [0x48] = true }
local function settle(x, y, occ, dx, dy)
  local b0 = behaviorAt(x, y)
  local f = FORCED[b0]
  local kind
  if f then dx, dy, kind = f[1], f[2], f[3]
  elseif SLIPPERY[b0] then kind = "ice"
  else return x, y end
  for _ = 1, 40 do
    local nx, ny = x + dx, y + dy
    if blocked(nx, ny) or occ[nx .. "," .. ny] then return x, y end
    x, y = nx, ny
    local b = behaviorAt(x, y)
    local g = FORCED[b]
    if g then dx, dy, kind = g[1], g[2], g[3]
    elseif SLIPPERY[b] then if kind ~= "spin" then kind = "ice" end
    elseif kind ~= "spin" or b == MB_STOP_SPINNING then return x, y end
  end
  return x, y
end
-- Ledges: a step onto MB_JUMP_<dir> in its own direction jumps over it (the ledge tile itself is
-- impassable in the floor's collision data, as in pokeemerald).
local STEPS = { { "Right", 1, 0, 0x38 }, { "Left", -1, 0, 0x39 }, { "Down", 0, 1, 0x3B }, { "Up", 0, -1, 0x3A } }
-- `avoid(x, y)` marks tiles the path must not cross (a floor's stair warps).
local function bfs(gx, gy, avoid)
  local sx, sy = F.pos()
  local occ = occupied()
  local q, head, prev = { { sx, sy } }, 1, { [sx .. "," .. sy] = false }
  while head <= #q do
    local x, y = q[head][1], q[head][2]; head = head + 1
    if x == gx and y == gy then
      local path, k = {}, x .. "," .. y
      while prev[k] do path[#path + 1] = { prev[k][3], x, y }; x, y = prev[k][1], prev[k][2]; k = x .. "," .. y end
      local rev = {}
      for i = #path, 1, -1 do rev[#rev + 1] = path[i] end
      return rev
    end
    for _, d in ipairs(STEPS) do
      local nx, ny = x + d[2], y + d[3]
      if behaviorAt(nx, ny) == d[4] then nx, ny = nx + d[2], ny + d[3] end
      if not blocked(nx, ny) and not occ[nx .. "," .. ny] and not (avoid and avoid(nx, ny)) then
        local lx, ly = settle(nx, ny, occ, d[2], d[3])
        local k = lx .. "," .. ly
        if prev[k] == nil and not (avoid and avoid(lx, ly)) then prev[k] = { x, y, d[1] }; q[#q + 1] = { lx, ly } end
      end
    end
  end
  return nil
end
local function still()
  local x0, y0, n = -1, -1, 0
  for _ = 1, 300 do
    local x, y = F.pos()
    if x == x0 and y == y0 and F.r8(S.gPlayerAvatar + S.PlayerAvatar.tileTransitionState) == 0 then
      n = n + 1
      if n >= 8 then return end
    else
      x0, y0, n = x, y, 0
    end
    F.idle(1)
  end
end
local function walkTo(gx, gy, avoid)
  for _ = 1, 6 do
    local path = bfs(gx, gy, avoid)
    if not path then F.L(string.format("  no path to (%d,%d) from %s", gx, gy, where())); return false end
    for _, p in ipairs(path) do
      if not F.step(p[1]) then break end
      still()
      local x, y = F.pos()
      if x ~= p[2] or y ~= p[3] then break end
    end
    local x, y = F.pos()
    if x == gx and y == gy then return true end
  end
  local x, y = F.pos()
  return x == gx and y == gy
end
local function dumpGrid(tag)
  local occ = {}
  for _, o in ipairs(objects()) do occ[o.x .. "," .. o.y] = true end
  for y = 0, 20 do
    local row = {}
    for x = 0, 15 do
      local b = behaviorAt(x, y)
      row[#row + 1] = occ[x .. "," .. y] and "o" or (blocked(x, y) and "#" or (b == 0 and "." or string.format("<%02X>", b)))
    end
    F.L(string.format("  %s %2d %s", tag, y, table.concat(row)))
  end
end
local function onStairRow(_, y) return y <= 1 end
-- Take a step that leaves the map, then wait for the next map with control.
local function stepThrough(dir, g, m)
  F.press(dir, 4)
  for _ = 1, 900 do
    if F.grp() == g and F.mapn() == m and hasControl() then F.idle(30); return true end
    if F.grp() ~= g or F.mapn() ~= m then
      if not F.ow() or not hasControl() then F.idle(1) else F.press(dir, 2) end
    else
      F.idle(1)
    end
  end
  return F.grp() == g and F.mapn() == m
end
-- Wait for a map, letting its ON_FRAME scripts play (answered by `answer`).
local function arrive(tag, g, m, answer)
  for _ = 1, 900 do if F.grp() == g and F.mapn() == m then break end; F.idle(1) end
  local lines = drive(tag, answer or function() return "B" end, 3000)
  return F.grp() == g and F.mapn() == m, lines
end

-- Read a sign or talk to a person in front of the player.
local function interact(tag, answer)
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2); F.idle(10)
  return drive(tag, answer or function() return "B" end, 4000)
end

-- The counter: step onto the entry trigger at (9,6) from (9,7).
local function toCounter(tag, plan)
  if not walkTo(9, 7) then return {}, {} end
  F.face("Up")
  F.w8(S.gStringVar4, 0xFF)
  F.press("Up", 4)
  local ci = 0
  return drive(tag, function(t, mx)
    if mx == 1 then return 0 end                         -- the save questions: YES
    if mx == 2 then ci = ci + 1; return plan.challenge[ci] or 1 end
    if mx == 4 then plan.rows = plan.rows or { modeMenuRows() }; return plan.mode end
    return "B"
  end, 8000)
end

-- Time on the sign: "MM min. SS.FF sec." to frames' whole seconds.
local function signSeconds(t)
  local m, s = t:match("(%d+) min%.%s*(%d+)%.%d+ sec%.")
  if not m then return nil end
  return tonumber(m) * 60 + tonumber(s)
end
local function readTimer(tag)
  if not walkTo(14, 2, onStairRow) then return nil, "" end
  F.face("Up")
  local t0 = timer()
  local lines = interact(tag)
  local t1 = timer()
  local t = lines[#lines] or ""
  return signSeconds(t), t, t0, t1
end

-- Climb from 1F's arrival to the roof, every floor by its stairs at (12,1).
local function climb(tag)
  for i, m in ipairs(FLOORS) do
    if F.mapn() ~= m then F.L("  " .. tag .. ": expected floor " .. m .. " at " .. where()); return false end
    F.w8(F.sb2() + HILL_TRAINER_FLAGS, 0xFF)
    if not walkTo(12, 2, onStairRow) then F.shot(tag .. "_stuck" .. i); dumpGrid(tag .. i); return false end
    F.face("Up")
    local nextMap = FLOORS[i + 1] or ROOF
    if not stepThrough("Up", HILL, nextMap) then return false end
    F.L("  " .. tag .. ": reached " .. where())
  end
  return F.mapn() == ROOF
end

local function giveMon(n)
  F.dbg(); F.sel(3); F.sel(1); F.idle(20)
  F.spin(n // 100, (n // 10) % 10, n % 10); F.idle(20); F.spin(0, 3, 0); F.idle(60); F.bOut(4)
end

F.run(function()
  assert(F.boot(100), "boot")
  giveMon(1); giveMon(4)
  setFlag(FLAG_HOENN_CHAMPION)
  F.check("setup: two Pokemon", F.r8(S.gPartiesCount) == 2, "party=" .. F.r8(S.gPartiesCount))
  F.check("setup: warped to the Trainer Hill entrance",
    F.warpTo(0, 2, 6, 0, 6, 0, 0, 0, 0, HILL, ENTRANCE, "entrance"), where())
  if not F.ensureFree() then F.dismiss(10) end

  -- ---- entry ---------------------------------------------------------------------------------
  F.L("== entry ==")
  local lines, menus = toCounter("visit1", { challenge = { 2, 1 }, mode = "B" })
  F.check("entry: the welcome names the Trainer Hill", saw(lines, "This is the TRAINER HILL"), lines[1])
  F.check("entry: the first visit asks to save first", saw(lines, "Before you enter, please save"))
  F.check("entry: INFO explains the Time Attack", saw(lines, "Time Attack"))
  F.check("entry: NO says please visit again", saw(lines, "Please do visit us again!"))
  F.check("entry: NO sends the player back below the counter", at(ENTRANCE, 9, 7) and hasControl(), where())

  local plan2 = { challenge = { 0 }, mode = "B" }
  lines = toCounter("visit2", plan2)
  local rowsOk, rowsWhy = table.unpack(plan2.rows or { false, "no mode menu" })
  F.check("entry: the mode menu lists the four tag matches and Exit in mixed case", rowsOk, rowsWhy)
  F.check("entry: saved once, the second visit does not ask again", not saw(lines, "please save"))
  F.check("entry: B on the mode menu cancels", saw(lines, "Please do visit us again!") and at(ENTRANCE, 9, 7), where())
  F.check("entry: no challenge after cancelling", hillActive() == 0, "active=" .. hillActive())

  lines = toCounter("visit3", { challenge = { 0 }, mode = HILL_MODE_EXPERT })
  F.check("entry: the start line counts down", saw(lines, "Go!"))
  F.check("entry: the challenge is on, Expert, timer running",
    hillActive() == 1 and hillMode() == HILL_MODE_EXPERT and timer() > 0,
    string.format("active=%d mode=%d timer=%d", hillActive(), hillMode(), timer()))
  F.check("entry: the player keeps control at the counter", at(ENTRANCE, 9, 6) and hasControl(), where())

  -- ---- timer -----------------------------------------------------------------------------------
  F.L("== timer ==")
  walkTo(9, 2)
  F.check("timer: up the stairs to 1F", stepThrough("Up", HILL, FLOORS[1]), where())
  F.w8(F.sb2() + HILL_TRAINER_FLAGS, 0xFF)
  dumpGrid("1F expert")
  local secs, line, t0, t1 = readTimer("sign1")
  F.check("timer: the sign prints minutes and seconds", secs ~= nil, line)
  F.check("timer: the sign's time is the challenge timer's",
    secs and t0 and secs >= t0 // 60 - 1 and secs <= t1 // 60 + 1,
    string.format("sign %s s, timer %d..%d frames", tostring(secs), t0 or -1, t1 or -1))

  -- ---- leave -----------------------------------------------------------------------------------
  F.L("== leave ==")
  F.check("leave: back to 2,2 below the 1F stairs", walkTo(2, 2), where())
  F.face("Up")
  local ok = stepThrough("Up", HILL, ENTRANCE)
  local _, back = arrive("back", HILL, ENTRANCE)
  F.check("leave: down the stairs to the counter mid-run", ok and F.mapn() == ENTRANCE, where())
  F.check("leave: walking back is no loss", not saw(back, "too bad"), table.concat(back, " / "))
  F.check("leave: the challenge still runs at the counter", hillActive() == 1, "active=" .. hillActive())
  walkTo(9, 6); F.face("Right")
  lines = interact("attendant")
  F.check("leave: the attendant says to give it your best", saw(lines, "I hope you give it your best."), lines[1])
  walkTo(9, 15); F.face("Down")
  F.check("leave: out of the front door", stepThrough("Down", ROUTE111_GROUP, ROUTE111_MAP), where())
  F.check("leave: Route 111 ends the challenge", hillActive() == 0, "active=" .. hillActive())
  F.shot("route111")
  F.check("leave: back in through the door", stepThrough("Up", HILL, ENTRANCE), where())

  -- ---- climb -----------------------------------------------------------------------------------
  F.L("== climb ==")
  lines = toCounter("visit4", { challenge = { 0 }, mode = HILL_MODE_EXPERT })
  F.check("climb: a new Expert challenge", hillActive() == 1 and hillMode() == HILL_MODE_EXPERT and timer() < 600,
    string.format("active=%d mode=%d timer=%d", hillActive(), hillMode(), timer()))
  walkTo(9, 2)
  stepThrough("Up", HILL, FLOORS[1])
  F.check("climb: up four floors to the roof", climb("climb"), where())
  F.shot("roof")
  walkTo(11, 7); F.face("Right")
  local fast = timer()
  lines = interact("owner")
  local prize
  for _, l in ipairs(lines) do prize = prize or l:match("^Obtained the (.-)!") end
  F.L(string.format("  climb: %d frames to the owner; prize %s", fast, tostring(prize)))
  F.check("climb: the owner gives the Expert prize, TM and move named", prize ~= nil and prize:match("^TM%d+ Brick Break$") ~= nil,
    tostring(prize))
  F.check("climb: a fast time is a new record", saw(lines, "marvelously quickly"))
  F.check("climb: the player is free on the roof", hasControl() and F.mapn() == ROOF, where())

  walkTo(15, 6); F.face("Up")
  F.press("Up", 4)
  for _ = 1, 600 do if F.mapn() == ELEVATOR then break end; F.idle(1) end
  lines = drive("elevator", function() return 0 end, 6000)
  F.check("climb: the elevator asks to go back to the counter", saw(lines, "return to|the reception counter?") or saw(lines, "reception counter"),
    lines[1])
  for _ = 1, 600 do if F.mapn() == ENTRANCE and hasControl() then break end; F.idle(1) end
  F.check("climb: the elevator lets the player out behind the counter", F.mapn() == ENTRANCE and hasControl(), where())

  walkTo(17, 11); walkTo(8, 11); F.face("Up")
  F.press("A", 2)
  waitFor(function() return F.cb2() ~= (S.CB2_Overworld & ~1) end, 200)
  F.idle(120)
  F.shot("board_fast")
  F.check("climb: the Time Board writes its title, the modes and Time cleared in mixed case", boardShows())
  F.press("B", 2)
  waitFor(hasControl, 600); F.idle(20)
  F.check("climb: the Time Board closes back to the counter", hasControl() and F.mapn() == ENTRANCE, where())

  -- ---- slow ------------------------------------------------------------------------------------
  F.L("== slow ==")
  -- A finished challenge leaves VAR_TRAINER_HILL_IS_ACTIVE set until Route 111 clears it, as in
  -- pokeemerald, so the next challenge starts after a trip out of the door.
  walkTo(9, 6); F.face("Right")
  lines = interact("attendant_done")
  F.check("slow: after the roof the attendant thanks the player", saw(lines, "Thank you for playing!"), lines[#lines])
  walkTo(9, 15); F.face("Down")
  stepThrough("Down", ROUTE111_GROUP, ROUTE111_MAP)
  stepThrough("Up", HILL, ENTRANCE)
  lines = toCounter("visit5", { challenge = { 0 }, mode = HILL_MODE_NORMAL })
  F.check("slow: a Normal challenge", hillActive() == 1 and hillMode() == HILL_MODE_NORMAL and timer() < 600,
    string.format("active=%d mode=%d timer=%d", hillActive(), hillMode(), timer()))
  walkTo(9, 2)
  stepThrough("Up", HILL, FLOORS[1])
  F.w8(F.sb2() + HILL_TRAINER_FLAGS, 0xFF)
  dumpGrid("1F normal")
  if hillSave() then F.w32(hillSave(), HILL_MAX_TIME) end
  secs, line = readTimer("sign_max")
  F.check("slow: at the largest time the sign reads 59 min. 59.99 sec.",
    line:find("59 min. 59.99 sec.", 1, true) ~= nil, line)
  F.check("slow: up four floors to the roof", climb("slow"), where())
  walkTo(11, 7); F.face("Right")
  lines = interact("owner_slow")
  prize = nil
  for _, l in ipairs(lines) do prize = prize or l:match("^Obtained the (.-)!") end
  F.check("slow: the slowest prize", prize == "Great Ball", tostring(prize))
  F.check("slow: no record", saw(lines, "You weren't very quick"))
  walkTo(15, 6); F.face("Up"); F.press("Up", 4)
  for _ = 1, 600 do if F.mapn() == ELEVATOR then break end; F.idle(1) end
  drive("elevator_slow", function() return 0 end, 6000)
  for _ = 1, 600 do if F.mapn() == ENTRANCE and hasControl() then break end; F.idle(1) end
  walkTo(17, 11); walkTo(8, 11); F.face("Up")
  F.press("A", 2)
  waitFor(function() return F.cb2() ~= (S.CB2_Overworld & ~1) end, 200)
  F.idle(120)
  F.shot("board_slow")
  F.press("B", 2)
  waitFor(hasControl, 600); F.idle(20)
  F.check("no crash screen", not F.crashScreen())
  F.L("frames used: " .. emu.framecount())
  F.finish()
end)
