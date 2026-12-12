-- Each region's Hall of Fame shows a 12-letter nickname in full.
--
-- The party is five level 100 Pokemon with 12-letter nicknames and an Egg, the player's name is seven
-- letters and the play time 999:59. Each region's Hall of Fame room is reached by a warp and the
-- induction is played to the title screen with A; the file is then continued and the next region's
-- room played the same way. While each member's page is up, the info window's pixels
-- (gWindows[0].tileData) are compared with "Squawkabilly" (the first member's nickname, 66 px wide,
-- so every region keeps FONT_NORMAL) drawn right-aligned at x 128, as both Hall of Fame screens place
-- it; the four columns left of it must be blank. Oracle: Kanto's screen (src/hall_of_fame_frlg.c)
-- copied only the first 10 letters of the nickname, FRLG's old name length, so it showed
-- "Squawkabil" where Hoenn and Johto show the whole name (#1277).
--
-- The Egg's page must name it "Egg", as the party menu does (#1292, the owner's choice B): the
-- screen's lower half is searched for the name drawn from the ROM's font, and "EGG" must never be
-- found there.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "HofLongNickname")
local G = require("glyphtext").new(F, S)

local MON = S.Pokemon.size
local VAR_JOHTO_LEAGUE_STATE = 0xA0BB
local SCRIPT_BUF = S.gStringVar4 + 960
local NICKNAMES = { "Squawkabilly", "MMMMMMMMMMMM", "Crabominable", "Fletchinderr", "WWWWWWWWWWWW" }
local NAME_RIGHT, NAME_Y, BLANK_LEFT = 128, 1, 4
-- The member's info window's first line, centred, in both Hall of Fame screens. A paces the pages, so
-- an Egg's page can be up for only a few frames: the band is searched every 6.
local INFO_BAND = { x0 = 40, y0 = 112, x1 = 200, y1 = 152 }

local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
end
local function setVar(id, v) local b = { 0x16 }; le16(b, id); le16(b, v); b[#b + 1] = 0x02; runScript(b); F.idle(20) end
local function createMon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, 0)
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
end
local function giveEgg(species) local b = { 0x7A }; le16(b, species); b[#b + 1] = 0x02; runScript(b); F.idle(20) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == 2
end
local function warpScript(g, n, x, y)
  local b = { 0x39, g, n, 0xFF }
  le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 400 do
    F.idle(4)
    if F.grp() == g and F.mapn() == n and F.ow() then return true end
  end
  return false
end

-- A party Pokemon's nickname: ten letters in the box header, the 11th and 12th in substruct 0.
local function slot(i) return S.gParties + i * MON end
local function words(a)
  local key = F.r32(a) ~ F.r32(a + 4)
  local w, o = {}, {}
  for i = 0, 11 do w[i] = F.r32(a + 32 + i * 4) ~ key end
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + F.r32(a) % 24) * 3 end
  return w, o
end
local function writeAll(a, w)
  local key = F.r32(a) ~ F.r32(a + 4)
  local sum = 0
  for i = 0, 11 do
    F.w32(a + 32 + i * 4, w[i] ~ key)
    sum = sum + (w[i] & 0xFFFF) + (w[i] >> 16)
  end
  F.w16(a + 28, sum & 0xFFFF)
end
local function encode(str)
  local t = {}
  for k = 1, #str do
    local b = str:byte(k)
    t[k] = (b >= 65 and b <= 90) and (0xBB + b - 65) or (0xD5 + b - 97)
  end
  return t
end
local function setNickname(i, name)
  local a = slot(i)
  local t = encode(name)
  for k = 0, 9 do F.w8(a + 8 + k, t[k + 1] or 0xFF) end
  local w, o = words(a)
  w[o[0] + 1] = (w[o[0] + 1] & ~(0xFF << 21)) | ((t[11] or 0xFF) << 21)
  w[o[0] + 2] = (w[o[0] + 2] & ~(0xFF << 22)) | ((t[12] or 0xFF) << 22)
  writeAll(a, w)
end

-- Number of pixels of the info window that differ from the nickname drawn right-aligned at x 128.
local EXPECT_W = G.width("normal", NICKNAMES[1])
local EXPECT = G.render(EXPECT_W + BLANK_LEFT, 15, { { font = "normal", x = BLANK_LEFT, y = 0, text = NICKNAMES[1] } })
local function windowDiff()
  local tiles = F.r32(S.gWindows + 8)
  local width = F.r8(S.gWindows + 3)
  if tiles < 0x02000000 or width == 0 then return nil end
  local x0, bad = NAME_RIGHT - EXPECT_W - BLANK_LEFT, 0
  for y = 0, 14 do
    for x = 0, EXPECT_W + BLANK_LEFT - 1 do
      local px, py = x0 + x, NAME_Y + y
      local b = F.r8(tiles + ((py // 8) * width + px // 8) * 32 + (py % 8) * 4 + (px % 8) // 2)
      local v = (px % 2 == 0) and (b & 0xF) or (b >> 4)
      if v ~= EXPECT[y * (EXPECT_W + BLANK_LEFT) + x] then bad = bad + 1 end
    end
  end
  return bad
end

-- Where `text` is drawn in FONT_NORMAL in the info band, with a blank column each side, or nil. The
-- band's background is striped, so only the ink and the shadow are matched by colour.
local function inInfoBand(img, text)
  local w, h = G.width("normal", text) + 2, G.height("normal")
  return G.find(img, INFO_BAND.x0, INFO_BAND.y0, INFO_BAND.x1 - w, INFO_BAND.y1 - h, w, h,
    { { font = "normal", x = 1, y = 0, text = text } }, true)
end

local HOF_CB2 = {}
for _, k in ipairs({ "CB2_DoHallOfFameScreen", "CB2_HallOfFame", "CB2_HofIdle" }) do
  if S[k] then HOF_CB2[S[k] & ~1] = true end
end
local STOP = {}
for _, k in ipairs({ "CB2_Intro", "CB2_InitTitleScreen", "CB2_InitMainMenu", "CB2_MainMenu", "MainCB2_Intro",
  "MainCB2_WorldTitleScreen", "CB2_InitCopyrightScreenAfterBootup" }) do
  if S[k] then STOP[S[k] & ~1] = k end
end

local function region(tag, room, setup)
  F.L("== " .. tag)
  if setup then setup() end
  if not F.check(tag .. ": reached the Hall of Fame room", warpScript(room[1], room[2], room[3], room[4])) then return end
  local best, stopAt, shot = nil, nil, false
  local egg, capsEgg = false, false
  for i = 1, 20000 do
    if F.reportCrash(tag) then break end
    local cb = F.cb2()
    if STOP[cb] then stopAt = STOP[cb]; break end
    if HOF_CB2[cb] and i % 8 == 0 then
      local d = windowDiff()
      if d and (best == nil or d < best) then best = d end
      if d == 0 and not shot then shot = true; F.shot(tag .. "_nickname") end
    end
    if HOF_CB2[cb] and i % 6 == 0 then
      local img = client.screenshotImage()
      if not egg and inInfoBand(img, "Egg") then egg = true; F.shot(tag .. "_egg") end
      if not capsEgg and inInfoBand(img, "EGG") then capsEgg = true; F.shot(tag .. "_egg_caps") end
    end
    if i % 60 == 0 then F.press("A", 2) else F.idle(1) end
  end
  F.L(string.format("  %s: closest page differs from \"%s\" in %s pixels", tag, NICKNAMES[1], tostring(best)))
  F.check(tag .. ": the page shows the 12-letter nickname in full", best == 0, string.format("%s pixels differ", tostring(best)))
  F.check(tag .. ": the Egg's page names it Egg", egg)
  F.check(tag .. ": no page names it EGG", not capsEgg)
  F.check(tag .. ": the induction ends at the title", stopAt ~= nil)
  F.idle(30)
  if not F.check(tag .. ": the file continues", F.boot(nil, true)) then return end
  for _ = 1, 400 do
    if hasControl() then break end
    F.press("B", 2); F.idle(10)
  end
end

F.run(function()
  if not F.boot(100) then F.finish(); return end
  for i, sp in ipairs({ 131, 6, 9, 3, 25 }) do createMon(sp, 100); setNickname(i - 1, NICKNAMES[i]) end
  giveEgg(175)
  F.check("party of five and an Egg", F.r8(S.gPartiesCount) == 6, tostring(F.r8(S.gPartiesCount)))
  local sb2, name = F.sb2(), encode("WWWWWWW")
  for k = 0, 6 do F.w8(sb2 + k, name[k + 1]) end
  F.w8(sb2 + 7, 0xFF)
  F.w16(sb2 + 0x0E, 999); F.w8(sb2 + 0x10, 59); F.w8(sb2 + 0x11, 0)
  region("kanto", { 35, 80, 5, 12 })
  region("hoenn", { 16, 11, 7, 16 })
  region("johto", { 99, 10, 5, 12 }, function() setVar(VAR_JOHTO_LEAGUE_STATE, 6) end)
  F.finish()
end)
