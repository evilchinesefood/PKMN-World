-- WORLD TRANSIT's arrival menu ("Resume at CENTER" / "Standard arrival" / Cancel) at the Kanto,
-- Johto and Hoenn gates, with no CENTER saved for the region and with one saved (#1273).
--
-- Debug setup sets each region's first three badges, Slateport visited and a lead, and warps the
-- player below the attendant; the CENTER is recorded the way the game records it, by loading the
-- region's Center map (RegionalTravel_RecordCenterEntry), here through a debug warp into it. Every
-- talk, menu answer, page and the Hub Pass home are real input. For each gate:
--   * no CENTER saved: the line above the menu says "No eligible CENTER visit is saved." and the
--     menu rests on "Standard arrival", as the team menu before it rests on "Keep current party"
--     when no team is remembered; B and Cancel close the talk with the player in the hub, on the
--     same tile, with control and the same party; A on the resting row lands at the region's
--     standard arrival;
--   * a CENTER saved: the line names the Center ("Resume at <PLACE> POKeMON CENTER.") and the menu
--     rests on "Resume at CENTER"; B and Cancel close the talk as before; A lands in that Center;
--   * Kanto only, the saved Center made unsafe by Vermilion's pending exit scene (a var write): the
--     line says "The remembered CENTER is not safe" and the menu rests on "Standard arrival"; B and
--     Cancel close the talk.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/HubArrivalMenuDefault.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "HubArrivalMenuDefault")

local HUB_GROUP = 100
local CONTEXT_RUNNING = 0
local PARTY_SIZE = 6
local SYSTEM_FLAGS = 0x948
local FLAG_JOHTO_BASE = 0x6000
local FLAG_VISITED_SLATEPORT_CITY = SYSTEM_FLAGS + 0x17
local ITEM_HUB_RETURN = 893
local ROW_RESUME, ROW_STANDARD, ROW_CANCEL = 0, 1, 2
local ROW_KEEP_PARTY = 1

-- attendant: its column in the hub. standard: where "Standard arrival" lands with three badges.
-- center: an OPEN Center of the region (src/regional_centers.c), its name and its resume tile.
local GATES = {
  { name = "KANTO", attendant = 11, badge1 = 0xA40 + 0x0B, standard = { 37, 5 },
    center = { 43, 1 }, place = "VERMILION CITY", tile = { 6, 7 }, unsafeVar = { 0xA057, 2 } },
  { name = "JOHTO", attendant = 16, badge1 = FLAG_JOHTO_BASE + 0x3F8, standard = { 84, 23 },
    center = { 84, 17 }, place = "GOLDENROD CITY", tile = { 7, 7 } },
  { name = "HOENN", attendant = 21, badge1 = SYSTEM_FLAGS + 0x7, standard = { 9, 9 },
    center = { 9, 11 }, place = "SLATEPORT CITY", tile = { 7, 7 } },
}

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  F.idle(20)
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
local function flagAddr(n)
  if n >= FLAG_JOHTO_BASE then return F.sb3() + S.SaveBlock3.johtoFlags + (n - FLAG_JOHTO_BASE) // 8 end
  return F.sb1() + S.SaveBlock1.flags + n // 8
end
local function setFlag(n, on)
  local a = flagAddr(n)
  if on then F.w8(a, F.r8(a) | (1 << (n % 8))) else F.w8(a, F.r8(a) & ~(1 << (n % 8))) end
end

local function setVar(id, v) F.w16(F.sb3() + S.SaveBlock3.regionVars + (id - 0xA000) * 2, v) end

local function decode(addr, max)
  local out = {}
  for i = 0, (max or 400) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAC then out[#out + 1] = "?"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xAE then out[#out + 1] = "-"
    elseif c == 0xB8 then out[#out + 1] = ","
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0x1B then out[#out + 1] = "e"
    elseif c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = " "
    else out[#out + 1] = string.format("<%02X>", c) end
  end
  return table.concat(out)
end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function awaitControl(budget)
  local calm = 0
  for i = 1, budget or 900 do
    calm = hasControl() and calm + 1 or 0
    if calm >= 10 then return true end
    if calm == 0 and i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end
local function facing() return F.r8(S.gObjectEvents + S.ObjectEvent.stride * F.r8(S.gPlayerAvatar + 5) + 0x18) & 0x0F end
local function faceUp()
  for _ = 1, 6 do
    F.face("Up")
    if facing() == 2 then return true end
    F.idle(20)
  end
  return facing() == 2
end
local function multiLive() return F.taskLive(S.Task_HandleMultichoiceInput) end
local function yesNoLive() return F.taskLive(S.Task_HandleYesNoInput) end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end

local function warpToCoords(g, m, x, y, tag)
  local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
  for _ = 1, 4 do
    awaitControl(600)
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(g)); F.spin(d(m))
    F.press("A", 2)
    for _ = 1, 400 do
      F.w8(S.sWarpDestination + 2, 0xFF)
      F.w16(S.sWarpDestination + 4, x)
      F.w16(S.sWarpDestination + 6, y)
      F.idle(1)
      local px, py = F.pos()
      if F.ow() and F.grp() == g and F.mapn() == m and px == x and py == y then
        F.idle(60)
        while F.taskLive(S.Task_MapNamePopUpWindow) do F.idle(1) end
        awaitControl(900)
        F.L("  WARP " .. tag .. " ok " .. where())
        return true
      end
    end
    F.bOut(5)
  end
  F.shot(tag .. "_warpfail")
  return false
end

-- Talk to the attendant and answer the menus in the order they open. A pick is
-- { kind = "multi", row = n } (the cursor is walked to row n by reading it, then A),
-- { kind = "multi", key = "B" } or { kind = "yesno", key = "A" }. A menu with no pick left is
-- cancelled with B. Messages are paged with B. Returns the menus seen: kind, cursor at opening
-- and the line printed above it. Stops at control or once the map changes.
local function converse(tag, picks)
  local lines, last, menus = {}, nil, {}
  local k = 1
  local g0, m0 = F.grp(), F.mapn()
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  local calm = 0
  for i = 1, 3000 do
    local s = decode(S.gStringVar4)
    if s ~= "" and s ~= last then lines[#lines + 1] = s; last = s end
    if F.grp() ~= g0 or F.mapn() ~= m0 then break end
    local kind = multiLive() and "multi" or (yesNoLive() and "yesno" or nil)
    if kind then
      F.idle(20)
      menus[#menus + 1] = { kind = kind, cur = F.mcur(), line = last or "" }
      F.shot(tag .. "_" .. #menus .. kind)
      local pick = picks[k]; k = k + 1
      if pick and pick.kind == kind and pick.row then
        for _ = 1, 6 do
          local c = F.mcur()
          if c == pick.row then break end
          F.press(c < pick.row and "Down" or "Up", 2); F.idle(10)
        end
        menus[#menus].picked = F.mcur()
        F.press("A", 2)
      else
        F.press(pick and pick.kind == kind and pick.key or "B", 2)
      end
      for _ = 1, 30 do if not (multiLive() or yesNoLive()) then break end F.idle(1) end
    end
    calm = (hasControl() and i > 20) and calm + 1 or 0
    if calm >= 20 then break end
    if i % 60 == 0 and F.reportCrash(tag) then break end
    if not hasControl() and not kind and i % 30 == 15 then F.press("B", 2) else F.idle(1) end
  end
  F.L(string.format("  %s lines: %s", tag, table.concat(lines, " | ")))
  for n, m in ipairs(menus) do
    F.L(string.format("  %s menu %d: %s cursor %d picked %s | %s", tag, n, m.kind, m.cur, tostring(m.picked), m.line))
  end
  return menus
end

local function awaitMap(g, m, budget)
  for i = 1, budget or 900 do
    if F.grp() == g and F.mapn() == m and hasControl() then return true end
    if i % 60 == 0 and F.reportCrash("awaitMap") then return false end
    if i % 40 == 20 and not (F.grp() == g and F.mapn() == m) then F.press("A", 2) else F.idle(1) end
  end
  return F.grp() == g and F.mapn() == m
end

-- SELECT with the Hub Pass, YES, back to the hub. Its YES/NO is the item menu's
-- (DoYesNoFuncWithChoice), not the script's, so it is found by its window at the field prompts'
-- place: a live one is still in gWindows (RemoveWindow writes bg 0xFF).
local function itemYesNoUp()
  local id = F.r8(S.sYesNoWindowId)
  if id == 0xFF then return false end
  local w = S.gWindows + id * S.Window.stride
  return F.r8(w + S.Window.bg) ~= 0xFF and F.r8(w + S.Window.tilemapLeft) == 21 and F.r8(w + S.Window.tilemapTop) == 9
end
local function hubPassHome(tag)
  awaitControl(600)
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_HUB_RETURN)
  F.press("Select", 2)
  for _ = 1, 8 do
    F.idle(50)
    if itemYesNoUp() then break end
    F.press("A", 2)
  end
  F.idle(20)
  F.press("Up", 2); F.idle(12)
  F.press("A", 2)
  return F.check(tag .. ": the Hub Pass brings the player back to the hub",
    awaitMap(HUB_GROUP, 0) and awaitControl(600), where())
end

local function partyCount() return F.r8(S.gPartiesCount) end

-- One state at one gate: B, Cancel, then (unless `noA`) A on the resting row. `state` is
-- "nocenter", "center" (a safe CENTER saved) or "unsafe" (the saved CENTER is not safe now).
local function playState(gate, state, noA)
  local saved = state == "center"
  local tag = gate.name:lower() .. "_" .. state
  local rest = saved and ROW_RESUME or ROW_STANDARD
  local restName = saved and "Resume at CENTER" or "Standard arrival"
  local line = saved and ("Resume at " .. gate.place .. " POKeMON CENTER.")
    or state == "unsafe" and "The remembered CENTER is not safe" or "No eligible CENTER visit is saved."
  F.L("== " .. tag .. " ==")
  local function below()
    return F.check(tag .. ": below the attendant", warpToCoords(HUB_GROUP, 0, gate.attendant, 3, tag)) and
      F.check(tag .. ": facing the attendant", faceUp())
  end
  local function arrivalMenu(menus, what)
    local m = menus[2]
    F.check(tag .. " " .. what .. ": the arrival menu opens under \"" .. line .. "\"",
      m ~= nil and m.kind == "multi" and m.line:find(line, 1, true) ~= nil, m and m.line or "no second menu")
    F.check(tag .. " " .. what .. ": the arrival menu rests on " .. restName,
      m ~= nil and m.kind == "multi" and m.cur == rest, m and ("cursor " .. m.cur) or "no second menu")
  end
  local function declined(what, x0, n0)
    local x, y = F.pos()
    F.check(tag .. " " .. what .. ": closes the talk, the player in the hub on the same tile with control",
      awaitControl(300) and F.grp() == HUB_GROUP and F.mapn() == 0 and x == x0 and y == 3, where())
    F.check(tag .. " " .. what .. ": the party is unchanged", partyCount() == n0, partyCount() .. " vs " .. n0)
    if F.reportCrash(tag .. "_" .. what) then F.check(tag .. " " .. what .. ": no crash screen", false) end
  end

  if not below() then return end
  local n0 = partyCount()
  local menus = converse(tag .. "_b", { { kind = "multi", row = ROW_KEEP_PARTY }, { kind = "multi", key = "B" } })
  arrivalMenu(menus, "B")
  declined("B", gate.attendant, n0)

  if not faceUp() then F.check(tag .. ": facing the attendant again", false); return end
  menus = converse(tag .. "_cancel", { { kind = "multi", row = ROW_KEEP_PARTY }, { kind = "multi", row = ROW_CANCEL } })
  arrivalMenu(menus, "Cancel")
  F.check(tag .. " Cancel: the cursor reached Cancel", menus[2] ~= nil and menus[2].picked == ROW_CANCEL,
    menus[2] and tostring(menus[2].picked) or "")
  declined("Cancel", gate.attendant, n0)
  if noA then return end

  if not faceUp() then F.check(tag .. ": facing the attendant again", false); return end
  menus = converse(tag .. "_a", { { kind = "multi", row = ROW_KEEP_PARTY }, { kind = "multi", key = "A" },
    { kind = "yesno", key = "A" } })
  arrivalMenu(menus, "A")
  local want = saved and gate.center or gate.standard
  F.check(tag .. " A: the resting row lands " .. (saved and ("in the " .. gate.place .. " CENTER") or "at the standard arrival"),
    awaitMap(want[1], want[2]), where())
  F.shot(tag .. "_landed")
  if F.reportCrash(tag) then F.check(tag .. ": no crash screen", false) end
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.w8(F.sb2() + S.SaveBlock2.optionsU16, (F.r8(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3) -- instant text
  setFlag(SYSTEM_FLAGS, true)
  for _, gate in ipairs(GATES) do for i = 0, 2 do setFlag(gate.badge1 + i, true) end end
  setFlag(FLAG_VISITED_SLATEPORT_CITY, true)
  createMon(151, 50, { 1 })
  for _, gate in ipairs(GATES) do
    local ok, err = pcall(function()
      playState(gate, "nocenter")
      if not (F.grp() == gate.standard[1] and F.mapn() == gate.standard[2]) then return end
      -- Record the region's CENTER as entering it does, then go home with the Hub Pass.
      if not F.check(gate.name .. ": into the " .. gate.place .. " CENTER",
        warpToCoords(gate.center[1], gate.center[2], gate.tile[1], gate.tile[2], gate.name .. "_center")) then return end
      if not hubPassHome(gate.name .. " from the CENTER") then return end
      playState(gate, "center")
      if not (F.grp() == gate.center[1] and F.mapn() == gate.center[2]) then return end
      if not hubPassHome(gate.name .. " after the resume") then return end
      -- Vermilion's Center is not safe while the city's S.S. Anne exit scene is pending
      -- (src/regional_centers.c sPendingExitScenes): the saved CENTER is then no eligible one.
      if gate.unsafeVar then
        setVar(gate.unsafeVar[1], gate.unsafeVar[2])
        playState(gate, "unsafe", true)
        setVar(gate.unsafeVar[1], 0)
      end
    end)
    if not ok then F.check(gate.name .. ": ran without a Lua error", false, tostring(err)) end
    awaitControl(600)
  end
  F.finish()
end)
