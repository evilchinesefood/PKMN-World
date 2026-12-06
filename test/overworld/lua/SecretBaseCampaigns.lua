-- Secret bases for a Kanto and a Johto campaign player (stress pass 19, lane trickhouse).
--
-- Each case crosses into its region through the hub attendant with real input, takes that
-- region's eight badges, its title and FLAG_SYS_GAME_CLEAR, then crosses into Hoenn through the
-- Hoenn attendant (the campaign region becomes Hoenn, Hoenn's opening unplayed). The crossing banks
-- the team, so a Machop that knows SECRET POWER is given there, with one SMALL DESK.
-- kanto: the Route 118 red cave, SECRET POWER chosen from the party menu.
-- johto: the Route 114 brown cave, the indent's own "use SECRET POWER?" prompt answered under a
--   seeded A/B mash (B says NO and the talk starts again) until the base opens.
-- Inside, each case reads the PC's top menu (three rows), places the SMALL DESK through the PC,
-- saves on a tile off the PC, soft resets and continues: the player must stand on the saved tile in
-- the base with control, the desk drawn, the campaign region Hoenn and the region's own badges and
-- title kept. The exit must lead back below the entrance, the open entrance (talked to under the A/B
-- mash) back in, and PACK UP must return the player to the route with the desk back in the PC.
--
-- Debug setup only reaches scenes: flags, the Machop, the desk, warp scripts to the approach tiles.
-- PW_SBC_TEXT=0..3 sets the text speed (default 3, instant); PW_SBC_SEED seeds the mashes.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/SecretBaseCampaigns.lua pokemonworld.gba
--        --out _pwtest/sbc --timeout 1800

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "SecretBaseCampaigns"
local F = require("lib").new(S, CASE)

local SEED = tonumber(os.getenv("PW_SBC_SEED") or "") or 1919
local TEXT_SPEED = tonumber(os.getenv("PW_SBC_TEXT") or "") or 3

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local MAIN_VBLANK_COUNTER1 = 0x20
local HUB = 100
local SYS = 0x948
local FLAG_SYS_POKEMON_GET, FLAG_SYS_GAME_CLEAR = SYS, SYS + 4
local FLAG_HOENN_BADGE1 = SYS + 7
local FLAG_KANTO_CHAMPION, FLAG_JOHTO_CHAMPION, FLAG_HOENN_CHAMPION = 0xA48, 0xA49, 0xA4A
local SPECIES_MACHOP, MOVE_KARATE_CHOP, MOVE_SECRET_POWER = 66, 2, 290
local DECOR_SMALL_DESK = 1
local SECRET_BASE_GROUP = 25
local USM_ICO_PARTY, USM_ICO_SAVE = 1, 7
local SENTINEL = 0xFFFF
local MENU_MAX_CURSOR = 4

local REGIONS = {
  kanto = { tag = "kanto", id = 1, x = 11, badge0 = 0xA4B, champion = FLAG_KANTO_CHAMPION },
  johto = { tag = "johto", id = 2, x = 16, badge0 = 0x63F8, champion = FLAG_JOHTO_CHAMPION },
  hoenn = { tag = "hoenn", id = 3, x = 21, badge0 = FLAG_HOENN_BADGE1, champion = FLAG_HOENN_CHAMPION },
}
-- entrance (ex, ey); the base map and the tile in front of its PC (data/maps/*/map.json)
local BASES = {
  kanto = { tag = "red", group = 0, map = 33, ex = 47, ey = 14, base = 0, px = 1, py = 3, party = true },
  johto = { tag = "brown", group = 0, map = 29, ex = 9, ey = 47, base = 1, px = 2, py = 3 },
}

local rng = SEED
local function rand(n)
  rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF
  return (rng >> 8) % n
end

local function vblank() return F.r32(S.gMain + MAIN_VBLANK_COUNTER1) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local FLAG_JOHTO_BASE = 0x6000          -- Johto's bank lives in SaveBlock3 (include/constants/region_flags.h)
local function flagAddr(id)
  if id >= FLAG_JOHTO_BASE then return F.sb3() + S.SaveBlock3.johtoFlags + (id - FLAG_JOHTO_BASE) // 8 end
  return F.sb1() + S.SaveBlock1.flags + (id // 8)
end
local function flagGet(id) return (F.r8(flagAddr(id)) & (1 << (id % 8))) ~= 0 end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function campaign() return F.r8(F.sb2() + S.SaveBlock2.currentRegion) end
local function inBase(b) return F.grp() == SECRET_BASE_GROUP and F.mapn() == b.base end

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
  for _ = 1, 200 do F.idle(2); if hasControl() then break end end
  F.idle(10)
end
local function setFlags(first, n, clear)
  local b = {}
  for i = 0, n - 1 do b[#b + 1] = clear and 0x2A or 0x29; le16(b, first + i) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
  return F.r8(S.gPartiesCount)
end
local function textSpeed(v)
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | v)
end

-- field messages are expanded into gStringVar4; read as uppercase ASCII
local function message()
  local out = {}
  for i = 0, 300 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    if c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(65 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    else out[#out + 1] = " " end
  end
  return (table.concat(out):gsub("%s+", " "))
end
local Said = {}
Said.__index = Said
local function newSaid() F.w8(S.gStringVar4, 0xFF); return setmetatable({ list = {}, last = "" }, Said) end
function Said:note()
  local t = message()
  if t ~= "" and t ~= " " and t ~= self.last then self.list[#self.list + 1] = t; self.last = t end
end
function Said:has(s) for _, t in ipairs(self.list) do if t:find(s, 1, true) then return true end end return false end
function Said:all() return table.concat(self.list, " | ") end

local function taskUp(fn) return F.taskLive(fn) end
local function scriptMenuUp() return taskUp(S.Task_HandleYesNoInput) or taskUp(S.Task_HandleMultichoiceInput) end

local function mash(tag, budget, keys, said)
  local frames, calm, lastVb, stalls, i = 0, 0, vblank(), 0, 0
  while frames < (budget or 6000) do
    if F.reportCrash(tag) then return false, "crash screen" end
    if said then said:note() end
    local vb = vblank()
    if vb == lastVb then stalls = stalls + 1 else stalls = 0 end
    lastVb = vb
    if stalls > 30 then return false, "vblank counter stopped" end
    if hasControl() then
      calm = calm + 1
      if calm >= 3 then return true, "frames=" .. frames end
      F.idle(10); frames = frames + 10
    else
      calm = 0
      i = i + 1
      F.press(keys and keys[(i % #keys) + 1] or "A", 2); F.idle(12); frames = frames + 14
    end
  end
  return false, string.format("no control after %d frames at %s", frames, where())
end

-- Seeded A/B mash until untilFn holds. With control back and the player facing the entrance, A
-- starts the talk again; B answers NO at the prompt.
local function mashAB(tag, budget, said, untilFn, outside)
  local frames, lastVb, stalls, presses, turns = 0, vblank(), 0, 0, 0
  while frames < budget do
    if F.reportCrash(tag) then return false, "crash screen" end
    said:note()
    if untilFn() then return true, string.format("frames=%d presses=%d turns=%d", frames, presses, turns) end
    -- Put back outside after a NO, the player faces away from the entrance: turn to it again.
    if outside and hasControl() and outside() then F.face("Up"); turns = turns + 1; frames = frames + 18 end
    local vb = vblank()
    if vb == lastVb then stalls = stalls + 1 else stalls = 0 end
    lastVb = vb
    if stalls > 30 then return false, "vblank counter stopped" end
    local hold = 1 + rand(3)
    F.press(rand(2) == 0 and "A" or "B", hold); presses = presses + 1
    local gap = rand(9)
    F.idle(gap); frames = frames + hold + gap
  end
  return false, string.format("no end after %d frames at %s", frames, where())
end

local function awaitControl(budget)
  local calm = 0
  for i = 1, budget or 600 do
    calm = hasControl() and calm + 1 or 0
    if calm >= 10 then return true end
    if calm == 0 and i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end

local function warpScript(g, n, x, y)
  local b = { 0x39, g, n, 0xFF }
  le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 400 do
    F.idle(4)
    if F.reportCrash("warp") then return false end
    if F.grp() == g and F.mapn() == n and F.ow() then return mash("warp_arrival", 3000, { "B" }) end
  end
  F.L("  warp to " .. g .. "." .. n .. " failed at " .. where())
  return false
end

local function metatileAt(x, y)
  local L = S.gBackupMapLayout
  local w, off = F.r32(L + S.BackupMapLayout.width), S.BackupMapLayout.mapOffset
  return F.r16(F.r32(L + S.BackupMapLayout.map) + 2 * ((x + off) + (y + off) * w)) & 0x3FF
end
local function layoutMetatileAt(x, y)
  local layout = F.r32(S.gMapHeader)
  local w = F.r32(layout)
  return F.r16(F.r32(layout + 12) + 2 * (x + y * w)) & 0x3FF
end

local function decorCount(category)
  local inv = S.gDecorationInventories + category * 8
  local items, size = F.r32(inv), F.r8(inv + 4)
  local n = 0
  for i = 0, size - 1 do if F.r8(items + i) ~= 0 then n = n + 1 end end
  return n
end

------------------------------------------------------------------------------------------------
-- hub
local function cross(r)
  if not F.check(r.tag .. ": on the hub crest", warpScript(HUB, 0, 16, 4)) then return false end
  awaitControl(600)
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
  F.check(r.tag .. ": control after the crossing", awaitControl(6000))
  F.L(string.format("  %s: landed at %s", r.tag, where()))
  return F.check(r.tag .. ": the crossing set the campaign region", campaign() == r.id, "currentRegion=" .. campaign())
end

------------------------------------------------------------------------------------------------
-- base
local function openPc(tag)
  F.face("Up")
  F.press("A", 2); F.idle(20)
  for _ = 1, 40 do
    if taskUp(S.Task_HandleMultichoiceInput) then F.idle(20); return true end
    F.press("A", 2); F.idle(30)
  end
  F.shot(tag .. "_nopc")
  return false
end
local function closeMenus(tag)
  for _ = 1, 20 do
    if hasControl() then break end
    F.press("B", 2); F.idle(30)
  end
  return F.check(tag .. ": control returns after backing out of the PC", awaitControl(300), where())
end

-- PC > DECORATION > DECORATE > DESK > SMALL DESK, cursor two tiles down, A, YES.
local function placeDesk(tag)
  if not openPc(tag) then return false end
  F.press("A", 2); F.idle(60)
  F.press("A", 2); F.idle(60)
  F.press("A", 2); F.idle(60)
  F.press("A", 2); F.idle(120)
  for _ = 1, 2 do F.press("Down", 2); F.idle(20) end
  F.press("A", 2); F.idle(40)
  for _ = 1, 30 do if taskUp(S.Task_HandleYesNoInput) then break end; F.idle(10) end
  F.shot(tag .. "_place_prompt")
  F.press("A", 2); F.idle(200)
  for _ = 1, 10 do F.press("A", 2); F.idle(30) end
  return closeMenus(tag)
end

local function inPartyMenu()
  local c = F.cb2()
  return c == S.CB2_UpdatePartyMenu or c == S.CB2_InitPartyMenu or c == S.CB2_PartyMenuFromStartMenu
end
-- Start > PARTY > lead > SECRET POWER (row 1: the Machop knows no other field move).
local function partySecretPower(tag)
  awaitControl(300)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_PARTY) then F.shot(tag .. "_noparty"); return false end
  F.press("A", 3)
  for _ = 1, 240 do F.idle(4); if inPartyMenu() then break end end
  F.idle(40)
  F.press("A", 3); F.idle(50)
  F.press("Down", 2); F.idle(12)
  F.shot(tag .. "_actions")
  F.press("A", 3)
  for _ = 1, 120 do F.idle(4); if not inPartyMenu() then return true end end
  F.shot(tag .. "_refused")
  for _ = 1, 20 do
    if not inPartyMenu() and hasControl() then break end
    F.press("B", 2); F.idle(30)
  end
  return false
end

-- Answer YES to every prompt of a script that is running or about to run, until it lets go.
local function followYes(tag, said)
  for _ = 1, 120 do if not hasControl() then break end; F.idle(2) end
  for _ = 1, 500 do
    if F.reportCrash(tag) then break end
    said:note()
    if scriptMenuUp() then
      F.idle(16)
      for _ = 1, 4 do if F.mcur() == 0 then break end; F.press("Up", 2); F.idle(10) end
      F.press("A", 2); F.idle(30)
    elseif hasControl() then
      F.idle(20); if hasControl() then break end
    else
      F.press("A", 2); F.idle(14)
    end
  end
end

local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1 and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end
local function softReset()
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
end

local function regionKept(r, tag)
  local n = 0
  for i = 0, 7 do if flagGet(r.badge0 + i) then n = n + 1 end end
  local hoenn = 0
  for i = 0, 7 do if flagGet(FLAG_HOENN_BADGE1 + i) then hoenn = hoenn + 1 end end
  F.check(tag .. ": " .. r.tag .. "'s eight badges and title kept, no Hoenn badge, campaign Hoenn",
    n == 8 and flagGet(r.champion) and hoenn == 0 and campaign() == REGIONS.hoenn.id,
    string.format("badges=%d champion=%s hoenn=%d campaign=%d", n, tostring(flagGet(r.champion)), hoenn, campaign()))
end

------------------------------------------------------------------------------------------------
local function campaignCase(key)
  local r, b = REGIONS[key], BASES[key]
  local DESK_X, DESK_Y = b.px, b.py + 2     -- the placing cursor starts on the player, then two Downs
  local tag = b.tag
  F.L("== campaign " .. key)
  for _, rr in pairs(REGIONS) do setFlags(rr.badge0, 8, true); setFlags(rr.champion, 1, true) end
  setFlags(FLAG_SYS_GAME_CLEAR, 1, true)
  if not cross(r) then return end
  setFlags(r.badge0, 8); setFlags(r.champion, 1); setFlags(FLAG_SYS_GAME_CLEAR, 1)
  awaitControl(300)
  if not cross(REGIONS.hoenn) then return end
  if F.r8(S.gPartiesCount) == 0 then createMon(SPECIES_MACHOP, 40, { MOVE_KARATE_CHOP, MOVE_SECRET_POWER }) end
  F.check(tag .. ": a Machop that knows SECRET POWER leads", F.r8(S.gPartiesCount) == 1, "party=" .. F.r8(S.gPartiesCount))
  setFlags(FLAG_SYS_POKEMON_GET, 1)
  local desks = decorCount(0) + 1
  runScript({ 0x4B, DECOR_SMALL_DESK, 0, 0x02 })                                 -- adddecoration
  F.check(tag .. ": a SMALL DESK added to the PC", decorCount(0) == desks, "desks=" .. decorCount(0))
  regionKept(r, tag .. " in Hoenn")

  if not F.check(tag .. ": at the entrance", warpScript(b.group, b.map, b.ex, b.ey + 1)) then return end
  F.face("Up")
  local said = newSaid()
  if b.party then
    F.check(tag .. ": SECRET POWER from the party menu starts the field move", partySecretPower(tag .. "_party"), where())
    followYes(tag .. "_open", said)
  else
    -- Control returns inside for a moment before the base's "make your SECRET BASE here?"; B there
    -- puts the player back outside and the mash carries on. Done once that prompt has been answered
    -- and the player still stands in the base with control.
    local ok, d = mashAB(tag .. "_open", 15000, said, function()
      return said:has("WANT TO MAKE YOUR SECRET BASE") and inBase(b) and hasControl()
    end, function() return F.grp() == b.group and F.mapn() == b.map end)
    F.check(tag .. ": the indent's SECRET POWER prompt under an A/B mash opens the base", ok, d)
  end
  F.L("  " .. tag .. " said: " .. said:all())
  awaitControl(900)
  F.shot(tag .. "_inside")
  F.check(tag .. ": the cavern is discovered", said:has("DISCOVERED A SMALL CAVERN"), said:all())
  local x, y = F.pos()
  F.check(tag .. ": in the new base in front of its PC", inBase(b) and x == b.px and y == b.py, where())
  if not inBase(b) then return end

  if openPc(tag .. "_pc") then
    local rows = F.r8(S.sMenu + MENU_MAX_CURSOR) + 1
    F.check(tag .. ": the base PC offers DECORATION, PACK UP and TURN OFF", rows == 3, "rows=" .. rows)
    closeMenus(tag .. "_pc")
  end
  local before = layoutMetatileAt(DESK_X, DESK_Y)
  placeDesk(tag .. "_desk")
  local desk = metatileAt(DESK_X, DESK_Y)
  F.check(tag .. ": the SMALL DESK is drawn where it was placed", desk ~= before,
    string.format("metatile 0x%03X, layout 0x%03X", desk, before))

  F.step("Down")
  local sx, sy = F.pos()
  F.check(tag .. ": save inside the base", driveSave() == "done")
  softReset()
  F.idle(60)
  F.check(tag .. ": continued to the field", F.boot(nil, true))
  F.idle(30)
  local cx, cy = F.pos()
  F.check(tag .. ": continue in the base on the saved tile", inBase(b) and cx == sx and cy == sy,
    where() .. string.format(" saved (%d,%d)", sx, sy))
  F.check(tag .. ": the desk is drawn after Continue", metatileAt(DESK_X, DESK_Y) == desk,
    string.format("metatile 0x%03X want 0x%03X", metatileAt(DESK_X, DESK_Y), desk))
  F.check(tag .. ": control after Continue", awaitControl(600), where())
  textSpeed(TEXT_SPEED)
  regionKept(r, tag .. " after Continue")
  F.shot(tag .. "_continued")

  F.route({ { 5, 3 }, { 5, 6 } }, tag .. "_to_exit")
  F.step("Down")
  F.press("Down", 20)                         -- the exit is a south arrow warp
  for i = 1, 600 do
    if F.ow() and F.grp() == b.group and F.mapn() == b.map then break end
    if i % 15 == 0 then F.press("B", 2) else F.idle(4) end
  end
  awaitControl(900)
  local ox, oy = F.pos()
  F.check(tag .. ": the exit leads back below the entrance",
    F.grp() == b.group and F.mapn() == b.map and ox == b.ex and oy == b.ey + 1, where())
  F.check(tag .. ": only the player's entrance is open", metatileAt(b.ex, b.ey) ~= layoutMetatileAt(b.ex, b.ey),
    string.format("0x%03X layout 0x%03X", metatileAt(b.ex, b.ey), layoutMetatileAt(b.ex, b.ey)))
  F.face("Up")
  said = newSaid()
  local ok, d = mashAB(tag .. "_back", 9000, said, function() return inBase(b) and hasControl() end)
  F.check(tag .. ": the open entrance under an A/B mash leads back in", ok, d)
  awaitControl(900)
  F.check(tag .. ": the desk is still there", metatileAt(DESK_X, DESK_Y) == desk,
    string.format("metatile 0x%03X want 0x%03X", metatileAt(DESK_X, DESK_Y), desk))

  F.route({ { 5, 3 }, { b.px, b.py } }, tag .. "_to_pc")
  if openPc(tag .. "_pack") then
    F.press("Down", 2); F.idle(12)
    F.press("A", 2); F.idle(40)
    said = newSaid()
    followYes(tag .. "_pack", said)
    F.L("  " .. tag .. " pack up said: " .. said:all())
    for _ = 1, 600 do if F.ow() and F.grp() == b.group and F.mapn() == b.map then break end; F.idle(4) end
    F.check(tag .. ": PACK UP returns the player to the route", F.grp() == b.group and F.mapn() == b.map, where())
    F.check(tag .. ": control after PACK UP", awaitControl(900), where())
    F.check(tag .. ": the entrance is closed again", metatileAt(b.ex, b.ey) == layoutMetatileAt(b.ex, b.ey),
      string.format("0x%03X layout 0x%03X", metatileAt(b.ex, b.ey), layoutMetatileAt(b.ex, b.ey)))
    F.check(tag .. ": the desk is back in the PC", decorCount(0) == desks, "desks=" .. decorCount(0))
  end
end

------------------------------------------------------------------------------------------------
F.run(function()
  if not F.check("boots to the hub", F.boot(HUB)) then F.finish(); return end
  textSpeed(TEXT_SPEED)
  createMon(SPECIES_MACHOP, 40, { MOVE_KARATE_CHOP })
  awaitControl(300)
  campaignCase("kanto")
  campaignCase("johto")
  F.check("no crash screen at the end", not F.crashScreen())
  F.L("frames " .. emu.framecount())
  F.finish()
end)
