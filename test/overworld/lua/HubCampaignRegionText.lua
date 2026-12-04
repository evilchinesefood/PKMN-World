-- In the World Transit hub and on the Battle Frontier, the field's region readouts follow the
-- campaign the player is on, not Hoenn.
--
-- GetCurrentRegion() is the region of the map underfoot. The hub's sections (MAPSEC_DYNAMIC on 1F,
-- MAPSEC_SPECIAL_AREA on 2F) and the Frontier's (MAPSEC_BATTLE_FRONTIER) all read as Hoenn, while
-- the campaign region, GetActiveRegion() (SaveBlock2.currentRegion), changes only when the player
-- crosses a hub gate. #1081 was the Pokedex keyed on the first where it meant the second. This suite
-- plays the other readouts a Johto or Kanto player meets in those places:
--
--   * the save window's BADGES count (Start > SAVE), which the Continue screen already reads for
--     the campaign region,
--   * the "time and place" advice a field item gives where it cannot be used (DAD in Hoenn, ELM in
--     Johto, OAK in Kanto), here the SUPER ROD on a floor tile through SELECT,
--   * the Trainer Card's opening badge page (it opens on the region the player is in; at the
--     Frontier, where the first visit hands over the FRONTIER PASS, TRAINER opens the pass instead),
--   * the storage PC's owner (BILL in Johto and Kanto once he is met, LANETTE in Hoenn).
--
-- Each case crosses into a region through its hub attendant with real input (talk, YES), reads the
-- save window, the rod and the card there as the control, then returns to the hub with a debug warp
-- standing in for the train and the other ways home (none of which change the campaign), and reads
-- them again with real input, plus the hub's storage PC. Johto goes on through the hub's Frontier
-- attendant to the reception gate and the Frontier Pokemon Center. Hoenn is the control that passes
-- either way.
--
-- Badges and the PC owners' flags are set with `setflag` once in the region: the state under test is
-- what a real player carries, only reached faster. Distinct counts per region (Kanto 3, Hoenn 2,
-- Johto 5) make a Hoenn count in the wrong place visible.
--
-- The sweep's case (HubCampaignRegion) runs all three regions in one boot, Kanto, Hoenn, Johto.
-- A case name HubCampaignRegionKanto, HubCampaignRegionHoenn or HubCampaignRegionJohto
-- (--case-name, PW_CASE_NAME) runs that region alone.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/HubCampaignRegionText.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "HubCampaignRegionText"
local F = require("lib").new(S, CASE)

local HUB = 100
local RECEPTION = { 26, 50 }
local FRONTIER_PC = { 26, 53 }
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKEDEX_GET = 0x948, 0x949
local FLAG_HOENN_CHAMPION = 0xA4A
local USM_ICO_TRAINER, USM_ICO_SAVE = 5, 7
local ITEM_SUPER_ROD = 711
local SPECIES_ZIGZAGOON, MOVE_TACKLE = 288, 33

local REGIONS = {
  kanto = { tag = "kanto", id = 1, x = 11, badge0 = 0xA4B, badges = 3, pcFlag = 0xC74,
            mentor = "OAK: ", owner = "BILL" },
  hoenn = { tag = "hoenn", id = 3, x = 21, badge0 = 0x94F, badges = 2, pcFlag = 0x993,
            mentor = "DAD's advice", owner = "LANETTE" },
  johto = { tag = "johto", id = 2, x = 16, badge0 = 0x63F8, badges = 5, pcFlag = 0x60E8,
            mentor = "ELM's advice", owner = "BILL", frontier = true },
}
local ORDER = { "kanto", "hoenn", "johto" }

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function runScript(bytes)
  local buf = S.gStringVar4 + 960
  for i, b in ipairs(bytes) do F.w8(buf + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, buf)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(20)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function callnative(fn)
  local b = { 0x23 }; le32(b, fn | 1); b[#b + 1] = 0x02
  runScript(b)
end
local function setFlags(first, n)
  local b = {}
  for i = 0, n - 1 do b[#b + 1] = 0x29; le16(b, first + i) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function addItem(item, qty)
  local b = { 0x44 }; le16(b, item); le16(b, qty); b[#b + 1] = 0x02
  runScript(b)
end
local function createMon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, MOVE_TACKLE); le16(b, 0); le16(b, 0); le16(b, 0)
  b[#b + 1] = 0x02
  runScript(b)
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function campaign() return F.r8(F.sb2() + S.SaveBlock2.currentRegion) end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end

local function decode(addr, max)
  local out = {}
  for i = 0, (max or 300) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 or c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0xB8 then out[#out + 1] = ","
    elseif c == 0xF0 then out[#out + 1] = ":"
    else out[#out + 1] = "?" end
  end
  return (table.concat(out):gsub("%s+", " "))
end

local function awaitControl(tag, budget)
  local calm = 0
  for i = 1, budget or 3000 do
    calm = hasControl() and calm + 1 or 0
    if calm >= 20 then return true end
    if calm == 0 and i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  F.shot(tag .. "_nocontrol")
  return hasControl()
end

local function scriptMenuActive()
  return F.taskLive(S.Task_HandleYesNoInput) or F.taskLive(S.Task_HandleMultichoiceInput)
end

-- The save window (src/save_dialog.c ShowSaveInfoWindow): a 14x10 window at (1,1) on BG0. Each
-- line is 16 pixels tall from y = 1: location, player, BADGES, POKEDEX, time. A line's pixels are
-- read out of the window's own tile buffer, so two lines compare equal only if they drew the same.
local WIN_STRIDE = 12
local function saveWindowTiles()
  for i = 0, 31 do
    local w = S.gWindows + i * WIN_STRIDE
    if F.r8(w) == 0 and F.r8(w + 1) == 1 and F.r8(w + 2) == 1 and F.r8(w + 3) == 14 and F.r8(w + 4) == 10 then
      local data = F.r32(w + 8)
      if data >= 0x02000000 and data < 0x02040000 then return data end
    end
  end
  return nil
end
local function windowLine(data, y0)
  local parts = {}
  for y = y0, y0 + 13 do
    local tr, ty = y // 8, y % 8
    for tx = 0, 13 do
      local a = data + ((tr * 14) + tx) * 32 + ty * 4
      parts[#parts + 1] = string.format("%08X", F.r32(a))
    end
  end
  return table.concat(parts)
end
local function lineDigest(s)
  local h = 0
  for i = 1, #s do h = (h * 31 + s:byte(i)) % 4294967296 end
  return string.format("%08X", h)
end

-- Open Start > SAVE up to its YES/NO, read the location and BADGES lines, then NO.
local function saveWindow(tag)
  F.press("Start", 2); F.idle(60)
  if not F.check(tag .. ": the SAVE icon is on the Start menu", F.selectStartIcon(USM_ICO_SAVE)) then
    awaitControl(tag .. "_nosave"); return nil
  end
  F.press("A", 2)
  local data
  for _ = 1, 240 do
    F.idle(1)
    data = saveWindowTiles()
    if data and F.taskLive(S.Task_HandleYesNoInput) then break end
  end
  if not data then
    F.check(tag .. ": the save window opens", false)
    awaitControl(tag .. "_nowin"); return nil
  end
  F.idle(20)
  F.shot(tag .. "_savewindow")
  local lines = { location = windowLine(data, 1), badges = windowLine(data, 33) }
  F.L(string.format("  %s: save window location=%s badges=%s", tag, lineDigest(lines.location), lineDigest(lines.badges)))
  F.press("B", 2)
  F.check(tag .. ": control returns after the save window", awaitControl(tag .. "_save"))
  return lines
end

-- The SUPER ROD on SELECT, on a floor tile: the item refuses with the region's advice line.
local function rodAdvice(tag)
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_SUPER_ROD)
  F.w8(S.gStringVar4, 0xFF)
  F.face("Down")
  F.press("Select", 2)
  local text = ""
  for _ = 1, 240 do
    F.idle(1)
    if F.r8(S.gStringVar4) ~= 0xFF then F.idle(10); text = decode(S.gStringVar4); break end
  end
  F.shot(tag .. "_rod")
  F.L(string.format("  %s: rod says: %s", tag, text))
  F.check(tag .. ": control returns after the rod", awaitControl(tag .. "_rod"))
  return text
end

-- The Trainer Card's badge row is BG3 rows 15-16 from column 4 (RedrawBadgesForPage clears that
-- 24x2 block and draws the page's badges into it), so the count of non-blank cells there is the
-- badges the opening page shows.
local function cardBadgeCells(tag)
  F.press("Start", 2); F.idle(60)
  if not F.check(tag .. ": the TRAINER icon is on the Start menu", F.selectStartIcon(USM_ICO_TRAINER)) then
    awaitControl(tag .. "_nocard"); return nil
  end
  F.press("A", 2)
  for _ = 1, 400 do F.idle(1); if F.cb2() == (S.CB2_TrainerCard & ~1) then break end end
  local open = F.check(tag .. ": the Trainer Card opens", F.cb2() == (S.CB2_TrainerCard & ~1))
  local cells
  if open then
    F.idle(150)
    F.shot(tag .. "_card")
    local cnt = F.r16(0x0400000E)
    local base = 0x06000000 + ((cnt >> 8) & 0x1F) * 0x800
    cells = 0
    for row = 15, 16 do
      for col = 4, 27 do
        if F.r16(base + (row * 32 + col) * 2) & 0x3FF ~= 0 then cells = cells + 1 end
      end
    end
    F.L(string.format("  %s: card badge cells=%d", tag, cells))
  end
  for _ = 1, 8 do
    if F.ow() then break end
    F.press("B", 2); F.idle(60)
  end
  F.check(tag .. ": control returns after the Trainer Card", awaitControl(tag .. "_card"))
  return cells
end

-- Boot the storage PC in front of the player and choose its first row (the storage system): the
-- line it prints names the PC's owner.
local function pcOwnerLine(tag)
  F.face("Up")
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  local live = false
  for _ = 1, 40 do
    if F.taskLive(S.Task_HandleMultichoiceInput) then live = true; break end
    F.press("A", 2); F.idle(20)
  end
  if not F.check(tag .. ": the PC's menu opens", live) then awaitControl(tag .. "_nopc"); return "" end
  F.idle(20)
  F.shot(tag .. "_pcmenu")
  F.w8(S.gStringVar4, 0xFF)
  for _ = 1, 8 do if F.mcur() == 0 then break end; F.press("Up", 2); F.idle(10) end
  F.press("A", 2)
  local text = ""
  for _ = 1, 200 do
    F.idle(1)
    if F.r8(S.gStringVar4) ~= 0xFF then F.idle(10); text = decode(S.gStringVar4); break end
  end
  F.L(string.format("  %s: PC says: %s", tag, text))
  for _ = 1, 60 do
    if hasControl() then break end
    F.press("B", 2); F.idle(30)
  end
  F.check(tag .. ": control returns after the PC", awaitControl(tag .. "_pc"))
  return text
end

-- The script `warp`, as the train, the Hub Pass and the other ways home use it.
local function warpScript(g, n, x, y)
  local b = { 0x39, g, n, 0xFF }
  le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 400 do
    F.idle(4)
    if F.reportCrash("warp") then return false end
    if F.grp() == g and F.mapn() == n and F.ow() then return true end
  end
  F.L(string.format("  warp to %d.%d failed: at %s cb2=%08X", g, n, where(), F.cb2()))
  return false
end
local function toHub(tag)
  local ok = F.check(tag .. ": back on the hub crest", warpScript(HUB, 0, 16, 4))
  awaitControl(tag .. "_hub_arrive")
  return ok
end

-- Talk to the attendant and board with YES; returns once the player has left the hub.
local function cross(r)
  if not toHub(r.tag .. "_go") then return false end
  if not F.check(r.tag .. ": walked to the attendant", F.leg(r.x, 3)) then return false end
  F.face("Up")
  F.press("A", 2)
  local asked = false
  for i = 1, 1200 do
    if F.grp() ~= HUB then break end
    if not asked and F.taskLive(S.Task_HandleYesNoInput) then
      asked = true; F.idle(10); F.press("A", 2)
    elseif i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  F.check(r.tag .. ": the attendant asked to board", asked)
  for _ = 1, 600 do if F.grp() ~= HUB then break end; F.idle(5) end
  if not F.check(r.tag .. ": the attendant sent the player across", F.grp() ~= HUB, where()) then return false end
  F.check(r.tag .. ": control after the crossing", awaitControl(r.tag .. "_arrive", 6000))
  F.L(string.format("  %s: landed at %s", r.tag, where()))
  return F.check(r.tag .. ": the crossing set the campaign region", campaign() == r.id, "currentRegion=" .. campaign())
end

local function compare(tag, r, here, there)
  if here.save and there.save then
    F.check(tag .. ": the save window counts the " .. r.tag .. " badges, as in " .. r.tag,
      here.save.badges == there.save.badges,
      string.format("badge line %s here, %s there", lineDigest(here.save.badges), lineDigest(there.save.badges)))
  end
  F.check(tag .. ": the rod gives " .. r.tag .. "'s advice", here.rod:find(r.mentor, 1, true) ~= nil, here.rod)
  if here.card and there.card then
    F.check(tag .. ": the Trainer Card opens on the " .. r.tag .. " badge page", here.card == there.card,
      string.format("%d badge cells here, %d there", here.card, there.card))
  end
end

local function readouts(tag, noCard)
  local t = {}
  t.save = saveWindow(tag)
  t.rod = rodAdvice(tag)
  if not noCard then t.card = cardBadgeCells(tag) end
  return t
end

local function playRegion(r)
  F.L("== " .. r.tag)
  if not cross(r) then return end
  setFlags(r.badge0, r.badges)
  setFlags(r.pcFlag, 1)
  awaitControl(r.tag .. "_flags")
  local there = readouts(r.tag .. "_in_region")
  F.check(r.tag .. ": in " .. r.tag .. " the rod gives its own advice", there.rod:find(r.mentor, 1, true) ~= nil, there.rod)
  F.check(r.tag .. ": in " .. r.tag .. " the card shows " .. r.badges .. " badges",
    there.card ~= nil and there.card > 0, tostring(there.card))

  if not toHub(r.tag) then return end
  F.check(r.tag .. ": the hub keeps the campaign region", campaign() == r.id, "currentRegion=" .. campaign())
  local hub = readouts(r.tag .. "_in_hub")
  compare(r.tag .. "_in_hub", r, hub, there)
  -- The hub's storage PC is the MB_PC metatile at (17,9), read from (17,10); the route is
  -- VerifyPCScreen's, around the concourse NPCs.
  if F.check(r.tag .. ": walked to the hub PC", F.route({ { 16, 6 }, { 9, 6 }, { 9, 7 }, { 8, 7 }, { 8, 8 }, { 6, 8 },
      { 6, 12 }, { 17, 12 }, { 17, 10 } }, r.tag .. "_pcwalk")) then
    local line = pcOwnerLine(r.tag .. "_in_hub")
    F.check(r.tag .. "_in_hub: the storage PC is " .. r.owner .. "'s", line:find(r.owner .. "'s PC", 1, true) ~= nil, line)
  end

  if r.frontier then
    -- The Frontier attendant at (4,3) needs a Hoenn champion; it never changes the campaign.
    setFlags(FLAG_HOENN_CHAMPION, 1)
    awaitControl("frontier_flag")
    toHub("frontier")
    if F.check("frontier: walked to the Frontier attendant", F.route({ { 16, 4 }, { 4, 4 }, { 4, 3 } }, "frontier_walk")) then
      F.face("Up"); F.press("A", 2)
      local asked = false
      for i = 1, 1500 do
        if F.grp() == RECEPTION[1] and F.mapn() == RECEPTION[2] then break end
        if not asked and scriptMenuActive() then asked = true; F.idle(10); F.press("A", 2)
        elseif i % 30 == 0 then F.press("A", 2) else F.idle(1) end
      end
      if F.check("frontier: the attendant sent the player to the reception gate",
          F.grp() == RECEPTION[1] and F.mapn() == RECEPTION[2], where()) then
        awaitControl("frontier_arrive", 6000)
        F.check("frontier: the campaign is still " .. r.tag, campaign() == r.id, "currentRegion=" .. campaign())
        local gate = readouts(r.tag .. "_frontier", true)
        compare(r.tag .. "_frontier", r, gate, there)
        -- The Frontier Pokemon Center's PC sits on the counter at (10,1).
        if F.check("frontier: in front of the Frontier Pokemon Center's PC",
            warpScript(FRONTIER_PC[1], FRONTIER_PC[2], 10, 2)) then
          awaitControl("frontier_pc_arrive")
          local line = pcOwnerLine(r.tag .. "_frontier")
          F.check(r.tag .. "_frontier: the storage PC is " .. r.owner .. "'s", line:find(r.owner .. "'s PC", 1, true) ~= nil, line)
        end
      end
    end
  end
end

F.run(function()
  if not F.check("boots to the hub", F.boot(HUB)) then F.finish(); return end
  instantText()
  setFlags(FLAG_SYS_POKEMON_GET, 2)
  callnative(S.EnableNationalPokedex)
  createMon(SPECIES_ZIGZAGOON, 30)
  addItem(ITEM_SUPER_ROD, 1)
  awaitControl("setup")

  -- HubCampaignRegionKanto / ...Hoenn / ...Johto run one region; any other name runs all three.
  local only = CASE:match("^HubCampaignRegion(%u%l+)$")
  only = only and only:lower()
  if only and not REGIONS[only] then only = nil end
  for _, k in ipairs(ORDER) do
    if not only or only == k then playRegion(REGIONS[k]) end
  end

  -- The last stop is a PC between counters, so prove a step back on the hub crest.
  F.check("back on the hub crest at the end", warpScript(HUB, 0, 16, 4) and awaitControl("end"))
  F.check("the field is walkable at the end", F.ensureFree())
  F.check("no crash screen", not F.crashScreen())
  F.L("frames " .. emu.framecount())
  F.finish()
end)
