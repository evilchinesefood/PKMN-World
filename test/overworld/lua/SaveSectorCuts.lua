-- The power fails between two sector writes of a save, at every such point, on the real write path.
--
-- The flash driver writes a sector through the ProgramFlashSector pointer. The suite points it at a
-- small Thumb stub above the IWRAM .bss end that lets N sector writes through to the driver and then
-- hangs, either before the next sector is touched or (mode "erased") once it has been erased. The
-- cartridge's flash then holds exactly what a console that lost power there would hold. The core is
-- reset, and at the main menu every one of the slot's 14 chunks in RAM (SaveBlock2, SaveBlock1, the
-- PC) and its SaveBlock3 piece must be byte for byte the previous save's or the new save's, all from
-- the same one. Every chunk is marked before each save, so all 14 differ between the two.
--
-- Rows in cases.tsv; the wrappers set PW_SSC_PART:
--   SaveSectorCuts               over a healthy cart with two saves.
--   SaveSectorCutsDamagedNewest  the newest slot has one damaged byte, so the boot falls back to the
--                                save before it, and the next save rewrites the damaged slot with the
--                                counter and rotation its old sectors already carry.
--   SaveSectorCutsBothDamaged    a cart saved once and damaged: only NEW GAME is offered, and the new
--                                game's first save uses the damaged save's counter and rotation.
--   SaveSectorCutsHallOfFame     a Kanto induction, which writes the slot and then the two Hall of Fame
--                                sectors, over a cart with one recorded team; then over a full Hall
--                                of 50 teams, where a cut between the two sectors is viewed at a PC.
--   SaveSectorCutsHallOfFameHoenn  the same with the Hoenn induction (hall_of_fame.c).
-- PW_SSC_ONLY=<n> runs the cuts after n sectors only.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/SaveSectorCuts.lua <rom>, or a wrapper.

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = PW_SSC_PART or "SaveSectorCuts"
local F = require("lib").new(S, CASE)

local HUB_GROUP = 100
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local CONTEXT_SHUTDOWN = 2
local EMPTY, OK, CORRUPT, ERROR = 0, 1, 2, 0xFF
local STATUS_NAME = { [EMPTY] = "EMPTY", [OK] = "OK", [CORRUPT] = "CORRUPT", [ERROR] = "ERROR" }
local HAS_NO_SAVED_GAME, HAS_SAVED_GAME = 0, 1
local SECTOR, PER_SLOT, DATA_SIZE, SB3_CHUNK = 0x1000, 14, 3968, 116
local OUT = os.getenv("PW_OUT") or "./"
local LIVE = OUT .. "../emulator/Verify1.sav"
local ONLY = tonumber(os.getenv("PW_SSC_ONLY") or "")

-- ---- flash images ----------------------------------------------------------------------------
local function readFile(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("a"); f:close(); return s end
local function writeFile(p, s) local f = assert(io.open(p, "wb")); f:write(s); f:close() end
local function sector(img, n) return img:sub(n * SECTOR + 1, (n + 1) * SECTOR) end
local function footer(s) return string.unpack("<I2I2I4I4", s, 0xFF5) end
local function phys(img, slot, id)
  for i = 0, PER_SLOT - 1 do
    if footer(sector(img, slot * PER_SLOT + i)) == id then return slot * PER_SLOT + i end
  end
end
local function damage(img, slot, id)
  local at = phys(img, slot, id) * SECTOR + 1
  return img:sub(1, at - 1) .. string.char(img:byte(at) ~ 0xFF) .. img:sub(at + 1)
end
local function describe(tag, img)
  local rows = {}
  for n = 0, 27 do
    local id, _, sig, ctr = footer(sector(img, n))
    rows[#rows + 1] = sig == 0x08012025 and string.format("%d/%d", id, ctr) or "-"
  end
  F.L("  [" .. tag .. "] id/counter " .. table.concat(rows, " "))
end

-- ---- the 14 chunks ---------------------------------------------------------------------------
-- From the live block pointers: gRamSaveSectorLocations keeps the addresses of the last save or load,
-- and the blocks move on every map load.
local sizes = {}
local function readSizes() for id = 0, PER_SLOT - 1 do sizes[id] = F.r16(S.gRamSaveSectorLocations + id * 8 + 4) end end
local function chunk(id)
  local block = id == 0 and F.sb2() or (id <= 4 and F.sb1() + (id - 1) * DATA_SIZE or F.r32(S.gPokemonStoragePtr) + (id - 5) * DATA_SIZE)
  return block, sizes[id]
end
local function sb3Bytes(id) return math.max(0, math.min((id + 1) * SB3_CHUNK, S.gSaveblock3_size) - id * SB3_CHUNK) end
-- One harmless byte per chunk: the seventh name byte, the registered item, an unused trainer flag
-- byte, the last secret base's trainer name, the last trainer name record, and in each PC chunk the
-- nickname of the first empty box slot that lies wholly inside it.
local MARK = { [0] = 6, 1174, S.SaveBlock1.flags + 160 - DATA_SIZE, 10884 - 2 * DATA_SIZE, 14486 - 3 * DATA_SIZE }
for c = 0, 8 do
  local slot = math.ceil((c * DATA_SIZE - 4) / S.BoxPokemon.size)
  if slot < 0 then slot = 0 end
  MARK[5 + c] = 4 + slot * S.BoxPokemon.size + 8 - c * DATA_SIZE
end
local JOHTO_FLAG_BYTE = S.SaveBlock3.johtoFlags + 127
local function mark(v)
  for id = 0, PER_SLOT - 1 do
    local at = chunk(id)
    F.w8(at + MARK[id], id == 0 and 0xA1 + v % 10 or v)
  end
  F.w8(F.sb3() + JOHTO_FLAG_BYTE, v)
end
-- The play time runs on after a save's bytes are taken, so it is left out of SaveBlock2's chunk.
local function noClock(id, s) return id == 0 and s:sub(1, 14) .. s:sub(20) or s end
-- RAM chunks as LoadGameSave left them, against the chunks a slot of an image holds.
local function ramChunks()
  local t = {}
  for id = 0, PER_SLOT - 1 do
    local at, size = chunk(id)
    local extra = sb3Bytes(id)
    t[id] = noClock(id, memory.readbyterange(at, size)) .. (extra > 0 and memory.readbyterange(F.sb3() + id * SB3_CHUNK, extra) or "")
  end
  return t
end
local function slotChunks(img, slot)
  local t = {}
  for id = 0, PER_SLOT - 1 do
    local _, size = chunk(id)
    local s = sector(img, phys(img, slot, id))
    t[id] = noClock(id, s:sub(1, size)) .. s:sub(DATA_SIZE + 1, DATA_SIZE + sb3Bytes(id))
  end
  return t
end

-- ---- the power switch ------------------------------------------------------------------------
local stub = (S.__bss_end + 15) & ~15
local saved = {}
local REMAINING, HANG = 28, 26
-- adr r3,REMAINING / ldr r2,[r3] / cmp r2,#0 / beq dead / subs r2,#1 / str r2,[r3] / ldr r2,[r3,#4]
-- bx r2 (the driver) / dead: ldr r2,[r3,#8] / lr = hang / bx r2 (erase, or hang) / hang: b hang
local CODE = { 0xA306, 0x681A, 0x2A00, 0xD003, 0x3A01, 0x601A, 0x685A, 0x4710,
  0x689A, 0x4679, 0x3105, 0x468E, 0x4710, 0xE7FE }
local function armCut(sectors, erased)
  saved[S.ProgramFlashSector] = F.r32(S.ProgramFlashSector)
  for i, w in ipairs(CODE) do F.w16(stub + (i - 1) * 2, w) end
  F.w32(stub + REMAINING, sectors)
  F.w32(stub + REMAINING + 4, saved[S.ProgramFlashSector])
  F.w32(stub + REMAINING + 8, erased and F.r32(S.EraseFlashSector) or (stub + HANG) | 1)
  F.w32(S.ProgramFlashSector, stub | 1)
end
local function hung() return (client.readRegister("pc") & ~7) == ((stub + HANG) & ~7) end

-- ---- driving ---------------------------------------------------------------------------------
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function awaitControl(budget)
  for i = 1, budget or 600 do
    if hasControl() then return true end
    if i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end
-- Control that holds for a second: a scene can start a few frames after an arrival.
local function settle()
  local held = 0
  for i = 1, 6000 do
    held = hasControl() and held + 1 or 0
    if held >= 60 then return true end
    if held == 0 and i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return false
end
-- Save from the Start menu. Returns "done", "cut" (the stub hung) or a stall reason.
local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  local c0 = F.r32(S.gSaveCounter)
  if not awaitControl(300) then return "nocontrol" end
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r32(S.gSaveCounter) ~= c0 then
      if hung() then F.idle(4); if hung() then return "cut" end end
      if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
        F.idle(30)
        for _ = 1, 6 do F.press("B", 2); F.idle(20) end
        return F.r16(S.gSaveAttemptStatus) == OK and "done" or "failed"
      end
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end
local function findTask(fn)
  for i = 0, S.Task.count - 1 do
    local task = S.gTasks + i * S.Task.stride
    if F.r8(task + S.Task.isActive) ~= 0 and (F.r32(task + S.Task.func) & ~1) == (fn & ~1) then return task end
  end
end
local function toMenu(tag)
  client.reboot_core()
  local menu, err = nil, false
  for frame = 1, 9000 do
    menu = findTask(S.Task_HandleMainMenuInput)
    if menu then break end
    if frame % 300 == 0 and F.noteCrash(tag .. "_menu") then break end
    if findTask(S.Task_WaitForSaveFileErrorWindow) then
      err = true
      joypad.set(frame % 40 < 2 and { A = true } or {})
    else
      joypad.set((not err and frame % 18 < 2) and { A = true } or {})
    end
    emu.frameadvance()
  end
  joypad.set({})
  if not menu then F.shot(tag .. "_nomenu"); return nil end
  F.idle(20)
  return { status = F.r16(S.gSaveFileStatus), err = err, menuType = F.r16(menu + S.Task.data), counter = F.r32(S.gSaveCounter),
    chunks = ramChunks() }
end
local function loadImage(tag, img) local p = OUT .. tag .. ".sav"; writeFile(p, img); client.loadsave(p); return p end
local function startGame(newGame)
  if newGame then return F.boot(HUB_GROUP) end
  return F.boot(nil, true) and awaitControl(1200)
end

-- Which save do the loaded chunks come from? "old", "new", or the ids that came from each.
local function origin(got, old, new)
  local fromOld, fromNew, neither = {}, {}, {}
  for id = 0, PER_SLOT - 1 do
    local o, n = old and got[id] == old[id], new and got[id] == new[id]
    if o and not n then fromOld[#fromOld + 1] = id
    elseif n and not o then fromNew[#fromNew + 1] = id
    elseif not o and not n then neither[#neither + 1] = id end
  end
  if #fromOld == PER_SLOT then return "old" end
  if #fromNew == PER_SLOT then return "new" end
  return string.format("MIX previous={%s} new={%s} neither={%s}", table.concat(fromOld, ","), table.concat(fromNew, ","),
    table.concat(neither, ","))
end

-- Cut the save that `base` (booted, continued or started anew, and marked 200) makes next, after
-- every number of sector writes. old is what a boot must show until the new save is complete:
-- chunks, a counter and the first boot's status; nil when only NEW GAME can be offered.
local function cutEverySector(base, old, newGame, modes)
  local tally = { old = 0, new = 0 }
  local lastSector
  for n = 0, PER_SLOT do
    for _, erased in ipairs(modes) do
      if (not ONLY or ONLY == n) and not (n == PER_SLOT and erased) then
        local tag = string.format("after_%02d%s", n, erased and "_erased" or "")
        local path = loadImage(tag, base)
        local v = toMenu(tag .. "_start")
        if not F.check(tag .. ": the cart boots as expected", v and v.status == (old and old.status or CORRUPT),
            v and STATUS_NAME[v.status]) then return end
        if not startGame(newGame) then F.check(tag .. ": the game starts", false); return end
        mark(200)
        if n < PER_SLOT then armCut(n, erased) end
        local st = driveSave()
        if n == PER_SLOT then F.idle(120) end
        local torn = readFile(path):sub(1, 32 * SECTOR)
        -- What the game was writing, read back from RAM: the finished save's chunks.
        local new = ramChunks()
        if not F.check(tag .. ": the save stops there", st == (n < PER_SLOT and "cut" or "done"), st) then return end
        -- With no sector written yet, only the one the save writes last may have changed: erased.
        if n == 0 and not erased then
          local changed = {}
          for i = 0, 31 do if sector(torn, i) ~= sector(base, i) then changed[#changed + 1] = i end end
          lastSector = changed[1]
          F.check(tag .. ": one sector is erased ahead of the first write", #changed == 1
            and sector(torn, changed[1]) == string.rep("\xFF", SECTOR), "changed " .. table.concat(changed, ","))
        elseif n == PER_SLOT and lastSector then
          F.check(tag .. ": the sector erased first is the one written last", footer(sector(torn, lastSector)) == PER_SLOT - 1, lastSector)
        end
        v = toMenu(tag)
        if not F.check(tag .. ": the main menu opens", v ~= nil) then return end
        local loaded = v.menuType == HAS_SAVED_GAME
        local which = loaded and origin(v.chunks, old and old.chunks, new) or "none"
        F.L(string.format("  %s: status=%s window=%s counter=%d loaded=%s", tag, STATUS_NAME[v.status] or tostring(v.status),
          tostring(v.err), v.counter, which))
        if #which > 4 then describe(tag, torn); F.shot(tag .. "_menu") end
        local want = n == PER_SLOT and "new" or (old and "old" or "none")
        F.check(tag .. ": the boot offers " .. (want == "none" and "NEW GAME only" or "the whole " .. want .. " save"), which == want, which)
        if want ~= "none" and which == want then
          tally[which] = tally[which] + 1
          if n == PER_SLOT or n % 5 == 0 then
            -- Play on from the recovered save: the next save must be whole and boot clean.
            local ok = startGame(false)
            mark(210)
            local again = ok and driveSave() or "nogame"
            F.idle(120)
            local wrote = ramChunks()
            v = toMenu(tag .. "_again")
            F.check(tag .. ": the next save is whole and boots clean",
              again == "done" and v and v.status == OK and not v.err and origin(v.chunks, nil, wrote) == "new",
              again .. " " .. (v and STATUS_NAME[v.status] .. " " .. origin(v.chunks, nil, wrote) or "nomenu"))
          end
        end
      end
    end
  end
  F.L(string.format("  previous=%d new=%d", tally.old, tally.new))
end

-- ---- the Hall of Fame ------------------------------------------------------------------------
local HOF_1, HOF_2, HOF_TEAM, HOF_MAX = 28, 29, 144, 50
local SPECIES_MEWTWO, SPECIES_PIDGEY = 150, 16
local KANTO_HOF, HOENN_HOF, VIRIDIAN_PC = { 35, 80, 5, 12 }, { 16, 11, 7, 16 }, { 39, 4, 11, 2 }
local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0); F.w8(S.sGlobalScriptContext + 1, 1); F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
end
local function createMon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level); le32(b, 0); b[#b + 1] = 0x02
  runScript(b); F.idle(20)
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
local STOP = {}
for _, k in ipairs({ "CB2_InitCopyrightScreenAfterBootup", "CB2_InitTitleScreen", "CB2_WorldTitleScreen", "CB2_InitMainMenu",
    "CB2_MainMenu" }) do
  if S[k] then STOP[S[k] & ~1] = true end
end
-- Pages the induction with A to its own reset ("done") or to the hang ("cut").
local function induct(room)
  if not warpScript(room) then return "nowarp" end
  for i = 1, 40000 do
    if hung() then F.idle(4); if hung() then return "cut" end end
    if i % 10 == 0 and F.reportCrash("induction") then return "crash" end
    if STOP[F.cb2()] then F.idle(120); return "done" end
    if i % 12 == 0 then F.press("A", 2) else F.idle(1) end
  end
  return "timeout"
end
-- The teams a viewer would list: each team's species, or nil when a sector would be refused.
local function hofTeams(img)
  local data = ""
  for n = HOF_1, HOF_2 do
    local s = sector(img, n)
    local id, _, sig = footer(s)
    local t = 0
    for i = 0, DATA_SIZE // 4 - 1 do t = (t + string.unpack("<I4", s, i * 4 + 1)) & 0xFFFFFFFF end
    if sig ~= 0x08012025 or id ~= ((t >> 16) + t) & 0xFFFF then return nil, "sector " .. n end
    data = data .. s:sub(1, DATA_SIZE)
  end
  local teams = {}
  for i = 0, HOF_MAX - 1 do
    local mons = {}
    for m = 0, 5 do
      local sp = string.unpack("<I2", data, i * HOF_TEAM + m * 24 + 9) >> 1
      if sp ~= 0 then mons[#mons + 1] = sp end
    end
    if #mons > 0 then teams[#teams + 1] = table.concat(mons, "/") end
  end
  return teams
end
local function hofText(img) local t, why = hofTeams(img); return t and #t .. " teams, last " .. tostring(t[#t]) or "refused: " .. why end
-- 50 teams of one Pokemon each, species 1 to 50, in the two sectors' own format.
local function fullHall(img)
  local teams = {}
  for i = 1, HOF_MAX do
    teams[i] = string.pack("<I4I4I2", i, i * 7919, (i << 1)) .. "\xBB\xFF" .. string.rep("\0", HOF_TEAM - 12)
  end
  local data = table.concat(teams); data = data .. string.rep("\0", 2 * DATA_SIZE - #data)
  local out = img:sub(1, HOF_1 * SECTOR)
  for n = 0, 1 do
    local d, t = data:sub(n * DATA_SIZE + 1, (n + 1) * DATA_SIZE), 0
    for i = 0, DATA_SIZE // 4 - 1 do t = (t + string.unpack("<I4", d, i * 4 + 1)) & 0xFFFFFFFF end
    out = out .. d .. string.rep("\0", SB3_CHUNK) .. string.pack("<I2I2I4I4", ((t >> 16) + t) & 0xFFFF, 0, 0x08012025, 0)
  end
  return out .. img:sub((HOF_2 + 1) * SECTOR + 1)
end
-- Every page of HALL OF FAME at the Viridian PC, from the newest team back, then out again.
local function viewHall(tag)
  if not F.check(tag .. ": reached the PC", warpScript(VIRIDIAN_PC) and settle()) then return end
  F.face("Up"); F.press("A", 2)
  local live = false
  for _ = 1, 120 do
    F.idle(10)
    if F.taskLive(S.Task_HandleMultichoiceInput) and F.r8(S.sMenu + S.Menu.maxCursorPos) == 3 then live = true; break end
    F.press("A", 2)
  end
  if not F.check(tag .. ": the PC offers HALL OF FAME", live) then F.shot(tag .. "_nopc"); return end
  F.idle(20)
  for _ = 1, 8 do if F.mcur() == 2 then break end; F.press("Down", 2); F.idle(12) end
  F.press("A", 2); F.idle(200)
  F.shot(tag .. "_hall")
  F.check(tag .. ": the Hall of Fame opens", not F.ow(), string.format("cb2=%08X", F.cb2()))
  local pages = 0
  for _ = 1, 400 do
    if F.reportCrash(tag) or F.ow() then break end
    F.press("A", 2); F.idle(40); pages = pages + 1
    if pages == 23 or pages == 24 then F.shot(tag .. "_page" .. pages) end
  end
  F.check(tag .. ": the viewer pages back to the PC with no crash", F.ow() and not F.crashScreen(), "presses=" .. pages)
  F.check(tag .. ": control after the viewer", settle())
end

local function hallOfFame(room)
  createMon(SPECIES_MEWTWO, 70)
  mark(1)
  local how = induct(room)
  local base = readFile(LIVE):sub(1, 32 * SECTOR)
  local before = hofTeams(base)
  F.L("  base: " .. hofText(base))
  if not F.check("setup: one team is recorded", how == "done" and before and #before == 1 and before[1] == "150", how) then return end
  local v = toMenu("base")
  local baseCounter = v and v.counter or -1
  local function trial(tag, img, n, erased, view)
    local path = loadImage(tag, img)
    v = toMenu(tag .. "_start")
    if not (F.check(tag .. ": the cart boots clean", v and v.status == OK and not v.err) and F.check(tag .. ": CONTINUE", startGame(false) and settle())) then
      return false
    end
    local old = v.chunks
    -- A second Pokemon tells the new team from the recorded one.
    if F.r8(S.gPartiesCount) < 2 then createMon(SPECIES_PIDGEY, 30) end
    if not F.check(tag .. ": a second Pokemon joins", F.r8(S.gPartiesCount) == 2, F.r8(S.gPartiesCount)) then return false end
    mark(200)
    if n < PER_SLOT + 2 then armCut(n, erased) end
    how = induct(room)
    local torn = readFile(path):sub(1, 32 * SECTOR)
    local new = n < PER_SLOT + 2 and ramChunks() or slotChunks(torn, (baseCounter + 1) % 2)
    if not F.check(tag .. ": the induction stops there", how == (n < PER_SLOT + 2 and "cut" or "done"), how) then return false end
    v = toMenu(tag)
    if not F.check(tag .. ": the main menu opens", v ~= nil) then return false end
    local which, hall = origin(v.chunks, old, new), hofText(torn)
    F.L(string.format("  %s: status=%s window=%s counter=%d loaded=%s hall=%s", tag, STATUS_NAME[v.status] or "?", tostring(v.err), v.counter, which, hall))
    F.check(tag .. ": one save comes back whole", which == (n >= PER_SLOT and "new" or "old"), which)
    local teams = hofTeams(torn)
    if n < PER_SLOT or (n == PER_SLOT and not erased) then
      F.check(tag .. ": the Hall of Fame still holds what it held", table.concat(teams or {}, " ") == table.concat(hofTeams(img), " "), hall)
    elseif n == PER_SLOT + 2 then
      F.check(tag .. ": the Hall of Fame holds the new team", teams and teams[#teams] == "150/16", hall)
    end
    if n == 0 or n >= PER_SLOT then
      F.check(tag .. ": CONTINUE gives back the field", startGame(false) and not F.crashScreen(), string.format("%d/%d", F.grp(), F.mapn()))
      if view and settle() then viewHall(tag) end
    end
    return true
  end
  for n = 0, PER_SLOT + 2 do
    for _, erased in ipairs({ false, true }) do
      if (not ONLY or ONLY == n) and not (erased and (n == PER_SLOT + 2 or n % 4 ~= 2 and n < PER_SLOT)) then
        if not trial(string.format("after_%02d%s", n, erased and "_erased" or ""), base, n, erased) then return end
      end
    end
  end
  if room == KANTO_HOF then
    local full = fullHall(base)
    F.check("setup: a full Hall of 50 teams", #hofTeams(full) == HOF_MAX, hofText(full))
    trial("full_after_15", full, 15, false, true)
    trial("full_after_16", full, 16, false, true)
  end
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  readSizes()
  if CASE:find("HallOfFame") then
    hallOfFame(CASE == "SaveSectorCutsHallOfFame" and KANTO_HOF or HOENN_HOF)
    F.finish(); return
  end
  mark(1)
  local a = driveSave(); F.idle(200)
  local one = readFile(LIVE):sub(1, 32 * SECTOR)
  mark(2)
  local b = driveSave(); F.idle(200)
  local two = readFile(LIVE):sub(1, 32 * SECTOR)
  describe("one save", one); describe("two saves", two)
  if not F.check("the hub game saves twice", a == "done" and b == "done" and F.r32(S.gSaveCounter) == 2, a .. "," .. b) then
    F.finish(); return
  end
  local c1, c2 = slotChunks(two, 1), slotChunks(two, 0)
  local same = {}
  for id = 0, PER_SLOT - 1 do if c1[id] == c2[id] then same[#same + 1] = id end end
  F.check("every chunk differs between the two saves", #same == 0, table.concat(same, ","))
  if CASE == "SaveSectorCuts" then
    cutEverySector(two, { chunks = c2, status = OK }, false, { false, true })
  elseif CASE == "SaveSectorCutsDamagedNewest" then
    cutEverySector(damage(two, 0, 0), { chunks = c1, status = ERROR }, false, { false, true })
  elseif CASE == "SaveSectorCutsBothDamaged" then
    cutEverySector(damage(one, 1, 0), nil, true, { false })
  end
  F.finish()
end)
