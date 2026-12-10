-- B in the storage box view asks "Continue PC operations?" in every region and mode.
--
-- The game writes PC everywhere else ("booted up the PC.", "Which PC should be accessed?",
-- SOMEONE'S PC, the item PC); the SwSh storage screen alone asked "Continue P.C. operations?"
-- (#1258). Emerald and FireRed ask "Continue BOX operations?". The suite opens Move Pokemon at
-- the Oldale, Viridian and Ecruteak Pokemon Center PCs with real input, presses B in the box, reads
-- the line from the storage screen's message buffer, answers Yes (the box stays open), presses B
-- again and answers No (back to the storage menu). In Oldale it also leaves Withdraw and Move
-- Items the same way. Setup only gives one party Pokemon and warps in front of each PC.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/StorageContinueLine.lua

local S = require("symbols")
local F = require("lib").new(S, "StorageContinueLine")

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local MON = S.Pokemon.size
local WANT = "Continue PC operations?"
local PCS = {
  { tag = "Oldale", warp = { 2, 2, 10, 2 }, modes = { 0, 2, 3 } },
  { tag = "Viridian", warp = { 39, 4, 11, 2 }, modes = { 0 } },
  { tag = "Ecruteak", warp = { 86, 4, 11, 2 }, modes = { 0 } },
}
local MODE_NAMES = { [0] = "Move Pokemon", [2] = "Withdraw", [3] = "Move Items" }

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function settle()
  for _ = 1, 300 do if hasControl() then return true end F.press("B", 2); F.idle(10) end
  return hasControl()
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function runScript(b)
  for i, v in ipairs(b) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function warpTo(p)
  local b = { 0x39, p[1], p[2], 0xFF }
  le16(b, p[3]); le16(b, p[4]); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 400 do
    F.idle(4)
    if F.grp() == p[1] and F.mapn() == p[2] and F.ow() then return settle() end
  end
  return false
end
-- One Lv. 10 Bulbasaur through the debug menu's Give Pokemon.
local function giveOne()
  for off = 0, 6 * MON - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
  F.dbg(); F.idle(30); F.bOut(4)
  F.dbg(); F.sel(3); F.sel(1); F.idle(20)
  F.spin(0, 0, 0); F.idle(20)
  F.spin(0, 0, 9); F.idle(60); F.bOut(4)
  return settle() and F.r8(S.gPartiesCount) == 1
end

-- GBA charset to ASCII, enough for this line.
local function decode(a, n)
  local out = {}
  for i = 0, n - 1 do
    local c = F.r8(a + i)
    if c == 0xFF then break end
    if c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c == 0x00 then out[#out + 1] = " "
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xAC then out[#out + 1] = "?"
    else out[#out + 1] = string.format("<%02X>", c) end
  end
  return table.concat(out)
end
-- The storage screen keeps the line it printed in sStorage->messageText (40 bytes); its offset
-- is not exported, so find the buffer by the line's first word.
local CONT = { 0xBD, 0xE3, 0xE2, 0xE8, 0xDD, 0xE2, 0xE9, 0xD9 }
local function storageLine()
  local base = F.r32(S.sStorage)
  if base == 0 then return nil end
  for off = 0, 0x4000 do
    local hit = true
    for i, c in ipairs(CONT) do
      if F.r8(base + off + i - 1) ~= c then hit = false; break end
    end
    if hit then return decode(base + off, 40) end
  end
  return nil
end

local function tap(k, n) F.press(k, 2); F.idle(n or 16) end
local function inBox() return F.taskLive(S.Task_PokeStorageMain) end
local function waitBox()
  for _ = 1, 300 do if inBox() then F.idle(6); return true end F.idle(2) end
  return false
end
local function storageOpen() return F.r32(S.sStorage) ~= 0 end

-- Facing the PC: boot line, Which PC, SOMEONE'S PC, access line, then the storage menu row.
local function openMode(row)
  F.face("Up"); F.idle(10)
  tap("A", 30); tap("A", 30); tap("A", 30); tap("A", 30); tap("A", 120)
  for _ = 1, row do tap("Down", 20) end
  tap("A", 30)
  return waitBox()
end

local function leaveMode(tag)
  tap("B", 40)
  local line = storageLine()
  F.shot(tag .. "_continue")
  F.check(tag .. ": B in the box asks \"" .. WANT .. "\"", line == WANT, "line '" .. tostring(line) .. "'")
  tap("A", 40)
  F.check(tag .. ": Yes keeps the box open", inBox() and storageOpen())
  tap("B", 40)
  tap("Down", 12); tap("A", 60)
  for _ = 1, 200 do if not storageOpen() then break end F.idle(2) end
  F.idle(30)
  F.shot(tag .. "_menu")
  F.check(tag .. ": No closes the box", not storageOpen())
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  instantText()
  F.check("one party Pokemon", giveOne())
  for _, pc in ipairs(PCS) do
    F.check(pc.tag .. ": warp to the PC", warpTo(pc.warp))
    for _, row in ipairs(pc.modes) do
      local tag = pc.tag .. " " .. MODE_NAMES[row]
      if openMode(row) then
        leaveMode(tag)
      else
        F.check(tag .. ": box opened", false)
      end
      settle()
    end
  end
  F.check("control back", hasControl())
  F.check("no crash", not F.reportCrash("end"))
  F.finish()
end)
