-- A save made standing on a map carries that map's object templates as the ROM of the day wrote
-- them. PRs #926, #958, #972 and #980 (and eight more in the same range) appended an object to a
-- small interior. Continue does not re-read templates, so such a save resumes with a zeroed slot
-- inside the new ROM's object table, and the first step spawned that empty template: a second
-- player sprite (graphics id 0) standing in the wall at the map origin.
--
-- For each house the suite stands inside, puts the map in the state a parent-ROM save holds
-- (the appended object removed with the game's own removeobject, its template slot zeroed, which
-- is how a map load leaves an unused slot), saves from the Start menu, soft resets, continues and
-- walks two steps. No live object may have local id 0, the appended slot must hold this ROM's
-- template, and the object must be shown or hidden as a fresh visit would have it.
--
-- With a save argument and PW_REAL=1 the suite resumes a real parent-ROM save instead of making
-- one (PW_CASE names the house the save stands in).
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/OldSaveAppendedObjects.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "OldSaveAppendedObjects")

local CONTEXT_SHUTDOWN = 2
local SENTINEL = 0xFFFF
local USM_ICO_SAVE = 7
local FLAG_SYS_POKEMON_GET = 0x860
local TEMPLATES, TEMPLATE_STRIDE = 3988, 24
local BUF = S.gStringVar4 + 900

-- name, map group, map num, stand tile, two steps, appended local id, its tile, shown on a fresh visit
local CASES = {
  { "cozmo", 5, 6, 5, 5, { "Down", "Up" }, 3, 3, 4, false },      -- the Meteorite is not back yet
  { "mauville", 10, 4, 5, 6, { "Up", "Down" }, 2, 2, 4, true },   -- the table display
  { "cianwood", 90, 3, 4, 6, { "Down", "Up" }, 2, 3, 4, true },   -- SHUCKIE at Kirk's side
  { "pacifidlog", 7, 1, 5, 6, { "Up", "Down" }, 3, 9, 2, true },  -- the telescope
}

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
local function warp(g, n, x, y)
  runScript({ 0x39, g, n, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and hasControl() then F.idle(40); return true end
  end
  return false
end
local function awaitControl(n) for _ = 1, n do if hasControl() then return true end; F.idle(1) end; return hasControl() end

-- Live objects other than the player: a list of { lid, gfx, x, y }.
local function objects()
  local out = {}
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) == 1 and F.r8(o + 8) ~= 0xFF then
      out[#out + 1] = { lid = F.r8(o + 8), gfx = F.r16(o + 4), x = F.rs16(o + 0x10) - 7, y = F.rs16(o + 0x12) - 7 }
    end
  end
  return out
end
local function find(lid)
  for _, o in ipairs(objects()) do if o.lid == lid then return o end end
end
local function describe()
  local parts = {}
  for _, o in ipairs(objects()) do parts[#parts + 1] = string.format("lid%d gfx%d@(%d,%d)", o.lid, o.gfx, o.x, o.y) end
  return table.concat(parts, " ")
end
local function templateLid(lid) return F.r8(F.sb1() + TEMPLATES + (lid - 1) * TEMPLATE_STRIDE) end

local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  F.press("Start", 2); F.idle(60)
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

-- The state a parent-ROM save holds for this map: no live object and no template for the slot.
local function makeLegacy(c)
  local lid = c[7]
  runScript({ 0x53, lid, 0x00, 0x02 }); settle(); F.idle(10)
  local base = F.sb1() + TEMPLATES + (lid - 1) * TEMPLATE_STRIDE
  for k = 0, TEMPLATE_STRIDE - 1 do F.w8(base + k, 0) end
  F.L(string.format("  %s legacy state: %s", c[1], describe()))
  return find(lid) == nil and templateLid(lid) == 0
end

local function resumed(c)
  local name, lid = c[1], c[7]
  awaitControl(600); F.idle(60)
  F.check(name .. ": Continue lands in the saved house", F.grp() == c[2] and F.mapn() == c[3],
    string.format("grp %d map %d", F.grp(), F.mapn()))
  for _, d in ipairs(c[6]) do F.step(d); F.idle(20) end
  F.L(string.format("  %s after Continue and two steps: %s", name, describe()))
  F.shot(name .. "_continued")
  F.check(name .. ": no crash", F.crashScreen() == nil)
  F.check(name .. ": control returns", hasControl())
  local ghost = find(0)
  F.check(name .. ": no object spawned from an empty template", ghost == nil,
    ghost and string.format("lid 0 gfx %d at (%d,%d)", ghost.gfx, ghost.x, ghost.y) or "")
  F.check(name .. ": the appended slot holds this ROM's template", templateLid(lid) == lid, "template lid " .. templateLid(lid))
  local o = find(lid)
  if c[10] then
    F.check(name .. ": the appended object stands on its tile", o ~= nil and o.x == c[8] and o.y == c[9],
      o and string.format("(%d,%d)", o.x, o.y) or "absent")
  else
    F.check(name .. ": the appended object stays hidden", o == nil, o and string.format("(%d,%d)", o.x, o.y) or "")
  end
end

F.run(function()
  local only = os.getenv("PW_CASE") or ""
  if os.getenv("PW_REAL") == "1" then
    if not F.boot(nil, true) then F.check("Continue the supplied save", false); F.finish(); return end
    for _, c in ipairs(CASES) do if c[1] == only then resumed(c) end end
    F.finish(); return
  end
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  runScript({ 0x29, FLAG_SYS_POKEMON_GET & 0xFF, FLAG_SYS_POKEMON_GET >> 8, 0x02 }); settle()
  for _, c in ipairs(CASES) do
    if only == "" or only == c[1] then
      local name = c[1]
      if F.check(name .. ": stand in the house", warp(c[2], c[3], c[4], c[5])) then
        F.check(name .. ": parent-ROM state", makeLegacy(c))
        F.check(name .. ": save from the Start menu", driveSave() == "done")
        softReset()
        if F.check(name .. ": Continue", F.boot(nil, true)) then resumed(c) end
      end
    end
  end
  F.finish()
end)
