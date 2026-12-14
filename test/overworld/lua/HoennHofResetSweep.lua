-- Soft resets and power cuts at a spread of frame offsets across the whole Hoenn Hall of Fame
-- sequence, which is the one region HofCreditsMash only reset at three points of (2, 40 and 400
-- frames into the induction screen) and ResetTransitStress never swept at all.
--
-- The sequence is: the champion battle in EverGrandeCity_ChampionsRoom, the post-battle scene
-- (Birch rates the Pokedex, the rival, Wallace), the warp into EverGrandeCity_HALL_OF_FAME, the
-- walk in with Wallace and the record machine, GameClear, then the induction screen, which saves
-- (TrySavingData(SAVE_HALL_OF_FAME): a full save slot, 14 sectors, then the two Hall of Fame
-- sectors), shows each Pokemon, and soft resets to the title because the credits were dropped.
--
-- Segment A plays the real champion battle. The league is armed one step short, the room's own
-- ON_FRAME scene starts the fight, and every button press is A on the real battle menu while the
-- foe is held at 1 HP so the KO comes from the player's own move (the same engine faint path
-- LeagueLossRetry and BattleUiStress use). One case carries the win all the way through the
-- ceremony and the save; the others cut the power or hold the reset chord partway through the
-- post-battle scene and the walk to the room, where nothing has saved yet.
--
-- Segment B is the offset sweep. It warps onto the tile the Champion's room warps to and lets the
-- room's own script run the induction. One calibration run records the frame of every landmark
-- (the induction screen, the first frame of the flash write, every slot sector by its footer id,
-- both Hall of Fame sectors, the end of the write) and the sweep then cuts at offsets taken from
-- that timeline: before the write, inside each sector of it, inside each Hall of Fame sector, and
-- after it, plus soft resets through the walk-in, the speeches and the record displays.
--
-- The first two party levels encode the trial number. After reboot they identify the save
-- that loaded, even in the every-frame sweep with more than 255 trials. Each trial checks what a
-- half-written save would break: a committed save means the Hall of Fame game stat went up by one,
-- the champion flags are set and the Elite Four is reset for a rematch; a lost save means the stat,
-- the party marker and the flags are all exactly what they were. The main menu's status must be OK
-- or "previous save loaded", never CORRUPT or EMPTY, and the save-error window may only appear for
-- a cut that really landed inside the write.
--
-- Segment C opens HALL OF FAME at the Oldale Center PC with real input and reads the records the
-- viewer loaded. It decodes the two levels to check for duplicated, garbled or misplaced records.
--
-- Segment D is two inductions back to back with a cut in the second, and segment E cuts the power
-- during the post-Hall-of-Fame warp home (Birch's doorstep scene and Mom's call), which saves
-- nothing, so Continue must land there again with the record untouched.
--
-- Segment F sweeps the write of the Kanto and Johto inductions as well, because Kanto's screen is
-- the other file (hall_of_fame_frlg.c) and Johto's runs from a third room, while both write the
-- same two Hall of Fame sectors behind the same save slot.
--
-- PW_HOF_ONLY=<text> runs matching segments ("A" to "F"). PW_HOF_SEED=<n> reseeds the
-- mash. PW_HOF_STEP=<n> keeps every n-th frame offset of the save slot write (default 4, which
-- cuts about four times inside each of its fourteen sectors; 1 sweeps every frame of it). Every
-- frame of the Hall of Fame sectors is cut whatever the step is. PW_HOF_TAMPER=dup|garble|state is
-- the control: `dup` copies one loaded record over the next, `garble` changes a Pokemon inside the
-- newest record, and `state` puts the Hall of Fame stat, the game-clear flag and the SaveBlock3
-- markers back by hand after a committed save. Each one must fail only its own assertions.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/HoennHofResetSweep.lua <rom> --env PW_MAX_FRAMES=900000

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "HoennHofResetSweep")

local ONLY = os.getenv("PW_HOF_ONLY")
local SEED = tonumber(os.getenv("PW_HOF_SEED") or "") or 1411
local STEP = tonumber(os.getenv("PW_HOF_STEP") or "") or 4
local TAMPER = os.getenv("PW_HOF_TAMPER")

local HUB_GROUP = 100
local HOENN_HOF = { 16, 11, 7, 16 }       -- EverGrandeCity_HallOfFame, the Champion's room arrival
local HOENN_CHAMP = { 16, 4 }             -- EverGrandeCity_ChampionsRoom
local KANTO_HOF = { 35, 80, 5, 12 }       -- PokemonLeague_HallOfFame_Frlg, the Champion's room arrival
local JOHTO_HOF = { 99, 10, 5, 12 }       -- JohtoPokemonLeague_HallOfFame, the Champion's room arrival (warp 0)
local OLDALE_PC = { 2, 2, 10, 2 }         -- the Center counter PC, approached from below
local VIRIDIAN_PC = { 39, 4, 11, 2 }      -- the Kanto viewer's PC
local LITTLEROOT = { 0, 9 }
local PALLET = { 37, 0 }
local NEW_BARK = { 75, 0 }

local PARTY_SIZE = 6
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local SENTINEL = 0xFFFF
local ST_EMPTY, ST_OK, ST_CORRUPT, ST_ERROR = 0, 1, 2, 0xFF
local STATUS_NAME = { [ST_EMPTY] = "EMPTY", [ST_OK] = "OK", [ST_CORRUPT] = "CORRUPT", [ST_ERROR] = "ERROR" }

local SEC_ID, SEC_SIGNATURE, SEC_COUNTER = 4084, 4088, 4092
local SECTOR_SIGNATURE = 0x8012025
local NUM_SECTORS_PER_SLOT = 14
local GAME_STAT_ENTERED_HOF = 10

local FLAG_SYS_GAME_CLEAR = 0x94C
local FLAG_IS_CHAMPION = 0x967
local FLAG_KANTO_CHAMPION, FLAG_JOHTO_CHAMPION, FLAG_HOENN_CHAMPION = 0xA48, 0xA49, 0xA4A
local FLAG_DEFEATED_ELITE_4_SIDNEY = 0x4FB
local BADGES_HOENN = 0x94F
local VAR_ELITE_4_STATE = 0x409C
local VAR_LEAGUE_STATE = 0xA080 + 0x3B
local MONEY = 123456

-- The region whose Hall of Fame the trials are inducting into. Hoenn is the subject of this
-- suite; Kanto and Johto are swept too because their induction screens are the other file
-- (hall_of_fame_frlg.c for Kanto) writing the same two flash sectors.
local HOENN = { name = "Hoenn", hof = HOENN_HOF, land = LITTLEROOT, flag = FLAG_HOENN_CHAMPION, e4Reset = true }
local KANTO = { name = "Kanto", hof = KANTO_HOF, land = PALLET, flag = FLAG_KANTO_CHAMPION }
local JOHTO = { name = "Johto", hof = JOHTO_HOF, land = NEW_BARK, flag = FLAG_JOHTO_CHAMPION,
                arm = function() F.w16(F.sb3() + S.SaveBlock3.regionVars + (VAR_LEAGUE_STATE - 0xA000) * 2, 6) end }
local R = HOENN

local SPECIES_RAYQUAZA, MOVE_SWIFT = 384, 129
local MON_LEVEL = S.Pokemon.level
local USM_ICO_SAVE = 7
local BUTTONS = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }

-- ------------------------------------------------------------------ RAM helpers

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function mapIs(g, m) return F.grp() == g and F.mapn() == m end

local function flagAddr(id)
  if id >= 0x6000 and id < 0x6400 then
    local o = id - 0x6000
    return F.sb3() + S.SaveBlock3.johtoFlags + o // 8, 1 << (o % 8)
  end
  return F.sb1() + S.SaveBlock1.flags + id // 8, 1 << (id % 8)
end
local function flagGet(id) local a, b = flagAddr(id); return F.r8(a) & b ~= 0 end
local function flag(id, on)
  local a, b = flagAddr(id)
  F.w8(a, on and (F.r8(a) | b) or (F.r8(a) & (~b & 255)))
end

local function varAddr(id)
  if id >= 0xA000 then return F.sb3() + S.SaveBlock3.regionVars + (id - 0xA000) * 2 end
  return F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2
end
local function varGet(id) return F.r16(varAddr(id)) end
local function var(id, v) F.w16(varAddr(id), v) end

local function key32() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ key32()) end
local function gameStat(i) return F.r32(F.sb1() + S.SaveBlock1.gameStats + i * 4) ~ key32() end
local function hofCount() return gameStat(GAME_STAT_ENTERED_HOF) end

-- SaveBlock3 does not live in one sector: 116 bytes of it ride in every sector of the slot, so a
-- half-written slot that still loaded could pair SaveBlock1 from one save with SaveBlock3 from
-- another. These two markers sit in different chunks (the last Johto flag byte is in sector 7's,
-- the Johto trainer flag byte in sector 11's) and must always travel with the rest of the save.
local SB3_MARK_A = S.SaveBlock3.johtoFlags + 127
local SB3_MARK_B = S.SaveBlock3.johtoTrainerFlags + 100
local function sb3Mark(a, b)
  F.w8(F.sb3() + SB3_MARK_A, a)
  F.w8(F.sb3() + SB3_MARK_B, b)
end

local function monAddr(i) return S.gParties + i * S.Pokemon.size end
local function partyCount() return F.r8(S.gPartiesCount) end
-- Each level is one byte. Use the range 20..100 on two party members to keep markers
-- unique past trial 255. The original pair of level 100s represents the initial save.
local LEVELS = 81
local function decodeMark(first, second)
  if first < 20 or first > 100 or second < 20 or second > 100 then return -1 end
  return (100 - second) * LEVELS + (100 - first)
end
local function partyMark()
  return decodeMark(F.r8(monAddr(0) + MON_LEVEL), F.r8(monAddr(1) + MON_LEVEL))
end
local function setPartyMark(mark)
  assert(mark >= 0 and mark < LEVELS * LEVELS, "trial marker out of range")
  F.w8(monAddr(0) + MON_LEVEL, 100 - mark % LEVELS)
  F.w8(monAddr(1) + MON_LEVEL, 100 - mark // LEVELS)
end
local function badges()
  local n = 0
  for i = 0, 7 do if flagGet(BADGES_HOENN + i) then n = n + 1 end end
  return n
end
local function e4Armed()
  if varGet(VAR_ELITE_4_STATE) ~= 4 then return false end
  for i = 0, 3 do if not flagGet(FLAG_DEFEATED_ELITE_4_SIDNEY + i) then return false end end
  return true
end
local function e4Reset()
  if varGet(VAR_ELITE_4_STATE) ~= 0 then return false end
  for i = 0, 3 do if flagGet(FLAG_DEFEATED_ELITE_4_SIDNEY + i) then return false end end
  return true
end
local function champState()
  return string.format("clear=%s champ=%s %s=%s e4=%d%s",
    tostring(flagGet(FLAG_SYS_GAME_CLEAR)), tostring(flagGet(FLAG_IS_CHAMPION)),
    R.name, tostring(flagGet(R.flag)), varGet(VAR_ELITE_4_STATE), e4Reset() and " (reset)" or "")
end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
-- Control must hold: Littleroot's doorstep scene starts a frame or two after the field comes up.
local function awaitControl(budget, calmFor)
  local calm = 0
  for i = 1, budget or 4000 do
    calm = hasControl() and calm + 1 or 0
    if calm >= (calmFor or 30) then return true end
    if calm == 0 and i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end

local rngState = SEED
local function rnd(n)
  rngState = (rngState * 1103515245 + 12345) & 0x7FFFFFFF
  return rngState % n
end

-- ------------------------------------------------------------- script injection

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
-- warp group num 0xFF x y; waitstate; end
local function warpScript(g, n, x, y, tag)
  local b = { 0x39, g, n, 0xFF }
  le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 400 do
    F.idle(4)
    if F.reportCrash("warp_" .. tostring(tag)) then return false end
    if mapIs(g, n) and F.ow() then return true end
  end
  F.L(string.format("  warp to %d.%d failed: at %s cb2=%08X", g, n, where(), F.cb2()))
  return false
end
local function giveMon(species, level, move)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for _, m in ipairs({ move, 0, 0, 0 }) do le16(b, m) end
  b[#b + 1] = 0x02
  local before = partyCount()
  runScript(b); F.idle(30)
  return partyCount() == before + 1
end

-- ------------------------------------------------------------------ front end

local function findTask(fn)
  for i = 0, S.Task.count - 1 do
    local t = S.gTasks + i * S.Task.stride
    if F.r8(t + S.Task.isActive) ~= 0 and (F.r32(t + S.Task.func) & ~1) == (fn & ~1) then return t end
  end
end

local function isFrontEnd(c)
  return c == S.MainCB2_Intro or c == S.CB2_InitCopyrightScreenAfterBootup
    or c == S.MainCB2_WorldTitleScreen or c == S.CB2_InitMainMenu or c == S.CB2_MainMenu
    or c == S.CB2_InitTitleScreen
end
local function isHof(c)
  return c == S.CB2_DoHallOfFameScreen or c == S.CB2_DoHallOfFameScreenFrlg
    or c == S.CB2_HallOfFame or c == S.CB2_HofIdle
end

-- Reach the main menu with real input and report what it says before anything is pressed on it.
local MASH = { "A", "B", "Start", "Select" }
local function toMainMenu(tag)
  local menu, errSeen = nil, false
  for f = 1, 12000 do
    if f % 300 == 0 and F.noteCrash(tag .. "_menu") then break end
    menu = findTask(S.Task_HandleMainMenuInput)
    if menu then break end
    if findTask(S.Task_WaitForSaveFileErrorWindow) then
      if not errSeen then
        errSeen = true
        -- The task starts before the window is visible. Let the warning finish
        -- printing before taking its screenshot and pressing A.
        for _ = 1, 240 do
          if F.r32(S.sFirstTextPrinter) == 0 then break end
          F.idle(1)
        end
        F.idle(2) -- Let the last window copy reach the screen.
        F.shot(tag .. "_save_error")
      end
      joypad.set({ A = true }); emu.frameadvance(); joypad.set({}); F.idle(8)
    else
      local b = MASH[(f // 20) % #MASH + 1]
      if f % 20 < 2 then joypad.set({ [b] = true }) else joypad.set({}) end
      emu.frameadvance()
    end
  end
  joypad.set({})
  if not menu then F.shot(tag .. "_no_menu"); return nil end
  F.idle(20)
  menu = findTask(S.Task_HandleMainMenuInput)
  if not menu then return nil end
  local v = { status = F.r16(S.gSaveFileStatus), err = errSeen,
              rows = F.r16(menu + S.Task.data + 24), counter = F.r32(S.gSaveCounter) }
  F.L(string.format("  %s: main menu status=%s error window=%s rows=%d counter=%d", tag,
    STATUS_NAME[v.status] or tostring(v.status), tostring(v.err), v.rows, v.counter))
  return v
end

-- CONTINUE is row 0 whenever a save exists.
local function continueToField(tag)
  F.press("A", 2)
  for _ = 1, 4000 do if F.ow() then break end F.idle(1) end
  if not F.ow() then F.shot(tag .. "_no_field"); return false end
  return true
end

local function rebootIfNeeded() client.reboot_core(); F.idle(60) end

-- ---------------------------------------------------------------- the ceremony

-- One induction, driven frame by frame from here so a cut can land on an exact frame. plan.when
-- is asked every frame and returns true to cut; plan.kind is "power" (reboot) or "reset" (hold the
-- A+B+Start+Select chord, which the save disables, until the game actually leaves).
local function runCeremony(tag, plan, budget, mash)
  local st = { f = 0, writeFrames = 0, hofSectorFrames = 0, timeline = {}, hofIds = {} }
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  local c0 = F.r32(S.gSaveCounter)
  local lastKey, nextShot = nil, 4000
  while st.f < budget do
    local c = F.cb2()
    if isHof(c) and not st.screenAt then st.screenAt = st.f end
    local started = F.r32(S.gSaveCounter) ~= c0
    local done = F.r16(S.gSaveAttemptStatus) ~= SENTINEL
    if started and not st.writeAt then st.writeAt = st.f end
    if started and not done then
      local p = F.r32(S.gReadWriteSector)
      if p >= 0x02000000 and p < 0x02040000 and F.r32(p + SEC_SIGNATURE) == SECTOR_SIGNATURE then
        local counter = F.r32(p + SEC_COUNTER)
        local id = F.r16(p + SEC_ID)
        st.wrPhase = (counter == 0) and "hof" or "slot"
        st.wrId = id
        if st.wrPhase == "hof" then
          st.hofSectorFrames = st.hofSectorFrames + 1
          st.hofAt = st.hofAt or st.f
        end
        local k = st.wrPhase .. ":" .. id
        if k ~= lastKey then
          lastKey = k
          if st.wrPhase == "hof" then st.hofIds[#st.hofIds + 1] = id end
          st.timeline[#st.timeline + 1] = { f = st.f, w = st.writeFrames, phase = st.wrPhase, id = id }
        end
      end
      st.writeFrames = st.writeFrames + 1
    end
    if done and not st.doneAt then
      st.doneAt = st.f
      st.writeSpan = st.writeFrames
      st.attempt = F.r16(S.gSaveAttemptStatus)
    end
    if not st.cut and plan and plan.when(st) then
      st.cut = true
      st.cutAt = st.f
      st.cutPhase = st.writeAt and (st.doneAt and "after" or (st.wrPhase or "write")) or
        (st.screenAt and "screen" or "ceremony")
      st.cutId = st.wrId
      st.cutWriteFrame = st.writeFrames
      st.cutCb2 = c
      if plan.shot then F.shot(tag .. "_at_cut") end
      if plan.kind == "power" then
        client.reboot_core()
        break
      else
        local held = 0
        repeat
          joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance()
          held = held + 1
        until held >= 10 and (isFrontEnd(F.cb2()) or held >= 4000)
        joypad.set({})
        st.resetHeld = held
        st.f = st.f + held
        if isFrontEnd(F.cb2()) then st.frontEnd = F.cb2(); break end
      end
    end
    if isFrontEnd(c) then st.frontEnd = c; break end
    if st.f >= nextShot then nextShot = nextShot + 4000; F.shot(string.format("%s_%05d", tag, st.f)) end
    if st.f % 600 == 599 and F.noteCrash(tag .. "_f" .. st.f) then break end
    -- One frame per pass either way, so a frame offset means the same thing in both modes.
    if mash then
      if (st.holdLeft or 0) <= 0 then
        st.holdBtn = (rnd(10) < 7) and BUTTONS[rnd(#BUTTONS) + 1] or nil
        st.holdLeft = 2 + rnd(5)
      end
      st.holdLeft = st.holdLeft - 1
      joypad.set(st.holdBtn and { [st.holdBtn] = true } or {})
    else
      if st.f % 12 < 2 then joypad.set({ A = true }) else joypad.set({}) end
    end
    emu.frameadvance()
    st.f = st.f + 1
  end
  joypad.set({})
  return st
end

local function describeTimeline(st)
  local parts = {}
  for _, e in ipairs(st.timeline) do
    parts[#parts + 1] = string.format("%s@w%d=%s:%d", e.phase, e.w, e.phase, e.id)
  end
  return table.concat(parts, " ")
end

-- ------------------------------------------------------------------ one trial

local committed = {}        -- trial numbers that reached flash, in order
local trialNo = 0

local function snapshot()
  return { stat = hofCount(), mark = partyMark(), n = partyCount(), money = F.money(),
           badges = badges(), clear = flagGet(FLAG_SYS_GAME_CLEAR), champ = flagGet(FLAG_IS_CHAMPION),
           hoenn = flagGet(R.flag), e4 = varGet(VAR_ELITE_4_STATE),
           sb3a = F.r8(F.sb3() + SB3_MARK_A), sb3b = F.r8(F.sb3() + SB3_MARK_B),
           heal = F.r32(F.sb1() + S.SaveBlock1.lastHealLocation) }
end

-- plan.when is built from the calibration numbers by the caller.
local function trial(tag, plan, mash, budget)
  trialNo = trialNo + 1
  local mark = trialNo
  awaitControl(4000, 4)
  local before = snapshot()
  if R.arm then R.arm() end
  if not F.check(tag .. ": Hall of Fame room reached", warpScript(R.hof[1], R.hof[2], R.hof[3], R.hof[4], tag), where()) then
    return nil
  end
  setPartyMark(mark)
  -- Mix in the high byte so trials 256 apart also have different SaveBlock3 markers.
  local byteA, byteB = mark & 0xFF, ((mark * 7) ~ (mark >> 8)) & 0xFF
  sb3Mark(byteA, byteB)
  local st = runCeremony(tag, plan, budget or 40000, mash)
  F.L(string.format("  %s: screen@%s write@%s span=%s done@%s cut@%s(%s id=%s wf=%s) front=%08X f=%d",
    tag, tostring(st.screenAt), tostring(st.writeAt), tostring(st.writeSpan), tostring(st.doneAt),
    tostring(st.cutAt), tostring(st.cutPhase), tostring(st.cutId), tostring(st.cutWriteFrame),
    st.frontEnd or 0, st.f))
  if #st.timeline > 0 then F.L("    sectors: " .. describeTimeline(st)) end
  if plan then
    F.check(tag .. ": the cut fired", st.cut == true, string.format("f=%d", st.f))
    if plan.kind == "reset" then
      F.check(tag .. ": the reset chord bit", (st.resetHeld or 9999) < 4000, "held " .. tostring(st.resetHeld))
    end
  end
  if F.reportCrash(tag .. "_after_cut") then F.check(tag .. ": no crash screen", false); return nil end

  if plan and plan.kind == "power" then F.idle(60) else F.idle(30) end
  local menu = toMainMenu(tag)
  if not F.check(tag .. ": the main menu came up", menu ~= nil) then return nil end
  F.check(tag .. ": the save loads whole or falls back to the previous one",
    menu.status == ST_OK or menu.status == ST_ERROR,
    "status=" .. (STATUS_NAME[menu.status] or tostring(menu.status)))
  F.check(tag .. ": CONTINUE is offered", menu.rows >= 2, "rows=" .. menu.rows)
  local tornCut = plan and plan.kind == "power" and st.writeAt ~= nil and st.doneAt == nil
  if not tornCut then
    F.check(tag .. ": no save error message for a cut outside the write", not menu.err,
      "phase=" .. tostring(st.cutPhase))
  end
  if not F.check(tag .. ": Continue reaches the field", continueToField(tag), string.format("cb2=%08X", F.cb2())) then
    return nil
  end
  F.idle(60)
  -- Read the landing before any input: the first Hoenn induction answers it with Birch's doorstep
  -- scene, which walks the player into his lab, so a position read after awaitControl is his lab.
  local lx, ly = F.pos()
  local landing = string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), lx, ly)
  local landedHome = mapIs(R.land[1], R.land[2])
  local ctl = awaitControl(9000)
  F.check(tag .. ": control returns after Continue", ctl, string.format("%s lock=%d script=%d",
    where(), F.r8(S.sLockFieldControls), F.r8(S.sGlobalScriptContextStatus)))
  F.shot(tag .. "_continued")
  -- The control for the state checks: leave the written save alone and put the champion state back
  -- by hand, so the assertions that read it have to be the ones that fail.
  if TAMPER == "state" then
    F.w32(F.sb1() + S.SaveBlock1.gameStats + GAME_STAT_ENTERED_HOF * 4, before.stat ~ key32())
    flag(FLAG_SYS_GAME_CLEAR, false)
    sb3Mark(before.sb3a, before.sb3b)
    F.L("  " .. tag .. ": TAMPER put the Hall of Fame stat, the game-clear flag and SaveBlock3 back")
  end
  local after = snapshot()
  local saved = after.mark == mark
  F.L(string.format("  %s: %s -- landed %s, now %s stat %d->%d trial %d->%d money=%d badges=%d %s",
    tag, saved and "the save committed" or "the save was lost", landing, where(), before.stat, after.stat,
    before.mark, after.mark, after.money, after.badges, champState()))
  if saved then
    committed[#committed + 1] = mark
    F.check(tag .. ": a committed save counts one more Hall of Fame entry", after.stat == before.stat + 1,
      string.format("%d->%d", before.stat, after.stat))
    F.check(tag .. ": a committed save is a champion", after.clear and after.hoenn, champState())
    if R.e4Reset then
      F.check(tag .. ": a committed save reset the Elite Four for a rematch", e4Reset(), champState())
    end
    F.check(tag .. ": a committed save lands at the " .. R.name .. " respawn", landedHome, landing)
    F.check(tag .. ": a committed save carries this induction's SaveBlock3 with it",
      after.sb3a == byteA and after.sb3b == byteB,
      string.format("sb3=%02X,%02X want %02X,%02X", after.sb3a, after.sb3b, byteA, byteB))
  else
    F.check(tag .. ": a lost save counts no Hall of Fame entry", after.stat == before.stat,
      string.format("%d->%d", before.stat, after.stat))
    F.check(tag .. ": a lost save keeps the party it had", after.mark == before.mark and after.n == before.n,
      string.format("trial %d n=%d want trial %d n=%d", after.mark, after.n, before.mark, before.n))
    F.check(tag .. ": a lost save keeps the league where it was", after.e4 == before.e4,
      string.format("e4=%d want %d", after.e4, before.e4))
    F.check(tag .. ": a lost save keeps the champion flags it had",
      after.clear == before.clear and after.champ == before.champ and after.hoenn == before.hoenn, champState())
    F.check(tag .. ": a lost save keeps the SaveBlock3 the file had",
      after.sb3a == before.sb3a and after.sb3b == before.sb3b,
      string.format("sb3=%02X,%02X want %02X,%02X", after.sb3a, after.sb3b, before.sb3a, before.sb3b))
  end
  F.check(tag .. ": money and badges survive", after.money == before.money and after.badges == before.badges,
    string.format("money=%d/%d badges=%d/%d", after.money, before.money, after.badges, before.badges))
  F.check(tag .. ": the party is not empty", after.n > 0, "n=" .. after.n)
  F.check(tag .. ": the field is walkable", F.step("Down") or F.step("Up") or F.step("Left") or F.step("Right"), where())
  st.saved = saved
  st.mark = mark
  return st
end

-- --------------------------------------------------------------- the PC viewer

local HOF_TEAM_SIZE, HOF_MON_SPECIES, HOF_MON_LVL = 24 * 6, 8, 10
-- HALL_OF_FAME_MAX_TEAMS, not what fits: two sectors hold 55 teams but the game only ever keeps 50,
-- so reading past 50 would be reading the slack the game never writes.
local HOF_CAPACITY = 50

local HOF_MON_SIZE = 24
local SPECIES_HOF = SPECIES_RAYQUAZA
local SPECIES_RAYQUAZA_WRONG = SPECIES_RAYQUAZA + 1

local function hofTeamMarks()
  local buf = F.r32(S.gHoFSaveBuffer)
  local out, shape = {}, {}
  if buf < 0x02000000 or buf >= 0x02040000 then return out, buf, shape end
  for t = 0, HOF_CAPACITY - 1 do
    local base = buf + t * HOF_TEAM_SIZE
    if (F.r16(base + HOF_MON_SPECIES) >> 1) == 0 then break end
    local mark = decodeMark(F.r8(base + HOF_MON_LVL), F.r8(base + HOF_MON_SIZE + HOF_MON_LVL))
    out[#out + 1] = mark
    -- The first two Rayquaza carry the marker. The third stays at level 100.
    local ok = mark > 0
    for i = 0, 5 do
      local m = base + i * HOF_MON_SIZE
      local sp = F.r16(m + HOF_MON_SPECIES) >> 1
      local lv = F.r8(m + HOF_MON_LVL)
      if i < 3 then
        if sp ~= SPECIES_HOF then ok = false end
        if i == 2 and lv ~= 100 then ok = false end
      elseif sp ~= 0 then ok = false end
    end
    shape[#shape + 1] = ok
  end
  return out, buf, shape
end

-- What the viewer shows has to survive torn Hall of Fame sectors, so the records are judged by
-- what must hold however much of them the flash kept: every record is one of this run's own
-- inductions, they are in order, none is repeated, and the newest one is the last induction that
-- wrote both Hall of Fame sectors whole.
local function judgeRecords(tag, marks, wantLast, shape)
  if shape then
    local bad = {}
    for i, ok in ipairs(shape) do if not ok then bad[#bad + 1] = tostring(marks[i]) end end
    F.check(tag .. ": every record holds the three Rayquaza that were inducted", #bad == 0,
      "garbled record " .. table.concat(bad, ","))
  end
  local isCommitted = {}
  for _, m in ipairs(committed) do isCommitted[m] = true end
  local strays, dupes, outOfOrder = {}, {}, 0
  local seen, prev = {}, -1
  for _, mark in ipairs(marks) do
    if not isCommitted[mark] then strays[#strays + 1] = mark end
    if seen[mark] then dupes[#dupes + 1] = mark end
    seen[mark] = true
    if mark <= prev then outOfOrder = outOfOrder + 1 end
    prev = mark
  end
  local got = table.concat(marks, ",")
  F.check(tag .. ": every record is one of this run's inductions", #strays == 0,
    "stray " .. table.concat(strays, ",") .. " in [" .. got .. "]")
  F.check(tag .. ": no record is duplicated", #dupes == 0,
    "duplicate " .. table.concat(dupes, ",") .. " in [" .. got .. "]")
  F.check(tag .. ": the records are oldest first", outOfOrder == 0, "[" .. got .. "]")
  if wantLast then
    F.check(tag .. ": the newest record is the latest induction", marks[#marks] == wantLast,
      string.format("newest %s want %d in [%s]", tostring(marks[#marks]), wantLast, got))
  end
  F.check(tag .. ": there are never more records than Hall of Fame entries", #marks <= hofCount(),
    string.format("%d records, %d entries", #marks, hofCount()))
end

-- PW_HOF_TAMPER is the control that shows the record checks are not vacuous: it damages the loaded
-- records in exactly one way and the matching assertion has to be the one that fails.
local function tamperRecords(tag)
  if TAMPER ~= "dup" and TAMPER ~= "garble" then return end
  local buf = F.r32(S.gHoFSaveBuffer)
  if buf < 0x02000000 or buf >= 0x02040000 then return end
  local n = 0
  while n < HOF_CAPACITY and (F.r16(buf + n * HOF_TEAM_SIZE + HOF_MON_SPECIES) >> 1) ~= 0 do n = n + 1 end
  if n == 0 then F.L("  " .. tag .. ": nothing to tamper with"); return end
  if TAMPER == "dup" then
    if n < 2 then F.L("  " .. tag .. ": only one record, cannot duplicate"); return end
    local src, dst = buf + (n - 2) * HOF_TEAM_SIZE, buf + (n - 1) * HOF_TEAM_SIZE
    for i = 0, HOF_TEAM_SIZE - 1 do F.w8(dst + i, F.r8(src + i)) end
    F.L(string.format("  %s: TAMPER copied record %d over record %d", tag, n - 1, n))
  else
    F.w16(buf + (n - 1) * HOF_TEAM_SIZE + HOF_MON_SIZE + HOF_MON_SPECIES, SPECIES_RAYQUAZA_WRONG << 1)
    F.L(string.format("  %s: TAMPER changed the second Pokemon of record %d", tag, n))
  end
end

local function viewRecords(tag, wantLast, expectCorrupt, pc)
  pc = pc or OLDALE_PC
  awaitControl(4000, 4)
  if not F.check(tag .. ": the Center PC reached", warpScript(pc[1], pc[2], pc[3], pc[4], tag), where()) then return end
  awaitControl(3000)
  F.face("Up")
  F.w8(S.sMenu + S.Menu.cursorPos, 0); F.w8(S.sMenu + S.Menu.maxCursorPos, 0)
  F.press("A", 2)
  local live = false
  for _ = 1, 120 do
    F.idle(10)
    if F.r8(S.sMenu + S.Menu.maxCursorPos) == 3 then live = true; break end
    F.press("A", 2)
  end
  if not F.check(tag .. ": the PC menu offers HALL OF FAME", live,
      string.format("maxCursorPos=%d at %s", F.r8(S.sMenu + S.Menu.maxCursorPos), where())) then
    F.shot(tag .. "_no_pc_menu"); return
  end
  F.idle(20)
  for _ = 1, 8 do
    if F.mcur() == 2 then break end
    F.press("Down", 2); F.idle(12)
  end
  F.check(tag .. ": the cursor is on HALL OF FAME", F.mcur() == 2, "cursor=" .. F.mcur())
  F.press("A", 2)
  for _ = 1, 400 do
    F.idle(5)
    if not F.ow() then F.idle(120); break end
  end
  F.shot(tag .. "_viewer")
  tamperRecords(tag)
  local marks, buf, shape = hofTeamMarks()
  local got = table.concat(marks, ",")
  F.L(string.format("  %s: viewer buffer by trial: [%s] (buffer %08X); %d Hall of Fame entries; committed [%s]",
    tag, got, buf, hofCount(), table.concat(committed, ",")))
  -- The buffer may hold complete teams even on the corrupted-data screen.
  -- Inspect the viewer itself before treating those bytes as visible records.
  F.check(tag .. ": the Hall of Fame viewer is active", isHof(F.cb2()), string.format("cb2=%08X", F.cb2()))
  if not expectCorrupt then
    F.check(tag .. ": the records buffer is populated", #marks > 0,
      string.format("buffer=%08X cb2=%08X", buf, F.cb2()))
    judgeRecords(tag, marks, wantLast, shape)
  end
  -- Which key closes it is the screen the player is on: the records list leaves on B
  -- (Task_HofPC_HandleInput), the "data is corrupted" screen ignores B and leaves on A only
  -- (Task_HofPC_ExitOnButtonPress, as in pokeemerald).
  -- The viewer returns to the PC menu first. Requiring field control here
  -- would keep pressing A in that menu and could open another screen.
  local closedBy
  for _, key in ipairs({ "B", "A" }) do
    for _ = 1, 8 do
      F.press(key, 2); F.idle(50)
      if not isHof(F.cb2()) then closedBy = key; break end
    end
    if closedBy then break end
  end
  local want = expectCorrupt and "A" or "B"
  F.check(tag .. (expectCorrupt and ": only A leaves the corrupted-data screen" or ": B leaves the records list"),
    closedBy == want, "closed on " .. tostring(closedBy))
  awaitControl(4000)
  F.check(tag .. ": the viewer closes back to the field with control", hasControl(), where())
  F.check(tag .. ": the field is walkable after the viewer",
    F.step("Down") or F.step("Up") or F.step("Left") or F.step("Right"), where())
end

-- ------------------------------------------------------------------- the setup

local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3 | 0x0200)   -- instant text, Battle Style SET
end

local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  if not awaitControl(600) then return "nocontrol" end
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 4000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == ST_OK and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end

local function armLeague()
  for i = 0, 3 do flag(FLAG_DEFEATED_ELITE_4_SIDNEY + i, true) end
  var(VAR_ELITE_4_STATE, 4)
end

local function setup()
  if not F.boot(HUB_GROUP) then return false, "boot" end
  instantText()
  for i = 0, 7 do flag(BADGES_HOENN + i, true) end
  setMoney(MONEY)
  -- Three distinct strong Pokemon, given through the game's own createmon.
  for _ = 1, 3 do giveMon(SPECIES_RAYQUAZA, 100, MOVE_SWIFT) end
  if partyCount() < 1 then return false, "party" end
  armLeague()
  F.dbg(); F.idle(30); F.bOut(4)         -- flush debug state before the first warp
  return true, ""
end

-- ---------------------------------------------------- segment A: the real win

local function inBattle() return F.cb2() == S.BattleMainCB2 and F.battlers() > 0 end

local TRACE = os.getenv("PW_HOF_TRACE")
local CHARMAP = {}
for i = 0, 9 do CHARMAP[0xA1 + i] = string.char(48 + i) end
for i = 0, 25 do CHARMAP[0xBB + i] = string.char(65 + i) end
for i = 0, 25 do CHARMAP[0xD5 + i] = string.char(97 + i) end
CHARMAP[0x00] = " "; CHARMAP[0xAD] = "."; CHARMAP[0xAE] = "-"; CHARMAP[0xB8] = ","
CHARMAP[0xAB] = "!"; CHARMAP[0xAC] = "?"
local function battleText()
  local t = {}
  for i = 0, 299 do
    local b = F.r8(S.gDisplayedStringBattle + i)
    if b == 0xFF then break end
    local c = CHARMAP[b]
    if c then t[#t + 1] = c elseif b == 0xFE or b == 0xFA or b == 0xFB then t[#t + 1] = " " end
  end
  return table.concat(t)
end

-- Press A only; a directional press drifts the battle menu out of FIGHT. The foe is held at 1 HP
-- and the player's side topped up so the KO comes from the player's own move on the real menu.
local function fightChampion(tag, budget)
  local last
  for f = 1, budget do
    if f % 40 == 0 and F.reportCrash(tag) then return false end
    if TRACE and f % 2000 == 0 then
      F.shot(string.format("%s_trace_%06d", tag, f))
      F.L(string.format("    f%d vblank=%d", f, F.r32(S.gMain + 0x20)))
    end
    if TRACE then
      local t = string.format("cb2=%08X n=%d out=%d hp=%s/%s %s", F.cb2(), F.battlers(), F.outcome(),
        tostring(F.r16(S.gBattleMons + S.BattlePokemon.hp)),
        tostring(F.r16(S.gBattleMons + S.BattlePokemon.size + S.BattlePokemon.hp)), battleText())
      if t ~= last then last = t; F.L(string.format("    f%d %s", f, t)) end
    end
    if inBattle() then
      for b = 0, F.battlers() - 1 do
        local a = S.gBattleMons + b * S.BattlePokemon.size
        local hp = F.r16(a + S.BattlePokemon.hp)
        if b % 2 == 1 and hp > 1 then F.w16(a + S.BattlePokemon.hp, 1) end
        if b % 2 == 0 and hp > 0 then F.w16(a + S.BattlePokemon.hp, F.r16(a + S.BattlePokemon.maxHP)) end
      end
    elseif F.outcome() ~= 0 and not F.ow() then
      return true
    elseif F.ow() and F.outcome() ~= 0 then
      return true
    end
    if f % 3 == 0 then F.press("A", 2) else F.idle(2) end
  end
  return false
end

local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function dbgWarp(g, m, w, tag)
  local gh, gt, go = d(g); local mh, mt, mo = d(m); local wh, wt, wo = d(w or 0)
  return F.warpTo(gh, gt, go, mh, mt, mo, wh, wt, wo, g, m, tag)
end

-- Win the real champion battle, then run plan from the frame the field comes back.
local function championCase(tag, plan, mash)
  if ONLY and #ONLY > 1 and not tag:find(ONLY, 1, true) then return end
  trialNo = trialNo + 1
  local mark = trialNo
  -- Snapshot what the save holds before arming anything, so a run that loses its save is compared
  -- with the file it falls back to and not with the state this case forced into RAM.
  awaitControl(4000, 4)
  local before = snapshot()
  armLeague()
  if not F.check(tag .. ": the Champion's room reached", dbgWarp(HOENN_CHAMP[1], HOENN_CHAMP[2], 0, tag), where()) then return end
  instantText()
  -- Match both party levels to their experience before fighting to avoid spurious level-ups.
  setPartyMark(0)
  local started = false
  for _ = 1, 700 do
    if inBattle() then started = true; break end
    F.press("A", 2); F.idle(8)
  end
  if not F.check(tag .. ": the champion battle started on entry", started,
      string.format("cb2=%08X at %s", F.cb2(), where())) then return end
  F.L(string.format("  %s: battle flags=0x%08X battlers=%d", tag, F.battleFlags(), F.battlers()))
  F.shot(tag .. "_champion_battle")
  local won = fightChampion(tag, 60000)
  F.check(tag .. ": the champion battle is won by the player's own move", won and F.outcome() == 1,
    "outcome=" .. F.outcome())
  if F.outcome() ~= 1 then return end
  -- Apply the marker only after the last knock-out and its experience award.
  setPartyMark(mark)
  -- The post-battle scene runs here and ends in a warp to the Hall of Fame room.
  local st = runCeremony(tag, plan, 60000, mash)
  F.L(string.format("  %s: post-win screen@%s write@%s done@%s cut@%s(%s) front=%08X f=%d",
    tag, tostring(st.screenAt), tostring(st.writeAt), tostring(st.doneAt), tostring(st.cutAt),
    tostring(st.cutPhase), st.frontEnd or 0, st.f))
  if #st.timeline > 0 then F.L("    sectors: " .. describeTimeline(st)) end
  if plan then F.check(tag .. ": the cut fired", st.cut == true, "f=" .. st.f) end
  if F.reportCrash(tag .. "_after_win") then F.check(tag .. ": no crash screen", false); return end
  F.idle(60)
  local menu = toMainMenu(tag)
  if not F.check(tag .. ": the main menu came up", menu ~= nil) then return end
  F.check(tag .. ": the save loads whole or falls back to the previous one",
    menu.status == ST_OK or menu.status == ST_ERROR,
    "status=" .. (STATUS_NAME[menu.status] or tostring(menu.status)))
  if not F.check(tag .. ": Continue reaches the field", continueToField(tag)) then return end
  F.idle(60)
  local lx, ly = F.pos()
  local landing = string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), lx, ly)
  local landedHome = mapIs(LITTLEROOT[1], LITTLEROOT[2])
  F.check(tag .. ": control returns after Continue", awaitControl(9000), where())
  F.shot(tag .. "_continued")
  local after = snapshot()
  local saved = after.mark == mark
  F.L(string.format("  %s: %s -- landed %s, now %s stat %d->%d trial %d->%d %s", tag,
    saved and "the save committed" or "the save was lost", landing, where(), before.stat, after.stat,
    before.mark, after.mark, champState()))
  if saved then
    committed[#committed + 1] = mark
    F.check(tag .. ": the induction counted one Hall of Fame entry", after.stat == before.stat + 1,
      string.format("%d->%d", before.stat, after.stat))
    F.check(tag .. ": the player is the Hoenn champion", after.clear and after.champ and after.hoenn, champState())
    F.check(tag .. ": the Elite Four is reset for a rematch", e4Reset(), champState())
    F.check(tag .. ": Continue lands outside the player's house in Littleroot", landedHome, landing)
  else
    F.check(tag .. ": the lost run counted no Hall of Fame entry", after.stat == before.stat,
      string.format("%d->%d", before.stat, after.stat))
    F.check(tag .. ": the lost run left the champion flags alone",
      after.clear == before.clear and after.champ == before.champ and after.hoenn == before.hoenn, champState())
    F.check(tag .. ": the lost run left the league exactly as the save had it", after.e4 == before.e4,
      string.format("e4=%d want %d", after.e4, before.e4))
    F.check(tag .. ": the lost run kept the party", after.mark == before.mark and after.n == before.n,
      string.format("trial %d n=%d", after.mark, after.n))
  end
  -- A won champion battle pays prize money, so a committed save may hold more than it started with
  -- and a rolled back one exactly what it had.
  F.check(tag .. ": money and badges survive",
    (saved and after.money >= before.money or after.money == before.money) and after.badges == before.badges,
    string.format("money=%d/%d badges=%d/%d", after.money, before.money, after.badges, before.badges))
  F.check(tag .. ": the field is walkable", F.step("Down") or F.step("Up") or F.step("Left") or F.step("Right"), where())
end

-- ------------------------------------------------------------------- the plans

local function atCeremony(off) return function(st) return not st.screenAt and st.f >= off end end
local function atScreen(off) return function(st) return st.screenAt ~= nil and (st.f - st.screenAt) >= off and not st.writeAt end end
local function atWrite(off)
  return function(st)
    if off == 0 then return st.writeAt ~= nil end
    return st.writeAt ~= nil and st.doneAt == nil and st.writeFrames >= off
  end
end
local function afterWrite(off) return function(st) return st.doneAt ~= nil and (st.f - st.doneAt) >= off end end
local function atField(off) return function(st) return st.f >= off end end

local function want(seg) return not ONLY or ONLY:find(seg, 1, true) end

-- ------------------------------------------------------------------------ run

F.run(function()
  local ok, why = setup()
  if not F.check("setup", ok, why) then F.finish(); return end
  F.check("eight badges, money and a party before the league", badges() == 8 and F.money() == MONEY and partyCount() == 3,
    string.format("badges=%d money=%d n=%d", badges(), F.money(), partyCount()))
  -- A real save must exist before any induction, or an interrupted first save leaves NEW GAME as
  -- the only main menu row and nothing can be continued.
  F.check("the hub saves before any induction", driveSave() == "done")

  -- Calibration: one clean induction, every landmark logged, nothing cut.
  local cal
  if want("B") or want("C") then
    cal = trial("calibrate", nil, false)
    if not F.check("the calibration induction committed", cal ~= nil and cal.saved == true) then F.finish(); return end
    F.check("the calibration measured the flash write", (cal.writeSpan or 0) > 0 and #cal.timeline >= NUM_SECTORS_PER_SLOT,
      string.format("span=%s sectors=%d", tostring(cal.writeSpan), #cal.timeline))
    F.check("the calibration saw both Hall of Fame sectors written after the slot",
      (cal.hofSectorFrames or 0) > 0 and #cal.hofIds >= 1,
      string.format("hof frames=%d ids=%d", cal.hofSectorFrames or 0, #cal.hofIds))
    F.L(string.format("  calibration: screen@%d write@%d span=%d hof phase starts at write frame %s",
      cal.screenAt or -1, cal.writeAt or -1, cal.writeSpan or -1,
      tostring(cal.timeline[#cal.timeline] and cal.timeline[#cal.timeline].w)))
  end

  if want("A") then
    F.L("=== A: the real champion battle")
    championCase("A1 win through the ceremony", nil, false)
    championCase("A2 power cut in the post-battle scene", { kind = "power", when = atField(240), shot = true }, false)
    championCase("A3 reset while Wallace leads the way", { kind = "reset", when = atField(1500), shot = true }, false)
    championCase("A4 mashed win then power cut on the walk in",
      { kind = "power", when = function(st) return st.f >= 2600 end, shot = true }, true)
  end

  if want("B") and cal then
    F.L("=== B: the offset sweep")
    -- Resets through the walk in, the speeches, the record machine and the record displays.
    local ceremonyOffsets = {}
    local span = cal.writeAt or 1200
    for i = 1, 7 do ceremonyOffsets[#ceremonyOffsets + 1] = math.floor(span * i / 8) end
    for _, off in ipairs(ceremonyOffsets) do
      trial(string.format("B reset %d frames into the ceremony", off), { kind = "reset", when = atCeremony(off) }, false)
    end
    -- The write starts about 34 frames into the screen, so stay inside that gap.
    local gap = (cal.writeAt or 34) - (cal.screenAt or 0)
    for _, off in ipairs({ 1, gap // 4, gap // 2, gap - 8 }) do
      trial(string.format("B reset %d frames into the induction screen", off), { kind = "reset", when = atScreen(off) }, false)
    end
    -- Power cuts: before the write, on every frame offset of it (so every sector and both Hall of
    -- Fame sectors are hit), and after it.
    trial("B power cut on the first frame of the write", { kind = "power", when = atWrite(0), shot = true }, false)
    -- Every STEP-th frame of the whole write (the slot sectors run about 17 frames each, so STEP=4
    -- cuts inside each of the 14 of them), and then every single frame from the first Hall of Fame
    -- sector to the end, which is the part nothing had ever cut.
    local hofFrom = cal.writeSpan or 1
    for _, e in ipairs(cal.timeline) do
      if e.phase == "hof" and e.w < hofFrom then hofFrom = e.w end
    end
    F.L(string.format("  the Hall of Fame sectors start at write frame %d of %d", hofFrom, cal.writeSpan or -1))
    local offsets, seen = {}, {}
    local function addOff(o)
      if o >= 1 and o <= (cal.writeSpan or 1) and not seen[o] then seen[o] = true; offsets[#offsets + 1] = o end
    end
    for off = 1, (cal.writeSpan or 1) do
      if off % STEP == 0 or off >= hofFrom - 1 then addOff(off) end
    end
    addOff(cal.writeSpan)
    table.sort(offsets)
    -- The footer of the sector being written names it: a slot sector carries its own 0..13 id and
    -- the save counter, a Hall of Fame sector carries a zero counter and the checksum of its data
    -- in the id field, which is zero for the second one (the records never fill the first sector).
    local slotSeen, hof1, hof2 = {}, 0, 0
    for _, off in ipairs(offsets) do
      local st = trial(string.format("B power cut %d frames into the write", off), { kind = "power", when = atWrite(off) }, false)
      if st and st.cutPhase == "slot" then slotSeen[st.cutId] = (slotSeen[st.cutId] or 0) + 1
      elseif st and st.cutPhase == "hof" then
        if (st.cutId or 0) == 0 then hof2 = hof2 + 1 else hof1 = hof1 + 1 end
      end
    end
    local missing = {}
    for i = 0, NUM_SECTORS_PER_SLOT - 1 do if not slotSeen[i] then missing[#missing + 1] = i end end
    F.L(string.format("  cuts inside the Hall of Fame sectors: first %d, second %d", hof1, hof2))
    F.check("the sweep cut inside every sector of the save slot", #missing == 0,
      "never cut in sector " .. table.concat(missing, ","))
    F.check("the sweep cut inside both Hall of Fame sectors", hof1 > 0 and hof2 > 0,
      string.format("first=%d second=%d", hof1, hof2))
    -- After the write the screen shows each Pokemon's record and then the player's panel, and
    -- ends in the soft reset that replaced the credits. These offsets walk that tail.
    local tail = (cal.f or 1400) - (cal.doneAt or 1300)
    F.L(string.format("  the record displays run for %d frames after the write", tail))
    -- The divisor leaves a margin: a cut that never fires because the front end arrived first
    -- would fail "the cut fired" for the wrong reason.
    for _, frac in ipairs({ 0, 1, 2, 3, 4 }) do
      local off = 2 + tail * frac // 6
      trial(string.format("B reset %d frames into the record displays", off),
        { kind = "reset", when = afterWrite(off) }, false)
    end
    trial("B power cut on the record displays", { kind = "power", when = afterWrite(2 + tail // 3) }, false)
    trial("B mashed induction, reset in the record displays",
      { kind = "reset", when = afterWrite(2 + tail // 6) }, true)
  end

  if want("D") then
    F.L("=== D: back to back, and the viewer over a torn Hall of Fame sector")
    local d1 = trial("D1 first of two inductions", nil, false)
    if d1 and d1.saved then viewRecords("D1 the viewer after a clean pair", d1.mark) end
    -- A cut inside the slot write: the whole induction is rolled back, so the records must be the
    -- ones D1 left.
    trial("D2 second induction, power cut inside the save slot write",
      { kind = "power", when = atWrite(120), shot = true }, false)
    if d1 and d1.saved then viewRecords("D2 the viewer after a rolled back induction", d1.mark) end
    -- A cut inside the Hall of Fame sectors: the slot committed, so the player is a champion with
    -- one more entry. The viewer must report the damaged records and close on A.
    -- The next induction must record cleanly on top of them.
    local hofCut = cal and ((cal.writeSpan or 275) - 10) or 265
    local d3 = trial("D3 third induction, power cut inside the Hall of Fame sectors",
      { kind = "power", when = atWrite(hofCut), shot = true }, false)
    if d3 then
      F.check("D3: a cut inside the Hall of Fame sectors still commits the save slot", d3.saved == true,
        "cut phase " .. tostring(d3.cutPhase))
      viewRecords("D3 the viewer over the torn sector", nil, true)
    end
    local d4 = trial("D4 fourth induction, clean after the torn one", nil, false)
    if d4 and d4.saved then viewRecords("D4 the viewer after the torn sector was rewritten", d4.mark) end
  end

  if want("E") then
    F.L("=== E: the warp home")
    -- The save in flash still carries the continue warp, so every cut here must land home again.
    local e0 = trial("E0 the induction before the walk home", nil, false)
    F.check("E: the induction before the walk home committed", e0 ~= nil and e0.saved == true)
    for _, off in ipairs({ 30, 300, 900 }) do
      local tag = string.format("E power cut %d frames into the walk home", off)
      local before = snapshot()
      local f = 0
      while f < off do joypad.set({}); emu.frameadvance(); f = f + 1 end
      F.shot(tag .. "_before")
      client.reboot_core(); F.idle(60)
      local menu = toMainMenu(tag)
      if F.check(tag .. ": the main menu came up", menu ~= nil) then
        F.check(tag .. ": the save still loads clean", menu.status == ST_OK,
          "status=" .. (STATUS_NAME[menu.status] or tostring(menu.status)))
        F.check(tag .. ": no save error message (nothing was being written)", not menu.err)
        if F.check(tag .. ": Continue reaches the field", continueToField(tag)) then
          F.idle(60)
          local lx, ly = F.pos()
          local landing = string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), lx, ly)
          local landedHome = mapIs(LITTLEROOT[1], LITTLEROOT[2])
          F.check(tag .. ": control returns", awaitControl(9000), where())
          F.shot(tag .. "_again")
          local after = snapshot()
          F.check(tag .. ": the champion lands home again", landedHome, landing)
          F.check(tag .. ": the Hall of Fame entry count is unchanged", after.stat == before.stat,
            string.format("%d->%d", before.stat, after.stat))
          F.check(tag .. ": the champion state is unchanged",
            after.clear == before.clear and after.champ == before.champ and after.hoenn == before.hoenn
              and after.mark == before.mark and after.money == before.money, champState())
          F.check(tag .. ": the field is walkable", F.step("Down") or F.step("Up") or F.step("Left") or F.step("Right"), where())
        end
      end
    end
  end

  if want("F") then
    F.L("=== F: the same cuts in Kanto and Johto")
    -- Kanto's induction is the other screen (hall_of_fame_frlg.c) and Johto's is the Emerald one
    -- from a different room, but both write the same two Hall of Fame sectors after the save slot.
    for _, reg in ipairs({ KANTO, JOHTO }) do
      R = reg
      local c = trial("F " .. reg.name .. " calibration induction", nil, false)
      F.check("F " .. reg.name .. ": the calibration induction committed", c ~= nil and c.saved == true)
      if c and c.saved and c.writeSpan then
        local hofFrom = c.writeSpan
        for _, e in ipairs(c.timeline) do if e.phase == "hof" and e.w < hofFrom then hofFrom = e.w end end
        F.L(string.format("  %s: write span %d, Hall of Fame sectors from write frame %d",
          reg.name, c.writeSpan, hofFrom))
        local offs = {}
        for off = 20, hofFrom - 1, 40 do offs[#offs + 1] = off end
        for off = hofFrom - 1, c.writeSpan, 3 do offs[#offs + 1] = off end
        for _, off in ipairs(offs) do
          trial(string.format("F %s power cut %d frames into the write", reg.name, off),
            { kind = "power", when = atWrite(off) }, false)
        end
      end
      trial("F " .. reg.name .. " reset in the induction screen", { kind = "reset", when = atScreen(8) }, false)
      trial("F " .. reg.name .. " mashed induction, reset after the write", { kind = "reset", when = afterWrite(120) }, true)
      local last = trial("F " .. reg.name .. " clean induction after the cuts", nil, false)
      if reg == KANTO then
        viewRecords("F the Viridian PC viewer", last and last.saved and last.mark or nil, false, VIRIDIAN_PC)
      end
    end
    R = HOENN
  end

  if want("C") then
    F.L("=== C: the records")
    R = HOENN
    local last = trial("C a clean induction before the viewer", nil, false)
    viewRecords("C the Oldale PC viewer", last and last.saved and last.mark or nil)
  end

  F.L(string.format("  committed inductions: [%s]", table.concat(committed, ",")))
  F.finish()
end)
