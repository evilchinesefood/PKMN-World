-- Every scrolling script list (ShowScrollableMultichoice) must keep its scroll arrows off its rows' text.
--
-- ScrollableMultichoice_UpdateScrollArrows (src/field_specials.c) places one arrow pair for all of
-- these lists: the up arrow over the window's top edge and the down arrow under its bottom edge. The
-- arrows bob, and at the end of each bob they covered the first visible row's capitals (the Cerulean
-- badge explainer's MARSH BADGE, #1242) and the last visible row's baseline, or the descenders of
-- the Fan Club's "pts".
--
-- The suite opens each list the way a player does (the Cerulean badge explainer, the Silph Co.
-- elevator panel, the Verdanturf Battle Tent rules board, the Route 113 glass worker, the Battle
-- Frontier facility guide, two Exchange Service Corner clerks, the vitamin clerk and both Lounge 7
-- move tutors), plus the Lilycove Fan Club's rating list, whose script is started directly because
-- reaching it by play takes a TV interview and an Easy Chat phrase. Debug setup only reaches the
-- scene. Real Down presses then walk the cursor through every row. On every row the list window is
-- decoded from the BG0 tilemap, tiles and palette and checked against the screen; then, on every
-- frame of a 40-frame watch (the bob cycle is 32 frames), each arrow is decoded from OAM and OBJ
-- VRAM. No arrow pixel may land on a text pixel (an opaque BG0 pixel that is not the window fill).
-- Each row must show exactly the arrows it needs, each arrow on the screen at the window's edge, and
-- B must give the field back.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/ScrollMultichoiceArrows.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "ScrollMultichoiceArrows")

local REGION_KANTO, REGION_HOENN = 1, 3
local VAR_GLASS_WORKSHOP_STATE, VAR_ASH_GATHER_COUNT, VAR_HAS_ENTERED_BATTLE_FRONTIER = 0x40BE, 0x4048, 0x40D0
local ITEM_SOOT_SACK = 723
local BOB_FRAMES = 40
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2

-- ---------------------------------------------------------------- field helpers
local function listTask()
  for i = 0, S.Task.count - 1 do
    local t = S.gTasks + i * S.Task.stride
    if F.r8(t + S.Task.isActive) ~= 0
      and (F.r32(t + S.Task.func) & ~1) == (S.ScrollableMultichoice_ProcessInput & ~1) then
      return t + S.Task.data
    end
  end
  return nil
end
local function menuUp()
  if listTask() then return true end
  for i = 0, S.Task.count - 1 do
    local t = S.gTasks + i * S.Task.stride
    local fn = F.r32(t + S.Task.func) & ~1
    if F.r8(t + S.Task.isActive) ~= 0 and (fn == (S.Task_HandleYesNoInput & ~1)
      or fn == (S.Task_HandleMultichoiceInput & ~1)) then return true end
  end
  return false
end
local function hasControl()
  return F.ow() and not menuUp() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function runScript(bytes)
  local buf = S.gStringVar4 + 960
  for i, b in ipairs(bytes) do F.w8(buf + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, buf)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
-- ops: {"setvar", id, v} {"additem", item, n}
local function setup(ops)
  local b = {}
  for _, op in ipairs(ops) do
    if op[1] == "setvar" then b[#b + 1] = 0x16; le16(b, op[2]); le16(b, op[3])
    elseif op[1] == "additem" then b[#b + 1] = 0x44; le16(b, op[2]); le16(b, op[3]) end
  end
  b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(20)
end
local function setRegion(r)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, r)
  F.w32(S.gCurrentRegion, r)
end
local function warp(group, num, x, y, tag)
  local b = { 0x39, group, num, 0xFF }
  le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 500 do
    F.idle(2)
    if F.reportCrash(tag) then return false end
    if F.grp() == group and F.mapn() == num and hasControl() then break end
  end
  F.idle(60)
  return F.check(tag .. ": arrived", F.grp() == group and F.mapn() == num, where())
end

-- ---------------------------------------------------------------- screen reading
local function s16(v) if v >= 0x8000 then return v - 0x10000 end return v end
-- The task's own window: tMaxItemsOnScreen, tNumItems, tLeft, tTop, tWidth, tHeight (data[0..5]).
local function geometry(d)
  local g = {}
  for i, k in ipairs({ "shown", "count", "left", "top", "width", "height" }) do g[k] = s16(F.r16(d + 2 * (i - 1))) end
  g.x0, g.y0 = g.left * 8, g.top * 8
  g.x1, g.y1 = (g.left + g.width) * 8 - 1, (g.top + g.height) * 8 - 1
  return g
end
-- BG0 text pixels in the window: opaque and not the window fill (palette index 1).
local function decodeBg0(g)
  local cnt = F.r16(0x04000008)
  local charBase = 0x06000000 + ((cnt >> 2) & 3) * 0x4000
  local screenBase = 0x06000000 + ((cnt >> 8) & 0x1F) * 0x800
  local bg = {}
  for y = g.y0, g.y1 do
    bg[y] = {}
    for x = g.x0, g.x1 do
      local e = F.r16(screenBase + ((y // 8) * 32 + (x // 8)) * 2)
      local px, py = x % 8, y % 8
      if (e & 0x400) ~= 0 then px = 7 - px end
      if (e & 0x800) ~= 0 then py = 7 - py end
      local b = F.r8(charBase + (e & 0x3FF) * 32 + py * 4 + (px // 2))
      local c = (px % 2 == 0) and (b & 0xF) or (b >> 4)
      local pal = 0x05000000 + (e >> 12) * 32
      bg[y][x] = c ~= 0 and F.r16(pal + c * 2) ~= F.r16(pal + 2)
    end
  end
  return bg
end
-- The two arrows: priority-0 16x16 sprites at the pair's shared x, each as its opaque screen pixels.
local function arrows(g)
  local ax = (g.width // 2) * 8 + 12 + (g.left - 1) * 8 - 8
  local out = {}
  for i = 0, 127 do
    local base = 0x07000000 + i * 8
    local a0, a1, a2 = F.r16(base), F.r16(base + 2), F.r16(base + 4)
    local x, y = a1 & 0x1FF, a0 & 0xFF
    if x >= 256 then x = x - 512 end
    if y >= 160 then y = y - 256 end
    local square16 = (a0 >> 14) == 0 and (a1 >> 14) == 1
    if (a0 & 0x0300) ~= 0x0200 and square16 and ((a2 >> 10) & 3) == 0 and x == ax then
      local hf, vf, tile = (a1 & 0x1000) ~= 0, (a1 & 0x2000) ~= 0, a2 & 0x3FF
      local pix = {}
      for py = 0, 15 do
        for px = 0, 15 do
          local sx, sy = hf and (15 - px) or px, vf and (15 - py) or py
          local t = tile + (sy // 8) * 2 + (sx // 8)   -- 1D OBJ mapping
          local b = F.r8(0x06010000 + t * 32 + (sy % 8) * 4 + ((sx % 8) // 2))
          if (((sx % 2) == 0) and (b & 0xF) or (b >> 4)) ~= 0 then pix[#pix + 1] = { x + px, y + py } end
        end
      end
      out[#out + 1] = { up = y + 8 < (g.y0 + g.y1) // 2, pixels = pix }
    end
  end
  return out
end
-- The decode must agree with the screen in the window wherever no arrow is drawn: a text pixel
-- differs from the window fill (the window's most common colour) and a fill pixel matches it.
local function decodeMismatches(g, bg)
  local img = client.screenshotImage()
  local covered, hist, fill, best = {}, {}, nil, -1
  for _, spr in ipairs(arrows(g)) do
    for _, p in ipairs(spr.pixels) do covered[p[2] * 256 + p[1]] = true end
  end
  for y = g.y0, g.y1 do
    for x = g.x0, g.x1 do
      local c = img:getPixel(x, y); hist[c] = (hist[c] or 0) + 1
      if hist[c] > best then best = hist[c]; fill = c end
    end
  end
  local bad, text = 0, 0
  for y = g.y0, g.y1 do
    for x = g.x0, g.x1 do
      if not covered[y * 256 + x] then
        local t = bg[y][x]
        if t then text = text + 1 end
        if t == (img:getPixel(x, y) == fill) then bad = bad + 1 end
      end
    end
  end
  return bad, text
end
-- Watch a bob cycle: the most arrow pixels on text in one frame, each arrow's ink rows over the
-- cycle, and the fewest of its pixels on the screen in one frame.
local function watchRow(g, bg)
  local r = { onText = 0, where = "", up = { seen = false, lo = 999, hi = -999, minOn = 999 },
              down = { seen = false, lo = 999, hi = -999, minOn = 999 } }
  for _ = 1, BOB_FRAMES do
    local frameOn = 0
    for _, spr in ipairs(arrows(g)) do
      local a = spr.up and r.up or r.down
      local on = 0
      a.seen = true
      for _, p in ipairs(spr.pixels) do
        a.lo = math.min(a.lo, p[2]); a.hi = math.max(a.hi, p[2])
        if p[2] >= 0 and p[2] < 160 then on = on + 1 end
        if bg[p[2]] and bg[p[2]][p[1]] then
          frameOn = frameOn + 1
          if #r.where < 60 then r.where = r.where .. string.format(" (%d,%d)", p[1], p[2]) end
        end
      end
      a.minOn = math.min(a.minOn, on)
    end
    r.onText = math.max(r.onText, frameOn)
    emu.frameadvance()
  end
  return r
end

-- ---------------------------------------------------------------- one list
local covered = {}
local function playList(tag, open, close)
  open()
  local d
  for _ = 1, 60 do
    d = listTask(); if d then break end
    F.press("A", 2); F.idle(30)
  end
  if not F.check(tag .. ": the list opens", d ~= nil, where()) then F.shot(tag .. "_no_list"); return end
  F.idle(30)
  local g = geometry(d)
  F.L(string.format("  %s: %d of %d rows shown, window x%d..%d y%d..%d", tag, g.shown, g.count, g.x0, g.x1, g.y0, g.y1))
  local hits, decodeOk, arrowsOk, placeOk, wholeOk = {}, true, true, true, true
  for row = 0, g.count - 1 do
    if row > 0 then F.press("Down", 2); F.idle(14) end
    local top = F.r16(S.gScrollableMultichoice_ScrollOffset)
    local bg = decodeBg0(g)
    local bad, text = decodeMismatches(g, bg)
    local r = watchRow(g, bg)
    local wantUp, wantDown = top > 0, top + g.shown < g.count
    F.L(string.format("    row %d (top %d): decode mismatches %d of %d text px; up %s y%d..%d, down %s y%d..%d; on text %d%s",
      row, top, bad, text, r.up.seen and "seen" or "-", r.up.lo, r.up.hi, r.down.seen and "seen" or "-",
      r.down.lo, r.down.hi, r.onText, r.where))
    if bad ~= 0 or text == 0 then decodeOk = false end
    if r.up.seen ~= wantUp or r.down.seen ~= wantDown then arrowsOk = false end
    -- At the window's edge, not moved away from it: the up arrow's lowest ink row within a tile
    -- above the window's first pixel row (4 px into it at most), the down arrow mirrored.
    if r.up.seen and (r.up.hi > g.y0 + 4 or r.up.hi < g.y0 - 8) then placeOk = false end
    if r.down.seen and (r.down.lo < g.y1 - 4 or r.down.lo > g.y1 + 9) then placeOk = false end
    -- On the screen: the arrow has 70 pixels, and at most its 2-pixel tip may leave the screen.
    if (r.up.seen and r.up.minOn < 68) or (r.down.seen and r.down.minOn < 68) then wholeOk = false end
    if r.onText > 0 then
      hits[#hits + 1] = string.format("row %d:%s", row, r.where)
      if #hits == 1 then F.shot(tag .. "_arrow_on_text_row" .. row) end
    end
    if row == 0 then F.shot(tag .. "_first_page") end
  end
  F.shot(tag .. "_last_page")
  F.check(tag .. ": the BG0 decode matches the screen on every row", decodeOk)
  F.check(tag .. ": every row shows exactly the arrows it needs", arrowsOk)
  F.check(tag .. ": the arrows sit at the window's top and bottom edges", placeOk)
  F.check(tag .. ": the arrows stay on the screen in every frame", wholeOk)
  F.check(tag .. ": no scroll arrow covers a pixel of row text on any row, in any frame of its bob",
    #hits == 0, table.concat(hits, "; "))
  if #hits > 0 then covered[#covered + 1] = tag end
  if close then close() else F.press("B", 2) end
  for _ = 1, 60 do if hasControl() then break end; F.press("B", 2); F.idle(20) end
  F.check(tag .. ": the field is back after the list", hasControl(), where())
end
local function talk(group, num, x, y, dir, tag)
  return function()
    warp(group, num, x, y, tag)
    F.press(dir, 2); F.idle(20)
    F.press("A", 2)
  end
end

F.run(function()
  client.speedmode(F.speed)
  if not F.boot(100) then F.finish(); return end
  local o = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(o, (F.r16(o) & ~7) | 3)

  setRegion(REGION_KANTO)
  playList("badges", talk(41, 0, 6, 6, "Up", "Cerulean badge house"))
  playList("silph", talk(35, 58, 0, 3, "Up", "Silph Co. elevator"))

  setRegion(REGION_HOENN)
  playList("tent_rules", talk(6, 0, 4, 6, "Up", "Verdanturf Battle Tent"))
  setup({ { "setvar", VAR_GLASS_WORKSHOP_STATE, 2 }, { "setvar", VAR_ASH_GATHER_COUNT, 9999 },
    { "additem", ITEM_SOOT_SACK, 1 } })
  playList("glass", talk(30, 0, 2, 4, "Up", "Glass Workshop"))
  setup({ { "setvar", VAR_HAS_ENTERED_BATTLE_FRONTIER, 1 } })
  playList("frontier_guide", talk(26, 50, 6, 11, "Right", "Frontier reception gate"))
  playList("decor_clerk", talk(26, 42, 2, 4, "Right", "Exchange Service Corner"))
  playList("vitamin_clerk", talk(26, 42, 9, 7, "Up", "Exchange Service Corner"))
  playList("hold_item_clerk", talk(26, 42, 12, 4, "Left", "Exchange Service Corner"))
  playList("tutor_left", talk(26, 49, 2, 6, "Up", "Lounge 7"))
  playList("tutor_right", talk(26, 49, 6, 6, "Up", "Lounge 7"))

  -- The rating list. B asks "Have you forgotten?", whose YES ends the interview.
  local rate = S.LilycoveCity_PokemonTrainerFanClub_EventScript_RateTrainer
  playList("fan_club_rating", function()
    warp(13, 9, 5, 6, "Lilycove Fan Club")
    runScript({ 0x05, rate & 0xFF, (rate >> 8) & 0xFF, (rate >> 16) & 0xFF, rate >> 24 })
    F.idle(30)
  end, function()
    F.press("B", 2)
    for _ = 1, 40 do
      F.idle(20)
      if F.taskLive(S.Task_HandleYesNoInput) then F.press("Up", 2); F.idle(10); F.press("A", 2); break end
      F.press("A", 2)
    end
  end)

  F.check("no scrolling list's arrows cover its row text", #covered == 0, table.concat(covered, " "))
  F.check("no crash screen", not F.crashScreen())
  F.L(string.format("  frames: %d", emu.framecount()))
  F.finish()
end)
