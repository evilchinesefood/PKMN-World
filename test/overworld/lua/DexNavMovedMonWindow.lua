-- On water and in caves a DexNav Pokemon moves away once when the player comes next to it, and once
-- more the next time (OnStep_DexNavSearch, `movementCount < 2`). The search window shows an arrow
-- toward the Pokemon (DexNavUpdateDirectionArrow: none within one tile, else the longer axis) and
-- sits at the top of the screen when the Pokemon is below the player, at the bottom otherwise
-- (AddSearchWindow). The move picked a new tile and redrew neither: the arrow stayed blank, as it
-- was with the player beside the old tile, until the player took another step, and the window
-- stayed where it was, over the bubbles when the Pokemon moved to its side of the screen.
--
-- Setup gives the Pokedex, the DexNav, a Lapras with SURF and the SURF tool, marks the water
-- species seen and the Hoenn and Johto trainers beaten (a swimmer's sight ends a search). Then, by
-- real input: SURF from the party menu, the DexNav from the Start menu with R on the water species
-- to register it, and in the field R to search and the D-pad to walk at the bubbles. Searches
-- repeat until two moves have been seen, one of them onto a spot the window covered before the
-- move (at most PW_DMW_SEARCHES, default 96: few moves land there).
--
-- Oracle, read 40 frames after each move with no key held:
--   arrow   the arrow cell of the window's own pixel buffer (x 196-223, rows 0-11, text colour 15)
--           holds the arrow the game's rule gives for the new tile. The same reader checks the
--           arrow the game draws after every step, so a wrong reader fails there too.
--   side    the window's tilemap top is 1 when the Pokemon is below the player, else 16.
--   clear   the Pokemon's tile on the screen (the player's tile is drawn at x 112, y 72) does not
--           meet the window's frame.
-- Each search ends with control back, on the mount over deep water or on foot where the chase left it
-- for the shallows or the shore.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/DexNavMovedMonWindow.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "DexNavMovedMonWindow")

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local PARTY_SIZE = 6
local USM_ICO_PARTY, USM_ICO_DEXNAV = 1, 4
local SPECIES_LAPRAS, MOVE_SURF, ITEM_SURF_TOOL = 131, 57, 876
local AVATAR_SURFING = 1 << 3
local VAR_REPEL_STEP_COUNT = 0x4021
local VAR_DEXNAV_SPECIES = 0x40FE
local DEXNAV_WATER = 1 << 14
local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKEDEX_GET = 0x948, 0x949
local FLAG_SYS_DEXNAV_SEARCHING, FLAG_SYS_DEXNAV_GET = 0x948 + 0xBD, 0x948 + 0xBE
local TRAINER_FLAGS_START, TRAINER_FLAGS_END = 0x500, 0x947
local ROW_WATER = 0
local UI_WATER, UI_ROW, UI_COL = 30, 46, 47
-- struct DexNavSearch (src/dexnav.c): tileX 18, tileY 20, movementCount 24, windowId 25.
local DN_TX, DN_TY, DN_MOVES, DN_WIN = 18, 20, 24, 25
local ARROW_X0, ARROW_X1, ARROW_ROWS, INK = 196, 223, 12, 15
local SEARCHES = tonumber(os.getenv("PW_DMW_SEARCHES") or "96")

local SPOT = { tag = "route124", g = 0, m = 39, shore = { 59, 45 }, species = 72 }

-- ---- script lever and state ----------------------------------------------------------------
local SCRIPT_BUF = S.gStringVar4 + 960
local function freeOnField()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function runScript(bytes, nowait)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0); F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  if nowait then return end
  for _ = 1, 200 do F.idle(4); if freeOnField() then break end end
  F.idle(10)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function setFlag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function flagOn(id) return (F.r8(F.sb1() + S.SaveBlock1.flags + id // 8) & (1 << (id % 8))) ~= 0 end
local function var(id) return F.r16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2) end
local function setVar(id, v) F.w16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2, v) end
local function repel() setVar(VAR_REPEL_STEP_COUNT, 250) end
local function surfing() return (F.r8(S.gPlayerAvatar) & AVATAR_SURFING) ~= 0 end
-- MB_DEEP_WATER and MB_OCEAN_WATER, the two kinds of this map's water that need SURF.
local MB_DEEP_WATER, MB_OCEAN_WATER = 0x12, 0x15
local function behaviorHere()
  local x, y = F.pos()
  local o, split = S.BackupMapLayout.mapOffset, S.Metatiles.inPrimary
  local width, map = F.r32(S.gBackupMapLayout + S.BackupMapLayout.width), F.r32(S.gBackupMapLayout + S.BackupMapLayout.map)
  local id = (F.r16(map + ((x + o) + (y + o) * width) * 2) >> S.Metatiles.idShift) & S.Metatiles.idMask
  local layout = F.r32(S.gMapHeader)
  local tileset = F.r32(layout + (id < split and S.MapLayout.primaryTileset or S.MapLayout.secondaryTileset))
  return F.r16(F.r32(tileset + S.Tileset.metatileAttributes) + (id < split and id or id - split) * 2) & 0xFF
end
local function afloatMatchesTile()
  local mb = behaviorHere()
  return surfing() == (mb == MB_DEEP_WATER or mb == MB_OCEAN_WATER)
end
local function where()
  local x, y = F.pos()
  return string.format("grp=%d map=%d (%d,%d) behavior %02X surfing=%s", F.grp(), F.mapn(), x, y, behaviorHere(), tostring(surfing()))
end
local function waitFree(frames)
  for _ = 1, (frames or 120) do
    if freeOnField() then return true end
    F.press("B", 2); F.idle(10)
  end
  return freeOnField()
end
-- warp group num 0xFF x y, waitstate, end
local function warp(g, m, x, y)
  for _ = 1, 3 do
    runScript({ 0x39, g, m, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 }, true)
    for _ = 1, 600 do
      F.idle(4)
      local px, py = F.pos()
      if F.grp() == g and F.mapn() == m and px == x and py == y and F.ow() then return waitFree(200) end
    end
    waitFree(100)
  end
  return false
end
local function inBattle() return (F.cb2() & ~1) == (S.BattleMainCB2 & ~1) end
-- Back to the field: RUN from a wild battle, B through any message.
local function settle()
  for i = 1, 6000 do
    if i > 60 and not inBattle() and freeOnField() then return true end
    if inBattle() then
      F.w8(S.gActionSelectionCursor, 3)
      if i % 10 == 0 then F.press("A", 2) else F.idle(1) end
    elseif i % 12 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return false
end

-- ---- real input: SURF and the DexNav registration -------------------------------------------
local function partySurf()
  waitFree(160)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_PARTY) then for _ = 1, 6 do F.press("B", 2); F.idle(20) end; return false end
  F.press("A", 2)
  for _ = 1, 150 do if F.taskLive(S.Task_HandleChooseMonInput) then break end; F.idle(2) end
  F.idle(40); F.press("A", 2); F.idle(60)
  if not F.taskLive(S.Task_HandleSelectionMenuInput) then return false end
  F.press("Down", 2); F.idle(14)   -- SURF, after SUMMARY: the lead knows no other field move
  F.press("A", 2)
  for _ = 1, 600 do
    if F.ow() and surfing() and freeOnField() then break end
    F.idle(1)
  end
  waitFree(40)
  return surfing()
end
local function ui() return F.r32(S.sDexNavUiDataPtr) end
local function guiLive() return F.taskLive(S.Task_DexNavMain) end
local function register(species)
  waitFree(100)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_DEXNAV) then for _ = 1, 4 do F.press("B", 2); F.idle(20) end; return false end
  F.press("A", 2)
  local up = false
  for _ = 1, 600 do if guiLive() then up = true; break end; F.idle(1) end
  if not up then return false end
  F.idle(40)
  local col
  for c = 0, 4 do if F.r16(ui() + UI_WATER + c * 2) == species then col = c end end
  if col then
    for _ = 1, 8 do if F.r8(ui() + UI_ROW) == ROW_WATER then break end; F.press("Down", 2); F.idle(20) end
    for _ = 1, 8 do
      local c = F.r8(ui() + UI_COL)
      if c == col then break end
      F.press(c < col and "Right" or "Left", 2); F.idle(20)
    end
    F.idle(20)
    F.press("R", 2); F.idle(60)
  end
  for _ = 1, 10 do if not guiLive() then break end; F.press("B", 2); F.idle(40) end
  waitFree(200)
  return var(VAR_DEXNAV_SPECIES) == (species | DEXNAV_WATER)
end

-- ---- what the search window shows ---------------------------------------------------------
local function dnPtr()
  local p = F.r32(S.sDexNavSearchDataPtr)
  if flagOn(FLAG_SYS_DEXNAV_SEARCHING) and p >= 0x02000000 and p < 0x02040000 then return p end
end
local function monTile(p) return F.rs16(p + DN_TX) - 7, F.rs16(p + DN_TY) - 7 end
local function window(p)
  local w = S.gWindows + F.r8(p + DN_WIN) * S.Window.stride
  return { top = F.r8(w + S.Window.tilemapTop), h = F.r8(w + S.Window.height), width = F.r8(w + S.Window.width),
    data = F.r32(w + S.Window.tileData) }
end
-- The arrow the game's rule gives (DexNavUpdateDirectionArrow).
local function wantArrow(tx, ty, px, py)
  local dx, dy = math.abs(tx - px), math.abs(ty - py)
  if dx <= 1 and dy <= 1 then return "none" end
  if dx > dy then return px > tx and "left" or "right" end
  return py > ty and "up" or "down"
end
-- The arrow drawn in the window's buffer: none, or the way its head points.
local function drawnArrow(win)
  local n, sx, sy, x0, x1, y0, y1 = 0, 0, 0, 999, -1, 999, -1
  for y = 0, ARROW_ROWS - 1 do
    for x = ARROW_X0, ARROW_X1 do
      local t = (x // 8) + (y // 8) * win.width
      local b = F.r8(win.data + t * 32 + (y % 8) * 4 + (x % 8) // 2)
      local px = (x % 2 == 0) and (b & 0xF) or (b >> 4)
      if px == INK then
        n = n + 1; sx = sx + x; sy = sy + y
        x0 = math.min(x0, x); x1 = math.max(x1, x); y0 = math.min(y0, y); y1 = math.max(y1, y)
      end
    end
  end
  if n == 0 then return "none" end
  -- An arrow is symmetric across its own axis; its head pulls the centre of its ink off the middle
  -- of its box along that axis.
  local offX, offY = sx / n - (x0 + x1) / 2, sy / n - (y0 + y1) / 2
  if math.abs(offY) > math.abs(offX) then return offY < 0 and "up" or "down" end
  return offX < 0 and "left" or "right"
end
-- Whether the tile dx,dy from the player meets the window's frame on the screen.
local function overWindow(dx, dy, win)
  if dx < -7 or dx > 7 then return false end
  local y0 = 72 + dy * 16
  local w0, w1 = (win.top - 1) * 8, (win.top + win.h + 1) * 8 - 1
  return y0 + 15 >= w0 and y0 <= w1 and y0 + 15 >= 0 and y0 <= 159
end

-- ---- the chase --------------------------------------------------------------------------------
-- One tile: F.step keeps the pad held 14 frames past the first coordinate change, which is a
-- second tile at SURF's speed. Hold only until the coordinates change, then let the step finish.
local function step(dir)
  local x0, y0 = F.pos()
  for _ = 1, 30 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 then F.idle(14); return true end
  end
  F.idle(4)
  return false
end
local R = { moves = 0, sideChanges = 0, arrowBad = {}, sideBad = {}, overBad = {}, steps = 0, stepBad = {},
  searches = 0, lost = {}, stuck = {}, underOld = 0 }
local function chase(tag)
  waitFree(100)
  repel()
  F.press("R", 2)
  local p
  for _ = 1, 240 do F.idle(1); p = dnPtr(); if p then break end end
  if not p then settle(); return end
  R.searches = R.searches + 1
  F.idle(10)
  local tx, ty = monTile(p)
  local win = window(p)
  local px, py = F.pos()
  F.L(string.format("  %s: player (%d,%d) mon (%d,%d) window top %d", tag, px, py, tx, ty, win.top))
  local moves = 0
  for _ = 1, 40 do
    p = dnPtr()
    if not p then break end
    local nx, ny = monTile(p)
    if nx ~= tx or ny ~= ty then
      local oldTop = win.top
      F.idle(40)
      p = dnPtr()
      if not p then break end
      px, py = F.pos()
      win = window(p)
      moves = moves + 1
      R.moves = R.moves + 1
      local want, got = wantArrow(nx, ny, px, py), drawnArrow(win)
      local wantTop = (ny > py) and 1 or 16
      if wantTop ~= oldTop then R.sideChanges = R.sideChanges + 1 end
      if overWindow(nx - px, ny - py, { top = oldTop, h = win.h }) then R.underOld = R.underOld + 1 end
      local over = overWindow(nx - px, ny - py, win)
      local line = string.format("%s move %d: player (%d,%d) mon (%d,%d)->(%d,%d) arrow %s want %s, window top %d->%d want %d%s",
        tag, moves, px, py, tx, ty, nx, ny, got, want, oldTop, win.top, wantTop, over and ", over the Pokemon" or "")
      F.L("  " .. line)
      if got ~= want then R.arrowBad[#R.arrowBad + 1] = line end
      if win.top ~= wantTop then R.sideBad[#R.sideBad + 1] = line end
      if over then R.overBad[#R.overBad + 1] = line end
      F.shot(tag .. "_move" .. moves)
      tx, ty = nx, ny
    end
    px, py = F.pos()
    local dir
    if px < tx then dir = "Right" elseif px > tx then dir = "Left" elseif py < ty then dir = "Down" else dir = "Up" end
    -- Round a rock or a ledge of shore: a side step, then the blocked way again.
    if not step(dir) then
      local sides = (dir == "Right" or dir == "Left") and { "Down", "Up" } or { "Right", "Left" }
      if (dir == "Right" or dir == "Left") and py > ty then sides = { "Up", "Down" } end
      if (dir == "Up" or dir == "Down") and px > tx then sides = { "Left", "Right" } end
      local moved = false
      for _, side in ipairs(sides) do
        if step(side) then moved = true; step(dir); break end
      end
      if not moved then break end
    end
    F.idle(6)
    p = dnPtr()
    if p then
      local sx, sy = monTile(p)
      if sx == tx and sy == ty then
        -- the game redrew the window for this step: the reader must agree with the rule
        local qx, qy = F.pos()
        local want, got = wantArrow(sx, sy, qx, qy), drawnArrow(window(p))
        R.steps = R.steps + 1
        if want ~= got then R.stepBad[#R.stepBad + 1] = string.format("%s step at (%d,%d) mon (%d,%d): %s want %s", tag, qx, qy, sx, sy, got, want) end
      end
    end
  end
  F.idle(20)
  if moves < 2 and not inBattle() then R.lost[#R.lost + 1] = tag .. ":" .. moves end
  if not (settle() and afloatMatchesTile()) then R.stuck[#R.stuck + 1] = tag .. " " .. where() end
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  setFlag(FLAG_SYS_POKEMON_GET, true); setFlag(FLAG_SYS_POKEDEX_GET, true); setFlag(FLAG_SYS_DEXNAV_GET, true)
  for f = TRAINER_FLAGS_START, TRAINER_FLAGS_END do setFlag(f, true) end
  local seen = F.sb1() + S.SaveBlock1.dexSeen + (SPOT.species - 1) // 8
  F.w8(seen, F.r8(seen) | (1 << ((SPOT.species - 1) % 8)))
  for off = 0, PARTY_SIZE * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
  createMon(SPECIES_LAPRAS, 60, { MOVE_SURF })
  runScript({ 0x44, ITEM_SURF_TOOL & 0xFF, ITEM_SURF_TOOL >> 8, 1, 0, 0x02 })
  F.w32(S.gCurrentRegion, 3); F.w8(F.sb2() + S.SaveBlock2.currentRegion, 3)
  if not F.check("warp to the Route 124 shore", warp(SPOT.g, SPOT.m, SPOT.shore[1], SPOT.shore[2]), where()) then F.finish(); return end
  F.face("Down"); F.idle(10)
  if not F.check("SURF from the party menu", partySurf(), where()) then F.finish(); return end
  for _ = 1, 5 do step("Down") end
  F.check("R on the water species in the DexNav registers it", register(SPOT.species), string.format("var %04X", var(VAR_DEXNAV_SPECIES)))
  -- A chase can cross the shore. Start each trial from the registered Surf position,
  -- varying the delay so the same encounter is not replayed on every restore.
  local start = F.out .. "surf.ss"
  assert(client.savestate(start))
  for i = 1, SEARCHES do
    if R.moves >= 2 and R.underOld >= 1 then break end
    if i > 1 then
      assert(client.loadstate(start))
      F.idle((i - 1) * 7)
    end
    chase(string.format("%s_%d", SPOT.tag, i))
    if F.reportCrash("search" .. i) then break end
  end
  F.L(string.format("  %d searches, %d moves (%d onto the window's side, %d under it), %d steps read; got away or lost: %s",
    R.searches, R.moves, R.sideChanges, R.underOld, R.steps, table.concat(R.lost, " ")))
  F.check("every search ends with control back, afloat only over deep water (" .. R.searches .. " searches)",
    R.searches > 0 and #R.stuck == 0, table.concat(R.stuck, "; "))
  F.check("the arrow reader agrees with the arrow the game draws after each step (" .. R.steps .. " steps)",
    R.steps >= 4 and #R.stepBad == 0, table.concat(R.stepBad, "; "))
  F.check("two moves were seen, one onto a spot of the screen the window covered before the move",
    R.moves >= 2 and R.underOld >= 1, string.format("%d moves, %d side changes, %d under the old window", R.moves, R.sideChanges, R.underOld))
  F.check("after each move the arrow points at the Pokemon's new tile (" .. R.moves .. " moves)",
    R.moves > 0 and #R.arrowBad == 0, table.concat(R.arrowBad, "; "))
  F.check("after each move the window is on the far side of the screen from the Pokemon",
    R.moves > 0 and #R.sideBad == 0, table.concat(R.sideBad, "; "))
  F.check("no move leaves the window over the Pokemon", R.moves > 0 and #R.overBad == 0, table.concat(R.overBad, "; "))
  setVar(VAR_DEXNAV_SPECIES, 0)
  F.L(string.format("  frames: %d", emu.framecount()))
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
