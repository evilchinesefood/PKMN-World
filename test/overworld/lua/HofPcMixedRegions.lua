-- The Hall of Fame PC viewer in Johto and Kanto, paging records from all three regions.
--
-- HofEggRecord and HofSharedCap open the viewer at the Viridian PC (Kanto, hall_of_fame_frlg.c) and
-- the Oldale PC (Hoenn, hall_of_fame.c). A Johto Center PC takes the Emerald viewer's branch of
-- AccessHallOfFamePC (src/hof_pc.c), which no suite opened. Three real inductions make the records,
-- each with a different team so a page showing the wrong record is caught: Hoenn inducts Mewtwo and
-- Pidgey (two members, the half-team layout), Johto adds a Togepi Egg (three), Kanto adds three more
-- (six, the full-team layout). Then HALL OF FAME is opened at the Cherrygrove PC and the Viridian PC
-- with real input and every page is walked: each record must show its own member count, Down must
-- stop on the last member and Up on the first, A must step to the next older record and, on the
-- oldest, leave the viewer for the PC menu, and B on a middle record must leave it too. The field
-- must come back with control and the party intact.
--
-- Every record's page must show its number left-aligned in the top bar, "HALL OF FAME No. 3", in
-- the Emerald viewer as in FireRed's (#1278, the owner's choice B): the bar's text is compared with
-- the string drawn from the ROM's font. After the first two passes the induction count is set to 100,
-- and a second Cherrygrove pass and a pass at the Oldale PC (the Emerald viewer's Hoenn branch) page
-- records 100, 99 and 98, so one, two and three digit numbers are all read.
--
-- The Egg, third in the Johto and Kanto records, must be named "Egg" on its page, as the party menu
-- names it (#1292, the owner's choice B): the screen's lower half is searched for the name drawn
-- from the ROM's font, and "EGG" must not be found there.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/HofPcMixedRegions.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "HofPcMixedRegions")
local G = require("glyphtext").new(F, S)

local SPECIES_PIDGEY, SPECIES_MEWTWO, SPECIES_TOGEPI = 16, 150, 175
local SPECIES_RATTATA, SPECIES_ZUBAT, SPECIES_GEODUDE = 19, 41, 74
local MON = S.Pokemon.size
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local VAR_JOHTO_LEAGUE_STATE = 0xA080 + 0x3B
local HOF_MON_SIZE, HOF_TEAM_SIZE = 24, 24 * 6
local TASK_SIZE, TASK_ACTIVE, TASK_DATA = 40, 4, 8
local NUM_TASKS = 16

local KANTO_HOF = { 35, 80, 5, 12 }
local HOENN_HOF = { 16, 11, 7, 16 }
local JOHTO_HOF = { 99, 10, 5, 12 }
local VIRIDIAN_PC = { 39, 4, 11, 2 }
local CHERRYGROVE_PC = { 77, 0, 11, 2 }
local OLDALE_PC = { 2, 2, 10, 2 }
local GAME_STAT_ENTERED_HOF = 10
-- The top bar (HofPCTopBar_PrintPair): a 240 x 16 window at the screen's top left, the label at x 4,
-- y 1. The box compared runs 4 px past the label: the first member's picture reaches into the bar
-- from x 114 on the six-member page.
local BAR_X, BAR_Y, BAR_H, LABEL_X, LABEL_Y, BAR_SLACK = 0, 0, 16, 4, 1, 4
-- The member's info window, in the screen's lower half in both viewers; the Egg is member 2.
local INFO_BAND = { x0 = 0, y0 = 96, x1 = 239, y1 = 159 }
local EGG_MEMBER = 2

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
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

local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function settle()
  for _ = 1, 400 do if hasControl() then return true end F.press("B", 2); F.idle(10) end
  return hasControl()
end

local function warpScript(p)
  local b = { 0x39, p[1], p[2], 0xFF }
  le16(b, p[3]); le16(b, p[4]); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 400 do
    F.idle(4)
    if F.reportCrash("warp") then return false end
    if F.grp() == p[1] and F.mapn() == p[2] and F.ow() then return true end
  end
  return false
end

local function slot(i) return S.gParties + i * MON end
local function isEgg(i) return (F.r8(slot(i) + 19) & 0x04) ~= 0 end
local function partyState()
  local t = {}
  for i = 0, F.r8(S.gPartiesCount) - 1 do
    t[#t + 1] = string.format("%08X/%d/%s", F.r32(slot(i)), F.r8(slot(i) + S.Pokemon.level), isEgg(i) and "egg" or "mon")
  end
  return table.concat(t, ",")
end

local STOP = {}
for _, k in ipairs({ "CB2_Intro", "CB2_InitTitleScreen", "CB2_WorldTitleScreen", "CB2_InitMainMenu", "CB2_MainMenu" }) do
  if S[k] then STOP[S[k] & ~1] = k end
end

-- The room's own script inducts the party; A paces the scene until the game soft resets to the title.
local function induct(tag, room, want)
  F.L("== induct " .. tag .. " ==")
  if not warpScript(room) then F.check(tag .. ": reached the Hall of Fame", false); return false end
  local stopAt, crashed = nil, false
  for i = 1, 30000 do
    if i % 10 == 0 and F.reportCrash(tag) then crashed = true; break end
    local cb = F.cb2()
    if STOP[cb] then stopAt = STOP[cb]; break end
    if i % 12 == 0 then F.press("A", 2) else F.idle(1) end
  end
  F.check(tag .. ": no crash during the induction", not crashed)
  if not F.check(tag .. ": the induction ended in the soft reset", stopAt ~= nil,
      string.format("cb2=%08X grp=%d map=%d", F.cb2(), F.grp(), F.mapn())) then
    F.shot(tag .. "_stuck"); return false
  end
  F.idle(30)
  if not F.check(tag .. ": Continue", F.boot(nil, true)) then return false end
  F.check(tag .. ": control after Continue", settle())
  instantText()
  F.check(tag .. ": party kept", partyState() == want, partyState())
  return true
end

-- Either viewer's input task: data[0] team, data[1] page number (up to 999), data[2] member, data[4]
-- members.
local function anyViewerTask()
  for i = 0, NUM_TASKS - 1 do
    local t = S.gTasks + i * TASK_SIZE
    if F.r8(t + TASK_ACTIVE) ~= 0 and F.r16(t + TASK_DATA + 2) >= 1 and F.r16(t + TASK_DATA + 2) <= 999
       and F.r16(t + TASK_DATA + 8) >= 1 and F.r16(t + TASK_DATA + 8) <= 6 and not F.ow() then
      return t
    end
  end
  return nil
end
local function tdata(t, i) return F.rs16(t + TASK_DATA + 2 * i) end

local function hofCount() return F.r32(F.sb1() + S.SaveBlock1.gameStats + GAME_STAT_ENTERED_HOF * 4) ~ F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function setHofCount(n)
  F.w32(F.sb1() + S.SaveBlock1.gameStats + GAME_STAT_ENTERED_HOF * 4, n ~ F.r32(F.sb2() + S.SaveBlock2.encryptionKey))
end
-- The bar must read exactly "HALL OF FAME No. <number>" from x 4, with nothing after it.
local function barShows(number)
  local label = "HALL OF FAME No. " .. number
  local w = LABEL_X + G.width("normal", label) + BAR_SLACK
  return G.matches(client.screenshotImage(), BAR_X, BAR_Y, w, BAR_H, { { font = "normal", x = LABEL_X, y = LABEL_Y, text = label } })
end

-- Where `text` is drawn in FONT_NORMAL in the info band, with a blank column each side, or nil. The
-- band's background is striped, so only the ink and the shadow are matched by colour.
local function inInfoBand(img, text)
  local w, h = G.width("normal", text) + 2, G.height("normal")
  return G.find(img, INFO_BAND.x0, INFO_BAND.y0, INFO_BAND.x1 - w, INFO_BAND.y1 - h, w, h,
    { { font = "normal", x = 1, y = 0, text = text } }, true)
end

local function records()
  local buf = F.r32(S.gHoFSaveBuffer)
  local out = {}
  if buf < 0x02000000 or buf >= 0x02040000 then return out end
  for t = 0, 3 do
    local team = {}
    for m = 0, 5 do
      local a = buf + t * HOF_TEAM_SIZE + m * HOF_MON_SIZE
      local sp = F.r16(a + 8) >> 1
      if sp ~= 0 then team[#team + 1] = { species = sp, lvl = F.r8(a + 10) } end
    end
    if #team == 0 then break end
    out[#out + 1] = team
  end
  return out
end

-- Waits for the viewer's input task to be live and idle on its page.
local function waitInput(tag)
  for _ = 1, 400 do
    F.idle(3)
    if F.reportCrash(tag) then return nil end
    local t = anyViewerTask()
    if t then F.idle(40); return anyViewerTask() end
  end
  return nil
end

local function openViewer(pc, tag)
  if not warpScript(pc) then F.check(tag .. ": reached the PC", false); return nil end
  settle(); instantText()
  F.face("Up")
  F.w8(S.sMenu + S.Menu.cursorPos, 0); F.w8(S.sMenu + S.Menu.maxCursorPos, 0)
  F.press("A", 2)
  local live = false
  for _ = 1, 120 do
    F.idle(10)
    if F.r8(S.sMenu + S.Menu.maxCursorPos) == 3 then live = true; break end
    F.press("A", 2)
  end
  if not F.check(tag .. ": PC menu with HALL OF FAME opened", live, string.format("at %d.%d (%d,%d)", F.grp(), F.mapn(), F.pos())) then
    F.shot(tag .. "_no_pc_menu"); settle(); return nil
  end
  F.idle(20)
  for _ = 1, 8 do
    if F.mcur() == 2 then break end
    F.press("Down", 2); F.idle(12)
  end
  F.press("A", 2)
  local t
  for _ = 1, 600 do
    F.idle(5)
    if F.reportCrash(tag) then return nil end
    t = anyViewerTask()
    if t then break end
  end
  if t then F.idle(150); t = anyViewerTask() end
  F.check(tag .. ": viewer opened", t ~= nil)
  return t
end

-- Back at the PC menu after the viewer: the four-row PC multichoice must be live again.
local function backAtPcMenu(tag)
  local ok = false
  for _ = 1, 400 do
    F.idle(3)
    if F.reportCrash(tag) then return false end
    if F.ow() and F.taskLive(S.Task_HandleMultichoiceInput) and F.r8(S.sMenu + S.Menu.maxCursorPos) == 3 then ok = true; break end
  end
  F.idle(30)
  F.shot(tag .. "_pc_menu_again")
  F.check(tag .. ": the viewer hands back to the PC menu", ok,
    string.format("ow=%s cb2=%08X", tostring(F.ow()), F.cb2()))
  F.press("B", 2); F.idle(40)
  F.check(tag .. ": control after logging off", settle())
end

local function walkViewer(pc, tag, party0, bOnMiddle)
  local t = openViewer(pc, tag)
  if not t then return end
  local recs = records()
  local desc = {}
  for _, team in ipairs(recs) do
    local m = {}
    for _, mon in ipairs(team) do m[#m + 1] = mon.species .. "/L" .. mon.lvl end
    desc[#desc + 1] = table.concat(m, " ")
  end
  F.L("  " .. tag .. " records: " .. table.concat(desc, " | "))
  F.check(tag .. ": three records loaded, two, three and six members",
    #recs == 3 and #recs[1] == 2 and #recs[2] == 3 and #recs[3] == 6, table.concat(desc, " | "))
  local stop = bOnMiddle and 2 or 1
  for team = #recs, stop, -1 do
    t = waitInput(tag .. "_team" .. team)
    if not F.check(string.format("%s: record %d's page is live", tag, team), t ~= nil) then F.shot(tag .. "_lost"); return end
    local count = #recs[team]
    F.check(string.format("%s: record %d shown with its %d members", tag, team, count),
      tdata(t, 0) == team - 1 and tdata(t, 4) == count and tdata(t, 2) == 0,
      string.format("team=%d members=%d cursor=%d", tdata(t, 0), tdata(t, 4), tdata(t, 2)))
    local number = hofCount() - (#recs - team)
    local ok, why = barShows(number)
    F.check(string.format("%s: record %d's bar reads HALL OF FAME No. %d, left-aligned", tag, team, number),
      ok and tdata(t, 1) == number, string.format("page %d; %s", tdata(t, 1), why or "the bar matches"))
    F.shot(string.format("%s_record%d_mon0", tag, team))
    for m = 1, count + 1 do
      F.press("Down", 2); F.idle(40)
      if F.reportCrash(tag) then return end
      if m == count - 1 then F.shot(string.format("%s_record%d_last", tag, team)) end
      if count > EGG_MEMBER and m == EGG_MEMBER then
        local img = client.screenshotImage()
        F.shot(string.format("%s_record%d_egg", tag, team))
        F.check(string.format("%s: record %d's Egg page names it Egg, not EGG", tag, team),
          tdata(t, 2) == EGG_MEMBER and inInfoBand(img, "Egg") ~= nil and inInfoBand(img, "EGG") == nil,
          string.format("member %d, Egg at %s, EGG at %s", tdata(t, 2), tostring(inInfoBand(img, "Egg")), tostring(inInfoBand(img, "EGG"))))
      end
    end
    F.check(string.format("%s: record %d Down stops on the last member", tag, team), tdata(t, 2) == count - 1,
      "cursor=" .. tdata(t, 2))
    for _ = 1, count + 1 do F.press("Up", 2); F.idle(30) end
    F.check(string.format("%s: record %d Up stops on the first member", tag, team), tdata(t, 2) == 0,
      "cursor=" .. tdata(t, 2))
    if bOnMiddle and team == stop then break end
    F.press("A", 2); F.idle(30)
  end
  if bOnMiddle then F.press("B", 2) end
  backAtPcMenu(tag)
  F.check(tag .. ": party intact after the viewer", partyState() == party0, partyState())
end

F.run(function()
  if not F.boot(100) then F.finish(); return end
  instantText()
  createMon(SPECIES_MEWTWO, 70)
  createMon(SPECIES_PIDGEY, 30)
  local p1 = partyState()
  F.check("setup: Mewtwo and Pidgey", F.r8(S.gPartiesCount) == 2, p1)
  if not induct("hoenn", HOENN_HOF, p1) then F.finish(); return end

  giveEgg(SPECIES_TOGEPI)
  local p2 = partyState()
  setVar(VAR_JOHTO_LEAGUE_STATE, 6)
  if not induct("johto", JOHTO_HOF, p2) then F.finish(); return end

  createMon(SPECIES_RATTATA, 11); createMon(SPECIES_ZUBAT, 12); createMon(SPECIES_GEODUDE, 13)
  local p3 = partyState()
  F.check("setup: a full team for Kanto", F.r8(S.gPartiesCount) == 6, p3)
  if not induct("kanto", KANTO_HOF, p3) then F.finish(); return end

  walkViewer(CHERRYGROVE_PC, "johto_viewer", p3, false)
  walkViewer(VIRIDIAN_PC, "kanto_viewer", p3, false)
  F.check("three inductions counted", hofCount() == 3, tostring(hofCount()))
  setHofCount(100)
  walkViewer(CHERRYGROVE_PC, "johto_viewer_b", p3, true)
  walkViewer(OLDALE_PC, "hoenn_viewer", p3, false)
  F.finish()
end)
