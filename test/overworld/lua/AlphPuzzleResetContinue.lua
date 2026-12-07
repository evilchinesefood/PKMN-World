-- The Ruins of Alph sliding puzzles left half done, soft reset with a tile in hand, reset during
-- the floor drop, mashed through the drop, and saved and continued before the puzzle, after the
-- drop on B1F and on the opened hole once the player climbs back up. Every trigger is real input:
-- the sign, the puzzle keys, the Start menu SAVE, A+B+Start+Select and Continue.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/AlphPuzzleResetContinue.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "AlphPuzzleResetContinue")

local CONTEXT_SHUTDOWN = 2
local USM_ICO_SAVE, SENTINEL = 7, 0xFFFF
local G, CHAMBERS, B1F = 79, 5, 4
local SPRITE_STRIDE, SPRITE_DATA = 68, 0x2E
local METATILE_HOLE_L, METATILE_HOLE_R = 0x302, 0x303
local BUF = S.gStringVar4 + 900
local SEED = tonumber(os.getenv("PW_SEED") or "1")
local SOLVED = { { 0, 1, 2, 3, 4, 0 }, { 0, 5, 6, 7, 8, 0 }, { 0, 9, 10, 11, 12, 0 }, { 0, 13, 14, 15, 16, 0 } }
local OMANYTE = { name = "omanyte", x = 5, y = 22, flag = 0x602C, itemFlag = 0x606E, item = 165 }
local AERO = { name = "aerodactyl", x = 21, y = 22, flag = 0x602A, itemFlag = 0x606F, item = 167 }
local ITEM_FLAGS = { 0x606D, 0x606E, 0x606F, 0x6070 }

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function runScript(bytes)
  for i, v in ipairs(bytes) do F.w8(BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
end
local function settle() for _ = 1, 300 do F.idle(1); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then return end end end
local function setflag(id) runScript({ 0x29, id & 0xFF, id >> 8, 0x02 }); settle() end
local function warp(g, n, x, y)
  runScript({ 0x39, g, n, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and hasControl() then F.idle(30); return true end
  end
  return false
end
local function johtoFlag(id)
  return (F.r8(F.sb3() + S.SaveBlock3.johtoFlags + ((id - 0x6000) // 8)) & (1 << (id % 8))) ~= 0
end
local function awaitControl(btn, tries)
  for _ = 1, tries or 60 do
    if hasControl() then F.idle(10); return true end
    F.press(btn or "B", 2); F.idle(20)
  end
  return hasControl()
end
local function at() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function on(map, x, y) local px, py = F.pos(); return F.grp() == G and F.mapn() == map and px == x and py == y end
local function tileAt(x, y)
  local w = F.r32(S.gBackupMapLayout + S.BackupMapLayout.width)
  local p = F.r32(S.gBackupMapLayout + S.BackupMapLayout.map)
  if p < 0x02000000 or w <= 0 then return -1 end
  return F.r16(p + 2 * ((x + 7) + (y + 7) * w)) & 0x3FF
end
local function holeOpen(p) return tileAt(p.x - 1, p.y) == METATILE_HOLE_L and tileAt(p.x, p.y) == METATILE_HOLE_R end

-- The live board: struct SlidingPuzzle { u8 tiles[4][6]; puzzleId; cursorSpriteId; heldTile; solved; }
-- and each tile sprite's data[] (row 2, col 3, tile id 4, orientation 5).
local function board() return F.r32(S.sSlidingPuzzle) end
local function cell(r, c) return F.r8(board() + r * 6 + c) end
local function held() return F.r8(board() + 26) end
local function solvedFlag() return F.r8(board() + 27) end
local function sdata(id, k) return F.rs16(S.gSprites + id * SPRITE_STRIDE + SPRITE_DATA + k * 2) end
local function cursorRC() local c = F.r8(board() + 25); return sdata(c, 2), sdata(c, 3) end
local function inPuzzle() return F.cb2() == (S.CB2_SlidingPuzzle & ~1) end
local function layout()
  local t = {}
  for r = 0, 3 do for c = 0, 5 do
    local id = cell(r, c)
    t[#t + 1] = id == 0 and "--" or string.format("%d/%d", sdata(id, 4), sdata(id, 5))
  end end
  return table.concat(t, " ")
end
local function placed()
  local n = 0
  for r = 0, 3 do for c = 0, 5 do
    local want, id = SOLVED[r + 1][c + 1], cell(r, c)
    if want ~= 0 and id ~= 0 and sdata(id, 4) == want and sdata(id, 5) == 0 then n = n + 1 end
  end end
  return n
end

local function press(b) F.press(b, 2); F.idle(16) end
local function moveTo(r, c)
  for _ = 1, 12 do
    local cr, cc = cursorRC()
    if cr == r and cc == c then return true end
    if cc < c then press("Right") elseif cc > c then press("Left") elseif cr < r then press("Down") else press("Up") end
  end
  return false
end
local function find(tileId)
  for r = 0, 3 do for c = 0, 5 do
    local id = cell(r, c)
    if id ~= 0 and sdata(id, 4) == tileId then return r, c end
  end end
end
-- Places tiles in reading order until `limit` of them have gone home (all of them with no limit).
-- With `keep` the last tile picked up stays in hand.
local function solve(limit, keep)
  local done = 0
  for r = 0, 3 do for c = 0, 5 do
    local want = SOLVED[r + 1][c + 1]
    local id = cell(r, c)
    if want ~= 0 and not (id ~= 0 and sdata(id, 4) == want and sdata(id, 5) == 0) then
      if limit and done >= limit then
        if keep then local sr, sc = find(want); moveTo(sr, sc); press("A") end
        return solvedFlag() == 1
      end
      local sr, sc = find(want)
      moveTo(sr, sc); press("A")
      moveTo(r, c)
      for _ = 1, 4 do if sdata(held(), 5) == 0 then break end press("R"); F.idle(30) end
      press("A")
      if held() ~= 0 then moveTo(sr, sc); press("A") end
      done = done + 1
    end
  end end
  return solvedFlag() == 1
end

local function openSign()
  F.face("Up"); F.press("A", 2)
  for _ = 1, 300 do F.idle(1); if inPuzzle() then F.idle(60); return true end end
  return false
end

local function openStart()
  for _ = 1, 60 do
    F.press("Start", 1); F.idle(1)
    if F.r8(S.sLockFieldControls) ~= 0 then F.idle(60); return true end
  end
  return false
end
local function save()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  if not openStart() then return "nomenu" end
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1 and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end
local function softReset()
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
end
local function resetAndContinue(tag)
  softReset(); F.idle(60)
  local ok = F.boot(G, true)
  F.check(tag .. ": Continue reaches the field", ok, at())
  if F.reportCrash(tag) then F.check(tag .. ": no crash", false); return false end
  F.check(tag .. ": control returns after Continue", awaitControl("B", 40), at())
  return ok
end

-- Falls through the opened floor: A on the solved board, then `mash` frames of seeded input (or
-- none) until the player stands on B1F on the same tile with control back.
local function drop(p, mash)
  local rng = SEED * 7919 + 17
  local function rand(n) rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF; return (rng >> 8) % n end
  local keys = { "A", "B", "Start", "Select", "Up", "Down", "Left", "Right", "L", "R" }
  F.press("A", 2)
  for _ = 1, 2400 do
    if mash then
      local k = rand(#keys + 4)
      if k < #keys then joypad.set({ [keys[k + 1]] = true }) else joypad.set({}) end
      emu.frameadvance()
    else
      F.idle(1)
    end
    if F.ow() and on(B1F, p.x, p.y) and hasControl() then F.idle(30); return true end
  end
  return false
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  for _, id in ipairs(ITEM_FLAGS) do setflag(id) end

  -- 1. Half solved, then left with B: nothing is kept and the next visit starts the same board.
  if F.check("half: stand before the Omanyte sign", warp(G, CHAMBERS, OMANYTE.x, OMANYTE.y), at())
    and F.check("half: the sign opens the puzzle", openSign()) then
    local start = layout()
    solve(6)
    F.check("half: six tiles placed by hand", placed() >= 6 and solvedFlag() == 0, "placed=" .. placed())
    F.shot("half_placed")
    press("B")
    F.check("half: B leaves a half-solved board", awaitControl("B", 20), at())
    F.check("half: the puzzle stays unsolved", not johtoFlag(OMANYTE.flag))
    F.check("half: the floor stays shut", not holeOpen(OMANYTE), string.format("%03X %03X", tileAt(4, 22), tileAt(5, 22)))
    F.check("half: the reward stays hidden", johtoFlag(OMANYTE.itemFlag))
    if F.check("half: the sign opens the puzzle again", openSign()) then
      local again = layout()
      F.check("half: the board starts over", again == start, again)
      press("B"); awaitControl("B", 20)
    end
  end

  -- 2. Saved before the Aerodactyl puzzle, soft reset with a tile in hand: Continue puts the player
  -- back before the sign with nothing solved, and the puzzle still works.
  local p = AERO
  if F.check("reset: stand before the Aerodactyl sign", warp(G, CHAMBERS, p.x, p.y), at()) then
    F.face("Up")
    F.check("reset: saved before the puzzle", save() == "done")
    if F.check("reset: the sign opens the puzzle", openSign()) then
      local start = layout()
      solve(5, true)
      F.check("reset: a tile is in hand at the reset", held() ~= 0, "held=" .. held())
      F.shot("reset_holding")
      if resetAndContinue("reset") then
        F.check("reset: back before the sign", on(CHAMBERS, p.x, p.y), at())
        F.check("reset: the puzzle is unsolved", not johtoFlag(p.flag))
        F.check("reset: the floor is shut", not holeOpen(p))
        F.shot("reset_continued")
        if F.check("reset: the sign opens the puzzle after Continue", openSign()) then
          F.check("reset: the board starts over", layout() == start, layout())
          F.check("reset: solved with real input after Continue", solve(), "solved=" .. solvedFlag())
        end
      end
    end
  end

  -- 3. Soft reset during the floor drop: the solve was never saved, so Continue gives the puzzle back.
  if inPuzzle() and solvedFlag() == 1 then
    F.idle(240); F.press("A", 2)
    local shaking = false
    for _ = 1, 600 do F.idle(1); if johtoFlag(p.flag) and F.ow() then shaking = true; break end end
    F.check("dropreset: the completion flag is set as the floor opens", shaking)
    F.idle(40); F.shot("dropreset_shaking")
    if resetAndContinue("dropreset") then
      F.check("dropreset: back before the sign", on(CHAMBERS, p.x, p.y), at())
      F.check("dropreset: the unsaved solve is gone", not johtoFlag(p.flag))
      F.check("dropreset: the floor is shut", not holeOpen(p), string.format("%03X %03X", tileAt(20, 22), tileAt(21, 22)))
      F.check("dropreset: the reward is hidden again", johtoFlag(p.itemFlag))
    end
  end

  -- 4. Solve again and mash through the drop.
  if F.check("mash: the sign opens the puzzle", openSign()) then
    F.check("mash: solved with real input", solve(), "solved=" .. solvedFlag())
    F.idle(240)
    F.check("mash: a mash through the drop lands on B1F with control", drop(p, true), at())
    F.check("mash: the completion flag is set", johtoFlag(p.flag))
    F.check("mash: the reward is unhidden", not johtoFlag(p.itemFlag))
    F.check("mash: no crash", not F.reportCrash("mash"))
    F.shot("mash_b1f")
  end

  -- 5. Saved on B1F right after the drop, reward still on the floor.
  if on(B1F, p.x, p.y) then
    awaitControl("B", 20)
    F.check("b1f: saved after the drop", save() == "done")
    if resetAndContinue("b1f") then
      F.check("b1f: back on B1F on the landing tile", on(B1F, p.x, p.y), at())
      F.check("b1f: the solve survived", johtoFlag(p.flag))
      F.shot("b1f_continued")
      F.face("Up"); F.press("A", 2); awaitControl("B", 30)
      F.check("b1f: the reward goes into the bag after Continue", F.itemCount(p.item) == 1 and johtoFlag(p.itemFlag),
        "count=" .. F.itemCount(p.item))
    end
  end

  -- 6. Out by B1F's ladder, then saved in the chamber one tile below the opened hole, continued,
  -- and down the hole again. B1F's landing tiles are plain floor: the ladder is the only way out.
  -- Wild Unown wander B1F as overworld Pokemon and can stand in the way, so a blocked leg waits and
  -- tries again.
  if on(B1F, p.x, p.y) then
    local out = true
    for _, pt in ipairs({ { 21, 20 }, { 9, 20 }, { 9, 18 }, { 15, 18 }, { 15, 17 } }) do
      local ok = false
      for _ = 1, 8 do if F.leg(pt[1], pt[2]) then ok = true; break end F.idle(60) end
      out = out and ok
    end
    F.step("Up")
    local outside = false
    for _ = 1, 300 do F.idle(2); if F.ow() and F.mapn() ~= B1F and hasControl() then outside = true; break end end
    F.check("hole: B1F's ladder leads out of the ruins", out and outside and F.grp() == 75 and F.mapn() == 7, at())
  end
  if F.check("hole: stand below the opened hole", warp(G, CHAMBERS, p.x, p.y + 1), at()) then
    F.check("hole: the hole is drawn on entry", holeOpen(p), string.format("%03X %03X", tileAt(20, 22), tileAt(21, 22)))
    F.face("Up")
    F.check("hole: saved below the hole", save() == "done")
    if resetAndContinue("hole") then
      F.check("hole: back below the hole", on(CHAMBERS, p.x, p.y + 1), at())
      F.check("hole: the hole is drawn after Continue", holeOpen(p), string.format("%03X %03X", tileAt(20, 22), tileAt(21, 22)))
      F.shot("hole_continued")
      F.step("Up")
      local fell = false
      for _ = 1, 400 do F.idle(2); if F.ow() and F.mapn() == B1F and hasControl() then fell = true; break end end
      F.check("hole: stepping into the hole drops to B1F", fell, at())
      F.check("hole: the solve and reward stay", johtoFlag(p.flag) and F.itemCount(p.item) == 1)
      F.check("hole: B1F is walkable after the fall", F.step("Left") or F.step("Right"), at())
      F.shot("hole_fell")
    end
  end
  F.finish()
end)
