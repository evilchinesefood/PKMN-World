-- Kirk's SHUCKIE sits on the tile west of Kirk while Kirk has it (#972). That tile is also one of
-- the three tiles Kirk can be spoken to from, and it is free while SHUCKIE is on loan. Handing
-- SHUCKIE back from there must not put it on the tile the player is standing on.
--
-- Real input drives both hand-overs: A through Kirk's offer (YES), B on the nickname question,
-- then A through the return (YES). Scenario 1 returns SHUCKIE from below Kirk and expects it back
-- on its usual tile. Scenario 2 resets the errand var (setup only), borrows SHUCKIE again and
-- returns it from SHUCKIE's own tile, then walks off and re-enters the house.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/KirkShuckieReturn.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "KirkShuckieReturn")

local CONTEXT_SHUTDOWN = 2
local MAP_GROUP, MAP_NUM = 90, 3 -- MAP_CIANWOOD_HOUSE3
local FLAG_JOHTO_BADGE_1, VAR_SHUCKIE = 25592, 41130
local LOCALID_SHUCKIE = 2
local BUF = S.gStringVar4 + 900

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
local function setvar(id, v) runScript({ 0x16, id & 0xFF, id >> 8, v & 0xFF, v >> 8, 0x02 }); settle() end
local function getvar(id) runScript({ 0x19, 0x04, 0x80, id & 0xFF, id >> 8, 0x02 }); settle(); return F.r16(S.gSpecialVar_0x8004) end
local function warp(g, n, x, y)
  runScript({ 0x39, g, n, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and hasControl() then F.idle(40); return true end
  end
  return false
end

local function nicknamePrompt()
  -- "nickname" in the game's charmap, lower case
  local want = { 0xE2, 0xDD, 0xD7, 0xDF, 0xE2, 0xD5, 0xE1, 0xD9 }
  for i = 0, 200 do
    local hit = true
    for j, c in ipairs(want) do if F.r8(S.gStringVar4 + i + j - 1) ~= c then hit = false; break end end
    if hit then return true end
    if F.r8(S.gStringVar4 + i) == 0xFF then return false end
  end
  return false
end

-- A through Kirk's lines, B on the nickname question.
local function talk()
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  for i = 1, 4000 do
    if i > 40 and hasControl() then break end
    local btn = nil
    if i % 30 == 0 then btn = nicknamePrompt() and "B" or "A" end
    joypad.set(btn and { [btn] = true } or {})
    emu.frameadvance()
  end
  F.idle(10)
  return hasControl()
end

-- Map coordinates of the live SHUCKIE object, or nil.
local function shuckie()
  for i = 0, 15 do
    local a = S.gObjectEvents + i * 0x24
    if F.r8(a) & 1 == 1 and F.r8(a + 8) == LOCALID_SHUCKIE and F.r8(a + 9) == MAP_NUM and F.r8(a + 10) == MAP_GROUP then
      return F.r16(a + 0x10) - 7, F.r16(a + 0x12) - 7
    end
  end
  return nil
end

local function giveStarter()
  F.dbg(); F.idle(60)
  for _ = 1, 3 do F.press("Down", 3); F.idle(16) end
  F.press("A", 3); F.idle(60)
  F.press("Down", 3); F.idle(16)
  F.press("A", 3); F.idle(60)
  F.spin(1, 3, 0)
  F.spin(0, 9, 9)
  F.idle(90)
  F.bOut(4); F.idle(60)
end

local function borrowAndReturn(tag, x, y, facing)
  F.check(tag .. ": stand below Kirk", warp(MAP_GROUP, MAP_NUM, 4, 5))
  F.face("Up")
  F.check(tag .. ": borrow returns control", talk())
  F.check(tag .. ": SHUCKIE is on loan", getvar(VAR_SHUCKIE) == 1 and F.r8(S.gPartiesCount) == 2, "var=" .. getvar(VAR_SHUCKIE))
  F.check(tag .. ": SHUCKIE left Kirk's side", shuckie() == nil)
  F.check(tag .. ": stand at (" .. x .. "," .. y .. ")", warp(MAP_GROUP, MAP_NUM, x, y))
  F.face(facing)
  F.check(tag .. ": return gives control back", talk())
  F.check(tag .. ": SHUCKIE handed back", getvar(VAR_SHUCKIE) == 3 and F.r8(S.gPartiesCount) == 1, "var=" .. getvar(VAR_SHUCKIE))
  F.check(tag .. ": no crash", F.crashScreen() == nil)
  F.shot(tag .. "_returned")
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  giveStarter()
  F.check("one POKeMON to keep", F.r8(S.gPartiesCount) == 1)
  setflag(FLAG_JOHTO_BADGE_1)

  borrowAndReturn("south", 4, 5, "Up")
  local sx, sy = shuckie()
  F.check("south: SHUCKIE is back on its tile", sx == 3 and sy == 4, tostring(sx) .. "," .. tostring(sy))

  setvar(VAR_SHUCKIE, 0)
  borrowAndReturn("west", 3, 4, "Right")
  sx, sy = shuckie()
  local px, py = F.pos()
  F.check("west: SHUCKIE is back at Kirk's side", sx ~= nil, "no SHUCKIE object")
  F.check("west: SHUCKIE is not on the player's tile", not (sx == px and sy == py),
    "SHUCKIE at " .. tostring(sx) .. "," .. tostring(sy) .. " player at " .. px .. "," .. py)
  F.step("Left")
  F.shot("west_stepped_away")
  px, py = F.pos()
  F.check("west: the player can walk away", px == 2 and py == 4, px .. "," .. py)
  F.check("west: re-enter the house", warp(MAP_GROUP, MAP_NUM, 4, 6))
  sx, sy = shuckie()
  F.check("west: SHUCKIE is on its usual tile after re-entry", sx == 3 and sy == 4, tostring(sx) .. "," .. tostring(sy))
  F.finish()
end)
