-- A move tutor's lines and menu rows must name the move the way the move table does.
--
-- The expansion renamed the Gen 3 run-together move names (Soft-Boiled, Thunder Punch, Dynamic
-- Punch, Sonic Boom), and the move learning messages, the summary and the battle menu all print
-- the table's name. Four tutor scenes kept the old spelling, so one conversation names the move
-- two ways: the Battle Frontier tutor's list row says SOFTBOILED and the confirm box right after
-- it says Soft-Boiled.
--
-- The oracle is not a hardcoded name. The suite asks the game for each move's name with a real
-- buffermovename (GetMoveName, what the learn message and the summary print), and requires every
-- row and message the scene shows that names the move to spell it that way, case aside, and none
-- to spell it run together.
--
-- Played with real input:
--   1. Battle Frontier Lounge 7, the left tutor. The scrollable list's first row is read out of
--      sScrollableMultichoice_ListMenuItem, then picked; the "will be 16 Battle Points" box names
--      the move with GetMoveName. NO, then B out of the list.
--   2. Lounge 7, the right tutor. Row 8 (Thunder Punch) the same way.
--   3. Mossdeep City, the Dynamic Punch tutor. YES, the storage chooser, a Mew with one move
--      learns it, and his closing line names it again.
--   4. Celadon City, the Soft-Boiled tutor (Kanto). YES, the party chooser, the Mew learns it.
--   5. Cerulean City, the girl drilling her Slowbro. She picks one of three commands at random;
--      the suite talks until she calls the Sonic Boom one.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/TutorTextNamesTheMove.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "TutorTextNamesTheMove")

local HUB_GROUP = 100
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local MAIN_VBLANK_COUNTER1 = 0x20
local TEXT_SPEED_INSTANT = 3
local REGION_KANTO, REGION_HOENN = 1, 3
local SPECIES_MEW = 151
local MOVE_POUND, MOVE_THUNDER_PUNCH, MOVE_SONIC_BOOM, MOVE_SOFT_BOILED, MOVE_DYNAMIC_PUNCH = 1, 9, 49, 135, 223
-- offsetof(struct SaveBlock2, frontier.battlePoints), as FrontierTutorPayment.lua probes it.
local SB2_BATTLE_POINTS = 3768

local LOUNGE7 = { 26, 49 }
local LEFT_TUTOR, RIGHT_TUTOR = { 2, 6 }, { 6, 6 }       -- one tile below each tutor
local MOSSDEEP, MOSSDEEP_TUTOR = { 0, 6 }, { 19, 26 }
local CELADON, CELADON_TUTOR = { 37, 6 }, { 26, 20 }
-- Before the S.S. Ticket, Cerulean's ON_TRANSITION moves the girl and her Slowbro to the south exit
-- (CeruleanCity_EventScript_BlockExits): she stands at (27,31).
local CERULEAN, CERULEAN_LASS = { 37, 3 }, { 27, 30 }
local THUNDER_PUNCH_ROW = 8

local function vblank() return F.r32(S.gMain + MAIN_VBLANK_COUNTER1) end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | TEXT_SPEED_INSTANT)
end
local function setRegion(r)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, r)
  F.w32(S.gCurrentRegion, r)
end

-- The charmap's letter, digit and punctuation runs; any other byte (a control code) reads "~".
local function decode(addr, max)
  local out = {}
  for i = 0, (max or 500) - 1 do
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
    else out[#out + 1] = "~" end
  end
  return table.concat(out)
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(20)
end

-- The game's own name for a move: a real buffermovename into STR_VAR_1, read back out.
local function moveName(move)
  F.w8(S.gStringVar1, 0xFF)
  local b = { 0x82, 0 }; le16(b, move); b[#b + 1] = 0x02
  runScript(b)
  return decode(S.gStringVar1, 32)
end

-- Setup only: a fresh party of one Mew that knows Pound, through the createmon command.
local function freshMew()
  for off = 0, 6 * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, SPECIES_MEW); le16(b, 50)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, MOVE_POUND); le16(b, 0); le16(b, 0); le16(b, 0)
  b[#b + 1] = 0x02
  runScript(b)
end
local function knows(move)
  local a = S.gParties
  local pers, otid = F.r32(a), F.r32(a + 4)
  local key = pers ~ otid
  local s1 = F.r8(S.sSubstructOffsets + 24 + pers % 24) * 3
  local w0, w1 = F.r32(a + 32 + s1 * 4) ~ key, F.r32(a + 32 + (s1 + 1) * 4) ~ key
  for _, m in ipairs({ w0 & 0x7FF, (w0 >> 16) & 0x7FF, w1 & 0x7FF, (w1 >> 16) & 0x7FF }) do
    if m == move then return true end
  end
  return false
end

local function warp(map, at, tag)
  local b = { 0x39, map[1], map[2], 0xFF }
  le16(b, at[1]); le16(b, at[2]); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 500 do
    F.idle(4)
    if F.reportCrash(tag) then return false end
    local px, py = F.pos()
    if hasControl() and F.grp() == map[1] and F.mapn() == map[2] and px == at[1] and py == at[2] then
      F.idle(90); return true
    end
  end
  return false
end

-- Press `key` every `gap` frames (none when nil), keeping each new gStringVar4 expansion in the
-- order it appeared, until `stop` says so or `frames` run out.
local function record(tag, frames, key, gap, seen, stop)
  seen = seen or {}
  local lastVb, stalls = vblank(), 0
  for i = 1, frames do
    if i % 8 == 0 and F.reportCrash(tag) then break end
    local vb = vblank()
    stalls = (vb == lastVb) and (stalls + 1) or 0
    lastVb = vb
    if stalls > 60 then F.L("  " .. tag .. ": vblank stopped"); break end
    local t = decode(S.gStringVar4)
    if t ~= "" and not seen[t] then
      seen[t] = true; seen[#seen + 1] = t; F.L("  " .. tag .. ": " .. t)
    end
    if stop and stop(t) then break end
    joypad.set((key and i % gap < 2) and { [key] = true } or {})
    emu.frameadvance()
  end
  joypad.set({})
  return seen
end
local function clearText() F.w8(S.gStringVar4, 0xFF) end
local function has(t, needle) return t:upper():find(needle:upper(), 1, true) ~= nil end
local function saying(seen, needle)
  for _, t in ipairs(seen) do if has(t, needle) then return t end end
  return nil
end
local function runTogether(name) return (name:upper():gsub("[^A-Z0-9]", "")) end

-- Every message in `seen` that mentions `marker` spells the move the table's way, at least one
-- does, and none spells it run together.
local function namesTheMove(tag, seen, marker, name)
  local lines = {}
  for _, t in ipairs(seen) do if has(t, marker) then lines[#lines + 1] = t end end
  F.check(tag .. ": a line naming the move was read", #lines > 0, table.concat(seen, " | "):sub(1, 400))
  for i, t in ipairs(lines) do
    F.check(string.format("%s: line %d spells the move the table's way (%s)", tag, i, name), has(t, name), t)
  end
  local glued = runTogether(name)
  F.check(tag .. ": no line says " .. glued, saying(seen, glued) == nil, saying(seen, glued) or "")
end

local function untilControl()
  for _ = 1, 60 do
    if hasControl() then return true end
    F.press("B", 2); F.idle(20)
  end
  return hasControl()
end
local function settle(tag)
  untilControl()
  F.check(tag .. ": control returned", hasControl(),
    "lock=" .. F.r8(S.sLockFieldControls) .. " ctx=" .. F.r8(S.sGlobalScriptContextStatus))
end

local function liveTask(fn)
  for i = 0, S.Task.count - 1 do
    local t = S.gTasks + i * S.Task.stride
    if F.r8(t + S.Task.isActive) ~= 0 and (F.r32(t + S.Task.func) & ~1) == (fn & ~1) then return true end
  end
  return false
end
local function listLive() return liveTask(S.ScrollableMultichoice_ProcessInput) end
local function yesNoLive() return liveTask(S.Task_HandleYesNoInput) end
local function untilList()
  for _ = 1, 80 do
    F.idle(20)
    if listLive() then F.idle(10); return true end
    if hasControl() then return false end
    F.press("A", 2)
  end
  return false
end

-- The rows the open scrollable list is drawing, read out of the live struct ListMenuItem array
-- ShowScrollableMultichoice allocated. Each entry is { const u8 *name; int id; }.
local LIST_ITEM_STRIDE = 8
local function listRow(i)
  local items = F.r32(S.sScrollableMultichoice_ListMenuItem)
  if items < 0x02000000 then return nil end
  local name = F.r32(items + i * LIST_ITEM_STRIDE)
  if name < 0x02000000 then return nil end
  return decode(name, 40)
end

-- A Lounge 7 tutor: open the list, read row `row`, pick it, read the price box, answer NO and
-- leave the list.
local function frontierTutor(tag, stand, row, move, marker)
  local name = moveName(move)
  F.L(tag .. ": the move table names it " .. name)
  if not F.check(tag .. ": below the tutor", warp(LOUNGE7, stand, tag), where()) then return end
  instantText()
  F.w16(F.sb2() + SB2_BATTLE_POINTS, 100)
  F.face("Up")
  clearText()
  F.press("A", 2); F.idle(40)
  if not F.check(tag .. ": the move list opened", untilList()) then F.shot(tag .. "_nolist"); settle(tag); return end
  local label = listRow(row)
  F.L("  " .. tag .. " row " .. row .. ": " .. tostring(label))
  F.check(tag .. ": the list row was read", label ~= nil and label:len() > 0, tostring(label))
  for _ = 1, row do F.press("Down", 2); F.idle(12) end
  F.idle(20)
  F.shot(tag .. "_list_row")
  local seen = { label or "" }
  seen[label or ""] = true
  clearText()
  F.press("A", 2)
  seen = record(tag, 1500, nil, nil, seen, function() return yesNoLive() end)
  F.idle(30)
  F.shot(tag .. "_price_box")
  namesTheMove(tag, seen, marker, name)
  F.press("B", 2); F.idle(60)
  for _ = 1, 30 do
    if listLive() then break end
    F.idle(10)
  end
  F.press("B", 2); F.idle(30)
  settle(tag)
end

-- A tutor who teaches one move: YES, the chooser, slot 0 learns it, the closing line.
local function oneMoveTutor(tag, map, stand, move, marker, chooserKeys)
  local name = moveName(move)
  F.L(tag .. ": the move table names it " .. name)
  freshMew()
  if not F.check(tag .. ": below the tutor", warp(map, stand, tag), where()) then return end
  instantText()
  F.face("Up")
  clearText()
  F.press("A", 2)
  local seen = record(tag, 4000, "A", 40, nil, function() return yesNoLive() end)
  F.idle(30)
  F.shot(tag .. "_offer")
  F.press("A", 2); F.idle(30)
  seen = record(tag, 3000, "A", 40, seen, function() return not F.ow() end)
  F.idle(150)
  F.shot(tag .. "_chooser")
  for _, k in ipairs(chooserKeys) do F.press(k, 2); F.idle(45) end
  F.press("A", 2); F.idle(45)
  local learned
  seen = record(tag, 4000, "A", 50, seen, function(t)
    if has(t, "learned") and not learned then learned = t; return true end
    return false
  end)
  F.idle(10)
  F.shot(tag .. "_learned")
  seen = record(tag, 4000, "A", 40, seen, function() return hasControl() end)
  F.shot(tag .. "_after")
  F.check(tag .. ": the Mew learned the move", knows(move))
  namesTheMove(tag, seen, marker, name)
  settle(tag)
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  freshMew()
  F.check("setup: a party of one Mew", F.r8(S.gPartiesCount) == 1)

  setRegion(REGION_HOENN)
  frontierTutor("left_tutor", LEFT_TUTOR, 0, MOVE_SOFT_BOILED, "BOILED")
  frontierTutor("right_tutor", RIGHT_TUTOR, THUNDER_PUNCH_ROW, MOVE_THUNDER_PUNCH, "PUNCH")
  oneMoveTutor("mossdeep", MOSSDEEP, MOSSDEEP_TUTOR, MOVE_DYNAMIC_PUNCH, "PUNCH", { "Left", "Up" })

  setRegion(REGION_KANTO)
  oneMoveTutor("celadon", CELADON, CELADON_TUTOR, MOVE_SOFT_BOILED, "BOILED", {})

  local sonic = moveName(MOVE_SONIC_BOOM)
  F.L("cerulean: the move table names it " .. sonic)
  if F.check("cerulean: above the girl", warp(CERULEAN, CERULEAN_LASS, "cerulean"), where()) then
    instantText()
    local seen, tries = {}, 0
    while tries < 20 and not saying(seen, "SONIC") do
      tries = tries + 1
      F.face("Down")
      clearText()
      F.press("A", 2)
      seen = record("cerulean", 900, nil, nil, seen, function(t) return has(t, "SONIC") end)
      if saying(seen, "SONIC") then F.idle(20); F.shot("cerulean_command") end
      untilControl()
    end
    F.L("  cerulean: " .. tries .. " talks")
    settle("cerulean")
    namesTheMove("cerulean", seen, "SONIC", sonic)
    F.check("cerulean: the field is walkable", F.ensureFree(), where())
  end

  F.check("no crash screen", not F.crashScreen(), F.crashScreen() or "")
  F.finish()
end)
