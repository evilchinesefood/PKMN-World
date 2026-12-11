-- A TV in a Kanto or Johto house stays a TV: looking at it, and a Hoenn show going on the air, leave
-- its tile alone and it answers A every time.
--
-- src/tv.c turns TV screens on and off by writing METATILE_Building_TV_On and _Off (0x003, 0x002)
-- into every MB_TELEVISION cell of the map: on an indoor map load once FLAG_SYS_TV_START is set and a
-- show, PokeNews or Gabby and Ty is on the air, and after the TV's own script. Those ids are
-- gTileset_Building's TV. Kanto's houses are built on gTileset_BuildingFrlg and Johto's on
-- gTileset_Johto_Building, where 0x002 and 0x003 are other furniture without the TV behaviour, so the
-- TV turned into a crate or a door and stopped answering. pokefirered never repaints a TV, and
-- pokemonHnS writes its own tileset's TV ids (include/constants/metatile_labels.h: 0x035, 0x061).
--
-- Played with the player named Wwwwwww:
--   quiet   Johto (Goldenrod, the house beside the Name Rater) and Kanto (Lavender Town) TVs looked at
--           twice with no show on the air; Slateport's Hoenn TV as the control (it turns off as in
--           Emerald and still answers).
--   on air  Mauville City visited (its on-transition sets FLAG_SYS_TV_START), a Pikachu renamed with
--           twelve letters at Slateport's Name Rater (the Name Rater show goes on the air). Slateport's
--           TV is lit; the Kanto and Johto TVs keep their tiles when their house loads, Kanto's prints
--           its line, Johto's airs the Name Rater show, and both answer again afterwards.
-- Setup (player name, party, flags, warps) is by script or RAM; every talk, answer, picker choice,
-- keyboard press and TV look is real input. The show's lines are logged for the record.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/TvScreenKeepsRegionTiles.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "TvScreenKeepsRegionTiles")

local HUB_GROUP = 100
local CONTEXT_SHUTDOWN = 2
local FLAG_SYS_POKEMON_GET, FLAG_SYS_B_DASH, FLAG_SYS_TV_START = 0x948, 0x9A8, 0x97A
local SPECIES_PIKACHU, MOVE_THUNDER_SHOCK = 25, 84
local TVSHOWS, TVSHOW_SIZE, TVSHOW_COUNT = 0x2BCC, 36, 25   -- offsetof(struct SaveBlock1, tvShows)
local TVSHOW_NAME_RATER_SHOW = 5
local TV_OFF, TV_ON = 0x002, 0x003                          -- gTileset_Building's TV
local CHAR_W, CHAR_w, EOS = 0xD1, 0xEB, 0xFF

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
-- The live map's block at a map cell (metatile id and collision bits).
local function blockAt(x, y)
  local w = F.r32(S.gBackupMapLayout + S.BackupMapLayout.width)
  local p = F.r32(S.gBackupMapLayout + S.BackupMapLayout.map)
  if p < 0x02000000 or w <= 0 then return -1 end
  return F.r16(p + 2 * ((x + 7) + (y + 7) * w))
end
local function showOnAir(kind)
  for i = 0, TVSHOW_COUNT - 1 do
    local b = F.sb1() + TVSHOWS + i * TVSHOW_SIZE
    if F.r8(b) == kind and F.r8(b + 1) == 1 then return true end
  end
  return false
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
-- it the keyboard turns lower case, so twelve A presses type W and eleven w.
local function nameTwelve(tag)
  return function()
    waitScreen(tag .. "_naming")
    local keys = {}
    for _ = 1, 14 do keys[#keys + 1] = "B" end
    for _ = 1, 3 do keys[#keys + 1] = "Down" end
    for _ = 1, 3 do keys[#keys + 1] = "Right" end
    for _ = 1, 12 do keys[#keys + 1] = "A" end
    for _, k in ipairs(keys) do F.press(k, 2); F.idle(40) end
    F.idle(30)
    F.shot(tag .. "_typed")
    F.press("Start", 2); F.idle(40)
    F.press("A", 2)
    backToField()
  end
end

local HOUSES = {
  johto = { tag = "johto", g = 84, m = 15, tv = { 7, 1 }, id = 837, line = "might like this program" },
  kanto = { tag = "kanto", g = 42, m = 3, tv = { 5, 1 }, id = 53, line = "There's a POKeMON on TV" },
  hoenn = { tag = "hoenn", g = 9, m = 10, tv = { 2, 1 } },
}

local function arrive(h, tag)
  if not warpXY(h.g, h.m, h.tv[1], h.tv[2] + 1, tag) then return nil end
  F.idle(20)
  local b = blockAt(h.tv[1], h.tv[2])
  F.L(string.format("  %s: TV cell (%d,%d) block 0x%04X", tag, h.tv[1], h.tv[2], b))
  F.shot(tag .. "_arrive")
  return b
end
-- Face the TV and press A; the messages until control returns.
local function look(h, tag)
  F.face("Up"); F.idle(10)
  local o = { tag = tag, budget = 9000 }
  F.press("A", 2)
  local back = converse(o)
  F.L("  " .. tag .. " said: " .. said(o))
  F.check(tag .. ": control returns", back and fieldFree())
  F.shot(tag .. "_after")
  return o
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
  if not F.check("setup: a Pikachu leads, the TV has not started", F.r8(S.gPartiesCount) == 1 and not flag(FLAG_SYS_TV_START)) then
    F.finish(); return
  end

  -- quiet: no show on the air.
  local home = {}
  for _, r in ipairs({ "johto", "kanto" }) do
    local h = HOUSES[r]
    local b = arrive(h, r .. "_quiet")
    home[r] = b
    F.check(r .. " quiet: the house's TV is its own tile (" .. h.id .. ")", b and (b & 0x3FF) == h.id, string.format("0x%04X", b or -1))
    local o = look(h, r .. "_quiet_first")
    F.check(r .. " quiet: the TV prints its line", saidHas(o, h.line), said(o))
    local after = blockAt(h.tv[1], h.tv[2])
    F.check(r .. " quiet: the TV keeps its tile after the line", after == b, string.format("0x%04X -> 0x%04X", b or -1, after))
    o = look(h, r .. "_quiet_again")
    F.check(r .. " quiet: the TV answers a second look", saidHas(o, h.line), said(o))
  end
  local hb = arrive(HOUSES.hoenn, "hoenn_quiet")
  local o = look(HOUSES.hoenn, "hoenn_quiet_first")
  F.check("hoenn quiet (control): the TV prints its line and turns off as in Emerald",
    saidHas(o, "might like this program") and (blockAt(2, 1) & 0x3FF) == TV_OFF, string.format("0x%04X -> 0x%04X", hb or -1, blockAt(2, 1)))
  o = look(HOUSES.hoenn, "hoenn_quiet_again")
  F.check("hoenn quiet (control): the TV answers a second look", saidHas(o, "might like this program"), said(o))

  -- on air: Mauville starts the TV, the Name Rater show goes on the air.
  if not warpXY(0, 2, 22, 6, "mauville") then F.check("warp to Mauville City", false); F.finish(); return end
  F.check("on air: Mauville City's arrival starts the TV", flag(FLAG_SYS_TV_START))
  if not warpXY(9, 5, 7, 6, "rater") then F.check("warp to the Name Rater", false); F.finish(); return end
  F.face("Up"); F.idle(10)
  o = { tag = "rater", answers = { "yes", "yes" }, screens = { pickLead("rater"), nameTwelve("rater") } }
  F.press("A", 2)
  local back = converse(o)
  F.L("  rater said: " .. said(o))
  F.check("on air: the Name Rater renames the Pikachu Wwwwwwwwwwww", back and saidHas(o, "known as Wwwwwwwwwwww!"), said(o))
  F.check("on air: the Name Rater show is on the air", showOnAir(TVSHOW_NAME_RATER_SHOW))

  hb = arrive(HOUSES.hoenn, "hoenn_onair")
  F.check("hoenn on air (control): the TV is lit", hb and (hb & 0x3FF) == TV_ON, string.format("0x%04X", hb or -1))

  local kb = arrive(HOUSES.kanto, "kanto_onair")
  F.check("kanto on air: the house loads with its TV tile", kb == home.kanto, string.format("0x%04X, quiet 0x%04X", kb or -1, home.kanto or -1))
  o = look(HOUSES.kanto, "kanto_onair_look")
  F.check("kanto on air: the TV prints its line", saidHas(o, HOUSES.kanto.line), said(o))
  F.check("kanto on air: the TV keeps its tile", blockAt(5, 1) == home.kanto, string.format("0x%04X", blockAt(5, 1)))

  local jb = arrive(HOUSES.johto, "johto_onair")
  F.check("johto on air: the house loads with its TV tile", jb == home.johto, string.format("0x%04X, quiet 0x%04X", jb or -1, home.johto or -1))
  o = look(HOUSES.johto, "johto_onair_show")
  F.check("johto on air: the TV airs the Name Rater show", saidHas(o, "THE NAME RATER SHOW"), said(o))
  F.check("johto on air: the TV keeps its tile after the show", blockAt(7, 1) == home.johto, string.format("0x%04X", blockAt(7, 1)))
  o = look(HOUSES.johto, "johto_onair_again")
  F.check("johto on air: the TV answers again after the show", saidHas(o, HOUSES.johto.line), said(o))

  F.check("the party still holds the one Pikachu", F.r8(S.gPartiesCount) == 1)
  F.check("no crash screen", not F.crashScreen())
  F.L("frames used: " .. emu.framecount())
  F.finish()
end)
