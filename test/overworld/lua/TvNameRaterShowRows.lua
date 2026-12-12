-- Every row of the Name Rater show fits the message box, with a seven-letter player name and the
-- show's ten-letter copy of the nickname.
--
-- The TV prints its shows in the SwSh message box: 208 pixels, and a row that waits on \l or \p from
-- the box's bottom row loses whatever it drew past 200 pixels while the corner arrow is up
-- (TextPrinterDrawDownArrow). The show's {STR_VAR_n} are filled in C (src/tv.c), which
-- ValidateTextWidth.py measures empty. gTVNameRaterText09, one of the three readings the show picks
-- at random when it is recorded, said "letter \"{STR_VAR_2},\" which gives it a solid sense\l" with
-- the nickname's first letter in the quotes: 203 pixels for any capital, so the arrow, drawn at a
-- fixed x = 200 after erasing its 8 columns, covered the last "e" of "sense" and the scroll kept it cut.
-- pokeemerald draws the arrow right after the row's last letter, in a 216-pixel box.
--
-- Played with the player named Wwwwwww and a Pikachu: Mauville City visited (its on-transition sets
-- FLAG_SYS_TV_START), the Pikachu renamed at Slateport's Name Rater through the party chooser and the
-- naming keyboard (Wwwwwwwwwwww, then Wwwwwwwwwww, and so on) until the recorded show's reading is the
-- first one (nameRaterShow.random 0, at most sixteen renames), then the show watched on the TV in the
-- Slateport house next door. Every message is read from gStringVar4; every row is drawn with the
-- ROM's font (glyphtext.lua) and its last drawn pixel must be inside 208, or inside 200 for a row that
-- waits on \l or \p from the bottom row. The show's copy of the nickname is logged (ten letters).
-- Setup (player name, party, flags, warps) is by script or RAM; every talk, answer, picker choice, key
-- press and TV look is real input.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/TvNameRaterShowRows.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "TvNameRaterShowRows")
local G = require("glyphtext").new(F, S)

local HUB_GROUP = 100
local CONTEXT_SHUTDOWN = 2
local FLAG_SYS_POKEMON_GET, FLAG_SYS_B_DASH, FLAG_SYS_TV_START = 0x948, 0x9A8, 0x97A
local SPECIES_PIKACHU, MOVE_THUNDER_SHOCK = 25, 84
local TVSHOWS, TVSHOW_SIZE, TVSHOW_COUNT = 0x2BCC, 36, 25   -- offsetof(struct SaveBlock1, tvShows)
local TVSHOW_NAME_RATER_SHOW = 5
local NAME_RATER_RANDOM = 0x1A                               -- nameRaterShow.random
local CHAR_W, CHAR_w, EOS = 0xD1, 0xEB, 0xFF
local BOX, BOX_ARROW = 208, 200

local function flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  if on == nil then return (F.r8(a) & m) ~= 0 end
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function findTask(fn)
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (fn & ~1) then return a end
  end
  return nil
end
local function scriptLive()
  local p = F.r32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr)
  return F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN and p >= 0x08000000 and p < 0x0A000000
end
local function fieldFree() return F.ow() and not scriptLive() and F.r8(S.sLockFieldControls) == 0 end
local function yesNoUp() return findTask(S.Task_HandleYesNoInput) ~= nil end

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes, frames)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  for _ = 1, 300 do F.idle(2); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then break end end
  F.idle(frames or 6)
end
-- createmon 0, slot, species, level, the player's own Pokemon with one move.
local function createMon(slotId, species, level, move)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = slotId
  le16(b, species); le16(b, level)
  le32(b, (1 << 4) | (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, 0)
  le16(b, move); le16(b, 0); le16(b, 0); le16(b, 0)
  b[#b + 1] = 0x02
  runScript(b)
end
-- warp G N 0xFF x y; waitstate
local function warpXY(g, m, x, y, tag)
  for _ = 1, 3 do
    runScript({ 0x39, g, m, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 }, 2)
    for _ = 1, 600 do
      F.idle(2)
      local px, py = F.pos()
      if F.ow() and F.grp() == g and F.mapn() == m and px == x and py == y and fieldFree() then F.idle(30); return true end
    end
  end
  F.shot(tag .. "_warpfail")
  return false
end
local function showOnAir(kind)
  for i = 0, TVSHOW_COUNT - 1 do
    local b = F.sb1() + TVSHOWS + i * TVSHOW_SIZE
    if F.r8(b) == kind and F.r8(b + 1) == 1 then return b end
  end
  return nil
end

-- gStringVar4 as text ("/" a new row, "/p " a new box).
local CH = {}
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
CH[0x00] = " "; CH[0xAB] = "!"; CH[0xAC] = "?"; CH[0xAD] = "."; CH[0xAE] = "-"; CH[0xB0] = "..."
CH[0xB4] = "'"; CH[0xB8] = ","; CH[0x1B] = "e"; CH[0xB1] = "\""; CH[0xB2] = "\""
CH[0xFE] = "/"; CH[0xFA] = "/"; CH[0xFB] = "/p "
local function text()
  local s = {}
  for i = 0, 400 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    s[#s + 1] = CH[c] or string.format("<%02X>", c)
  end
  return table.concat(s)
end

-- Talk through a script: the messages it shows, YES or NO at each Yes/No, `screens` run in turn
-- when the field gives way to a menu.
local function converse(o)
  local answers = o.answers or {}
  local used, calm, last = 0, 0, nil
  o.said = {}
  F.w8(S.gStringVar4, EOS)
  for f = 1, o.budget or 6000 do
    local s = text()
    if s ~= last then last = s; if #s > 0 then o.said[#o.said + 1] = s end end
    if F.reportCrash(o.tag) then return false end
    if not F.ow() and o.screens and o.screens[1] then
      table.remove(o.screens, 1)()
      calm = 0
    elseif yesNoUp() then
      F.idle(10)
      used = used + 1
      if answers[used] == "yes" then
        for _ = 1, 4 do if F.mcur() == 0 then break end F.press("Up", 2); F.idle(8) end
        F.press("A", 2)
      else
        F.press("B", 2)
      end
      for _ = 1, 120 do F.idle(1); if not yesNoUp() then break end end
      F.idle(20)
      calm = 0
    elseif fieldFree() then
      calm = calm + 1
      if calm >= 30 then return true end
      F.idle(1)
    else
      calm = 0
      if f % 16 == 0 then F.press("A", 2) else F.idle(1) end
    end
  end
  F.shot(o.tag .. "_stuck")
  return false
end
local function said(o) return table.concat(o.said or {}, " | ") end
local function saidHas(o, s) return said(o):find(s, 1, true) ~= nil end

local function waitScreen(tag)
  for _ = 1, 240 do F.idle(1); if not F.ow() then break end end
  F.idle(150)
  F.shot(tag)
end
local function backToField()
  for _ = 1, 900 do F.idle(2); if F.ow() then break end end
  F.idle(30)
end
local function pickLead(tag)
  return function()
    waitScreen(tag .. "_picker")
    F.press("A", 2); F.idle(50)
    F.press("A", 2)
    backToField()
  end
end
-- The naming screen opens empty for a nickname. W is row 4, column 4 of the upper-case page; after
-- it the keyboard turns lower case, so n A presses type W and n - 1 w.
local function nameW(tag, n)
  return function()
    waitScreen(tag .. "_naming")
    local keys = {}
    for _ = 1, 14 do keys[#keys + 1] = "B" end
    for _ = 1, 3 do keys[#keys + 1] = "Down" end
    for _ = 1, 3 do keys[#keys + 1] = "Right" end
    for _ = 1, n do keys[#keys + 1] = "A" end
    for _, k in ipairs(keys) do F.press(k, 2); F.idle(40) end
    F.idle(30)
    F.shot(tag .. "_typed")
    F.press("Start", 2); F.idle(40)
    F.press("A", 2)
    backToField()
  end
end


-- A message's rows: codes, the break that ends the row, and whether it is the box's bottom row.
local function rows(base)
  local out, cur, bottom = {}, {}, false
  for i = 0, 400 do
    local c = F.r8(base + i)
    if c == EOS or c == 0xFE or c == 0xFA or c == 0xFB then
      out[#out + 1] = { codes = cur, brk = c, bottom = bottom }
      if c == EOS then break end
      cur = {}
      bottom = (c ~= 0xFB)
    elseif c == 0xFC then
      return nil
    else
      cur[#cur + 1] = c
    end
  end
  return out
end
-- The last drawn pixel of a row, plus one.
local function ink(codes)
  local w = G.width("normal", codes)
  local buf = G.render(w, 16, { { font = "normal", x = 0, y = 0, codes = codes } })
  for x = w - 1, 0, -1 do
    for y = 0, 15 do if buf[y * w + x] ~= 0 then return x + 1 end end
  end
  return 0
end
local function decode(codes)
  local s = {}
  for _, c in ipairs(codes) do s[#s + 1] = CH[c] or string.format("<%02X>", c) end
  return table.concat(s)
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.finish(); return end
  flag(FLAG_SYS_POKEMON_GET, true)
  flag(FLAG_SYS_B_DASH, true)
  local opt = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(opt, (F.r16(opt) & ~7) | 3)
  local name = { CHAR_W, CHAR_w, CHAR_w, CHAR_w, CHAR_w, CHAR_w, CHAR_w, EOS }
  for i, c in ipairs(name) do F.w8(F.sb2() + S.SaveBlock2.playerName + i - 1, c) end
  for i = 0, 5 do for o = 0, S.Pokemon.size - 4, 4 do F.w32(S.gParties + i * S.Pokemon.size + o, 0) end end
  F.w8(S.gPartiesCount, 0)
  createMon(0, SPECIES_PIKACHU, 10, MOVE_THUNDER_SHOCK)
  if not F.check("setup: a Pikachu leads", F.r8(S.gPartiesCount) == 1) then F.finish(); return end
  if not warpXY(0, 2, 22, 6, "mauville") then F.check("warp to Mauville City", false); F.finish(); return end
  F.check("Mauville City's arrival starts the TV", flag(FLAG_SYS_TV_START))

  local show, reading
  for k = 1, 16 do
    if not warpXY(9, 5, 7, 6, "rater" .. k) then break end
    F.face("Up"); F.idle(10)
    local n = (k % 2 == 1) and 12 or 11
    local o = { tag = "rater" .. k, answers = { "yes", "yes" }, screens = { pickLead("rater" .. k), nameW("rater" .. k, n) } }
    F.press("A", 2)
    local back = converse(o)
    show = showOnAir(TVSHOW_NAME_RATER_SHOW)
    reading = show and F.r8(show + NAME_RATER_RANDOM)
    F.L(string.format("  rename %d (%d letters): back=%s show=%s reading=%s", k, n, tostring(back), tostring(show ~= nil), tostring(reading)))
    if not (back and saidHas(o, "shall be known as")) then F.check("rename " .. k .. " by the Name Rater", false, said(o)); break end
    if not show or reading == 0 then break end
    -- TryReplaceOldTVShowOfKind keeps the current reading until someone watches it.
    if not warpXY(9, 10, 2, 2, "watch" .. k) then break end
    F.face("Up"); F.idle(10)
    F.press("A", 2)
    if not F.check("watch reading before the next rename", converse({ tag = "watch" .. k })
        and not showOnAir(TVSHOW_NAME_RATER_SHOW)) then break end
  end
  if not F.check("the Name Rater show is on the air with the first reading", show ~= nil and reading == 0, tostring(reading)) then
    F.finish(); return
  end

  if not warpXY(9, 10, 2, 2, "tv") then F.check("warp to the Slateport house TV", false); F.finish(); return end
  F.face("Up"); F.idle(10)
  F.w8(S.gStringVar4, EOS)
  F.press("A", 2)
  local msgs, last, calm, pages = {}, nil, 0, 0
  for f = 1, 9000 do
    local s = text()
    if s ~= last and #s > 0 then
      last = s
      F.idle(8)
      msgs[#msgs + 1] = rows(S.gStringVar4)
      F.shot("msg" .. #msgs)
    end
    if F.reportCrash("tv") then break end
    if fieldFree() then calm = calm + 1; if calm >= 30 then break end else calm = 0 end
    if calm == 0 and f % 16 == 0 then
      if s:find("is rooted by", 1, true) and pages < 4 then pages = pages + 1; F.shot("reading_page" .. pages) end
      F.press("A", 2)
    else
      F.idle(1)
    end
  end
  F.check("control returns after the show", fieldFree())

  local worst, n, saw09, nick = nil, 0, false, nil
  for m, rs in ipairs(msgs) do
    if not rs then F.check("message " .. m .. " has no control codes", false) else
      for _, r in ipairs(rs) do
        local t, px = decode(r.codes), ink(r.codes)
        local limit = (r.bottom and (r.brk == 0xFA or r.brk == 0xFB)) and BOX_ARROW or BOX
        n = n + 1
        F.L(string.format("  msg %d %3d/%d %s", m, px, limit, t))
        if px > limit and (not worst or px - limit > worst.over) then worst = { over = px - limit, t = t, px = px, limit = limit } end
        if t:find("is rooted by", 1, true) then saw09 = true end
        nick = nick or t:match("nickname (W%a+) ")
      end
    end
  end
  F.check("the show printed the first reading (\"rooted by\")", saw09)
  F.check("every row of the show fits the box (" .. n .. " rows)", worst == nil,
    worst and string.format("%dpx past %d: %s", worst.px, worst.limit, worst.t))
  F.L("  the show names the nickname " .. tostring(nick) .. " (" .. (nick and #nick or 0) .. " letters)")
  F.check("no crash screen", not F.crashScreen())
  F.L("frames used: " .. emu.framecount())
  F.finish()
end)
