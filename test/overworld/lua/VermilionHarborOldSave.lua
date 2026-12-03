-- A save made in Vermilion's harbor before #870, continued on this ROM (#1025). The harbor office
-- door at (26,29) became boardwalk, the Port Terminal was built on the harbor water south of the
-- pier with its door at (34,32), and the city gained an eleventh object. Continue must show this
-- ROM's harbor at once, the new door must work both ways, and a surfer who saved on the water the
-- terminal now covers must not resume walled in under its roof.
--
-- Fresh run: for each case the suite stands on the tile, leaves the state the older ROM's save
-- holds (the eleventh object removed with the game's own removeobject and its template zeroed, the
-- older ROM's two door blocks written into the saved view), saves from the Start menu, soft
-- resets, continues and then walks with real input.
--   office: saved below the former office door.
--   door:   saved on the boardwalk two tiles north of the new door.
--   surf:   saved where the terminal now stands (the older ROM's open water).
--
-- Then three real saves from the older ROM (8024639d41, see MANIFEST.md) are continued and walked
-- the same way: fixtures/v14_vermilion_office.srm, _door.srm and _surf.srm (a surfer afloat at
-- (34,35)).
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/VermilionHarborOldSave.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "VermilionHarborOldSave")

local CONTEXT_SHUTDOWN = 2
local SENTINEL, USM_ICO_SAVE = 0xFFFF, 7
local KANTO, VERMILION = 37, 5
local PORT_GROUP, PORT_INSIDE = 43, 2
local TEMPLATES, TEMPLATE_STRIDE = 3988, 24
local APPENDED_LID = 11
local OFFICE = { x = 26, y = 29, old = 0x069E }
local DOOR = { x = 34, y = 32, old = 0x112B }
local AVATAR_SURFING = 0x08
local BUF = S.gStringVar4 + 900
local OUT = os.getenv("PW_OUT") or "./"

local CASES = {
  office = { x = 26, y = 30 },
  door = { x = 34, y = 30 },
  surf = { x = 34, y = 35, face = "Up" },
}
local ORDER = { "office", "door", "surf" }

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
local function blockAddr(x, y)
  local w = F.r32(S.gBackupMapLayout)
  return F.r32(S.gBackupMapLayout + 8) + 2 * ((x + 7) + w * (y + 7))
end
local function block(x, y) return F.r16(blockAddr(x, y)) end
local function blocked(x, y) return (block(x, y) >> 10) & 3 ~= 0 end
local function where()
  local x, y = F.pos()
  return string.format("%d/%d (%d,%d) block %04X avatar %02X", F.grp(), F.mapn(), x, y, block(x, y), F.r8(S.gPlayerAvatar))
end
local function ghost()
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) == 1 and F.r8(o + 8) == 0 then return true end
  end
  return false
end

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

-- The state the older ROM's save holds: ten objects, and its own blocks at the two doors.
local function makeLegacy()
  runScript({ 0x53, APPENDED_LID, 0x00, 0x02 }); settle(); F.idle(10)
  local base = F.sb1() + TEMPLATES + (APPENDED_LID - 1) * TEMPLATE_STRIDE
  for k = 0, TEMPLATE_STRIDE - 1 do F.w8(base + k, 0) end
  F.w16(blockAddr(OFFICE.x, OFFICE.y), OFFICE.old)
  F.w16(blockAddr(DOOR.x, DOOR.y), DOOR.old)
  return F.r8(base) == 0
end

local function hold(dir, frames)
  for _ = 1, frames do joypad.set({ [dir] = true }); emu.frameadvance() end
  joypad.set({})
end

-- `fresh` holds this ROM's blocks at the two doors, read on an ordinary visit (nil for a real save).
local function resumed(name, fresh, tag)
  local c = CASES[name]
  local case = name
  name = tag or name
  awaitControl(900); F.idle(60)
  F.shot(name .. "_continued")
  F.L("  " .. name .. " after Continue: " .. where())
  F.check(name .. ": Continue lands in Vermilion City with control", F.grp() == KANTO and F.mapn() == VERMILION and hasControl(), where())
  F.check(name .. ": no crash", F.crashScreen() == nil)
  local o, d = block(OFFICE.x, OFFICE.y), block(DOOR.x, DOOR.y)
  F.check(name .. ": the former office door is boardwalk on the first frame", o ~= OFFICE.old and (fresh == nil or o == fresh.office) and (o >> 10) & 3 == 0,
    string.format("%04X", o))
  F.check(name .. ": the Port Terminal door stands on the pier on the first frame", d ~= DOOR.old and (fresh == nil or d == fresh.door), string.format("%04X", d))
  F.check(name .. ": no object spawned from an empty template", not ghost())
  local x, y = F.pos()
  if case == "office" then
    F.check(name .. ": the player stands where the save was made", x == c.x and y == c.y, where())
    F.step("Up")
    x, y = F.pos()
    F.shot(name .. "_" .. "office_walked_up")
    F.check(name .. ": the old door tile is walked over, with no warp", F.grp() == KANTO and F.mapn() == VERMILION and x == OFFICE.x and y == OFFICE.y, where())
  elseif case == "door" then
    F.check(name .. ": the player stands where the save was made", x == c.x and y == c.y, where())
    hold("Down", 60)
    for _ = 1, 400 do if F.grp() == PORT_GROUP and F.mapn() == PORT_INSIDE and hasControl() then break end; F.idle(1) end
    F.idle(30)
    F.shot(name .. "_" .. "door_inside")
    F.check(name .. ": walking down enters the Port Terminal", F.grp() == PORT_GROUP and F.mapn() == PORT_INSIDE, where())
    for _ = 1, 600 do
      joypad.set({ Up = true }); emu.frameadvance()
      if F.grp() == KANTO and F.mapn() == VERMILION then break end
    end
    joypad.set({})
    awaitControl(400); F.idle(40)
    x, y = F.pos()
    F.shot(name .. "_" .. "door_back_outside")
    F.check(name .. ": walking back out lands on the pier at the door", F.grp() == KANTO and F.mapn() == VERMILION and x == DOOR.x and y == DOOR.y, where())
  else
    local open = false
    for _, n in ipairs({ { 0, -1 }, { 0, 1 }, { -1, 0 }, { 1, 0 } }) do
      if not blocked(x + n[1], y + n[2]) then open = true end
    end
    F.check(name .. ": the player is not walled in under the terminal roof", not blocked(x, y) and open, where())
    local moved = false
    for _, dir in ipairs({ "Up", "Left", "Right", "Down" }) do
      if F.grp() == KANTO and F.mapn() == VERMILION and F.step(dir) then moved = true; break end
    end
    F.shot(name .. "_" .. "surf_after_step")
    F.check(name .. ": the player can walk away", moved, where())
    F.check(name .. ": on foot on land, or afloat on water", (F.r8(S.gPlayerAvatar) & AVATAR_SURFING) == 0 or not blocked(F.pos()), where())
  end
  F.check(name .. ": control at the end", awaitControl(300) and F.crashScreen() == nil, where())
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  local hx, hy = F.pos()
  local hg, hn = F.grp(), F.mapn()
  local only = os.getenv("PW_CASE") or ""
  for _, name in ipairs(ORDER) do
    if only == "" or only == name then
      local c = CASES[name]
      if F.check(name .. ": stand in the harbor", warp(KANTO, VERMILION, c.x, c.y)) then
        local fresh = { office = block(OFFICE.x, OFFICE.y), door = block(DOOR.x, DOOR.y) }
        if c.face then F.face(c.face) end; F.idle(10)
        F.check(name .. ": the older ROM's saved state", makeLegacy())
        F.check(name .. ": save from the Start menu", driveSave() == "done")
        softReset()
        if F.check(name .. ": Continue", F.boot(nil, true)) then resumed(name, fresh) end
        -- leave the city so the next case starts from an ordinary map load
        F.check(name .. ": back to the hub", warp(hg, hn, hx, hy))
      end
    end
  end
  -- Real saves from the older ROM.
  for _, name in ipairs(ORDER) do
    if only == "" or only == name then
      local fixture = "v14_vermilion_" .. name
      local f = io.open(here .. "fixtures/" .. fixture .. ".srm", "rb")
      local img = f and f:read("a")
      if f then f:close() end
      if F.check(fixture .. ": fixture present", img ~= nil and #img >= 0x20000) then
        local p = OUT .. fixture .. ".sav"
        f = assert(io.open(p, "wb")); f:write(img:sub(1, 0x20000)); f:close()
        client.loadsave(p)
        client.reboot_core()
        F.idle(60)
        if F.check(fixture .. ": Continue", F.boot(nil, true)) then resumed(name, nil, fixture) end
      end
    end
  end
  F.finish()
end)
