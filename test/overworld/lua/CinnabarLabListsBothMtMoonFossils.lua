-- The Cinnabar Lab's fossil list offers every fossil the player carries, both Mt. Moon fossils included.
--
-- #240 lets a player take both Mt. Moon fossils, and the Ruins of Alph hands out a Helix and a Dome
-- too, so the bag can hold the Helix Fossil and the Dome Fossil at once. pokefirered never had that
-- state: its scientist checks the Helix first and, if it is there, opens a list of the Helix (and the
-- Old Amber) only. The Dome Fossil in the bag was not on the list until the Helix had been revived.
--
-- Setup puts the fossils where Mt. Moon's script leaves them (the "got" flags and the items), then the
-- player walks to the scientist and talks with real input. Oracle, per case: the list has one row per
-- fossil held plus Exit (sMenu.maxCursorPos), and the row a player would pick for the fossil under
-- test hands that fossil over and no other (the bag counts and the lab's revive state).
--   helix_dome        Helix + Dome: the list is HELIX FOSSIL, DOME FOSSIL, Exit; row 1 takes the Dome.
--   helix_dome_amber  Helix + Dome + Old Amber: four rows; row 2 takes the Old Amber.
-- `PW_CASE=<name>` runs one; the default runs both.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "CinnabarLabListsBothMtMoonFossils")

local CINNABAR_G, ENTRANCE_M, EXPERIMENT_M = 46, 1, 4
local HELIX, DOME, AMBER = 165, 166, 167
local KANTO_FLAGS = 0xA40
local FLAG_GOT_FOSSIL_FROM_MT_MOON = KANTO_FLAGS + 0x232
local FLAG_GOT_OLD_AMBER = KANTO_FLAGS + 0x25E
local FLAG_GOT_DOME_FOSSIL, FLAG_GOT_HELIX_FOSSIL = KANTO_FLAGS + 0x272, KANTO_FLAGS + 0x273
local VAR_REVIVE_STATE = 0xA043
local LOCALID_SCIENTIST = 2
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local ONLY = os.getenv("PW_CASE")

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function var(id) return F.r16(S.gSaveblock3 + S.SaveBlock3.regionVars + (id - 0xA000) * 2) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function taskLive(fn)
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (fn & ~1) then return true end
  end
  return false
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(30)
end
local function lo(v) return v & 0xFF end
local function hi(v) return v >> 8 end
-- What Mt. Moon's fossil script leaves: the "got" flag set and the fossil in the bag.
local function gotFossil(flag, item)
  runScript({ 0x29, lo(flag), hi(flag), 0x44, lo(item), hi(item), 1, 0, 0x02 })
end
local function settle(tag)
  for i = 1, 900 do
    if F.reportCrash(tag) then return false end
    if hasControl() then F.idle(30); if hasControl() then return true end end
    if i % 15 == 0 then F.press("B", 2) else F.idle(1) end
  end
  F.shot(tag .. "_stuck")
  return false
end

-- The scientist wanders one tile around (12,3), so a blocked step waits for him to move on.
local function walk(path, tag)
  local i = 1
  for _ = 1, 12 do
    while i <= #path and F.leg(path[i][1], path[i][2]) do i = i + 1 end
    if i > #path then return true end
    F.idle(40)
  end
  F.shot(tag .. "_stuck")
  return false
end
local function askScientist(tag)
  local px, py = F.pos()
  local path = (py == 4 and px >= 10) and { { 12, 4 } } or { { 7, 7 }, { 10, 7 }, { 10, 4 }, { 12, 4 } }
  F.check(tag .. ": walk to the scientist", walk(path, tag .. "_walk"), where())
  for _ = 1, 120 do
    local dir
    for i = 0, 15 do
      local b = S.gObjectEvents + i * S.ObjectEvent.stride
      if (F.r8(b) & 1) == 1 and F.r8(b + S.ObjectEvent.localId) == LOCALID_SCIENTIST then
        local x, y = F.rs16(b + S.ObjectEvent.x) - 7, F.rs16(b + S.ObjectEvent.y) - 7
        if x == 12 and y == 3 then dir = "Up" elseif x == 11 and y == 4 then dir = "Left" elseif x == 13 and y == 4 then dir = "Right" end
      end
    end
    if dir then
      F.face(dir)
      F.press("A", 2); F.idle(30)
      if not hasControl() then return true end
    else
      F.idle(30)
    end
  end
  F.check(tag .. ": the scientist answers", false, where())
  return false
end

-- Page the greeting with A until the fossil list is up. Returns its row count (0 if it never opened).
local function openList(tag)
  for _ = 1, 40 do
    if taskLive(S.Task_HandleMultichoiceInput) then
      F.idle(10)
      F.shot(tag .. "_list")
      return F.r8(S.sMenu + S.Menu.maxCursorPos) + 1
    end
    if hasControl() then break end
    F.press("A", 2); F.idle(30)
  end
  F.shot(tag .. "_nolist")
  return 0
end
local function pickRow(row)
  for _ = 1, 8 do
    local c = F.mcur()
    if c == row then break end
    F.press(c < row and "Down" or "Up", 2); F.idle(10)
  end
  F.press("A", 2); F.idle(30)
end
-- Answer the doctor's Yes/No with Yes and page the rest.
local function finishYes(tag)
  for i = 1, 40 do
    if hasControl() then break end
    if i <= 6 then F.shot(string.format("%s_t%d", tag, i)) end
    F.press("A", 2); F.idle(30)
  end
  settle(tag .. "_settle")
end

local function leaveRoom()
  F.warpTo(0, 4, 6, 0, 0, 1, 0, 0, 0, CINNABAR_G, ENTRANCE_M, "entrance")
  instantText()
end
local function enterRoom()
  F.warpTo(0, 4, 6, 0, 0, 4, 0, 0, 0, CINNABAR_G, EXPERIMENT_M, "lab")
  instantText()
end

local CASES = {
  { name = "helix_dome", fossils = { { FLAG_GOT_HELIX_FOSSIL, HELIX }, { FLAG_GOT_DOME_FOSSIL, DOME } },
    rows = 3, pick = 1, taken = DOME, label = "the Dome Fossil" },
  { name = "helix_dome_amber",
    fossils = { { FLAG_GOT_HELIX_FOSSIL, HELIX }, { FLAG_GOT_DOME_FOSSIL, DOME }, { FLAG_GOT_OLD_AMBER, AMBER } },
    rows = 4, pick = 2, taken = AMBER, label = "the Old Amber" },
}

local function counts() return { [HELIX] = F.itemCount(HELIX), [DOME] = F.itemCount(DOME), [AMBER] = F.itemCount(AMBER) } end
local function countStr(c) return string.format("helix=%d dome=%d amber=%d", c[HELIX], c[DOME], c[AMBER]) end

local function runCase(c)
  leaveRoom()
  for _, f in ipairs(c.fossils) do gotFossil(f[1], f[2]) end
  runScript({ 0x29, lo(FLAG_GOT_FOSSIL_FROM_MT_MOON), hi(FLAG_GOT_FOSSIL_FROM_MT_MOON), 0x02 })
  local before = counts()
  F.check(c.name .. ": setup, every fossil is in the bag", before[c.taken] == 1, countStr(before))
  enterRoom()
  askScientist(c.name)
  local rows = openList(c.name)
  F.check(c.name .. ": the list has a row for each fossil carried, plus Exit", rows == c.rows,
    string.format("rows=%d want %d", rows, c.rows))
  pickRow(c.pick)
  finishYes(c.name .. "_yes")
  local after = counts()
  F.check(c.name .. ": row " .. c.pick .. " hands over " .. c.label .. " and nothing else",
    after[c.taken] == before[c.taken] - 1 and
    (after[HELIX] + after[DOME] + after[AMBER]) == (before[HELIX] + before[DOME] + before[AMBER]) - 1,
    countStr(before) .. " -> " .. countStr(after))
  F.check(c.name .. ": the revival starts", var(VAR_REVIVE_STATE) == 1, "revive state " .. var(VAR_REVIVE_STATE))
  F.check(c.name .. ": control returns", hasControl(), where())
  -- Clear the lab for the next case: no revival pending, bag emptied of fossils.
  runScript({ 0x16, lo(VAR_REVIVE_STATE), hi(VAR_REVIVE_STATE), 0, 0, 0x02 })
  for _, id in ipairs({ HELIX, DOME, AMBER }) do
    local n = F.itemCount(id)
    if n > 0 then runScript({ 0x45, lo(id), hi(id), lo(n), hi(n), 0x02 }) end
  end
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  for _, c in ipairs(CASES) do
    if not ONLY or ONLY == c.name then runCase(c) end
  end
  F.check("no crash", not F.crashScreen())
  F.finish()
end)
