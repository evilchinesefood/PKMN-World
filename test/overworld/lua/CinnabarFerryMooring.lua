-- One Seagallop serves both sides of the Cinnabar / Route 20 connection.
local S = require("symbols")
local F = require("lib").new(S, "CinnabarFerryMooring")

local KANTO, CINNABAR, ROUTE20 = 37, 8, 38
local TRI_PASS, RAINBOW_PASS = 753, 754
local SEAGALLOP, BOAT_ID = 344, 4
local BOAT_HIDE_FLAG = 0xA40 + 0x6B
local SCR_ADDITEM, SCR_REMOVEITEM = 0x44, 0x45

local function runScript(bytes)
  local buf = S.gStringVar4 + 900
  for i, byte in ipairs(bytes) do F.w8(buf + i - 1, byte) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, buf)
  F.w8(S.sGlobalScriptContextStatus, 0)
end

local function visitShore(map, x, y)
  -- warp to coordinates; waitstate; end
  runScript({0x39, KANTO, map, 0xFF, x, 0, y, 0, 0x27, 0x02})
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == KANTO and F.mapn() == map and px == x and py == y
        and F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= 0 then
      F.idle(90)
      return true
    end
  end
  return false
end

local function changeItem(op, id)
  runScript({op, id & 255, id >> 8, 1, 0, 0x02})
  F.idle(50)
end

local function setBoatHidden(hidden)
  local addr = F.sb1() + S.SaveBlock1.flags + (BOAT_HIDE_FLAG >> 3)
  local mask = 1 << (BOAT_HIDE_FLAG & 7)
  local current = F.r8(addr)
  F.w8(addr, hidden and (current | mask) or (current & ~mask))
  return ((F.r8(addr) & mask) ~= 0) == hidden
end

local function expectBoat(label, map, expected)
  local total, visible, moored = 0, 0, 0
  local berthX = map == CINNABAR and 25 or 1
  for _, obj in ipairs(F.objdump()) do
    local addr = S.gObjectEvents + obj.i * S.ObjectEvent.stride
    if F.r16(addr + S.ObjectEvent.graphicsId) == SEAGALLOP then
      total = total + 1
      if (F.r8(addr + S.ObjectEvent.flags1) & 0x20) == 0 then visible = visible + 1 end
      -- A native connection clone keeps the original Cinnabar object's local ID and map.
      local localId = addr + S.ObjectEvent.localId
      if F.r8(localId) == BOAT_ID and F.r8(localId + 1) == CINNABAR and F.r8(localId + 2) == KANTO
          and obj.x == berthX and obj.y == 8 then
        moored = moored + 1
      end
    end
  end
  F.check(label, F.grp() == KANTO and F.mapn() == map and total == expected and visible == expected and moored == expected,
    ("map %d.%d, active %d, visible %d, native at berth %d"):format(F.grp(), F.mapn(), total, visible, moored))
end

local function crossDock(label, expected)
  if not F.check(label .. " walk to dock edge", F.route({{23, 10}}, "dockEdge")) then return end
  F.press("Right", 27); F.idle(80)
  expectBoat(label .. " cross east onto Route 20", ROUTE20, expected)
  F.press("Left", 40); F.idle(70)
  expectBoat(label .. " cross west onto Cinnabar", CINNABAR, expected)
end

local function oldSaveWithTriPass()
  -- The pre-dock ROM saved this hidden boat as Cinnabar's fourth template at (23,7).
  -- Reproduce the actual old template before saving, while there is no active boat.
  local template = F.sb1() + 0xF94 + (BOAT_ID - 1) * 24
  if not F.check("recognized current ferry template", F.r8(template) == BOAT_ID
      and F.r16(template + 4) == 25 and F.r16(template + 6) == 8) then return false end
  F.w16(template + 4, 23); F.w16(template + 6, 7)
  F.check("legacy template and hide flag set before save",
    F.r16(template + 4) == 23 and F.r16(template + 6) == 7 and setBoatHidden(true))
  expectBoat("legacy save has no active ferry", CINNABAR, 0)

  local x, y = F.pos()
  F.press("Start", 2); F.idle(60)
  if not F.check("open in-game save", F.selectStartIcon(7)) then return false end
  for _ = 1, 8 do F.press("A", 2); F.idle(90) end
  F.idle(300)
  client.reboot_core(); F.idle(240)
  if not F.check("Continue saved game", F.boot(KANTO, true)) then return false end
  local px, py = F.pos()
  return F.check("Continue restores player and Tri-Pass", F.mapn() == CINNABAR and x == px and y == py
    and F.itemCount(TRI_PASS) == 1 and F.itemCount(RAINBOW_PASS) == 0)
end

F.run(function()
  if F.check("boot", F.boot(100)) then
    -- Bill's initial voyage is over. The pass in the bag controls subsequent mooring.
    F.w16(F.sb3() + S.SaveBlock3.regionVars + 2 * 0x4A, 4)
    F.check("neither pass in bag", F.itemCount(TRI_PASS) == 0 and F.itemCount(RAINBOW_PASS) == 0)
    F.check("clear previous hide flag before no-pass arrival", setBoatHidden(false))
    if F.check("arrive on the Cinnabar shore", visitShore(CINNABAR, 21, 10)) then
      expectBoat("empty berth without a pass", CINNABAR, 0)
      crossDock("no pass", 0)
      changeItem(SCR_ADDITEM, TRI_PASS)
      F.check("Tri-Pass alone in bag", F.itemCount(TRI_PASS) == 1 and F.itemCount(RAINBOW_PASS) == 0)
      if oldSaveWithTriPass() then
        expectBoat("Tri-Pass restores the mooring on Continue", CINNABAR, 1)
        crossDock("Tri-Pass", 1)
      end
    end
    changeItem(SCR_REMOVEITEM, TRI_PASS)
    changeItem(SCR_ADDITEM, RAINBOW_PASS)
    F.check("Rainbow Pass alone in bag", F.itemCount(TRI_PASS) == 0 and F.itemCount(RAINBOW_PASS) == 1)
    F.check("set previous hide flag before Rainbow Pass arrival", setBoatHidden(true))
    if F.check("arrive directly on Route 20", visitShore(ROUTE20, 1, 10)) then
      expectBoat("Rainbow Pass shows the native ferry from Route 20", ROUTE20, 1)
      F.press("Left", 40); F.idle(70)
      expectBoat("Rainbow Pass cross west onto Cinnabar", CINNABAR, 1)
      crossDock("Rainbow Pass", 1)
    end
  end
  F.finish()
end)
