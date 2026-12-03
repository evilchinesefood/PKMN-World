-- The Ride Music option (#948, #1007) and the per-map night track (#988), played through.
--
-- The option is only ever changed on the real Options screen, from the Start menu while riding
-- and from the main menu before Continue. The song is read from the BGM player after each step:
--
--   bike  Route 102 / Petalburg City: mount, switch to Area, cross the seam, switch back, dismount,
--         mount again in Area, save on the bike and continue, then switch the option on the main
--         menu (where nothing re-applies the music) and continue again.
--   surf  Petalburg pond: start Surf in Area, switch to Theme and back on the water, save and
--         continue on the water, step ashore.
--   night Fallarbor Town (the one map with a night track): the clock rolls over while the player
--         sits on the bike, the option is switched both ways, and the town is left and re-entered
--         at night and by day, on the bike and on foot through a door.
--   takeover Goldenrod City while Team Rocket holds it (#1037): the music trigger starts the
--         takeover theme, and in Area the bike keeps it through a mount and a dismount. Riding
--         out to Route 34 ends it. After the story the city plays its own track on and off the bike.
--   warps Theme unless stated, after riding: through Petalburg's Pokemon Center door and out; a won
--         wild battle on the bike in Theme (cycling theme back) and in Area (the city's song); Fly
--         from the real party menu and fly map while riding; a whiteout (Explosion draw) while
--         riding with the cycling theme saved. Each lands on the map's own song with none saved.
--
-- PW_RMO_ONLY=<bike|surf|night|takeover|warps> runs one part.
-- Run: test/overworld/mgba-run.sh test/overworld/lua/RidingMusicOption.lua pokemonworld.gba

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "RidingMusicOption")

local ROUTE102, PETALBURG = { 0, 17 }, { 0, 0 }
local FALLARBOR, ROUTE113 = { 0, 13 }, { 0, 28 }
local GOLDENROD, ROUTE34 = { 83, 0 }, { 80, 2 }
local VAR_GOLDENROD_CITY_STATE = 0xA080 + 0x03
local ONLY = os.getenv("PW_RMO_ONLY")
local function wanted(part) return not ONLY or ONLY == part end
local SPECIES_JOLTEON, MOVE_NUZZLE = 135, 609
local SPECIES_LAPRAS, MOVE_SURF = 131, 57
local ITEM_MACH_BIKE, ITEM_SURF_TOOL = 707, 876
local FLAG_BADGE05_GET = 2387
local VARS_START, VAR_REPEL_STEP_COUNT = 0x4000, 0x4021
local AVATAR_BIKE, AVATAR_SURFING = (1 << 1) | (1 << 2), 1 << 3
local CONTEXT_RUNNING = 0
local USM_ICO_SAVE, USM_ICO_OPTIONS = 7, 9
local ROW_RIDE_MUSIC, SLOT_AREA_MUSIC = 7, 12
local OPTION_AREA_BIT = 1 << 10
local SAVED_MUSIC = 0x2C
local SENTINEL = 0xFFFF
local DAY_HOUR, NIGHT_HOUR = 12, 22

local MUS = { CYCLING = 403, SURF = 365, PETALBURG = 362, ROUTE101 = 359, FALLARBOR = 437, RG_MT_MOON = 500,
              ROUTE113 = 418, POKE_CENTER = 400, HG_GOLDENROD = 624, HG_ROCKET_TAKEOVER = 641, HG_ROUTE34 = 645,
              HG_CYCLING = 669 }
local NAMES = { [0] = "none" }
for k, v in pairs(MUS) do NAMES[v] = k end
local function musName(id) return (NAMES[id] or "song") .. "(" .. tostring(id) .. ")" end

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function mapIs(m) return F.grp() == m[1] and F.mapn() == m[2] end
local function avatar() return F.r8(S.gPlayerAvatar) end
local function onBike() return (avatar() & AVATAR_BIKE) ~= 0 end
local function surfing() return (avatar() & AVATAR_SURFING) ~= 0 end
local function savedMusic() return F.r16(F.sb1() + SAVED_MUSIC) end
local function areaOption() return (F.r16(F.sb2() + S.SaveBlock2.ratesU16) & OPTION_AREA_BIT) ~= 0 end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end

local function playingSong()
  local hdr = F.r32(S.gMPlayInfo_BGM)
  if hdr == 0 then return 0 end
  for id = 0, 800 do
    if F.r32(S.gSongTable + id * 8) == hdr then return id end
  end
  return -1
end
-- The song once it has stopped changing: a fade swaps the header late, so wait for `want`, then
-- make sure it holds.
local function settledSong(want)
  for _ = 1, 400 do
    if playingSong() == want then break end
    F.idle(1)
  end
  F.idle(90)
  return playingSong()
end
local function expect(tag, want, savedWant)
  local p = settledSong(want)
  F.L(string.format("  %s: playing %s saved %s area=%s avatar=0x%02X at %s", tag, musName(p), musName(savedMusic()),
    tostring(areaOption()), avatar(), where()))
  F.check(tag .. ": plays " .. musName(want), p == want, musName(p))
  if savedWant then
    F.check(tag .. ": saved music is " .. musName(savedWant), savedMusic() == savedWant, musName(savedMusic()))
  end
end

-- ---- setup scripts --------------------------------------------------------------------------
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
  F.idle(20)
end
local function giveMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 3) | (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, 0)
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function setupItems()
  local b = {}
  b[#b + 1] = 0x44; le16(b, ITEM_MACH_BIKE); le16(b, 1)
  b[#b + 1] = 0x44; le16(b, ITEM_SURF_TOOL); le16(b, 1)
  b[#b + 1] = 0x29; le16(b, FLAG_BADGE05_GET)
  b[#b + 1] = 0x02
  runScript(b)
end
local function repel()
  F.w16(F.sb1() + S.SaveBlock1.vars + (VAR_REPEL_STEP_COUNT - VARS_START) * 2, 250)
end
local function scriptWarp(map, x, y)
  local b = { 0x39, map[1], map[2], 0xFF }; le16(b, x); le16(b, y)
  b[#b + 1] = 0x27; b[#b + 1] = 0x02
  for i, v in ipairs(b) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 900 do
    F.idle(1)
    if mapIs(map) and hasControl() then F.idle(40); repel(); return true end
  end
  return false
end

-- ---- real input -----------------------------------------------------------------------------
local function tap(key) F.press(key, 2); F.idle(12) end
local function hold(dir, done, budget)
  for _ = 1, budget or 900 do
    if done() then joypad.set({}); F.idle(20); return true end
    if hasControl() then joypad.set({ [dir] = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  joypad.set({})
  return done()
end
local function toggleBike()
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_MACH_BIKE)
  F.press("Select", 2); F.idle(60)
  for _ = 1, 6 do
    if hasControl() then break end
    F.press("B", 2); F.idle(40)
  end
end

local function optionTask()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == S.Task_OptionMenuProcessInput then return a end
  end
end
local function staged(slot) local t = optionTask(); return t and F.r16(t + S.Task.data + slot * 2) or -1 end
local function awaitOptions()
  for _ = 1, 150 do
    if optionTask() then F.idle(20); return true end
    F.idle(4)
  end
  return false
end
-- On the open Options screen: move to Ride Music and leave it on Theme (false) or Area (true).
local function chooseRideMusic(tag, area)
  for _ = 1, 30 do
    local c = staged(0)
    if c == ROW_RIDE_MUSIC or c < 0 then break end
    tap(c > ROW_RIDE_MUSIC and "Up" or "Down")
  end
  F.check(tag .. ": cursor on the Ride Music row", staged(0) == ROW_RIDE_MUSIC, "row=" .. staged(0))
  local want = area and 1 or 0
  if staged(SLOT_AREA_MUSIC) ~= want then tap(area and "Right" or "Left") end
  F.check(tag .. ": Ride Music shows " .. (area and "Area" or "Theme"), staged(SLOT_AREA_MUSIC) == want,
    "staged=" .. staged(SLOT_AREA_MUSIC))
end
-- Start menu -> Options -> Ride Music -> back to the field.
local function setFromField(tag, area)
  tap("Start"); F.idle(50)
  if not F.selectStartIcon(USM_ICO_OPTIONS) then F.check(tag .. ": Options icon on the Start menu", false); return end
  tap("A")
  if not F.check(tag .. ": Options opens", awaitOptions()) then F.shot(tag:gsub("[^%w]", "_") .. "_no_options"); return end
  chooseRideMusic(tag, area)
  tap("B")
  for _ = 1, 120 do if not optionTask() then break end F.idle(2) end
  F.idle(90)
  tap("B"); F.idle(60)
  F.check(tag .. ": the field resumes", hasControl() and not F.reportCrash(tag), where())
  F.check(tag .. ": the option is stored", areaOption() == area)
end
local function setFromMainMenu(tag, area)
  for _ = 1, 600 do
    if F.cb2() == S.CB2_MainMenu then break end
    F.press("Start", 2); F.idle(20)
  end
  if not F.check(tag .. ": main menu reached", F.cb2() == S.CB2_MainMenu) then return false end
  F.idle(60)
  tap("Down"); F.idle(10); tap("Down"); F.idle(10)
  tap("A")
  if not F.check(tag .. ": Options opens from the main menu", awaitOptions()) then
    F.shot(tag:gsub("[^%w]", "_") .. "_no_options")
    return false
  end
  chooseRideMusic(tag, area)
  tap("B")
  for _ = 1, 200 do if F.cb2() == S.CB2_MainMenu and not optionTask() then break end F.idle(2) end
  F.idle(60)
  tap("Up"); F.idle(10); tap("Up"); F.idle(10)
  return true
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
  F.idle(60)
end
local function continueGame(tag, map)
  local ok = F.boot(nil, true)
  for _ = 1, 600 do if hasControl() then break end F.idle(1) end
  F.check(tag .. ": Continue returns to the saved map", ok and mapIs(map), where())
  repel()
end

-- gLocalTime = RTC - localTimeOffset, so winding the offset forward winds the clock back.
local function setClock(targetHour)
  local off = F.sb2() + S.SaveBlock2.localTimeOffset
  local h, m = F.rs8(S.gLocalTime + S.Time.hours), F.rs8(S.gLocalTime + S.Time.minutes)
  local deltaMin = ((h * 60 + m) - (targetHour * 60 + 30)) % (24 * 60)
  local newMin = F.rs8(off + S.Time.minutes) + (deltaMin % 60)
  local carry = 0
  if newMin >= 60 then newMin, carry = newMin - 60, 1 end
  F.w8(off + S.Time.minutes, newMin % 60)
  F.w8(off + S.Time.hours, (F.rs8(off + S.Time.hours) + (deltaMin // 60) + carry) % 24)
  F.w16(S.gTimeUpdateCounter, 0)
  F.idle(10)
  F.L(string.format("  clock now %02d:%02d", F.rs8(S.gLocalTime + S.Time.hours), F.rs8(S.gLocalTime + S.Time.minutes)))
end

local function intoPetalburg() return hold("Left", function() local x = F.pos(); return mapIs(PETALBURG) and x <= 27 end) end
local function intoRoute102() return hold("Right", function() local x = F.pos(); return mapIs(ROUTE102) and x >= 2 end) end
local function intoRoute113() return hold("Right", function() local x = F.pos(); return mapIs(ROUTE113) and x >= 2 end) end
local function intoFallarbor() return hold("Left", function() local x = F.pos(); return mapIs(FALLARBOR) and x <= 17 end) end

-- ---- warps part helpers ---------------------------------------------------------------------
local SPECIES_PIDGEOT, SPECIES_ELECTRODE, SPECIES_MAGIKARP = 18, 101, 129
local MOVE_FLY, MOVE_TACKLE, MOVE_EXPLOSION = 19, 33, 153
local FLAG_SYS_POKEMON_GET = FLAG_BADGE05_GET - 0xB
local FLAG_VISITED_PETALBURG = FLAG_SYS_POKEMON_GET + 0x16
local OUT_WON, OUT_DREW = 1, 3
local USM_ICO_PARTY = 1
local function headerMusic() return F.r16(S.gMapHeader + 0x10) end
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function inPartyMenu()
  local c = F.cb2()
  return c == S.CB2_UpdatePartyMenu or c == S.CB2_PartyMenuFromStartMenu
end
local function inFlyMap() local c = F.cb2(); return c == S.CB2_FlyMap or c == S.CB2_OpenFlyMap end
local function wipeParty()
  F.w8(S.gPartiesCount, 0)
  for s = 0, 5 do
    for o = 0, S.Pokemon.size - 1, 4 do F.w32(S.gParties + s * S.Pokemon.size + o, 0) end
  end
end
local function setFlags(ids)
  local b = {}
  for _, id in ipairs(ids) do b[#b + 1] = 0x29; le16(b, id) end
  b[#b + 1] = 0x02
  runScript(b)
end
-- A scripted wild encounter (setwildbattle, dowildbattle) fought with A presses on the first move.
local function battle(tag, species, level)
  local b = { 0xB6 }
  le16(b, species); b[#b + 1] = level; le16(b, 0)
  le16(b, 0); b[#b + 1] = 0; le16(b, 0)
  b[#b + 1] = 0xB7; b[#b + 1] = 0x02
  runScript(b)
  local started = false
  for _ = 1, 1500 do if inBattle() then started = true; break end; F.idle(1) end
  if not started then F.shot(tag .. "_nostart"); return 0, false end
  local outcome = 0
  for f = 1, 30000 do
    if inBattle() then
      local o = F.outcome()
      if o ~= 0 then outcome = o end
      if f % 12 == 0 then F.press("A", 2) else F.idle(1) end
    elseif F.ow() and hasControl() then
      F.idle(30)
      return outcome, true
    elseif f % 20 == 0 then F.press("A", 2) else F.idle(1) end
    if f % 120 == 0 and F.reportCrash(tag) then return outcome, false end
  end
  return outcome, false
end
-- Start menu -> Party -> first Pokemon -> its Fly row (the row after Summary). True once the fly map is up.
local function flyFromParty()
  tap("Start"); F.idle(50)
  if not F.selectStartIcon(USM_ICO_PARTY) then F.L("  warps: no Party icon"); F.shot("warps_no_party_icon"); return false end
  tap("A")
  for _ = 1, 240 do if inPartyMenu() then break end; F.idle(2) end
  if not inPartyMenu() then F.L(string.format("  warps: party menu cb2=%08X", F.cb2())); F.shot("warps_no_party"); return false end
  F.idle(40)
  tap("A"); F.idle(40)
  F.shot("warps_party_actions")
  tap("Down")
  tap("A")
  for _ = 1, 400 do if inFlyMap() then F.idle(60); return true end; F.idle(2) end
  F.L(string.format("  warps: no fly map cb2=%08X", F.cb2())); F.shot("warps_no_fly_map")
  return false
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  giveMon(SPECIES_JOLTEON, 100, { MOVE_NUZZLE })
  giveMon(SPECIES_LAPRAS, 50, { MOVE_SURF })
  setupItems()
  F.check("setup: Theme is the new-game default", not areaOption())
  setClock(DAY_HOUR)

  if wanted("bike") then
  -- ---- bike -------------------------------------------------------------------------------
  F.L("== bike ==")
  F.check("bike: on Route 102", scriptWarp(ROUTE102, 3, 9), where())
  expect("bike: on foot on Route 102", MUS.ROUTE101, 0)
  toggleBike()
  F.check("bike: mounted", onBike(), where())
  expect("bike: Theme, mounted", MUS.CYCLING, MUS.CYCLING)
  setFromField("bike: Theme to Area while riding", true)
  expect("bike: Area, still riding", MUS.ROUTE101, 0)
  F.shot("bike_area_route102")
  F.check("bike: rode into Petalburg City", intoPetalburg(), where())
  expect("bike: Area, rode into Petalburg City", MUS.PETALBURG, 0)
  setFromField("bike: Area to Theme while riding", false)
  expect("bike: Theme again, still riding", MUS.CYCLING, MUS.CYCLING)
  toggleBike()
  F.check("bike: dismounted", not onBike(), where())
  expect("bike: Theme, on foot in Petalburg City", MUS.PETALBURG, 0)
  setFromField("bike: Theme to Area on foot", true)
  expect("bike: Area, on foot", MUS.PETALBURG, 0)
  toggleBike()
  F.check("bike: mounted in Area", onBike(), where())
  expect("bike: Area, mounted", MUS.PETALBURG, 0)
  F.check("bike: rode back to Route 102", intoRoute102(), where())
  expect("bike: Area, rode onto Route 102", MUS.ROUTE101, 0)

  local saved = driveSave()
  F.check("bike: saved on the bike in Area", saved == "done", saved)
  softReset()
  continueGame("bike: Area", ROUTE102)
  F.check("bike: still on the bike after Continue", onBike(), where())
  expect("bike: Area, after Continue", MUS.ROUTE101)
  setFromField("bike: Area to Theme after Continue", false)
  expect("bike: Theme after Continue", MUS.CYCLING, MUS.CYCLING)

  -- The main menu's Options screen stores the option and nothing else: the save still holds the
  -- cycling theme as its saved music.
  saved = driveSave()
  F.check("bike: saved on the bike in Theme", saved == "done", saved)
  softReset()
  if setFromMainMenu("bike: main menu Theme to Area", true) then
    continueGame("bike: main menu Area", ROUTE102)
    F.check("bike: on the bike after the main-menu change", onBike(), where())
    expect("bike: Area chosen on the main menu", MUS.ROUTE101)
    F.shot("bike_main_menu_area")
    toggleBike()
    F.check("bike: dismounted after the main-menu change", not onBike(), where())
    expect("bike: on foot after the main-menu change", MUS.ROUTE101, 0)
    setFromField("bike: Area to Theme on foot", false)
    expect("bike: Theme on foot plays the route", MUS.ROUTE101, 0)
  end

  end

  if wanted("surf") then
  -- ---- surf -------------------------------------------------------------------------------
  F.L("== surf ==")
  setFromField("surf: Area before Surf", true)
  F.check("surf: below the Petalburg pond", scriptWarp(PETALBURG, 22, 9), where())
  expect("surf: on foot in Petalburg City", MUS.PETALBURG, 0)
  F.face("Up"); F.idle(20)
  for _ = 1, 8 do
    F.press("A", 2); F.idle(40)
    if surfing() then break end
  end
  F.idle(200)
  if F.check("surf: on the water", surfing() and hasControl(), where()) then
    expect("surf: Area, surfing", MUS.PETALBURG, 0)
    F.shot("surf_area")
    setFromField("surf: Area to Theme on the water", false)
    expect("surf: Theme, surfing", MUS.SURF, 0)
    setFromField("surf: Theme to Area on the water", true)
    expect("surf: Area again, surfing", MUS.PETALBURG, 0)
    setFromField("surf: back to Theme on the water", false)
    expect("surf: Theme again, surfing", MUS.SURF, 0)
    saved = driveSave()
    F.check("surf: saved on the water in Theme", saved == "done", saved)
    softReset()
    if setFromMainMenu("surf: main menu Theme to Area", true) then
      continueGame("surf: main menu Area", PETALBURG)
      F.check("surf: on the water after Continue", surfing(), where())
      expect("surf: Area chosen on the main menu", MUS.PETALBURG, 0)
      setFromField("surf: Area to Theme after Continue", false)
      expect("surf: Theme after Continue", MUS.SURF, 0)
    end
    F.check("surf: stepped ashore", hold("Down", function() return not surfing() and hasControl() end, 600), where())
    expect("surf: ashore", MUS.PETALBURG, 0)
  else
    F.shot("surf_refused")
  end

  end

  if wanted("night") then
  -- ---- Fallarbor night track ----------------------------------------------------------------
  F.L("== night ==")
  setFromField("night: Area before Fallarbor", true)
  setClock(DAY_HOUR)
  F.check("night: in Fallarbor Town by day", scriptWarp(FALLARBOR, 17, 10), where())
  expect("night: day track on foot", MUS.FALLARBOR, 0)
  toggleBike()
  F.check("night: mounted in Fallarbor Town", onBike(), where())
  expect("night: Area, mounted by day", MUS.FALLARBOR, 0)
  setClock(NIGHT_HOUR)
  F.idle(240)
  F.L("  after the clock rolled over: playing " .. musName(playingSong()))
  setFromField("night: Area to Theme after nightfall", false)
  expect("night: Theme after nightfall", MUS.CYCLING, MUS.CYCLING)
  setFromField("night: Theme to Area after nightfall", true)
  expect("night: Area after nightfall", MUS.RG_MT_MOON, 0)
  F.shot("night_area_fallarbor")
  F.check("night: rode onto Route 113", intoRoute113(), where())
  expect("night: Route 113 has no night track", MUS.ROUTE113, 0)
  F.check("night: rode back into Fallarbor Town", intoFallarbor(), where())
  expect("night: Area, rode in at night", MUS.RG_MT_MOON, 0)
  -- Day breaks while the night track plays; Theme must still take over at once (#1007's mirror).
  setClock(DAY_HOUR)
  F.idle(240)
  F.L("  after daybreak: playing " .. musName(playingSong()))
  setFromField("night: Area to Theme after daybreak", false)
  expect("night: Theme after daybreak", MUS.CYCLING, MUS.CYCLING)
  setClock(NIGHT_HOUR)
  F.check("night: Theme, rode onto Route 113", intoRoute113(), where())
  F.check("night: Theme, rode back into Fallarbor Town", intoFallarbor(), where())
  expect("night: Theme, rode in at night", MUS.RG_MT_MOON, 0)
  toggleBike()
  F.check("night: dismounted", not onBike(), where())
  expect("night: on foot at night", MUS.RG_MT_MOON, 0)

  -- Through the Pokemon Center door and back at night.
  F.check("night: below the Pokemon Center door", scriptWarp(FALLARBOR, 14, 8), where())
  expect("night: warped in at night", MUS.RG_MT_MOON, 0)
  F.check("night: inside the Pokemon Center", hold("Up", function() return not mapIs(FALLARBOR) and hasControl() end, 900), where())
  expect("night: Pokemon Center", MUS.POKE_CENTER, 0)
  F.check("night: back outside", hold("Down", function() return mapIs(FALLARBOR) and hasControl() end, 900), where())
  expect("night: outside again at night", MUS.RG_MT_MOON, 0)
  F.shot("night_fallarbor_door")
  saved = driveSave()
  F.check("night: saved in Fallarbor Town at night", saved == "done", saved)
  softReset()
  continueGame("night", FALLARBOR)
  expect("night: Continue at night", MUS.RG_MT_MOON, 0)
  end

  if wanted("takeover") then
  -- ---- Goldenrod City under Team Rocket (#1037) -----------------------------------------------
  -- The city state is set up; the music comes from the city's own trigger row at y = 26, walked over.
  F.L("== takeover ==")
  setClock(DAY_HOUR)
  local function setCityState(v)
    local b = { 0x16 }; le16(b, VAR_GOLDENROD_CITY_STATE); le16(b, v); b[#b + 1] = 0x02
    runScript(b)
  end
  local function overTrigger() return hold("Up", function() local _, y = F.pos(); return mapIs(GOLDENROD) and y <= 24 end) end
  if not areaOption() then setFromField("takeover: Area before Goldenrod", true) end
  setCityState(6)
  F.check("takeover: below the music trigger in Goldenrod City", scriptWarp(GOLDENROD, 33, 29), where())
  expect("takeover: the city's own track before the trigger", MUS.HG_GOLDENROD, 0)
  F.check("takeover: walked over the trigger", overTrigger(), where())
  expect("takeover: the trigger starts the takeover theme", MUS.HG_ROCKET_TAKEOVER, MUS.HG_ROCKET_TAKEOVER)
  toggleBike()
  F.check("takeover: mounted in Area", onBike(), where())
  expect("takeover: Area, mounted", MUS.HG_ROCKET_TAKEOVER, MUS.HG_ROCKET_TAKEOVER)
  toggleBike()
  F.check("takeover: dismounted in Area", not onBike(), where())
  expect("takeover: Area, dismounted", MUS.HG_ROCKET_TAKEOVER, MUS.HG_ROCKET_TAKEOVER)
  F.shot("takeover_dismounted")
  for n = 1, 3 do
    toggleBike(); toggleBike()
  end
  F.check("takeover: on foot after three more rides", not onBike(), where())
  expect("takeover: Area, after three more rides", MUS.HG_ROCKET_TAKEOVER, MUS.HG_ROCKET_TAKEOVER)
  -- Leaving the city ends the theme (#204), on the bike as on foot.
  toggleBike()
  F.check("takeover: rode out to Route 34", hold("Down", function() local _, y = F.pos(); return mapIs(ROUTE34) and y >= 2 end, 2400), where())
  expect("takeover: Area, Route 34 on the bike", MUS.HG_ROUTE34, 0)
  toggleBike()
  F.check("takeover: dismounted on Route 34", not onBike(), where())
  expect("takeover: Route 34 on foot", MUS.HG_ROUTE34, 0)

  -- Theme: the cycling theme replaces the takeover theme, as it replaces any other saved track.
  setFromField("takeover: Area to Theme", false)
  F.check("takeover: below the trigger again", scriptWarp(GOLDENROD, 33, 29), where())
  F.check("takeover: walked over the trigger in Theme", overTrigger(), where())
  expect("takeover: Theme, on foot past the trigger", MUS.HG_ROCKET_TAKEOVER, MUS.HG_ROCKET_TAKEOVER)
  toggleBike()
  F.check("takeover: mounted in Theme", onBike(), where())
  expect("takeover: Theme, mounted", MUS.HG_CYCLING, MUS.HG_CYCLING)
  toggleBike()
  F.check("takeover: dismounted in Theme", not onBike(), where())
  expect("takeover: Theme, dismounted", MUS.HG_GOLDENROD, 0)
  -- Riding over the trigger in Theme: the script's track takes over from the cycling theme and
  -- outlives the ride.
  F.check("takeover: below the trigger a third time", scriptWarp(GOLDENROD, 33, 29), where())
  toggleBike()
  F.check("takeover: mounted below the trigger in Theme", onBike(), where())
  expect("takeover: Theme, mounted below the trigger", MUS.HG_CYCLING, MUS.HG_CYCLING)
  F.check("takeover: rode over the trigger in Theme", overTrigger(), where())
  expect("takeover: Theme, rode over the trigger", MUS.HG_ROCKET_TAKEOVER, MUS.HG_ROCKET_TAKEOVER)
  toggleBike()
  F.check("takeover: dismounted past the trigger in Theme", not onBike(), where())
  expect("takeover: Theme, dismounted after riding over the trigger", MUS.HG_ROCKET_TAKEOVER, MUS.HG_ROCKET_TAKEOVER)

  -- The story is over: the trigger is silent and the bike behaves as in any other city.
  setCityState(11)
  F.check("takeover: Goldenrod City after the story", scriptWarp(GOLDENROD, 33, 29), where())
  F.check("takeover: walked over the silent trigger", overTrigger(), where())
  expect("takeover: after the story, on foot", MUS.HG_GOLDENROD, 0)
  toggleBike()
  expect("takeover: after the story, Theme, mounted", MUS.HG_CYCLING, MUS.HG_CYCLING)
  toggleBike()
  expect("takeover: after the story, Theme, dismounted", MUS.HG_GOLDENROD, 0)
  setFromField("takeover: Theme to Area after the story", true)
  toggleBike()
  F.check("takeover: mounted after the story", onBike(), where())
  expect("takeover: after the story, Area, mounted", MUS.HG_GOLDENROD, 0)
  toggleBike()
  F.check("takeover: dismounted after the story", not onBike(), where())
  expect("takeover: after the story, Area, dismounted", MUS.HG_GOLDENROD, 0)
  F.check("takeover: the field is walkable", F.step("Up") or F.step("Down") or F.step("Left") or F.step("Right"), where())
  end

  if wanted("warps") then
  -- ---- door, battle, Fly and whiteout after riding (Theme unless stated) -------------------
  F.L("== warps ==")
  setClock(DAY_HOUR)
  if areaOption() then setFromField("warps: Theme", false) end
  wipeParty()
  giveMon(SPECIES_PIDGEOT, 100, { MOVE_FLY, MOVE_TACKLE })
  setFlags({ FLAG_SYS_POKEMON_GET, FLAG_BADGE05_GET + 1, FLAG_VISITED_PETALBURG })
  F.check("warps: below the Pokemon Center door", scriptWarp(PETALBURG, 20, 17), where())
  toggleBike()
  expect("warps: Theme, mounted below the door", MUS.CYCLING, MUS.CYCLING)
  F.check("warps: rode in through the door", hold("Up", function() return not mapIs(PETALBURG) and hasControl() end), where())
  F.check("warps: on foot inside", not onBike(), where())
  expect("warps: Pokemon Center after riding in", MUS.POKE_CENTER, 0)
  F.check("warps: walked back out", hold("Down", function() return mapIs(PETALBURG) and hasControl() end), where())
  expect("warps: Petalburg on foot after the door", MUS.PETALBURG, 0)
  F.step("Down")

  -- A battle on the bike returns to the cycling theme in Theme and to the area's song in Area.
  for _, area in ipairs({ false, true }) do
    local mode = area and "Area" or "Theme"
    if areaOption() ~= area then setFromField("warps: " .. mode .. " before the battle", area) end
    toggleBike()
    F.check("warps: " .. mode .. ", mounted for the battle", onBike(), where())
    local outcome, back = battle("warps_battle_" .. mode, SPECIES_MAGIKARP, 5)
    F.check("warps: " .. mode .. ", the battle on the bike is won and the field returns", outcome == OUT_WON and back,
      string.format("outcome=%d cb2=%08X", outcome, F.cb2()))
    F.check("warps: " .. mode .. ", still riding after the battle", onBike(), where())
    expect("warps: " .. mode .. ", after the battle on the bike", area and MUS.PETALBURG or MUS.CYCLING,
      area and 0 or MUS.CYCLING)
    toggleBike()
    expect("warps: " .. mode .. ", dismounted after the battle", MUS.PETALBURG, 0)
  end
  setFromField("warps: back to Theme", false)

  -- Fly while riding: Petalburg to Petalburg through the real party menu and fly map.
  toggleBike()
  expect("warps: Theme, mounted before Fly", MUS.CYCLING, MUS.CYCLING)
  if F.check("warps: Fly map opens from the party menu", flyFromParty()) then
    F.shot("warps_fly_map")
    tap("A")
    for _ = 1, 30 do if not inFlyMap() then break end; tap("A") end
    local landed = false
    for _ = 1, 900 do
      if not inFlyMap() and mapIs(PETALBURG) and hasControl() then landed = true; break end
      F.idle(1)
    end
    F.check("warps: landed in Petalburg City", landed, where())
    F.L("  warps: after Fly riding=" .. tostring(onBike()))
    expect("warps: after Fly, the map's own song", headerMusic(), 0)
    F.shot("warps_after_fly")
    if onBike() then toggleBike() end
    F.check("warps: on foot after Fly", not onBike(), where())
    expect("warps: on foot after Fly", MUS.PETALBURG, 0)
  end

  -- White out while riding with the cycling theme saved.
  wipeParty()
  giveMon(SPECIES_ELECTRODE, 50, { MOVE_EXPLOSION })
  F.check("warps: back on Route 102", scriptWarp(ROUTE102, 3, 9), where())
  toggleBike()
  expect("warps: Theme, mounted before the whiteout", MUS.CYCLING, MUS.CYCLING)
  local outcome, back = battle("warps_whiteout", SPECIES_MAGIKARP, 5)
  F.check("warps: Explosion draws and the field returns", outcome == OUT_DREW and back,
    string.format("outcome=%d cb2=%08X", outcome, F.cb2()))
  F.check("warps: on foot after the whiteout", not onBike(), where())
  expect("warps: after the whiteout, the map's own song", headerMusic(), 0)
  F.shot("warps_after_whiteout")
  F.check("warps: the field is walkable after the whiteout",
    F.step("Down") or F.step("Up") or F.step("Left") or F.step("Right"), where())
  end

  F.check("no crash screen", not F.reportCrash("end"))
  F.finish()
end)
