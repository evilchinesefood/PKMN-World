-- The Seagallop at Vermilion and the island harbours in each ticket state, sailed by real input.
-- Before Bill's trip the Vermilion sailor does not sail. With the Tri-Pass the boat goes to Two
-- Island, before and after the Cinnabar return. With the Rainbow Pass the Seven Island harbour
-- lists the right pages and rows, then the boat runs the island chain Four, One, Three, Five, Six
-- and back to Vermilion, landing on each harbour. The Mystic Ticket sails to Navel Rock and the
-- Aurora Ticket to Birth Island.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "SeagallopTicketDestinations")

local HUB = 100
local KANTO = 37
local VERMILION = { 37, 5 }
local HARBOR = {
  one = { 64, 1 }, two = { 65, 3 }, three = { 70, 0 }, four = { 67, 5 }, five = { 68, 2 }, six = { 69, 2 },
  seven = { 63, 4 }, navel = { 36, 59 }, birth = { 36, 58 },
}
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local REGION_KANTO = 1
local FLAG_KANTO_BASE = 0xA40
local VAR_SCENE_ONE_PC, VAR_SCENE_CINNABAR, VAR_SCENE_VERMILION = 0x4F, 0x4A, 0x57
local ITEM_TRI_PASS, ITEM_RAINBOW_PASS, ITEM_MYSTIC, ITEM_AURORA = 753, 754, 729, 730
local FLAG_ENABLE_NAVEL = 0x948 + 0x80
local FLAG_ENABLE_BIRTH = 0x948 + 0x75

local SCRIPT_BUF = S.gStringVar4 + 960
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function addItem(id, n) runScript({ 0x44, id & 0xFF, id >> 8, n or 1, 0, 0x02 }); F.idle(30) end
local function setFlag(n, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + n // 8, 1 << (n % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function setKVar(slice, v) F.w16(F.sb3() + S.SaveBlock3.regionVars + 2 * slice, v) end
local function setKanto()
  F.w32(S.gCurrentRegion, REGION_KANTO)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_KANTO)
  for i = 0, 7 do setFlag(FLAG_KANTO_BASE + 0x0B + i, true) end
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function where()
  local x, y = F.pos()
  return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y)
end
local function warpXY(g, m, x, y)
  runScript({ 0x39, g, m, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 900 do
    F.idle(2)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == m and px == x and py == y and hasControl() then F.idle(60); return true end
  end
  return false
end
local function decode(addr, max)
  local out = {}
  for i = 0, (max or 200) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xB0 then out[#out + 1] = "~"
    elseif c == 0xB8 then out[#out + 1] = ","
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0xAC then out[#out + 1] = "?"
    elseif c == 0xAE then out[#out + 1] = "-"
    elseif c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = " / "
    else out[#out + 1] = string.format("<%02X>", c) end
  end
  return table.concat(out)
end
local function mcLive() return F.taskLive(S.Task_HandleMultichoiceInput) end
local function ynLive() return F.taskLive(S.Task_HandleYesNoInput) end
local function cursor() return F.rs8(S.sMenu + 2) end
local function maxCursor() return F.rs8(S.sMenu + 4) end

-- Talk to whatever the player faces and answer each menu in order. answers: "yes" / "no" / row number.
-- Returns texts seen, menu sizes seen.
local function talk(answers, tag, budget)
  F.w8(S.gStringVar4, 0xFF)
  local texts, menus, ai = {}, {}, 1
  F.press("A", 2)
  for _ = 1, budget or 400 do
    F.idle(8)
    local t = decode(S.gStringVar4, 240)
    if t ~= "" and texts[#texts] ~= t then texts[#texts + 1] = t end
    if mcLive() or ynLive() then
      F.idle(20)
      local ans = answers[ai]; ai = ai + 1
      local size = mcLive() and (maxCursor() + 1) or 2
      menus[#menus + 1] = size
      F.shot(tag .. "_menu" .. #menus)
      if ans == "yes" then F.press("A", 2)
      elseif ans == "no" or ans == nil then F.press("B", 2)
      else
        for _ = 1, 12 do
          if cursor() == ans then break end
          F.press("Down", 2); F.idle(10)
        end
        F.L(string.format("  %s menu %d: size %d cursor %d", tag, #menus, size, cursor()))
        F.press("A", 2)
      end
      F.idle(30)
    elseif hasControl() and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then
      break
    elseif F.ow() and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN then
      F.press("B", 2)
    end
  end
  F.idle(30)
  return texts, menus
end
local function arrive(m, tag)
  for _ = 1, 1500 do
    if F.grp() == m[1] and F.mapn() == m[2] and hasControl() then F.idle(80); F.shot(tag .. "_arrive"); return true end
    if F.reportCrash(tag) then return false end
    F.idle(4)
  end
  return false
end
local function atVermilionSailor()
  return warpXY(KANTO, 5, 24, 32) and (F.face("Down") or true)
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  setKanto(); instantText()
  setKVar(VAR_SCENE_VERMILION, 3)

  -- Before Bill's trip.
  F.check("Vermilion pier", atVermilionSailor(), where())
  local t, m = talk({ "no" }, "v0")
  F.L("  v0 texts: " .. table.concat(t, " || "))
  F.check("scene 0: the sailor says the ship set sail", t[#t] and t[#t]:find("set sail") ~= nil, t[#t])

  -- Tri-Pass state: sail to Two Island.
  setKVar(VAR_SCENE_ONE_PC, 1); addItem(ITEM_TRI_PASS)
  F.check("Vermilion pier (tri)", atVermilionSailor(), where())
  t, m = talk({ "no", 1 }, "v1")
  F.L("  v1 texts: " .. table.concat(t, " || "))
  F.check("tri-pass menu has four rows", m[2] == 4, tostring(m[2]))
  F.check("arrived at Two Island harbor", arrive(HARBOR.two, "v1"), where())
  F.check("landing tile", select(1, F.pos()) == 8 and select(2, F.pos()) == 5, where())
  F.face("Down")
  t, m = talk({ 2 }, "two_pre")
  F.L("  two_pre texts: " .. table.concat(t, " || "))
  F.check("Two Island before Cinnabar's return: three rows", m[1] == 3, tostring(m[1]))
  F.check("exit leaves the player on the harbor", F.grp() == HARBOR.two[1] and F.mapn() == HARBOR.two[2], where())

  setKVar(VAR_SCENE_CINNABAR, 4)
  t, m = talk({ 0 }, "two_v")
  F.L("  two_v texts: " .. table.concat(t, " || "))
  F.check("Two Island with Vermilion: four rows", m[1] == 4, tostring(m[1]))
  F.check("sailed home to Vermilion", arrive(VERMILION, "two_v"), where())

  -- Rainbow Pass: Seven Island through OTHER.
  setKVar(VAR_SCENE_ONE_PC, 5); addItem(ITEM_RAINBOW_PASS)
  F.check("Vermilion pier (rainbow)", atVermilionSailor(), where())
  t, m = talk({ "no", 4, 2 }, "v5")
  F.L("  v5 texts: " .. table.concat(t, " || "))
  F.check("rainbow page 1 has six rows", m[2] == 6, tostring(m[2]))
  F.check("rainbow page 2 has five rows", m[3] == 5, tostring(m[3]))
  F.check("arrived at Seven Island harbor", arrive(HARBOR.seven, "v5"), where())
  F.face("Down")
  t, m = talk({ 4, 0 }, "seven")
  F.L("  seven texts: " .. table.concat(t, " || "))
  F.check("Seven Island page 1/2 sizes", m[1] == 6 and m[2] == 5, tostring(m[1]) .. "/" .. tostring(m[2]))
  F.check("Seven to Four Island", arrive(HARBOR.four, "seven"), where())
  F.face("Down")
  -- Island to island through the rest of the harbors, then home.
  local chain = {
    { "four", { 1 }, "one" }, { "one", { 2 }, "three" }, { "three", { 4, 0 }, "five" },
    { "five", { 4, 1 }, "six" },
  }
  for _, c in ipairs(chain) do
    t, m = talk(c[2], c[1])
    F.check(c[1] .. " to " .. c[3] .. ": page sizes", m[1] == 6 and (m[2] == nil or m[2] == 5),
      tostring(m[1]) .. "/" .. tostring(m[2]))
    F.check(c[1] .. " to " .. c[3], arrive(HARBOR[c[3]], c[3]), where())
    F.face("Down")
  end
  t, m = talk({ 0 }, "six")
  F.check("Six to Vermilion", arrive(VERMILION, "six"), where())

  -- Mystic and Aurora tickets.
  setFlag(FLAG_ENABLE_NAVEL, true); addItem(ITEM_MYSTIC)
  F.check("Vermilion pier (mystic)", atVermilionSailor(), where())
  t, m = talk({ "no", 1 }, "vnavel")
  F.L("  vnavel texts: " .. table.concat(t, " || "))
  F.check("mystic menu has three rows", m[2] == 3, tostring(m[2]))
  F.check("arrived at Navel Rock harbor", arrive(HARBOR.navel, "vnavel"), where())
  F.face("Down")
  t, m = talk({ 0 }, "navel")
  F.L("  navel texts: " .. table.concat(t, " || "))
  F.check("Navel Rock home to Vermilion", arrive(VERMILION, "navel"), where())

  setFlag(FLAG_ENABLE_BIRTH, true); addItem(ITEM_AURORA)
  F.check("Vermilion pier (both)", atVermilionSailor(), where())
  t, m = talk({ "no", 2 }, "vboth")
  F.L("  vboth texts: " .. table.concat(t, " || "))
  F.check("both-ticket menu has four rows", m[2] == 4, tostring(m[2]))
  F.check("arrived at Birth Island harbor", arrive(HARBOR.birth, "vboth"), where())
  F.face("Down")
  t, m = talk({ 0 }, "birth")
  F.L("  birth texts: " .. table.concat(t, " || "))
  F.check("Birth Island home to Vermilion", arrive(VERMILION, "birth"), where())
  F.L("  frames " .. emu.framecount())
  F.finish()
end)
