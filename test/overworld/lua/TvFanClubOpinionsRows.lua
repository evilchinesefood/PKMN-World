-- Every row of Slateport's fan club interview and of the Fan Club Opinions show it records fits the
-- message box, with the widest species, a 12-letter nickname and a 7-letter player name.
--
-- The TV prints its shows in the SwSh message box: 208 pixels, and its down arrow sits at a fixed
-- x = 200 after erasing its 8 columns, so a row that waits on \l or \p from the box's bottom row must
-- end by 200 (pokeemerald draws the arrow after the row's last letter, in a 216-pixel box). The
-- show's {STR_VAR_n} are filled in C (src/tv.c), which ValidateTextWidth.py measures empty.
-- gTVFanClubOpinionsText01, the show for the reporter's first question, said "laid eyes on your
-- {STR_VAR_2}, what was\l" with the lead's species: 207 pixels for Dudunsparce and 202 for Kangaskhan,
-- the two of this game's 429 species past 200. gTVFanClubOpinionsText00, which opens every version of
-- the show, said "say about {STR_VAR_3} the {STR_VAR_2}.\p" with the show's 10-letter copy of the
-- nickname: 206 pixels for Wwwwwwwwww the Dudunsparce.
--
-- Played with the player named Wwwwwww and a Dudunsparce nicknamed Wwwwwwwwwwww (the nickname written
-- into the party, the reporter only asks a nicknamed lead): Mauville City visited (its on-transition sets
-- FLAG_SYS_TV_START); at Slateport's fan club the reporter is talked to, YES, and both Easy Chat answers
-- are picked on the real word screens (the TRAINER group's first word; Start, YES);
-- then the show is watched on the TV in Slateport's house next door. A watched show turns inactive and
-- the reporter asks again, so the loop repeats (at most twelve times) until the show for her first
-- question (fanclubOpinions.questionAsked 0, picked by `random 3`) has aired. Every message is read from
-- gStringVar4 and every row drawn with the ROM's font (glyphtext.lua); its last drawn pixel must be inside
-- 208, or 200 for a row that waits on \l or \p from the bottom row. Setup (name, party, nickname, flags,
-- warps) is by script or RAM; every talk, answer, word pick and TV look is real input.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/TvFanClubOpinionsRows.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "TvFanClubOpinionsRows")
local G = require("glyphtext").new(F, S)

local HUB_GROUP = 100
local CONTEXT_SHUTDOWN = 2
local FLAG_SYS_POKEMON_GET, FLAG_SYS_B_DASH, FLAG_SYS_TV_START = 0x948, 0x9A8, 0x97A
local SPECIES_DUDUNSPARCE, MOVE_THUNDER_SHOCK = 1373, 84
local TVSHOWS, TVSHOW_SIZE, TVSHOW_COUNT = 0x2BCC, 36, 25   -- offsetof(struct SaveBlock1, tvShows)
local TVSHOW_PKMN_FAN_CLUB_OPINIONS = 3
local CHAR_W, CHAR_w, EOS = 0xD1, 0xEB, 0xFF
local BOX, BOX_ARROW = 208, 200
local EASY_CHAT_PHRASE, EC_EMPTY_WORD = 0x3C, 0xFFFF
local FAN_CLUB, FAN_CLUB_X, FAN_CLUB_Y = { 9, 6 }, 10, 5     -- the reporter stands at (11,5)
local HOUSE, TV_X, TV_Y = { 9, 10 }, 2, 2                  -- SlateportCity_House, TV at (2,1)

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
      if f % 16 == 0 then
        if pageShots > 0 then pageShots = pageShots - 1; F.shot(o.tag .. "_page") end
        F.press("A", 2)
      else
        F.idle(1)
      end
    end
  end
  F.shot(o.tag .. "_stuck")
  return false
end
local function said(o) return table.concat(o.said or {}, " | ") end
local function saidHas(o, s) return said(o):find(s, 1, true) ~= nil end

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


local function show(kind)
  for i = 0, TVSHOW_COUNT - 1 do
    local b = F.sb1() + TVSHOWS + i * TVSHOW_SIZE
    if F.r8(b) == kind then return b end
  end
  return nil
end

-- Twelve-letter nickname: ten letters in the box header, the 11th and 12th in substruct 0.
local function mon(i) return S.gParties + i * S.Pokemon.size end
local function order(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end
local function setNickname(i, t)
  local a = mon(i)
  for k = 0, 9 do F.w8(a + 8 + k, t[k + 1] or EOS) end
  local key = F.r32(a) ~ F.r32(a + 4)
  local w = {}
  for k = 0, 11 do w[k] = F.r32(a + 32 + k * 4) ~ key end
  local o = order(F.r32(a))
  w[o[0] + 1] = (w[o[0] + 1] & ~(0xFF << 21)) | ((t[11] or EOS) << 21)
  w[o[0] + 2] = (w[o[0] + 2] & ~(0xFF << 22)) | ((t[12] or EOS) << 22)
  local sum = 0
  for k = 0, 11 do
    F.w32(a + 32 + k * 4, w[k] ~ key)
    sum = sum + (w[k] & 0xFFFF) + (w[k] >> 16)
  end
  F.w16(a + 28, sum & 0xFFFF)
end

local function tap(k, n) F.press(k, 2); F.idle(n or 40) end
local function easyChat() return F.cb2() == (S.CB2_EasyChatScreen & ~1) and F.r32(S.sEasyChatScreen) ~= 0 end
-- One answer on the real word screen: A on the slot opens the group list, Right to TRAINER (the
-- POKeMON group lists only species the Pokedex has seen), A, A on the first word; Start, YES.
local picks = 0
local function pickWord(tag)
  return function()
    for _ = 1, 300 do F.idle(1); if easyChat() then break end end
    F.idle(180)
    tap("A", 60); tap("Right", 40); tap("A", 90); tap("A", 90)
    local w = easyChat() and F.r16(F.r32(S.sEasyChatScreen) + EASY_CHAT_PHRASE) or EC_EMPTY_WORD
    if w ~= EC_EMPTY_WORD then picks = picks + 1 end
    F.L(string.format("  %s: picked word %04X", tag, w))
    F.shot(tag .. "_phrase")
    tap("Start", 60); tap("A", 60)
    for i = 1, 600 do
      F.idle(1)
      if not easyChat() then break end
      if i % 120 == 0 then F.press("A", 2) end
    end
    for _ = 1, 600 do F.idle(1); if F.ow() then break end end
    F.idle(30)
  end
end

-- Every message a script shows while A, the answers and the screens drive it, as rows.
local measured, over, nRows, pageShots = {}, {}, 0, 0
local function measure(tag)
  local rs = rows(S.gStringVar4)
  if not rs then F.check(tag .. ": message has no control codes", false); return end
  for _, r in ipairs(rs) do
    local t, px = decode(r.codes), ink(r.codes)
    local limit = (r.bottom and (r.brk == 0xFA or r.brk == 0xFB)) and BOX_ARROW or BOX
    nRows = nRows + 1
    F.L(string.format("  %s %3d/%d %s", tag, px, limit, t))
    measured[#measured + 1] = t
    if px > limit then over[#over + 1] = string.format("%dpx past %d: %s", px, limit, t); pageShots = 14 end
  end
end
local function drive(o)
  local answers, used, calm, last = o.answers or {}, 0, 0, nil
  F.w8(S.gStringVar4, EOS)
  for f = 1, o.budget or 9000 do
    local s = text()
    if s ~= last and #s > 0 then last = s; F.idle(8); measure(o.tag) end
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
      if f % 16 == 0 then
        if pageShots > 0 then pageShots = pageShots - 1; F.shot(o.tag .. "_page") end
        F.press("A", 2)
      else
        F.idle(1)
      end
    end
  end
  F.shot(o.tag .. "_stuck")
  return false
end
local function said(prefix)
  for _, t in ipairs(measured) do if t:find(prefix, 1, true) then return true end end
  return false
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
  createMon(0, SPECIES_DUDUNSPARCE, 50, MOVE_THUNDER_SHOCK)
  local nick = { CHAR_W }
  for _ = 2, 12 do nick[#nick + 1] = CHAR_w end
  setNickname(0, nick)
  if not F.check("setup: a Dudunsparce nicknamed Wwwwwwwwwwww leads", F.r8(S.gPartiesCount) == 1) then F.finish(); return end
  if not warpXY(0, 2, 22, 6, "mauville") then F.check("warp to Mauville City", false); F.finish(); return end
  F.check("Mauville City's arrival starts the TV", flag(FLAG_SYS_TV_START))

  local asked, firstAired = {}, false
  for k = 1, 12 do
    if not warpXY(FAN_CLUB[1], FAN_CLUB[2], FAN_CLUB_X, FAN_CLUB_Y, "fanclub" .. k) then break end
    F.face("Right"); F.idle(10)
    F.press("A", 2)
    local ok = drive({ tag = "interview" .. k, answers = { "yes" }, screens = { pickWord("q" .. k .. "a"), pickWord("q" .. k .. "b") } })
    local b = show(TVSHOW_PKMN_FAN_CLUB_OPINIONS)
    local q = b and (F.r8(b + 4) >> 4)
    F.L(string.format("  interview %d: back=%s show=%s active=%s question=%s", k, tostring(ok), tostring(b ~= nil),
      tostring(b and F.r8(b + 1)), tostring(q)))
    if not (ok and b and F.r8(b + 1) == 1) then F.check("interview " .. k .. " records the show", false); break end
    asked[q] = true
    if not warpXY(HOUSE[1], HOUSE[2], TV_X, TV_Y, "tv" .. k) then F.check("warp to the Slateport house TV", false); break end
    F.face("Up"); F.idle(10)
    F.press("A", 2)
    F.check("show " .. k .. " airs and control returns", drive({ tag = "show" .. k }))
    F.shot("show" .. k .. "_after")
    -- The warp can move SaveBlock1. Look up the show again at its current address.
    local watched = show(TVSHOW_PKMN_FAN_CLUB_OPINIONS)
    F.check("show " .. k .. " is off the air after it is watched", watched and F.r8(watched + 1) == 0)
    if q == 0 then firstAired = true; break end
  end
  F.check("the reporter's two answers were picked on the word screen", picks >= 2, "picks " .. picks)
  F.check("the show for the first question aired", firstAired)
  F.check("the show named the species (\"laid eyes on your Dudunsparce\")", said("laid eyes on your Dudunsparce"))
  F.check("every row of the interviews and shows fits the box (" .. nRows .. " rows)", #over == 0, table.concat(over, " | "))
  F.check("no crash screen", not F.crashScreen())
  F.L("frames used: " .. emu.framecount())
  F.finish()
end)
