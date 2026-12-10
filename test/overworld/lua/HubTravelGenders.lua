-- WORLD TRANSIT's three region gates, played as the boy and as the girl, before and after the
-- region's first badges, then the Hub Pass home with SELECT.
--
-- Debug setup sets the gender, the badges (and Slateport visited) and a lead for the regional
-- menus, puts the player below the attendant and registers the Hub Pass the attendant handed over;
-- every talk, answer, page and SELECT is real input. For each gate:
--   * before the badges: the question ends "Travel to <REGION>?" with the YES/NO window where every
--     field prompt puts it (21,9 5x4) and the cursor on YES; after them the regional travel menus
--     open at the top left, the team menu resting on "Keep current party" while no team is
--     remembered and on "Use regional team" once one is;
--   * NO (or Cancel) closes the talk and leaves the player in the hub with control;
--   * YES (Standard arrival after the badges) lands where the gate sends that region: its bedroom
--     before the badges (Hoenn's is the boy's or the girl's house by gender), its transit point
--     after (Vermilion City, the Goldenrod train station, Slateport's harbor), with the player
--     sprite of the chosen gender and control back;
--   * an arrival on a map that shows its name (Vermilion City) runs the pop-up to full screen and
--     out again in the map's own section; an indoor arrival shows none;
--   * SELECT with the Hub Pass warns that the trip is one-way, then asks "Warp to the WORLD
--     TRANSIT hub?" on the last page, so the YES/NO (resting on NO) opens under the question: the
--     message box then shows exactly that line, drawn from the ROM's font (glyphtext.lua). YES
--     brings the player back to the hub.
--
-- Knobs (runner --env): PW_HTG_ONLY=<text> runs the gates whose tag contains it.
-- Run via test/overworld/mgba-run.sh test/overworld/lua/HubTravelGenders.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "HubTravelGenders")
local G = require("glyphtext").new(F, S)

local HUB_GROUP = 100
local CONTEXT_RUNNING = 0
local PARTY_SIZE = 6
local SYSTEM_FLAGS = 0x948
local FLAG_JOHTO_BASE = 0x6000
local ITEM_HUB_RETURN = 893
local REG_WINOUT = 0x0400004A
local WINOUT_FIELD = 0x0101
local GPU_WIN0H, GPU_BG0HOFS = 0x40, 0x10
local ONLY = os.getenv("PW_HTG_ONLY")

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
  return F.r8(S.gPartiesCount)
end
local function addItem(id, qty) runScript({ 0x44, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }) end
local function removeItem(id, qty) runScript({ 0x45, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }) end
local function flagAddr(n)
  if n >= FLAG_JOHTO_BASE then return F.sb3() + S.SaveBlock3.johtoFlags + (n - FLAG_JOHTO_BASE) // 8 end
  return F.sb1() + S.SaveBlock1.flags + n // 8
end
local function setFlag(n, on)
  local a = flagAddr(n)
  if on then F.w8(a, F.r8(a) | (1 << (n % 8))) else F.w8(a, F.r8(a) & ~(1 << (n % 8))) end
end
local function setRegion(r) F.w32(S.gCurrentRegion, r); F.w8(F.sb2() + S.SaveBlock2.currentRegion, r) end
local BADGE1 = { [1] = 0xA40 + 0x0B, [2] = FLAG_JOHTO_BASE + 0x3F8, [3] = SYSTEM_FLAGS + 0x7 } -- Kanto, Johto, Hoenn
-- Each region's eight badges on or off: `which(r)` says, per region, whether it is badged.
local function badges(which)
  for r = 1, 3 do for i = 0, 7 do setFlag(BADGE1[r] + i, which(r)) end end
end
local function none() return false end
local function tools(on)
  for _, id in ipairs(TOOLS) do
    if on then if F.itemCount(id) == 0 then addItem(id, 1) end else while F.itemCount(id) > 0 do removeItem(id, 1) end end
  end
end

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
    elseif c == 0xB0 then out[#out + 1] = "..."
    elseif c == 0x1B then out[#out + 1] = "e"
    elseif c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = " "
    else out[#out + 1] = string.format("<%02X>", c) end
  end
  return table.concat(out)
end

-- The printed message split at its last page break (\p, 0xFB): the text before it and the last
-- page, which is what the box holds once the printer is done.
local function lastPage(addr)
  local cut = 0
  for i = 0, 399 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0xFB then cut = i + 1 end
  end
  return cut > 0 and decode(addr, cut) or "", decode(addr + cut)
end

local QUESTION = "Warp to the WORLD TRANSIT hub?"
local function encode(text)
  local codes = {}
  for ch in text:gmatch(".") do
    local b = ch:byte()
    codes[#codes + 1] = ch == " " and 0x00 or ch == "?" and 0xAC
      or (b >= 65 and b <= 90) and 0xBB + b - 65 or (b >= 97 and b <= 122) and 0xD5 + b - 97 or error("encode " .. ch)
  end
  return codes
end

-- The field message box (window 0) shows exactly `codes` as one line from its top left, in the
-- normal font, and nothing else.
local function boxShowsOnly(codes)
  local w = S.gWindows + 0 * S.Window.stride
  local ox, oy = F.r8(w + S.Window.tilemapLeft) * 8, F.r8(w + S.Window.tilemapTop) * 8
  return G.matches(client.screenshotImage(), ox, oy, F.r8(w + S.Window.width) * 8, F.r8(w + S.Window.height) * 8,
    { { font = "normal", x = 0, y = 1, codes = codes } })
end

local function avatar() return F.r8(S.gPlayerAvatar) end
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
local DIRCODE = { Down = 1, Up = 2, Left = 3, Right = 4 }
local function facing() return F.r8(S.gObjectEvents + S.ObjectEvent.stride * F.r8(S.gPlayerAvatar + 5) + 0x18) & 0x0F end
-- Turn toward the obstacle and confirm the turn took: a surfer just off a warp or a party change
-- can miss the first press.
local function faceDir(dir)
  for _ = 1, 6 do
    F.face(dir)
    if facing() == DIRCODE[dir] then return true end
    F.idle(20)
  end
  return facing() == DIRCODE[dir]
end
local function yesNoLive() return F.taskLive(S.Task_HandleYesNoInput) end
local function yesNoWindow()
  local id = F.r8(S.sYesNoWindowId)
  if id == 0xFF then return nil end
  local w = S.gWindows + id * S.Window.stride
  return string.format("%d,%d %dx%d", F.r8(w + S.Window.tilemapLeft), F.r8(w + S.Window.tilemapTop),
    F.r8(w + S.Window.width), F.r8(w + S.Window.height))
end

-- Press `first` (A) in front of the obstacle, then page every message with B. At a YES/NO box,
-- `answer` ("A" for YES, "B" for NO) is pressed once. Returns the lines printed (in order, no
-- repeats), whether a YES/NO box opened, its window and its cursor when it opened.
local function interact(tag, answer, budget, first)
  local lines, last = {}, nil
  local yn, ynWin, ynCursor, answered = false, nil, nil, false
  F.w8(S.gStringVar4, 0xFF)
  -- A bump into the obstacle (F.face) must finish before A is read.
  local still = 0
  for _ = 1, 120 do
    still = (hasControl() and F.r8(S.gPlayerAvatar + S.PlayerAvatar.tileTransitionState) == 0) and still + 1 or 0
    if still >= 8 then break end
    F.idle(1)
  end
  local px, py = F.pos()
  F.L(string.format("  %s start: (%d,%d) facing=%d avatar=%02X", tag, px, py, facing(), avatar()))
  F.press(first or "A", 2)
  local calm = 0
  for i = 1, budget or 1500 do
    local s = decode(S.gStringVar4)
    if s ~= "" and s ~= last then lines[#lines + 1] = s; last = s end
    if yesNoLive() and not answered then
      if not yn then
        F.idle(20)
        yn, ynWin, ynCursor = true, yesNoWindow(), F.mcur()
        F.shot(tag .. "_yesno")
      end
      F.press(answer or "B", 2); answered = true
    end
    calm = (hasControl() and i > 20) and calm + 1 or 0
    if calm >= 20 then break end
    if i % 60 == 0 and F.reportCrash(tag) then break end
    -- Page messages only while a script runs. Before the YES/NO is answered, page with the key
    -- that answers it, so a press that lands on the box's first frame gives the intended answer.
    if not hasControl() and not yesNoLive() and i % 30 == 15 then
      F.press(answered and "B" or (answer or "B"), 2)
    else
      F.idle(1)
    end
  end
  F.L(string.format("  %s lines: %s", tag, table.concat(lines, " | ")))
  return lines, yn, ynWin, ynCursor
end

local function has(lines, want)
  for _, l in ipairs(lines) do if l:find(want, 1, true) then return true end end
  return false
end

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
        F.L(string.format("  WARP %s ok (%d,%d) avatar=%02X", tag, px, py, avatar()))
        return true
      end
    end
    F.bOut(5)
  end
  F.shot(tag .. "_warpfail")
  return false
end


local function popupActive() return F.taskLive(S.Task_MapNamePopUpWindow) end
local function regs()
  return F.r16(REG_WINOUT), F.r16(S.sGpuRegBuffer + GPU_WIN0H), F.r16(S.sGpuRegBuffer + GPU_BG0HOFS)
end
-- From the moment of the trigger: the pop-up starts, slides fully on screen (shot there), ends by
-- itself and gives the field's registers back.
local function watchPopup(tag, budget)
  local started, onAt = nil, nil
  for i = 1, budget or 600 do
    if not started and popupActive() then started = i end
    if started and not onAt and select(3, regs()) == 0 and i > started + 30 then
      onAt = i
      F.idle(6); F.shot(tag)
    end
    if onAt then break end
    if i % 60 == 0 and F.reportCrash(tag) then break end
    F.idle(1)
  end
  F.check(tag .. ": a pop-up starts", started ~= nil, string.format("%d/%d", F.grp(), F.mapn()))
  F.check(tag .. ": the banner comes fully on screen", onAt ~= nil, started and ("started at frame " .. started) or "")
  local frames = 0
  while popupActive() and frames < 900 do F.idle(1); frames = frames + 1 end
  F.idle(10)
  local winout, win0h, hofs = regs()
  F.check(tag .. ": the pop-up ends by itself", not popupActive(), frames .. " frames")
  F.check(tag .. ": the field's window registers are back",
    winout == WINOUT_FIELD and win0h == 0x00FF and hofs == 0,
    string.format("WINOUT=%04X WIN0H=%04X BG0HOFS=%04X", winout, win0h, hofs))
  if F.reportCrash(tag) then F.check(tag .. ": no crash screen", false) end
  return started ~= nil
end


local BADGE1 = { [1] = 0xA40 + 0x0B, [2] = FLAG_JOHTO_BASE + 0x3F8, [3] = SYSTEM_FLAGS + 0x7 } -- Kanto, Johto, Hoenn
local NAME = { [1] = "KANTO", [2] = "JOHTO", [3] = "HOENN" }
local ATTENDANT_X = { [1] = 11, [2] = 16, [3] = 21 }
-- Where RegionHub's gates land: before the first badge, after it.
local function arrival(region, post, gender)
  if region == 1 then return post and { 37, 5 } or { 38, 1 } end
  if region == 2 then return post and { 84, 23 } or { 76, 4 } end
  if post then return { 9, 9 } end
  return gender == 1 and { 1, 3 } or { 1, 1 }
end
-- After a region's first badge the gate opens the regional travel menus (team, then arrival), and
-- the standard arrival is the region's transit point (src/regional_travel.c StandardDestination).
local MAPSEC_VERMILION_CITY = 93 -- region_map_sections.json order

local FLAG_VISITED_SLATEPORT_CITY = SYSTEM_FLAGS + 0x17
-- "post": each region's first three badges (Johto's third puts the story past Ilex Forest, so the
-- standard arrival is Goldenrod's station) and Slateport visited (the Hoenn harbor arrival).
local function setProgress(post)
  for r = 1, 3 do for i = 0, 2 do setFlag(BADGE1[r] + i, post) end end
  setFlag(FLAG_VISITED_SLATEPORT_CITY, post)
end
local function multiLive() return F.taskLive(S.Task_HandleMultichoiceInput) end
local function menuWindow()
  local id = F.r8(S.sMenu + S.Menu.windowId)
  local w = S.gWindows + id * S.Window.stride
  return string.format("%d,%d %dx%d", F.r8(w + S.Window.tilemapLeft), F.r8(w + S.Window.tilemapTop),
    F.r8(w + S.Window.width), F.r8(w + S.Window.height))
end

-- Talk to the attendant and drive the conversation. `picks` is the list of answers for the menus
-- in the order they open: each is { kind = "multi"|"yesno", keys = {...} } or { kind = "multi",
-- row = n }, whose cursor is walked to row n by reading it before A; a menu with no pick
-- left is cancelled with B. Messages are paged with B. Returns the lines, the menus seen (kind,
-- window, cursor at opening) and stops at control or when the map changes.
local function converse(tag, picks, stopAt)
  local lines, last, menus = {}, nil, {}
  local k = 1
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  local calm = 0
  for i = 1, 3000 do
    local s = decode(S.gStringVar4)
    if s ~= "" and s ~= last then lines[#lines + 1] = s; last = s end
    if stopAt and F.grp() == stopAt[1] and F.mapn() == stopAt[2] then break end
    local kind = multiLive() and "multi" or (yesNoLive() and "yesno" or nil)
    if kind then
      F.idle(20)
      local win = kind == "yesno" and yesNoWindow() or menuWindow()
      menus[#menus + 1] = { kind = kind, win = win, cur = F.mcur() }
      F.shot(tag .. "_" .. #menus .. kind)
      local pick = picks[k]; k = k + 1
      if pick and pick.kind == kind and pick.row then
        for _ = 1, 6 do
          local c = F.mcur()
          if c == pick.row then break end
          F.press(c < pick.row and "Down" or "Up", 2); F.idle(8)
        end
        F.press("A", 2); F.idle(8)
      elseif pick and pick.kind == kind then
        for _, key in ipairs(pick.keys) do F.press(key, 2); F.idle(8) end
      else
        F.press("B", 2)
      end
      for _ = 1, 30 do if not (multiLive() or yesNoLive()) then break end F.idle(1) end
    end
    calm = (hasControl() and i > 20) and calm + 1 or 0
    if calm >= 20 then break end
    if i % 60 == 0 and F.reportCrash(tag) then break end
    if not hasControl() and not kind and i % 30 == 15 then F.press("B", 2) else F.idle(1) end
  end
  F.L(string.format("  %s lines: %s", tag, table.concat(lines, " | ")))
  for n, m in ipairs(menus) do F.L(string.format("  %s menu %d: %s at %s cursor %d", tag, n, m.kind, tostring(m.win), m.cur)) end
  return lines, menus
end

local function gate(gender, region, post)
  local tag = string.format("%s_%s_%s", gender == 1 and "girl" or "boy", NAME[region]:lower(), post and "post" or "pre")
  if ONLY and not tag:find(ONLY, 1, true) then return end
  F.L("== " .. tag .. " ==")
  setProgress(post)
  -- The regional travel menus refuse a party with no usable Pokemon, and every real cross boxes
  -- the party, so the post gates get a lead first.
  if post and F.r8(S.gPartiesCount) == 0 then createMon(151, 50, { 1 }) end
  if not F.check(tag .. ": below the attendant", warpToCoords(HUB_GROUP, 0, ATTENDANT_X[region], 3, tag)) then return end
  F.check(tag .. ": facing the attendant", faceDir("Up"))
  local want = arrival(region, post, gender)
  -- NO (pre: the gate's YES/NO; post: Cancel on the team menu)
  local lines, menus = converse(tag .. "_no", {})
  if post then
    -- With no team remembered for the region the menu rests on "Keep current party"; once the
    -- boy's trip has remembered one (the Hub Pass records the team of the region it leaves), on
    -- "Use regional team".
    local remembered = not (lines[1] and lines[1]:find("No team has been remembered", 1, true))
    F.check(tag .. ": the team menu opens at the top left on " .. (remembered and "Use regional team" or "Keep current party"),
      menus[1] and menus[1].kind == "multi" and menus[1].win:find("^1,1 ") ~= nil and menus[1].cur == (remembered and 0 or 1),
      menus[1] and (menus[1].kind .. " " .. menus[1].win .. " cursor " .. menus[1].cur .. " | " .. (lines[1] or "")) or "no menu")
  else
    local ask = "Travel to " .. NAME[region] .. "?"
    F.check(tag .. ": the question asks to travel to " .. NAME[region],
      lines[#lines] ~= nil and lines[#lines]:find(ask, 1, true) ~= nil, table.concat(lines, " | "))
    F.check(tag .. ": a YES/NO box at the field prompts' place with YES selected",
      menus[1] and menus[1].kind == "yesno" and menus[1].win == "21,9 5x4" and menus[1].cur == 0,
      menus[1] and (menus[1].kind .. " " .. tostring(menus[1].win) .. " cursor " .. menus[1].cur) or "no menu")
  end
  F.check(tag .. ": NO leaves the player in the hub with control",
    awaitControl(300) and F.grp() == HUB_GROUP and F.mapn() == 0 and select(1, F.pos()) == ATTENDANT_X[region])
  -- YES
  F.check(tag .. ": facing the attendant again", faceDir("Up"))
  local picks = post and {
    { kind = "multi", keys = { "A" } },              -- the default team choice
    { kind = "multi", row = 1 },                     -- Standard arrival, wherever the menu rests
    { kind = "yesno", keys = { "A" } },              -- Travel with this team and destination?
  } or { { kind = "yesno", keys = { "A" } } }
  lines, menus = converse(tag .. "_yes", picks, want)
  local started
  for i = 1, 600 do
    if popupActive() and not started then started = i end
    if F.grp() == want[1] and F.mapn() == want[2] and hasControl() then break end
    if i % 60 == 0 and F.reportCrash(tag) then break end
    F.idle(1)
  end
  F.check(tag .. ": YES lands at " .. want[1] .. "/" .. want[2], F.grp() == want[1] and F.mapn() == want[2],
    string.format("%d/%d", F.grp(), F.mapn()))
  F.check(tag .. ": the Hub Pass is in the Bag", F.itemCount(ITEM_HUB_RETURN) == 1)
  F.check(tag .. ": the player sprite is the chosen gender", F.r8(S.gPlayerAvatar + 7) == gender,
    "gPlayerAvatar.gender " .. F.r8(S.gPlayerAvatar + 7))
  if want[1] == 37 and want[2] == 5 then
    if popupActive() or started then watchPopup(tag .. "_popup") else F.check(tag .. ": the arrival pop-up runs", false) end
    F.check(tag .. ": the pop-up names the arrival's own section",
      F.r16(S.gMapHeader + S.MapHeader.regionMapSectionId) == MAPSEC_VERMILION_CITY,
      tostring(F.r16(S.gMapHeader + S.MapHeader.regionMapSectionId)))
  else
    F.idle(60)
    F.check(tag .. ": an indoor arrival shows no pop-up", not started and not popupActive())
  end
  F.check(tag .. ": control at the arrival", awaitControl(900))
  F.shot(tag .. "_arrival")
  -- Home with SELECT: the Hub Pass warns, then asks, resting on NO (item_use.c: the warp is one-way).
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_HUB_RETURN)
  F.w8(S.gStringVar4, 0xFF)
  F.press("Select", 2)
  -- The confirm is a message first and the YES/NO after it (DisplayItemMessageOnField): wait for
  -- the message (its whole text is in gStringVar4 from the first page), then read the box.
  local asked, cur = false, nil
  for _ = 1, 300 do
    if decode(S.gStringVar4):find("one-way trip", 1, true) then break end
    F.idle(1)
  end
  -- The confirm runs over two pages and a scroll (sText_HubPassConfirm): A turns them, then the
  -- YES/NO opens. A live YES/NO window is one whose template is still in gWindows (RemoveWindow
  -- writes bg 0xFF) at the field prompts' place.
  local function yesNoUp()
    local id = F.r8(S.sYesNoWindowId)
    if id == 0xFF then return false end
    local w = S.gWindows + id * S.Window.stride
    return F.r8(w + S.Window.bg) ~= 0xFF and F.r8(w + S.Window.tilemapLeft) == 21 and F.r8(w + S.Window.tilemapTop) == 9
  end
  for _ = 1, 8 do
    F.idle(50)
    if yesNoUp() then break end
    F.press("A", 2)
  end
  F.idle(20)
  asked, cur = yesNoUp(), F.mcur()
  F.shot(tag .. "_hubpass_yesno")
  F.check(tag .. ": the Hub Pass asks before it warps, with NO selected", asked and cur == 1,
    decode(S.gStringVar4) .. " cursor " .. tostring(cur))
  local before, last = lastPage(S.gStringVar4)
  F.check(tag .. ": the one-way warning prints before the question's page",
    before:find("one-way trip", 1, true) ~= nil, "before: " .. before .. " | last page: " .. last)
  local shown, why = boxShowsOnly(encode(QUESTION))
  F.check(tag .. ": the YES/NO opens under \"" .. QUESTION .. "\", alone in the box",
    asked and shown, (why or "") .. " | last page: " .. last)
  F.press("Up", 2); F.idle(12)
  F.press("A", 2)
  -- "<player> used the Hub Pass." waits for a press.
  for i = 1, 900 do
    if F.grp() == HUB_GROUP and F.mapn() == 0 and hasControl() then break end
    if i % 40 == 20 and not (F.grp() == HUB_GROUP and F.mapn() == 0) then F.press("A", 2) else F.idle(1) end
  end
  F.check(tag .. ": the Hub Pass brings the player back to the hub with control",
    F.grp() == HUB_GROUP and F.mapn() == 0 and awaitControl(600), string.format("%d/%d", F.grp(), F.mapn()))
  if F.reportCrash(tag) then F.check(tag .. ": no crash screen", false) end
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end

  F.w8(F.sb2() + S.SaveBlock2.optionsU16, (F.r8(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3) -- instant text
  setFlag(SYSTEM_FLAGS, true)
  for _, gender in ipairs({ 0, 1 }) do
    F.w8(F.sb2() + S.SaveBlock2.playerGender, gender)
    for _, post in ipairs({ false, true }) do
      for region = 1, 3 do
        local ok, err = pcall(gate, gender, region, post)
        if not ok then F.check("gate ran without a Lua error", false, tostring(err)) end
        awaitControl(600)
      end
    end
  end
  F.finish()
end)
