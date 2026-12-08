-- The World Transit preview names a remembered Center the way the region map names its place.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "TravelCenterName")

local JOHTO, MT_SILVER_CENTER = 2, 47
local JOHTO_ATTENDANT_X = 16
local FLAG_SILVER_GUARD_GONE = 0x61E5

local CH = {}
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
CH[0x00] = " "; CH[0xAD] = "."; CH[0xAB] = "!"; CH[0xAC] = "?"; CH[0xB8] = ","; CH[0x1B] = "e"
CH[0xFE] = "\n"; CH[0xFA] = "\n"; CH[0xFB] = "|"
local function shownText()
  local s = {}
  for i = 0, 299 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    s[#s + 1] = CH[c] or "#"
  end
  return table.concat(s)
end
local function flag(id, value)
  local base, offset = F.sb1() + S.SaveBlock1.flags, id
  if id >= 0x6000 and id < 0x6400 then base, offset = F.sb3() + S.SaveBlock3.johtoFlags, id - 0x6000 end
  local a = base + offset // 8
  local bit = 1 << (offset % 8)
  F.w8(a, value and (F.r8(a) | bit) or (F.r8(a) & (~bit & 255)))
end
local function centerAddress(region) return F.sb3() + S.SaveBlock3.regionalTravel + 160 + (region - 1) * 2 end
local function scriptMenuActive()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    local fn = F.r32(a + S.Task.func) & 0xFFFFFFFE
    if F.r8(a + S.Task.isActive) ~= 0 and fn == S.Task_HandleMultichoiceInput then return true end
  end
  return false
end
local function untilMenu(tag)
  for _ = 1, 65 do
    if F.reportCrash(tag) then return false end
    if scriptMenuActive() then F.idle(12); return true end
    F.press("A", 2); F.idle(25)
  end
  return false
end
local function drain()
  for _ = 1, 30 do
    F.press("B", 2); F.idle(16)
    if F.ensureFree() then return true end
  end
  return false
end

F.run(function()
  if not F.boot(100) then F.check("fresh boot", false); F.finish(); return end
  flag(0xDCF, true) -- the Hub tour is done
  flag(0x51, true) -- the clock is set
  flag(0x63F8, true) -- a Johto badge: Johto's opening is complete, so its attendant offers regional travel
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, 7)
  F.dbg(); F.idle(40); F.sel(2); F.idle(40) -- debug party: one Pokemon to carry
  for _ = 1, 9 do F.press("Down", 3); F.idle(16) end
  F.press("A", 3); F.idle(180)
  drain()
  F.check("one Pokemon to carry", F.r8(S.gPartiesCount) == 1, "count=" .. F.r8(S.gPartiesCount))
  F.w16(centerAddress(JOHTO), MT_SILVER_CENTER) -- last Johto Center visited: Mt. Silver's
  flag(FLAG_SILVER_GUARD_GONE, true) -- and the guard is gone, so the preview offers it

  if not F.route({{16, 4}, {JOHTO_ATTENDANT_X, 4}, {JOHTO_ATTENDANT_X, 3}}, "walk") then
    F.check("walk to the Johto attendant", false); F.finish(); return
  end
  F.face("Up"); F.press("A", 3); F.idle(60)
  local team = untilMenu("team")
  F.check("the Johto attendant offers a team", team)
  if not team then F.finish(); return end
  F.shot("team")
  for _ = 1, 10 do
    local c = F.mcur()
    if c == 1 then break end
    F.press(c > 1 and "Up" or "Down", 2); F.idle(12)
  end
  F.press("A", 2) -- keep the current party; the preview prints next
  local text = ""
  for _ = 1, 240 do
    F.idle(1)
    text = shownText()
    if text:find("Resume at", 1, true) then break end
  end
  local resume = text:match("Resume at ([^\n|]*)\n") or "?"
  F.L("  preview: " .. text:gsub("\n", "/"))
  for page = 1, 4 do -- one page per A; the last one is the Center line
    F.idle(200)
    if scriptMenuActive() then break end
    F.shot("preview_" .. page)
    F.press("A", 2)
  end
  F.check("the preview resumes at a Center", resume ~= "?", text)
  F.check("the preview names the Center as the region map does (MT. SILVER)", resume == "MT. SILVER", "shown=" .. resume)
  F.check("the line still reads POKeMON CENTER", text:find("Resume at " .. resume .. "\nPOKeMON CENTER.", 1, true) ~= nil)
  F.check("cancel returns control", drain())
  F.finish()
end)
