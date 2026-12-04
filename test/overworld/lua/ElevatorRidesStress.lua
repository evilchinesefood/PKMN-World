-- The Celadon Department Store, Rocket Hideout and Lilycove Department Store elevators, which no
-- suite rode (GoldenrodElevatorRides covers Goldenrod's). Celadon and the Rocket Hideout run the
-- FireRed panel script (DrawElevatorCurrentFloorWindow, InitElevatorFloorSelectMenuPos,
-- AnimateElevator); Lilycove runs Emerald's attendant (ShowDeptStoreElevatorFloorSelect,
-- MoveElevator). Each elevator remembers the floor it was entered from in the dynamic warp.
--
-- Setup gives one Pokemon (so a follower walks behind the player) and warps beside the ground
-- floor's elevator door. Everything after that is real input: walking in through the door, the
-- panel or attendant, the floor list, the ride, walking out, and walking back in. Each ride must
-- open the list with the cursor on the current floor and "Now on:" naming it, then end with the
-- floor variable and dynamic warp on the chosen floor and control back; walking out must land on
-- that floor's elevator door. Rides cover every floor, the current floor, the list's EXIT row,
-- B, seeded mashes (PW_SEED) through the doors and the ride, and the Rocket Hideout's refusal
-- without the Lift Key. Last, the suite saves inside the Celadon elevator after a ride, soft
-- resets in the middle of the next ride and continues: the player must stand in the elevator,
-- which must still know the floor of the save, and the next ride must work.
--
-- PW_ELEV_ONLY=<celadon|rocket|lilycove|reset> runs one part.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/ElevatorRidesStress.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "ElevatorRidesStress")

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local PARTY_SIZE = 6
local SPECIES_GROWLITHE = 58
local OBJ_EVENT_ID_FOLLOWER = 0xFE
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local FLAG_CAN_USE_ROCKET_HIDEOUT_LIFT = 0xA40 + 0x2A5
local VAR_ELEVATOR_FLOOR = 0xA000 + 0x15
local VAR_DEPT_STORE_FLOOR = 0x4043
local ONLY = os.getenv("PW_ELEV_ONLY")
local OPP = { Up = "Down", Down = "Up", Left = "Right", Right = "Left" }

local seed = tonumber(os.getenv("PW_SEED") or "") or 1
local function rand(n)
  seed = (seed * 1103515245 + 12345) % 2147483648
  return (seed >> 16) % n + 1
end
local PRE_MENU_KEYS = { "A", "B", "Up", "Down", "Left", "Right", "Start", "Select", "L", "R" }
local LOCKED_KEYS = { "A", "B", "Select", "L", "R", "Start" }

-- Buildings. rows: list row -> floor map num. floor: map num -> floor index (the "Now on" table
-- and the floor variable). door: each floor's elevator door, where the dynamic warp lands.
local B = {
  celadon = {
    g = 44, elev = 6, base = 0, cancel = 5, var = VAR_ELEVATOR_FLOOR,
    rows = { [0] = 4, 3, 2, 1, 0 },
    floor = { [0] = 4, 5, 6, 7, 8 },
    name = { [0] = "1F", "2F", "3F", "4F", "5F" },
    door = function() return 6, 1 end,
    panel = { 0, 3, "Up" }, exit = { 2, 5 },
  },
  rocket = {
    g = 35, elev = 46, base = 42, cancel = 3, var = VAR_ELEVATOR_FLOOR,
    rows = { [0] = 42, 43, 45 },
    floor = { [42] = 3, [43] = 2, [45] = 0 },
    name = { [42] = "B1F", [43] = "B2F", [45] = "B4F" },
    door = function(m) if m == 42 then return 24, 25 elseif m == 43 then return 28, 16 end return 20, 23 end,
    panel = { 0, 3, "Up" }, exit = { 2, 5 },
  },
  lilycove = {
    g = 13, elev = 7, base = 16, cancel = 5, var = VAR_DEPT_STORE_FLOOR,
    rows = { [0] = 20, 19, 18, 17, 16 },
    floor = { [16] = 4, [17] = 5, [18] = 6, [19] = 7, [20] = 8 },
    name = { [16] = "1F", [17] = "2F", [18] = "3F", [19] = "4F", [20] = "5F" },
    door = function() return 2, 1 end,
    panel = { 1, 5, "Left" }, exit = { 1, 5 },
  },
}

local SCRIPT_BUF = S.gStringVar4 + 900
local function runScript(bytes)
  for i, v in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, 0)
  for _ = 1, 4 do le16(b, 0) end
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function awaitControl(n)
  local steady = 0
  for i = 1, n do
    if hasControl() then steady = steady + 1 else steady = 0 end
    if steady >= 20 then return true end
    emu.frameadvance()
    if i % 120 == 0 and F.reportCrash("await") then return false end
  end
  return false
end
local function sb1Flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  if on == nil then return (F.r8(a) & m) ~= 0 end
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function getVar(v)
  if v >= 0xA000 then return F.r16(F.sb3() + S.SaveBlock3.regionVars + (v - 0xA000) * 2) end
  return F.r16(F.sb1() + S.SaveBlock1.vars + (v - 0x4000) * 2)
end
local function dyn() -- dynamicWarp: group, num
  local a = F.sb1() + S.SaveBlock1.dynamicWarp
  return F.rs8(a), F.rs8(a + 1)
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function follower()
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 and F.r8(o + S.ObjectEvent.localId) == OBJ_EVENT_ID_FOLLOWER then
      return { hidden = ((F.r8(o + 1) >> 5) & 1) == 1, x = F.rs16(o + 0x10) - 7, y = F.rs16(o + 0x12) - 7 }
    end
  end
end

local function warp(g, n, x, y)
  runScript({ 0x39, g, n, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and hasControl() then F.idle(20); return true end
  end
  return false
end

-- Walk back in through a floor's elevator door from the tile below it.
local function enter(b, tag)
  local dx, dy = b.door(F.mapn())
  F.leg(dx, dy + 1)
  for _ = 1, 120 do
    if F.grp() == b.g and F.mapn() == b.elev then break end
    joypad.set({ Up = true }); emu.frameadvance()
  end
  joypad.set({})
  local ok = F.grp() == b.g and F.mapn() == b.elev and awaitControl(900)
  F.check(tag .. ": walks into the elevator", ok, where())
  return ok
end

local function toPanel(b)
  if not F.leg(b.panel[1], b.panel[2]) then return false end
  F.face(b.panel[3])
  return true
end

local function menuOpen(b) return F.r8(S.sMenu + S.Menu.maxCursorPos) == b.cancel end

-- One ride from inside the elevator. row = list row (nil with useB for B, b.cancel for EXIT).
local function ride(b, tag, row, mash, useB)
  local fromNum = select(2, dyn())
  local dest = (useB or row == b.cancel) and fromNum or b.rows[row]
  if not F.check(tag .. ": reaches the panel", toPanel(b), where()) then return false end
  F.w8(S.sMenu + S.Menu.cursorPos, 0)
  F.w8(S.sMenu + S.Menu.maxCursorPos, 0)
  F.press("A", 2)
  local opened = false
  for i = 1, 900 do
    if menuOpen(b) then opened = true; break end
    joypad.set((mash and i % 4 == 0) and { [PRE_MENU_KEYS[rand(#PRE_MENU_KEYS)]] = true } or (i % 30 == 0 and { A = true } or {}))
    emu.frameadvance()
  end
  joypad.set({}); F.idle(8)
  if not F.check(tag .. ": floor list opens", opened, where()) then return false end
  local cur = F.mcur()
  local nowOn = F.r16(S.gSpecialVar_0x8005)
  local wantRow
  for r, n in pairs(b.rows) do if n == fromNum then wantRow = r end end
  F.check(tag .. ": cursor starts on the current floor", cur == wantRow, string.format("cursor %d want %s", cur, tostring(wantRow)))
  F.check(tag .. ": Now on names " .. (b.name[fromNum] or "?"), nowOn == b.floor[fromNum], string.format("0x8005=%d want %s", nowOn, tostring(b.floor[fromNum])))
  F.shot(tag .. "_list")
  if useB then
    F.press("B", 2)
  else
    for _ = 1, 16 do
      local c = F.mcur()
      if c == row then break end
      F.press(c < row and "Down" or "Up", 2); F.idle(6)
    end
    F.check(tag .. ": cursor on row " .. row, F.mcur() == row, tostring(F.mcur()))
    F.press("A", 2)
  end
  local steady, crashed, shotRide = 0, false, false
  for i = 1, 2400 do
    if hasControl() then steady = steady + 1 else steady = 0 end
    if steady >= 30 then break end
    if not shotRide and i == 40 and dest ~= fromNum then F.shot(tag .. "_riding"); shotRide = true end
    joypad.set((mash and not hasControl() and i % 3 == 0) and { [LOCKED_KEYS[rand(#LOCKED_KEYS)]] = true } or {})
    emu.frameadvance()
    if i % 60 == 0 and F.reportCrash(tag) then crashed = true; break end
  end
  joypad.set({})
  local _, dn = dyn()
  F.check(tag .. ": control returns, no crash", steady >= 30 and not crashed, where())
  F.check(tag .. ": still in the elevator", F.grp() == b.g and F.mapn() == b.elev, where())
  F.check(tag .. ": dynamic warp on " .. (b.name[dest] or "?"), dn == dest, string.format("num %d want %d", dn, dest))
  F.check(tag .. ": floor variable on " .. (b.name[dest] or "?"), getVar(b.var) == b.floor[dest],
    string.format("%d want %d", getVar(b.var), b.floor[dest]))
  F.L(string.format("  %s: %s -> %s", tag, b.name[fromNum] or "?", b.name[dest] or "?"))
  return true
end

-- Walk out through the elevator's exit and check the landing floor.
local function walkOut(b, tag)
  local _, dest = dyn()
  if not F.leg(b.exit[1], b.exit[2]) then F.check(tag .. ": reaches the exit", false, where()); return false end
  for _ = 1, 120 do
    if F.mapn() ~= b.elev then break end
    joypad.set({ Down = true }); emu.frameadvance()
  end
  joypad.set({})
  local ok = awaitControl(900)
  local x, y = F.pos()
  local dx, dy = b.door(dest)
  F.check(tag .. ": walks out on " .. (b.name[dest] or "?"), F.grp() == b.g and F.mapn() == dest, where())
  F.check(tag .. ": steps out one tile below the floor's elevator door", x == dx and y == dy + 1 and ok, where())
  F.shot(tag .. "_out")
  -- the follower comes back out with the player's first step
  F.check(tag .. ": a step away from the door lands", F.step("Down") or F.step("Left") or F.step("Right"), where())
  x, y = F.pos()
  F.idle(30)
  local fo = follower()
  F.check(tag .. ": follower out beside the player", fo ~= nil and not fo.hidden
    and math.abs(fo.x - x) + math.abs(fo.y - y) <= 1, fo and string.format("(%d,%d) hidden=%s", fo.x, fo.y, tostring(fo.hidden)) or "none")
  return F.mapn() == dest
end

local function want(part) return not ONLY or ONLY == part end

local function building(key, plan)
  local b = B[key]
  local dx, dy = b.door(b.base)
  local ox, oy = dx, dy + 1
  if key == "rocket" then ox, oy = 24, 26 end
  if not F.check(key .. ": warp below the ground-floor door", warp(b.g, b.base, ox, oy), where()) then return end
  -- step onto the door from below
  for _ = 1, 120 do
    if F.mapn() == b.elev then break end
    joypad.set({ Up = true }); emu.frameadvance()
  end
  joypad.set({})
  if not F.check(key .. ": walks into the elevator", F.mapn() == b.elev and awaitControl(900), where()) then return end
  plan(b)
end

local function saveNow()
  for try = 1, 3 do
    awaitControl(1800)
    F.w16(S.gSaveAttemptStatus, SENTINEL)
    F.press("Start", 2); F.idle(60)
    if F.selectStartIcon(USM_ICO_SAVE) then
      for i = 1, 3000 do
        if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
          F.idle(30)
          for _ = 1, 6 do F.press("B", 2); F.idle(20) end
          if F.r16(S.gSaveAttemptStatus) == 1 then return true end
          break
        end
        if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
        emu.frameadvance()
      end
    end
    F.L("  save attempt " .. try .. " failed")
    for _ = 1, 6 do F.press("B", 2); F.idle(20) end
  end
  return false
end

local function softReset()
  local before = F.cb2()
  for held = 1, 600 do
    joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance()
    if held >= 10 and F.cb2() ~= before then break end
  end
  joypad.set({})
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  createMon(SPECIES_GROWLITHE, 30)
  F.check("one Pokemon in the party", F.r8(S.gPartiesCount) >= 1, tostring(F.r8(S.gPartiesCount)))

  if want("celadon") then
    building("celadon", function(b)
      ride(b, "celadon 1F->5F", 0, false)
      ride(b, "celadon 5F->2F mash", 3, true)
      ride(b, "celadon 2F exit row", b.cancel, false)
      ride(b, "celadon 2F B", nil, false, true)
      ride(b, "celadon 2F->2F", 3, false)
      ride(b, "celadon 2F->4F", 1, true)
      if walkOut(b, "celadon out 4F") and enter(b, "celadon 4F back in") then
        ride(b, "celadon 4F->3F", 2, false)
        ride(b, "celadon 3F->1F mash", 4, true)
        walkOut(b, "celadon out 1F")
      end
    end)
  end

  if want("rocket") then
    building("rocket", function(b)
      sb1Flag(FLAG_CAN_USE_ROCKET_HIDEOUT_LIFT, false)
      toPanel(b)
      F.w8(S.sMenu + S.Menu.maxCursorPos, 0)
      F.press("A", 2); F.idle(90)
      F.shot("rocket_needs_key")
      F.check("rocket: no floor list without the Lift Key", not menuOpen(b), "")
      for _ = 1, 4 do F.press("B", 2); F.idle(20) end
      F.check("rocket: control back after the refusal", awaitControl(600), where())
      F.check("rocket: no ride without the key", F.mapn() == b.elev and select(2, dyn()) == b.base, where())
      sb1Flag(FLAG_CAN_USE_ROCKET_HIDEOUT_LIFT, true)
      ride(b, "rocket B1F->B4F", 2, false)
      ride(b, "rocket B4F->B2F mash", 1, true)
      ride(b, "rocket B2F exit row", b.cancel, true)
      if walkOut(b, "rocket out B2F") and enter(b, "rocket B2F back in") then
        ride(b, "rocket B2F->B1F", 0, false)
        ride(b, "rocket B1F->B4F mash", 2, true)
        if walkOut(b, "rocket out B4F") and enter(b, "rocket B4F back in") then
          ride(b, "rocket B4F->B1F", 0, true)
          walkOut(b, "rocket out B1F")
        end
      end
    end)
  end

  if want("lilycove") then
    building("lilycove", function(b)
      ride(b, "lilycove 1F->5F", 0, false)
      ride(b, "lilycove 5F->3F mash", 2, true)
      ride(b, "lilycove 3F B", nil, true, true)
      ride(b, "lilycove 3F->3F", 2, false)
      if walkOut(b, "lilycove out 3F") and enter(b, "lilycove 3F back in") then
        ride(b, "lilycove 3F->2F", 3, false)
        ride(b, "lilycove 2F->4F mash", 1, true)
        ride(b, "lilycove 4F->1F", 4, false)
        walkOut(b, "lilycove out 1F")
      end
    end)
  end

  if want("reset") then
    building("celadon", function(b)
      ride(b, "reset 1F->3F", 2, false)
      if not F.check("reset: save in the elevator", saveNow(), where()) then return end
      local sx, sy = F.pos()
      -- start the next ride and reset partway through the shake
      toPanel(b)
      F.w8(S.sMenu + S.Menu.maxCursorPos, 0)
      F.press("A", 2)
      for i = 1, 900 do if menuOpen(b) then break end; if i % 30 == 0 then F.press("A", 2) end; F.idle(1) end
      for _ = 1, 16 do local c = F.mcur(); if c == 0 then break end; F.press("Up", 2); F.idle(6) end
      F.press("A", 2)
      F.idle(30 + rand(60))
      F.check("reset: ride under way", not hasControl() and select(2, dyn()) == 4, string.format("dyn %d", select(2, dyn())))
      softReset()
      F.idle(60)
      local booted = F.boot(nil, true)
      F.check("reset: Continue reaches the field", booted)
      if not booted then return end
      F.check("reset: no crash screen", not F.reportCrash("reset"), "")
      local x, y = F.pos()
      F.check("reset: resumes in the elevator where it saved", F.grp() == b.g and F.mapn() == b.elev and x == sx and y == sy, where())
      F.check("reset: dynamic warp still names 3F", select(2, dyn()) == 2, string.format("num %d", select(2, dyn())))
      F.check("reset: control returns", awaitControl(2400), where())
      F.shot("reset_continued")
      ride(b, "reset 3F->5F after Continue", 0, true)
      walkOut(b, "reset out 5F")
    end)
  end
  F.finish()
end)
