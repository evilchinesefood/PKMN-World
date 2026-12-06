-- The Cianwood medicine's name, as the player meets it from the pharmacy to the lighthouse.
--
-- The item table names it SecretPotion: the Bag, the obtain message and the item's description
-- all print that. The Cianwood pharmacist (after handing it over) and the lighthouse hand-over line
-- must name the same item, in the uppercase NPC style the rest of the game uses for item names
-- (Squirtbottle is SQUIRTBOTTLE, Basement Key is BASEMENT KEY), so SECRETPOTION.
--
-- Setup sets Jasmine's request (VAR_OLIVINE_CITY_STATE 3), shows her on the lighthouse top floor
-- and warps to the pharmacy counter and to the top-floor stairs. The walk to Jasmine, the talks,
-- the gift and the hand-over are real input.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/SecretPotionName.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "SecretPotionName")

local REGION_JOHTO = 2
local VAR_OLIVINE_CITY_STATE = 0xA0A4
local FLAG_HIDE_LIGHTHOUSE_JASMINE = 0x6136
local FLAG_AMPHAROS_HEALED = 0x60EB
local ITEM_SECRET_POTION = 888
local CONTEXT_RUNNING = 0

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function on(g, m) return F.grp() == g and F.mapn() == m end
local function flagAddr(n)
  if n >= 0x6000 then return F.sb3() + S.SaveBlock3.johtoFlags + (n - 0x6000) // 8 end
  return F.sb1() + S.SaveBlock1.flags + n // 8
end
local function setFlagTo(n, v)
  local a, m = flagAddr(n), 1 << (n % 8)
  F.w8(a, v and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function varAddr(id) return F.sb3() + S.SaveBlock3.regionVars + (id - 0xA000) * 2 end
local function setRegion(r)
  F.w32(S.gCurrentRegion, r)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, r)
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function awaitControl(budget)
  local calm = 0
  for i = 1, budget or 1200 do
    calm = hasControl() and calm + 1 or 0
    if calm >= 20 then return true end
    F.idle(1)
  end
  return hasControl()
end

local function decodeStr(addr, maxLen)
  local out = {}
  for i = 0, (maxLen or 400) - 1 do
    local b = F.r8(addr + i)
    if b == 0xFF then break end
    local c
    if b == 0x00 then c = " "
    elseif b >= 0xA1 and b <= 0xAA then c = string.char(48 + b - 0xA1)
    elseif b == 0xAB then c = "!"
    elseif b == 0xAC then c = "?"
    elseif b == 0xAD then c = "."
    elseif b == 0xB8 then c = ","
    elseif b == 0xB4 then c = "'"
    elseif b >= 0xBB and b <= 0xD4 then c = string.char(65 + b - 0xBB)
    elseif b >= 0xD5 and b <= 0xEE then c = string.char(97 + b - 0xD5)
    elseif b == 0xFA or b == 0xFB or b == 0xFE then c = " "
    elseif b == 0xFC or b == 0xFD then c = ""
    else c = "~" end
    out[#out + 1] = c
  end
  return table.concat(out)
end
local seen = {}
local function clearText() F.w8(S.gStringVar4, 0xFF); seen = {} end
local function sampleText()
  if F.r8(S.gStringVar4) == 0xFF then return end
  local s = decodeStr(S.gStringVar4)
  if #s > 0 and seen[#seen] ~= s then seen[#seen + 1] = s end
end
local function saw(p)
  for _, s in ipairs(seen) do if s:find(p, 1, true) then return s end end
  return nil
end
local function seenText() return table.concat(seen, " | ") end

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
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
-- Warp to warp event `w` (0xFF: to cell x,y). The script warp keeps cell coordinates in s8, so a
-- cell past x 127 (the lighthouse top floor) has to be reached through one of the map's warps.
local function warpXY(g, m, x, y, w)
  local b = { 0x39, g, m, w or 0xFF }
  le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 600 do
    F.idle(4)
    if on(g, m) and F.ow() then awaitControl(600); return true end
  end
  return false
end

-- Face `dir`, press A, then page every message; Yes/No gets `answer`.
local function talk(dir, answer, tag)
  awaitControl(600)
  F.face(dir)
  clearText()
  F.press("A", 2)
  for i = 1, 400 do
    sampleText()
    if i > 10 and hasControl() then break end
    if F.taskLive(S.Task_HandleYesNoInput) then F.press(answer or "A", 2) else F.press("B", 2) end
    F.idle(16)
    if i == 3 then F.shot(tag) end
  end
  awaitControl(600)
  F.L("  " .. tag .. " said: " .. seenText())
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  awaitControl(600)
  setRegion(REGION_JOHTO)
  F.w16(varAddr(VAR_OLIVINE_CITY_STATE), 3)
  setFlagTo(FLAG_HIDE_LIGHTHOUSE_JASMINE, false)
  setFlagTo(FLAG_AMPHAROS_HEALED, false)

  F.check("warp to the Cianwood pharmacy counter", warpXY(90, 5, 8, 9), where())
  talk("Up", "A", "pharmacist_gift")
  F.check("the pharmacist hands over the medicine", F.itemCount(ITEM_SECRET_POTION) == 1, seenText())
  F.check("the obtain message names the item as the Bag does", saw("SecretPotion") ~= nil, seenText())
  talk("Up", "A", "pharmacist_after")
  F.check("the pharmacist names it SECRETPOTION", saw("SECRETPOTION") ~= nil, seenText())
  F.check("the pharmacist does not name a SECRET POTION", saw("SECRET POTION") == nil, seenText())

  F.check("warp to the lighthouse top-floor stairs", warpXY(88, 5, 0, 0, 14), where())
  for _ = 1, 6 do
    local _, y = F.pos()
    if y <= 10 then break end
    F.step("Up")
  end
  local x, y = F.pos()
  F.check("walk up to Jasmine", on(88, 5) and x == 156 and y == 10, where())
  talk("Up", "A", "jasmine_handover")
  F.check("the medicine is handed over", F.itemCount(ITEM_SECRET_POTION) == 0, seenText())
  F.check("the hand-over names it SECRETPOTION", saw("SECRETPOTION") ~= nil, seenText())
  F.check("the hand-over does not name a SECRET POTION", saw("SECRET POTION") == nil, seenText())
  F.check("no crash", not F.crashScreen() and awaitControl(600))
  F.L("frames used: " .. tostring(emu.framecount()))
  F.finish()
end)
