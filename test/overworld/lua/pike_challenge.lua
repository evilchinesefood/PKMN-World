-- Shared driver for PikeChallengeStress.lua, PikeFollowerChoice.lua and
-- KantoChampionPikeRound.lua: Battle Pike challenges played with real input from the lobby
-- attendant to the end, room by room. See PikeChallengeStress.lua for what each case asserts.
--
-- opts.setup(F, S) runs once on the fresh game, before the six entrants are given and before the
-- base savestate every case loads, so a suite can put the player in a campaign or a progress state
-- the cases all share. Returning false stops the suite. It runs before the party because a setup
-- that crosses regions boxes the carried party.
--
-- A case may also carry pre(F, S, tag), run on the loaded state before the lobby, and
-- after(F, S, tag), run in the lobby once the challenge is over.

return function(suiteName, CASES, opts)
local S = require("symbols")
local F = require("lib").new(S, suiteName)

local FRONTIER, LOBBY, THREE, NORMAL, WILD = 26, 34, 36, 37, 39
local STATUS = S.SaveBlock2.frontierChallengeStatus
local BP = S.SaveBlock2.bp
local FOLLOWER_SLOT = S.SaveBlock2.followerSlot
-- SaveBlock2.frontier fields, from an offsetof probe built with the repo's flags (calibrated on
-- money 1168, bp 3768, arenaWinStreaks 0xDDA).
local PIKE_STREAK, PIKE_RECORD, PIKE_TOTAL, STREAK_ACTIVE, BATTLE_NUM = 0xE04, 0xE08, 0xE0C, 0xCDC, 0xCB2
local STREAK_PIKE_50 = 1 << 10
local FLAG_SYS_PIKE_SILVER = 0x9B6
local FOLLOWER = 0xFE
local ROOMS = { [0] = "single", "heal_full", "npc", "status", "heal_part", "wild", "hard", "double", "queen" }
local HEAL_PART = 4
local TRACE = os.getenv("PW_PIKE_TRACE") ~= nil

local SPECIES = { 6, 9, 3, 25, 94, 143 }
local MOVES = { { 53, 89 }, { 57, 58 }, { 202, 89 }, { 85, 98 }, { 247, 85 }, { 34, 89 } }
local ITEMS = { 472, 462, 473 } -- Leftovers, Quick Claw, Shell Bell on the three that enter

-- Walls of the three Pike layouts (data/layouts). "b" marks the entry row, whose coord events turn
-- the player back once the room is entered: it is walkable only while the player is still on it.
local GRID = {
  [THREE] = { "#############", "#############", "#############", "##.###.###.##", "#...#...#...#",
              ".............", ".............", ".............", ".............", ".............",
              "bbb#bbbb#bbbb" },
  [NORMAL] = { "#########", "#########", "#########", "####.####", "..#...#..", ".........", ".........",
               "bb#bbb#bb" },
  [WILD] = { "#########", "#########", "#########", "##.#.#.##", "..#...#..", ".........", "###...###",
             ".........", "########.", ".........", ".########", ".........", "#######.#", ".........",
             "#.#######", ".........", "#######.#", ".........", "##.....##", "bb#bbb#bb" },
}
local DOORS = { { 2, 3 }, { 6, 3 }, { 10, 3 } }

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function giveMon(species, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, 50)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for i = 1, 4 do le16(b, moves[i] or 0) end
  b[#b + 1] = 0x02
  for i, v in ipairs(b) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  F.idle(20)
end

local function party(slot) return S.gParties + slot * S.Pokemon.size end
local function setHeldItem(a, item)
  local pers = F.r32(a)
  local key = pers ~ F.r32(a + 4)
  local w = {}
  for i = 0, 11 do w[i] = F.r32(a + 32 + i * 4) ~ key end
  local s0 = F.r8(S.sSubstructOffsets + pers % 24) * 3
  w[s0] = (w[s0] & ~(0x3FF << 16)) | (item << 16)
  local sum = 0
  for i = 0, 11 do
    local v = w[i] & 0xFFFFFFFF
    sum = sum + (v & 0xFFFF) + (v >> 16)
    F.w32(a + 32 + i * 4, v ~ key)
  end
  F.w16(a + 28, sum & 0xFFFF)
end

local function partyBytes()
  local t = {}
  for i = 0, F.r8(S.gPartiesCount) * S.Pokemon.size - 1 do t[#t + 1] = F.r8(S.gParties + i) end
  return F.r8(S.gPartiesCount) .. ":" .. table.concat(t, ",")
end
local function personalities()
  local t = {}
  for i = 0, F.r8(S.gPartiesCount) - 1 do t[#t + 1] = string.format("%08X", F.r32(party(i))) end
  return table.concat(t, " ")
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function sb2u16(off) return F.r16(F.sb2() + off) end
local function flag(id) return (F.r8(F.sb1() + S.SaveBlock1.flags + (id >> 3)) & (1 << (id & 7))) ~= 0 end

local function cb(addr) return F.cb2() == (addr & ~1) end
local function inPartyMenu() return cb(S.CB2_UpdatePartyMenu) or cb(S.CB2_InitPartyMenu) end
local function inBattle() return cb(S.BattleMainCB2) end
local function atTitle() return cb(S.MainCB2_WorldTitleScreen) or cb(S.MainCB2_Intro) end

local function liveMenu()
  for i = 0, S.Task.count - 1 do
    local task = S.gTasks + i * S.Task.stride
    local fn = F.r32(task + S.Task.func) & 0xFFFFFFFE
    if F.r8(task + S.Task.isActive) ~= 0 then
      if fn == S.Task_HandleYesNoInput or fn == S.Task_CallYesOrNoCallback then return "yesno" end
      if fn == S.Task_HandleMultichoiceInput then return "multi" end
    end
  end
end
local function choose(want)
  for _ = 1, 8 do
    local c = F.mcur()
    if c == want then F.press("A", 2); F.idle(45); return true end
    F.press(c > want and "Up" or "Down", 2); F.idle(12)
  end
  return false
end
local function menu(want, tag)
  for _ = 1, 80 do
    if F.reportCrash("menu_" .. tag) then return false end
    if liveMenu() then F.idle(12); return choose(want) end
    F.press("A", 2); F.idle(30)
  end
  F.L("  " .. tag .. ": no menu went live"); F.shot(tag .. "_nomenu")
  return false
end

-- The frontier party screen, steered by gPartyMenu.slotId: A on a member opens Enter/Summary/Cancel
-- with Enter first.
local function pickSlots(slots)
  for _ = 1, 300 do
    if inPartyMenu() then break end
    F.press("A", 2); F.idle(20)
  end
  if not inPartyMenu() then return false end
  F.idle(60)
  for _, s in ipairs(slots) do
    for _ = 1, 12 do
      local cur = F.r8(S.gPartyMenu + 9)
      if cur == s - 1 then break end
      F.press(cur < s - 1 and "Down" or "Up", 2); F.idle(16)
    end
    F.press("A", 2); F.idle(30)
    F.press("A", 2); F.idle(40)
  end
  F.press("Start", 2); F.idle(40)
  for _ = 1, 8 do
    if not inPartyMenu() then break end
    F.press("A", 2); F.idle(60)
  end
  return not inPartyMenu()
end

local function pointToMove(slot)
  F.press("Up", 2); F.idle(4); F.press("Left", 2); F.idle(4)
  if slot % 2 == 1 then F.press("Right", 2); F.idle(4) end
  if slot >= 2 then F.press("Down", 2); F.idle(4) end
end

local switchKey = F.forcedSwitchKeys()
-- lose: the mirror of the normal steering, as frontier_facility.lua does it. The foes stay at full
-- HP and the player's battlers are held at 1, so the room's battle is lost to real attacks.
local function steerBattle(f, lose)
  for b = 1, 3, 2 do
    local a = S.gBattleMons + b * S.BattlePokemon.size
    local mx = F.r16(a + S.BattlePokemon.maxHP)
    if lose then
      if F.r16(a + S.BattlePokemon.hp) > 0 and mx > 0 then F.w16(a + S.BattlePokemon.hp, mx) end
    elseif F.r16(a + S.BattlePokemon.hp) > 1 then F.w16(a + S.BattlePokemon.hp, 1) end
  end
  for b = 0, 2, 2 do
    local a = S.gBattleMons + b * S.BattlePokemon.size
    local mx = F.r16(a + S.BattlePokemon.maxHP)
    if lose then
      if F.r16(a + S.BattlePokemon.hp) > 1 then F.w16(a + S.BattlePokemon.hp, 1) end
    elseif F.r16(a + S.BattlePokemon.hp) > 0 and mx > 0 then F.w16(a + S.BattlePokemon.hp, mx) end
  end
  if f % 20 ~= 0 then F.idle(1); return end
  for b = 0, math.min(F.battlers(), 4) - 1, 2 do
    if (F.r32(S.gBattlerControllerFuncs + 4 * b) & ~1) == (S.HandleInputChooseMove & ~1) then
      if b == 0 then pointToMove((f // 20) % 4) end
      -- The no-PP message can take exactly two cursor cycles, repeating the same empty
      -- move forever. Check the actual cursor for either ally in a double battle.
      local mon = S.gBattleMons + b * S.BattlePokemon.size
      local pp = mon + S.BattlePokemon.pp
      local cursor = F.r8(S.gMoveSelectionCursor + b)
      if F.r8(pp + cursor) == 0 then
        for slot = 0, 3 do
          if F.r16(mon + S.BattlePokemon.moves + slot * 2) ~= 0 and F.r8(pp + slot) > 0 then
            F.L(string.format("  Pike: battler %d out of PP in slot %d, choosing slot %d", b, cursor, slot))
            pointToMove(slot)
            break
          end
        end
      end
      break
    end
  end
  F.press("A", 2)
end

local function follower()
  for i = 0, 15 do
    local a = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(a) & 1) ~= 0 and F.r8(a + S.ObjectEvent.localId) == FOLLOWER then
      return { gfx = F.r16(a + S.ObjectEvent.graphicsId), visible = (F.r8(a + 1) & 0x20) == 0 }
    end
  end
end

-- A wild battle started from the grass leaves the script context WAITING with the player free, so
-- "not RUNNING" is the control test, not SHUTDOWN.
local function free()
  return F.ow() and F.r8(S.sGlobalScriptContextStatus) ~= 0 and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.gPlayerAvatar + S.PlayerAvatar.tileTransitionState) == 0 and not liveMenu()
end
local function settled()
  for _ = 1, 10 do
    if not free() then return false end
    F.idle(1)
  end
  return true
end

-- Tiles held by visible map objects (not the player, not the follower, which swaps places).
local function blockers()
  local t = {}
  for i = 0, 15 do
    local a = S.gObjectEvents + i * S.ObjectEvent.stride
    local id = F.r8(a + S.ObjectEvent.localId)
    if (F.r8(a) & 1) ~= 0 and (F.r8(a + 1) & 0x20) == 0 and id ~= FOLLOWER and id ~= 0xFF then
      t[(F.r16(a + 0x10) - 7) .. "," .. (F.r16(a + 0x12) - 7)] = true
    end
  end
  return t
end

-- First step of a shortest walk to (tx, ty), or nil. `block` holds the tiles to walk around.
local function nextDir(grid, tx, ty, block)
  local x0, y0 = F.pos()
  local function open(x, y)
    local row = grid[y + 1]
    if not row or x < 0 or x >= #row then return false end
    local cell = row:sub(x + 1, x + 1)
    if cell == "#" or (cell == "b" and y ~= y0) then return false end
    return not block[x .. "," .. y] or (x == tx and y == ty)
  end
  local seen, q = { [x0 .. "," .. y0] = "start" }, { { x0, y0 } }
  local steps = { { 0, -1, "Up" }, { -1, 0, "Left" }, { 1, 0, "Right" }, { 0, 1, "Down" } }
  local head = 1
  while head <= #q do
    local x, y = q[head][1], q[head][2]; head = head + 1
    if x == tx and y == ty then
      local k = x .. "," .. y
      while seen[k] ~= "start" do
        local p = seen[k]
        if p.from == x0 .. "," .. y0 then return p.dir end
        k = p.from
      end
      return nil
    end
    for _, d in ipairs(steps) do
      local nx, ny = x + d[1], y + d[2]
      local k = nx .. "," .. ny
      if not seen[k] and open(nx, ny) then
        seen[k] = { from = x .. "," .. y, dir = d[3] }
        q[#q + 1] = { nx, ny }
      end
    end
  end
  return nil
end

-- The fortune teller of the three-path room (cases with `fortune`). She stands at (8,5) and is
-- talked to from (8,6). Accepting her fortune must put the gold eye on the carpet before the arch
-- she names, (2,5), (6,5) or (10,5), and nowhere else; declining and the Pike Queen warning draw none.
local EYE, EYES = 0x35B, { { 2, 5 }, { 6, 5 }, { 10, 5 } }
local SIDES = { "on the left", "in the center", "on the right" }
local HINTS = { [0] = "nostalgia", "whispering", "aroma", "presence of people" }
local ROOM_HINT = { [0] = 3, 3, 1, 0, 0, 2, 2, 1, 4 }
local HINTED = 0xE10
local function tile(x, y)
  local w = F.r32(S.gBackupMapLayout)
  return F.r16(F.r32(S.gBackupMapLayout + 8) + 2 * ((x + 7) + w * (y + 7))) & 0x3FF
end
local function eyeMask()
  local m = 0
  for i, p in ipairs(EYES) do if tile(p[1], p[2]) == EYE then m = m | (1 << (i - 1)) end end
  return m
end
local function decode(addr)
  local out = {}
  for i = 0, 300 do
    local ch = F.r8(addr + i)
    if ch == 0xFF then break end
    if ch >= 0xBB and ch <= 0xD4 then out[#out + 1] = string.char(65 + ch - 0xBB)
    elseif ch >= 0xD5 and ch <= 0xEE then out[#out + 1] = string.char(97 + ch - 0xD5)
    else out[#out + 1] = " " end
  end
  return table.concat(out)
end
-- Talk once and answer the Yes/No with `accept`. Returns the pages shown and whether she asked.
local function askFortune(accept)
  local pages, last, asked = {}, nil, false
  F.w8(S.gStringVar4, 0xFF)
  F.face("Up"); F.press("A", 2)
  for i = 1, 4000 do
    F.idle(1)
    local t = decode(S.gStringVar4)
    if t ~= "" and t ~= last then pages[#pages + 1] = t; last = t end
    if liveMenu() == "yesno" then
      F.idle(20); choose(accept and 0 or 1); asked = true
    elseif i > 60 and settled() then
      break
    elseif i % 24 == 0 then
      F.press("A", 2)
    end
  end
  return table.concat(pages, " // "), asked
end
-- Returns the door the fortune names (1 to 3) and its hint, or nil when none was given.
local function fortune(tag, room, mode)
  local name = string.format("%s room %d fortune", tag, room)
  local hinted = F.r8(F.sb2() + HINTED)
  local idx, rtype = hinted & 7, (hinted >> 3) & 0xF
  F.check(name .. ": no eye before she is asked", eyeMask() == 0, "mask=" .. eyeMask())
  local text, asked = askFortune(mode ~= "decline")
  local mask = eyeMask()
  if rtype == 8 then
    F.check(name .. ": the Pike Queen warning draws no eye", not asked and mask == 0 and text:find("dreadful") ~= nil,
      string.format("mask=%d %s", mask, text))
    return nil
  end
  if mode == "decline" then
    F.check(name .. ": declining draws no eye", asked and mask == 0 and text:find("impertinence") ~= nil,
      string.format("mask=%d %s", mask, text))
    return nil
  end
  local hint = ROOM_HINT[rtype]
  F.check(name .. ": the eye lies before the " .. SIDES[idx + 1]:sub(8) .. " arch only", asked and mask == 1 << idx,
    string.format("mask=%d index=%d", mask, idx))
  F.check(name .. ": she names the path " .. SIDES[idx + 1], text:find("path " .. SIDES[idx + 1], 1, true) ~= nil, text)
  F.check(name .. ": she gives the " .. HINTS[hint] .. " fortune", text:find(HINTS[hint], 1, true) ~= nil, text)
  if room <= 2 or mode == "twice" then F.shot(string.format("%s_eye%d_%d", tag, room, idx)) end
  if mode == "twice" then
    -- Asked again and declined: the fortune already given keeps its mark.
    local again = askFortune(false)
    F.check(name .. ": declining a second ask keeps the eye", eyeMask() == 1 << idx and again:find("impertinence") ~= nil,
      string.format("mask=%d %s", eyeMask(), again))
  end
  return idx + 1, hint
end

-- One planned step toward (tx, ty); true once there.
local function walkTo(grid, tx, ty)
  local x, y = F.pos()
  if x == tx and y == ty then return true end
  local dir = nextDir(grid, tx, ty, blockers())
  -- The wild room is one lane wide, so a wandering wild Pokemon anywhere along it leaves no way
  -- around. Walk up to it as a player would: the contact starts its battle and clears the lane.
  if not dir and grid == GRID[WILD] then dir = nextDir(grid, tx, ty, {}) end
  if dir then F.step(dir) else F.idle(20) end
  return false
end

local function runCase(c, base, seed)
  local tag = c.name
  client.loadstate(base); F.idle(10)
  -- Case reads and setup that have to land before the lobby, on the state this case starts from.
  if c.pre then c.pre(F, S, tag) end
  if c.follow then F.w8(F.sb2() + FOLLOWER_SLOT, c.follow) end
  if c.streak then
    F.w16(F.sb2() + PIKE_STREAK, c.streak)
    F.w16(F.sb2() + PIKE_RECORD, c.streak)
    F.w16(F.sb2() + PIKE_TOTAL, c.streak // 14)
    F.w32(F.sb2() + STREAK_ACTIVE, F.r32(F.sb2() + STREAK_ACTIVE) | STREAK_PIKE_50)
  end
  assert(F.warpTo(0, 2, 6, 0, 3, 4, 0, 0, 0, FRONTIER, LOBBY, tag), "lobby warp failed")
  F.idle(60)
  local party0 = partyBytes()
  local follower0 = follower()
  local bp0 = F.r16(F.sb2() + BP)
  local lv = c.open and 1 or 0
  local streak0, record0, total0 = sb2u16(PIKE_STREAK + 2 * lv), sb2u16(PIKE_RECORD + 2 * lv), sb2u16(PIKE_TOTAL + 2 * lv)
  F.L(string.format("  %s: followerSlot=%d follower=%s streak=%d record=%d total=%d bp=%d", tag,
    F.r8(F.sb2() + FOLLOWER_SLOT), follower0 and string.format("%04X", follower0.gfx) or "none", streak0, record0, total0, bp0))

  if not F.check(tag .. ": walked to the lobby attendant", F.route({ { 5, 7 }, { 5, 6 } }, tag), where()) then return end
  F.face("Up"); F.press("A", 2); F.idle(30)
  local took = menu(0, tag .. "_challenge") and menu(lv, tag .. "_level")
  took = took and pickSlots(c.picks or { 1, 2, 3 })
  took = took and menu(0, tag .. "_save")
  if not F.check(tag .. ": took the challenge", took) then return end

  local rng = seed + (c.salt or 0)
  local function roll() rng = (rng * 1103515245 + 12345) % 2147483648; return rng end
  local doors, rooms, pauseDone, resumed, ended = 0, {}, false, false, false
  local answers = {}
  local lastMap, talked, door, inB, battles, wilds, lastNum = -1, false, nil, false, 0, 0, -1
  local lostRun = nil
  local writes, lastStreak, baseStreak = {}, streak0, streak0
  -- Save-block relocation bookkeeping for c.watch; see the watch block below.
  local transients, lastBase, moves, lastMoveFrame = {}, 0, 0, -99
  local asked, wantHint, fortunes, queenWarnings, declines = false, nil, 0, 0, 0
  local resumeParty = nil
  for f = 1, 160000 do
    if F.reportCrash(tag .. "_" .. f) then break end
    if TRACE and f % 2000 == 0 then
      F.L(string.format("    trace f=%d %s cb2=%08X ctx=%d lock=%d tts=%d menu=%s", f, where(), F.cb2(),
        F.r8(S.sGlobalScriptContextStatus), F.r8(S.sLockFieldControls),
        F.r8(S.gPlayerAvatar + S.PlayerAvatar.tileTransitionState), tostring(liveMenu() or "none")))
      if f % 10000 == 0 then F.shot(tag .. "_trace") end
    end
    local m = F.mapn()
    -- c.watch: every change of the Pike's own win-streak field, frame by frame, with the map it
    -- happened on, how many battles the run had seen by then and the script command that was
    -- running. The harness has no watchpoint API (mgba_shim.lua keeps mGBA's core object private
    -- and exposes no debugger), so a once-a-frame sample of the save field plus the live
    -- sGlobalScriptContext.scriptPtr is what names the writer: a script-driven write leaves the
    -- pointer inside the label that did it, and a write from C code leaves the context idle.
    if c.watch then
      local base = F.sb2()
      local v = F.r16(base + PIKE_STREAK + 2 * lv)
      -- ★ THE SAVE BLOCKS MOVE, so two samples of "the same address" are not always samples of the
      -- same object. MoveSaveBlocks_ResetHeap (src/load_save.c:251) backs SaveBlock1/2 and the
      -- storage up into gHeap, calls SetSaveBlocksPointers to slide all three to a NEW base, and
      -- only then copies the data back; CB2_InitBattle runs it on every battle entry
      -- (src/battle_main.c:514) and the field return runs it again (src/overworld.c:3069). A
      -- once-a-frame sampler can therefore land on the new base before the copy-back and read
      -- whatever was there, which is how the first run of this watch logged a 1 -> 0 -> 1 pair on
      -- consecutive frames with the script context WAITING at the same address both times.
      --
      -- A change is only counted as a WRITE while CB2_Overworld owns the screen. That loses no
      -- real write and is not a guard over a symptom: pikeWinStreaks has exactly three writers --
      -- SetBattlePikeData (src/battle_pike.c:656), reachable only as BATTLE_PIKE_FUNC_SET_DATA
      -- through the CallBattlePikeFunction special, and the two zeroing paths at
      -- src/battle_pike.c:1616 and src/frontier_util.c:1891 -- and all three run from script
      -- specials, which only run under CB2_Overworld. Every change seen under any other main
      -- callback is recorded as a TRANSIENT with the distance to the last relocation, and asserted
      -- to be one, so the artifact is proven rather than hidden.
      local inOw = (F.cb2() & ~1) == (S.CB2_Overworld & ~1)
      -- The lobby's EventScript_EnterChallenge zeroes the streak as it starts the challenge, and
      -- that runs in the attendant's menus, before this loop. Take the value the loop starts on as
      -- the baseline so the init is not counted as one of the challenge's own writes.
      if f == 1 then lastStreak, baseStreak, lastBase = v, v, base end
      if base ~= lastBase then
        moves = moves + 1
        lastMoveFrame = f
        F.L(string.format("    SAVE BLOCKS MOVED at frame %d: gSaveBlock2Ptr %08X -> %08X under cb2=%08X",
          f, lastBase, base, F.cb2()))
        lastBase = base
      end
      if v ~= lastStreak then
        -- ★ The SaveBlock2 POINTER goes in the record too. A once-a-frame sample cannot tell a
        -- write to the field from the field moving under the read, and the first run of this watch
        -- logged a 1 -> 0 -> 1 pair on consecutive frames with the script context WAITING at the
        -- same address both times -- which no script command and no sane C write can do. Logging
        -- gSaveBlock2Ptr and the whole eight-byte neighbourhood (both level modes' streaks and both
        -- records) says which it was: a real write moves one u16 and leaves the pointer alone.
        local nb = {}
        for i = 0, 3 do nb[#nb + 1] = string.format("%04X", F.r16(base + PIKE_STREAK + 2 * i)) end
        local w = { f = f, from = lastStreak, to = v, map = m, battles = battles,
                    battle = inBattle(), ctx = F.r8(S.sGlobalScriptContextStatus),
                    ptr = F.r32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr),
                    sb2 = base, grp = F.grp(), cb2 = F.cb2(), ow = F.ow(), inOw = inOw,
                    sinceMove = f - lastMoveFrame, nb = table.concat(nb, " ") }
        if inOw then writes[#writes + 1] = w else transients[#transients + 1] = w end
        F.L(string.format("    %s %d -> %d at frame %d on %d/%d (battles=%d inBattle=%s " ..
          "scriptStatus=%d scriptPtr=%08X sb2=%08X cb2=%08X ow=%s sinceMove=%d streak+record=[%s])",
          inOw and "STREAK" or "TRANSIENT", w.from, w.to, w.f, w.grp, w.map, w.battles,
          tostring(w.battle), w.ctx, w.ptr, w.sb2, w.cb2, tostring(w.ow), w.sinceMove, w.nb))
        lastStreak = v
      end
    end
    if F.ow() and m ~= lastMap then
      local num = F.r16(F.sb2() + BATTLE_NUM)
      if (m == NORMAL or m == WILD) and num ~= lastNum then
        doors, lastNum = doors + 1, num
        local rt = F.r8(S.sRoomType)
        rooms[#rooms + 1] = ROOMS[rt] or tostring(rt)
        F.L(string.format("  %s: room %d (battle num %d) %s at frame %d", tag, doors, num, rooms[#rooms], f))
        if wantHint then
          F.check(string.format("%s room %d: the room behind the marked arch matches the fortune", tag, doors),
            ROOM_HINT[rt] == wantHint, string.format("room %s, fortune %s", rooms[#rooms], HINTS[wantHint]))
          wantHint = nil
        end
      end
      lastMap, talked, door, asked = m, false, nil, false
    end
    if inBattle() then
      if not inB then
        inB, battles = true, battles + 1
        if F.mapn() == WILD then wilds = wilds + 1 end
      end
      -- gBattleOutcome is set while the battle is still running and the overworld clears it
      -- again on the way out, so sample it here rather than after F.ow() comes back.
      local oc = F.r8(S.gBattleOutcome)
      if oc ~= 0 then lostRun = oc end
      steerBattle(f, c.lose)
    elseif inB and inPartyMenu() then
      -- A faint mid-battle opens the forced switch on the fainted Pokemon, where A alone loops.
      if f % 20 == 0 then F.press(switchKey(), 2) else F.idle(1) end
    elseif atTitle() then
      F.shot(tag .. "_title")
      local booted = F.boot(nil, true)
      local status = F.r8(F.sb2() + STATUS)
      resumeParty = F.r8(S.gPartiesCount)
      F.L(string.format("  %s: continued at %s status=%d party=%d", tag, where(), status, resumeParty))
      resumed = booted and F.grp() == FRONTIER and F.mapn() == THREE
      lastMap = F.mapn()
    else
      if inB and F.ow() then inB = false end
      local k = liveMenu()
      if k then
        F.idle(20)
        choose(table.remove(answers, 1) or 0)
      elseif F.grp() == FRONTIER and (m == THREE or m == NORMAL or m == WILD) and settled() then
        if m == THREE then
          if c.resetAfter and doors == c.resetAfter and not pauseDone then
            pauseDone = true
            F.shot(tag .. "_reset")
            for _ = 1, 10 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
            F.idle(30)
          elseif c.pauseAfter and doors == c.pauseAfter and not pauseDone then
            if walkTo(GRID[THREE], 4, 9) then
              F.face("Down"); F.shot(tag .. "_attendant")
              answers = { 1, 0 } -- "Continue?" NO, then "Save and quit?" YES
              pauseDone = true
              F.press("A", 2); F.idle(30)
            end
          elseif c.fortune and not asked then
            if walkTo(GRID[THREE], 8, 6) then
              asked = true
              local queen = (F.r8(F.sb2() + HINTED) >> 3) & 0xF == 8
              local mode = ({ "accept", "accept", "twice", "decline" })[roll() % 4 + 1]
              local d, hint = fortune(tag, doors + 1, mode)
              if d then door, wantHint, fortunes = DOORS[d], hint, fortunes + 1
              elseif queen then queenWarnings = queenWarnings + 1
              else declines = declines + 1 end
            end
          else
            door = door or DOORS[roll() % 3 + 1]
            walkTo(GRID[THREE], door[1], door[2])
          end
        elseif m == NORMAL and F.r8(S.sRoomType) == HEAL_PART and not talked then
          if walkTo(GRID[NORMAL], 4, 5) then
            F.face("Up"); F.press("A", 2); F.idle(30); talked = true
          end
        else
          walkTo(GRID[m], 4, 3)
        end
      elseif f % 30 == 0 then
        F.press("A", 2)
      else
        F.idle(1)
      end
      if doors >= 1 and F.grp() == FRONTIER and m == LOBBY and F.r8(F.sb2() + STATUS) == 0 and free() then
        F.idle(240)
        if free() then ended = true; break end
      end
    end
  end
  F.shot(tag .. "_end")
  F.L(string.format("  %s: rooms %s; battles %d (wild %d); emulator frame %d", tag, table.concat(rooms, ","), battles,
    wilds, emu.framecount()))

  local lvSuffix = 2 * lv
  local streak, record, total = sb2u16(PIKE_STREAK + lvSuffix), sb2u16(PIKE_RECORD + lvSuffix), sb2u16(PIKE_TOTAL + lvSuffix)
  local bp = F.r16(F.sb2() + BP)
  F.check(tag .. ": back in the lobby with control", ended and F.grp() == FRONTIER and F.mapn() == LOBBY, where())
  F.check(tag .. ": the party is byte-identical to the one that walked in", partyBytes() == party0,
    "now " .. personalities())
  F.check(tag .. ": frontier status cleared", F.r8(F.sb2() + STATUS) == 0, "status=" .. F.r8(F.sb2() + STATUS))
  if c.resetAfter then
    -- The last save is the lobby's, so Continue lands there and the attendant ends the challenge
    -- as unsaved.
    F.check(tag .. ": the reset came after the rooms it waited for", pauseDone and doors == c.resetAfter, "doors=" .. doors)
    F.check(tag .. ": Continue landed in the lobby", resumeParty == 6, "party=" .. tostring(resumeParty))
    F.check(tag .. ": the unsaved challenge ended the streak", streak == 0, string.format("%d -> %d", streak0, streak))
    F.check(tag .. ": the record and the total are unchanged", record == record0 and total == total0,
      string.format("record %d -> %d, total %d -> %d", record0, record, total0, total))
    F.check(tag .. ": no Battle Points for the unsaved challenge", bp == bp0, string.format("%d -> %d", bp0, bp))
  elseif c.lose then
    -- A facility loss ends in the lobby, never at a Pokemon Center, and pays nothing.
    -- EventScript_LostChallenge clears PIKE_DATA_WIN_STREAK_ACTIVE and leaves the streak VALUE
    -- alone (EventScript_QuitWithoutSaving is the one that zeroes it, and the next challenge's
    -- own init zeroes it again), so the active flag is the contract to assert here. The streak
    -- and record values are logged as well, and under c.watch they are asserted: the +1 on a run
    -- that cleared no room is the three-path room's own door pick, not a battle.
    F.L(string.format("  %s: streak %d -> %d, record %d -> %d, total %d -> %d after the loss",
      tag, streak0, streak, record0, record, total0, total))
    F.check(tag .. ": the challenge was lost for real", lostRun == 2,
      string.format("rooms=%d battles=%d outcome=%s", doors, battles, tostring(lostRun)))
    F.check(tag .. ": a lost challenge clears the Pike's active-streak flag",
      (F.r32(F.sb2() + STREAK_ACTIVE) & STREAK_PIKE_50) == 0,
      string.format("winStreakActiveFlags=%08X", F.r32(F.sb2() + STREAK_ACTIVE)))
    F.check(tag .. ": the completed-challenge total is unchanged", total == total0,
      string.format("total %d -> %d", total0, total))
    F.check(tag .. ": a lost challenge pays no Battle Points", bp == bp0, string.format("%d -> %d", bp0, bp))
    if c.watch then
      -- Where the +1 comes from. The Pike counts fourteen "rooms" per challenge
      -- (NUM_PIKE_ROOMS), not seven: the three-path room's own door pick is one and the room
      -- behind it is the next. data/scripts/battle_pike.inc raises PIKE_DATA_WIN_STREAK in
      -- BattlePikeThreePathRoom_EventScript_RoomWarp, which runs when the player steps through an
      -- arch, and again in the rooms' own _EventScript_Exit. So a run lost in room k has k door
      -- picks and k - 1 room exits behind it and the streak reads 2k - 1, with no write from the
      -- battle at all. That is the claim, asserted here rather than reasoned about.
      local onThree, inRoom, plusOne, duringBattle = 0, 0, true, 0
      for _, w in ipairs(writes) do
        if w.to ~= w.from + 1 then plusOne = false end
        if w.battle then duringBattle = duringBattle + 1 end
        if w.map == THREE then onThree = onThree + 1
        elseif w.map == NORMAL or w.map == WILD then inRoom = inRoom + 1 end
      end
      F.L(string.format("  %s: %d streak writes; %d on the three-path room, %d in a room, %d during a battle",
        tag, #writes, onThree, inRoom, duringBattle))
      -- The relocation artifact, named and held to its own contract rather than dropped quietly.
      local strayTransients = 0
      for _, t in ipairs(transients) do if t.sinceMove > 2 then strayTransients = strayTransients + 1 end end
      F.L(string.format("  %s: the save blocks moved %d times; %d changes seen outside CB2_Overworld",
        tag, moves, #transients))
      F.check(tag .. ": every change seen outside the overworld was the save blocks moving under the read",
        strayTransients == 0,
        string.format("%d of %d transients more than 2 frames from a relocation", strayTransients, #transients))
      F.check(tag .. ": every streak write was a single step up", plusOne and #writes > 0,
        "writes=" .. #writes)
      F.check(tag .. ": no streak write happened inside a battle", duringBattle == 0,
        "writes in battle=" .. duringBattle)
      F.check(tag .. ": the door picks account for one write each", onThree == doors,
        string.format("%d writes on the three-path room, %d rooms entered", onThree, doors))
      F.check(tag .. ": the rooms the run left account for the rest", inRoom == doors - 1,
        string.format("%d writes in a room, %d rooms entered", inRoom, doors))
      F.check(tag .. ": the lost run's streak is its door picks plus its room exits",
        streak == baseStreak + 2 * doors - 1,
        string.format("%d -> %d, %d rooms entered", baseStreak, streak, doors))
      F.check(tag .. ": the first write came before the run's first battle, on the three-path room",
        writes[1] ~= nil and writes[1].battles == 0 and writes[1].map == THREE,
        writes[1] and string.format("map=%d battles=%d", writes[1].map, writes[1].battles) or "none")
      F.check(tag .. ": the record only ever holds the streak the run reached", record == math.max(record0, streak),
        string.format("record %d -> %d, streak %d", record0, record, streak))
    end
  else
    F.check(tag .. ": seven rooms were played", doors == 7, "doors=" .. doors)
    F.check(tag .. ": the streak counts the fourteen rooms", streak == streak0 + 14, string.format("%d -> %d", streak0, streak))
    F.check(tag .. ": the record holds the streak", record == math.max(record0, streak), string.format("%d -> %d", record0, record))
    F.check(tag .. ": one more completed challenge", total == total0 + 1, string.format("%d -> %d", total0, total))
    local award = c.streak and 11 or 1
    F.check(tag .. ": the Battle Point award was added", bp - bp0 == award, string.format("%d -> %d (want +%d)", bp0, bp, award))
  end
  if c.fortune then
    F.L(string.format("  %s: %d fortunes followed, %d declined, %d Pike Queen warnings", tag, fortunes, declines, queenWarnings))
    F.check(tag .. ": she was asked in every three-path room", fortunes + declines + queenWarnings == doors,
      string.format("%d of %d", fortunes + declines + queenWarnings, doors))
    if c.streak then F.check(tag .. ": the last room's ask was the Pike Queen warning", queenWarnings == 1, "n=" .. queenWarnings) end
  end
  if c.streak then
    F.check(tag .. ": the last room was the Pike Queen's", rooms[#rooms] == "queen", tostring(rooms[#rooms]))
    F.check(tag .. ": the Pike Queen gave the silver symbol", flag(FLAG_SYS_PIKE_SILVER))
  end
  if c.pauseAfter then
    F.check(tag .. ": Continue resumed the challenge in the three-path room", resumed, "party=" .. tostring(resumeParty))
    F.check(tag .. ": the paused save kept all six Pokemon", resumeParty == 6, "party=" .. tostring(resumeParty))
  end
  F.step("Down"); F.idle(20); F.step("Down"); F.idle(60)
  local fol = follower()
  F.check(tag .. ": the chosen follower walks behind the player again", fol ~= nil and fol.visible and follower0 ~= nil
    and fol.gfx == follower0.gfx, fol and string.format("gfx=%04X visible=%s want=%04X", fol.gfx, tostring(fol.visible),
      follower0 and follower0.gfx or 0) or "none")
  if c.follow then
    local slot = F.r8(F.sb2() + FOLLOWER_SLOT)
    F.check(tag .. ": the follower choice names the same party slot", slot == c.follow, "followerSlot=" .. slot)
  end
  -- Whatever else this case wants read back in the lobby once the challenge is over.
  if c.after then c.after(F, S, tag) end
end

F.run(function()
  assert(F.boot(100), "Fresh game did not boot")
  -- Before the party, so a setup that crosses regions (which boxes the carried party) still
  -- leaves the six entrants this driver's cases expect.
  if opts and opts.setup and not opts.setup(F, S) then
    F.check("shared setup finished", false)
    F.finish()
    return
  end
  for i, sp in ipairs(SPECIES) do giveMon(sp, MOVES[i]) end
  F.check("six Pokemon in the party", F.r8(S.gPartiesCount) == 6, "n=" .. F.r8(S.gPartiesCount))
  for i, item in ipairs(ITEMS) do setHeldItem(party(i - 1), item) end
  setHeldItem(party(3), 522) -- Lum Berry on the Pikachu that pause_resume enters first
  local base = F.out .. suiteName .. "_base.ss"
  client.savestate(base)
  local only = os.getenv("PW_CASE")
  local seed = tonumber(os.getenv("PW_PIKE_SEED") or "") or 20261119
  F.L("  door seed " .. seed)
  for _, c in ipairs(CASES) do
    if not only or c.name:find(only, 1, true) then runCase(c, base, seed) end
  end
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
end
