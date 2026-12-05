-- KANTO's ELITE FOUR rooms: the doors they seal behind you, and what a loss leaves behind.
--
-- Each FRLG league room seals its entry with `setmetatile` the moment the player walks in and
-- opens the north door only once its owner is beaten, so the room's state lives in six metatiles
-- plus VAR_MAP_SCENE_POKEMON_LEAGUE. A whiteout runs EventScript_ResetEliteFour, which clears the
-- four DEFEATED flags and puts that var back to 0. Nothing played any of that before this: the
-- KANTO suites all warp straight to the Hall of Fame.
--
--   loss <member>   armed to that member's rung, the entry scene plays, the way back is sealed
--                   and the north door is shut; the fight is then thrown and the whiteout must
--                   leave VAR_MAP_SCENE_POKEMON_LEAGUE at 0 with all four flags clear
--   win             the whole ladder played for real: beat LORELEI, walk through the door she
--                   opens into BRUNO's room, and on through AGATHA and LANCE to the CHAMPION,
--                   the Hall of Fame and Continue
--   after           a champion who whites out in the rematch keeps the title and the game-clear
--                   bit, and loses only the ladder
--
-- The parts are separate cases so each fits the runner's default frame budget: this file plays
-- the four losses, KantoLeagueRoomDoorsLadder1.lua wins LORELEI and BRUNO, Ladder2 wins AGATHA
-- and LANCE, and KantoLeagueRoomDoorsCrown.lua plays the CHAMPION, the Hall of Fame and the
-- whiteout after it.
--
-- `PW_KLRD_SEED=<n>` reseeds the induction mash. `PW_KLRD_FULL=1` plays every part in one run
-- and needs `--env PW_MAX_FRAMES=900000`.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/KantoLeagueRoomDoors.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "KantoLeagueRoomDoors")

local HUB = { 100, 0 }
local LORELEI, BRUNO, AGATHA, LANCE = { 35, 75 }, { 35, 76 }, { 35, 77 }, { 35, 78 }
local CHAMPION, KANTO_HOF = { 35, 79 }, { 35, 80 }
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local ROW_PARTY_MENU, ROW_CLEAR_PARTY = 2, 8
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local PARTY_SIZE = 6
local SPECIES_RAYQUAZA, MOVE_SWIFT, MOVE_PSYCHIC = 384, 129, 94
local FLAG_DEFEATED_LORELEI = 0xEF8          -- BRUNO, AGATHA, LANCE and CHAMP follow it
local FLAG_KANTO_CHAMPION, FLAG_SYS_GAME_CLEAR = 0xA48, 0x94C
local VAR_MAP_SCENE_POKEMON_LEAGUE = 0xA041
local REGION_VARS_START = 0xA000
local SEED = tonumber(os.getenv("PW_KLRD_SEED") or "") or 1101
-- The whole thing runs to roughly 500,000 frames, so it is registered in three parts that each
-- fit the runner's default budget. PW_KLRD_FULL=1 plays all three in one run.
local PART = PW_KLRD_PART or os.getenv("PW_KLRD_PART") or "losses"
local FULL = (os.getenv("PW_KLRD_FULL") or "") ~= ""
local LADDER_FROM, LADDER_TO = 1, 4
if PART == "ladder1" then LADDER_FROM, LADDER_TO = 1, 2 end
if PART == "ladder2" then LADDER_FROM, LADDER_TO = 3, 4 end
local function want(p)
  if FULL or PART == "all" then return true end
  if p == "ladder" then return PART == "ladder" or PART == "ladder1" or PART == "ladder2" end
  return PART == p
end

local MASH = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
local rngState = SEED
local function rnd(n)
  rngState = (rngState * 1103515245 + 12345) & 0x7FFFFFFF
  return (rngState >> 8) % n
end

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function on(m) return F.grp() == m[1] and F.mapn() == m[2] end
local function flagAddr(id)
  if id >= 0x6000 then return F.sb3() + S.SaveBlock3.johtoFlags + (id - 0x6000) // 8, (id - 0x6000) % 8 end
  return F.sb1() + S.SaveBlock1.flags + id // 8, id % 8
end
local function flag(id) local a, b = flagAddr(id); return (F.r8(a) >> b) & 1 == 1 end
local function setFlag(id, on_)
  local a, b = flagAddr(id)
  if on_ == false then F.w8(a, F.r8(a) & ~(1 << b)) else F.w8(a, F.r8(a) | (1 << b)) end
end
local function varAddr(id) return F.sb3() + S.SaveBlock3.regionVars + (id - REGION_VARS_START) * 2 end
local function setVar(id, v) F.w16(varAddr(id), v) end
local function getVar(id) return F.r16(varAddr(id)) end
local function scene() return getVar(VAR_MAP_SCENE_POKEMON_LEAGUE) end
local function ladderClear()
  for i = 0, 4 do if flag(FLAG_DEFEATED_LORELEI + i) then return false end end
  return true
end
local function partyCount() return F.r8(S.gPartiesCount) end
local function monAddr(i) return S.gParties + i * S.Pokemon.size end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function free(n)
  for _ = 1, n or 40 do
    if hasControl() then return true end
    F.press("B", 2); F.idle(20)
  end
  return hasControl()
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function le16(b, v) b[#b + 1] = v & 0xFF; b[#b + 1] = (v >> 8) & 0xFF end
local function le32(b, v) le16(b, v & 0xFFFF); le16(b, (v >> 16) & 0xFFFF) end
-- Warp id 0 of each league room is its own entry tile, so the scene the room plays on arrival is
-- the one a player walking in from below would get.
local function warpToScene(m, frames)
  free(120)
  runScript({ 0x39, m[1], m[2], 0, 0, 0, 0, 0, 0x27, 0x02 })
  for _ = 1, (frames or 700) do
    F.idle(4)
    if on(m) then return true end
  end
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
  runScript(b); F.idle(40)
  return partyCount() == before + 1
end
local function tapDown(n) for _ = 1, n do F.press("Down", 3); F.idle(16) end end
local function clearParty()
  F.dbg(); F.idle(60)
  tapDown(ROW_PARTY_MENU); F.press("A", 3); F.idle(60)
  tapDown(ROW_CLEAR_PARTY); F.press("A", 3); F.idle(120)
  for _ = 1, 6 do F.press("B", 3); F.idle(20) end
  free()
end
local function sweepers(move)
  clearParty()
  for _ = 1, 3 do giveMon(SPECIES_RAYQUAZA, 100, move or MOVE_SWIFT) end
  return partyCount() == 3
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

local function isHof(c)
  return c == S.CB2_DoHallOfFameScreen or c == S.CB2_DoHallOfFameScreenFrlg
    or c == S.CB2_HallOfFame or c == S.CB2_HofIdle
end
local function isFrontEnd(c)
  return c == S.MainCB2_Intro or c == S.CB2_InitCopyrightScreenAfterBootup
    or c == S.MainCB2_WorldTitleScreen or c == S.CB2_InitMainMenu or c == S.CB2_MainMenu
    or c == S.CB2_InitTitleScreen
end
local function mashToFrontEnd(tag, budget)
  local seen, f, nextCrash = { hof = false }, 0, 600
  while f < budget do
    local c = F.cb2()
    if isHof(c) then seen.hof = true end
    if isFrontEnd(c) then seen.frontEnd = c; break end
    if f >= nextCrash then
      nextCrash = nextCrash + 600
      if F.noteCrash(tag .. "_mash" .. f) then break end
    end
    local hold, btn = 2 + rnd(5), MASH[rnd(#MASH) + 1]
    for _ = 1, hold do joypad.set({ [btn] = true }); emu.frameadvance() end
    local gap = rnd(6)
    for _ = 1, gap do joypad.set({}); emu.frameadvance() end
    f = f + hold + gap
  end
  joypad.set({})
  seen.frames = f
  return seen
end
local function continueFromFrontEnd()
  for _ = 1, 3000 do
    local c = F.cb2()
    if c == S.MainCB2_WorldTitleScreen or c == S.CB2_MainMenu then break end
    if c == S.MainCB2_Intro then F.press("Start", 2) end
    F.idle(1)
  end
  if F.cb2() == S.MainCB2_WorldTitleScreen then F.idle(120); F.press("Start", 2) end
  for _ = 1, 600 do if F.cb2() == S.CB2_MainMenu then break end F.idle(1) end
  F.idle(90)
  if F.cb2() ~= S.CB2_MainMenu then return false end
  F.press("A", 2)
  for _ = 1, 3000 do if F.ow() then break end F.idle(1) end
  return F.ow()
end

local function inBattle() return F.cb2() == S.BattleMainCB2 and F.battlers() > 0 end
local function awaitBattle(tag, frames)
  for _ = 1, (frames or 8000) // 10 do
    if F.reportCrash(tag) then return false end
    if inBattle() then F.idle(30); return true end
    F.press("A", 2); F.idle(8)
  end
  return false
end
-- Instant text, and Battle Style SET (optionsU16 bit 9): without SET the ELITE FOUR ask "will you
-- switch?" between every Pokemon and a pure-A driver answers YES and strands in the party screen.
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, F.r16(a) | 0x0007 | 0x0200)
end
local function pureA(tag, budget, until_)
  for f = 1, budget do
    if f % 20 == 0 and F.reportCrash(tag) then return false end
    if until_() then return true end
    if f % 3 == 0 then F.press("A", 2) else F.idle(2) end
  end
  return false
end
-- The doors are the subject, not the fights, so each fight is decided through the engine's own
-- faint path while the driver still presses A on the real battle menu, exactly as
-- LeagueLossRetry's champion rematch does: every foe on the field is held at 1 HP and the
-- player's side topped up. The faint still has to come from a move that lands, which is why
-- AGATHA's room is swept with PSYCHIC rather than SWIFT: a NORMAL move cannot touch her GHOSTs,
-- and a GENGAR pinned at 1 HP that nothing can hit never falls.
local function sweep(tag, budget)
  return pureA(tag, budget or 80000, function()
    if inBattle() then
      for b = 0, F.battlers() - 1 do
        local a = S.gBattleMons + b * S.BattlePokemon.size
        local hp = F.r16(a + S.BattlePokemon.hp)
        if b % 2 == 1 and hp > 1 then F.w16(a + S.BattlePokemon.hp, 1) end
        if b % 2 == 0 and hp > 0 then F.w16(a + S.BattlePokemon.hp, F.r16(a + S.BattlePokemon.maxHP)) end
      end
      return false
    end
    return F.outcome() ~= 0
  end)
end
-- Throw the fight through the engine's own faint path, so the whiteout is the game's.
local function bailOut(tag)
  for i = 0, PARTY_SIZE - 1 do
    local a = monAddr(i)
    if F.r16(a + S.Pokemon.maxHP) ~= 0 then F.w16(a + S.Pokemon.hp, 0) end
  end
  for i = 0, 3 do F.w16(S.gBattleMons + i * S.BattlePokemon.size + S.BattlePokemon.hp, 0) end
  return pureA(tag .. "_bail", 80000, function() return hasControl() end)
end

-- Walk in one direction until a step is refused, and report where that happened.
local function walkUntilBlocked(dir, limit)
  for _ = 1, limit or 12 do
    if not F.step(dir) then break end
  end
  local x, y = F.pos()
  return x, y
end

-- Each member stands in the middle of the column the door is in, so the tile below the door is
-- reached around the side aisle, not through them.
local SIDE = { { 5, 7 }, { 5, 3 }, { 6, 3 } }
local MEMBERS = {
  { tag = "lorelei", map = LORELEI, scene = 0, stand = { 6, 7 }, talk = { 6, 6 },
    door = SIDE, belowDoor = { 6, 3 }, backY = 11, next_ = BRUNO },
  { tag = "bruno",   map = BRUNO,   scene = 1, stand = { 6, 7 }, talk = { 6, 6 },
    door = SIDE, belowDoor = { 6, 3 }, backY = 11, next_ = AGATHA },
  { tag = "agatha",  map = AGATHA,  scene = 2, stand = { 6, 7 }, talk = { 6, 6 },
    door = SIDE, belowDoor = { 6, 3 }, backY = 11, next_ = LANCE, move = MOVE_PSYCHIC },
  -- LANCE's room is the long one: the entry is at (23,13), the corridor walk ends at (6,10), and
  -- the entry it seals at rows 14 to 16 is the only one of the four that was walkable to begin with.
  { tag = "lance",   map = LANCE,   scene = 3, stand = { 6, 10 }, talk = { 6, 9 },
    door = { { 5, 10 }, { 5, 6 }, { 6, 6 } }, belowDoor = { 6, 6 }, backY = 14, next_ = CHAMPION },
}

local function arm(i)
  for k = 0, 4 do setFlag(FLAG_DEFEATED_LORELEI + k, false) end
  for k = 0, i - 2 do setFlag(FLAG_DEFEATED_LORELEI + k, true) end
  setVar(VAR_MAP_SCENE_POKEMON_LEAGUE, MEMBERS[i].scene)
end

-- Warp in, let the entry scene run, and report where it parked the player.
local function enterRoom(m, tag)
  if not F.check(tag .. ": warped into the room", warpToScene(m.map), where()) then return false end
  for _ = 1, 600 do if hasControl() then break end F.idle(4) end
  F.idle(30)
  local x, y = F.pos()
  F.check(tag .. ": the entry scene walks the player in", x == m.stand[1] and y == m.stand[2], where())
  F.check(tag .. ": the scene var moved on", scene() == m.scene + 1, "scene=" .. scene())
  return hasControl()
end

-- The member stands directly above the tile the player must speak from, so the approach runs up
-- the side aisle at x=5 and steps back in. `leg` walks x first, so this works from either end.
local function talkTo(m, tag)
  local ok = F.route({ { 5, m.stand[2] }, { 5, m.talk[2] }, m.talk }, tag:gsub(" ", "_") .. "_talk")
  F.L(string.format("  %s: approach=%s party=%d at %s", tag, tostring(ok), partyCount(), where()))
  F.face("Up")
  F.press("A", 2)
end

F.run(function()
  if not F.boot(HUB[1]) then F.check("boot to the hub", false); F.finish(); return end
  F.idle(40)
  instantText()
  F.check("setup: a sweeping party", sweepers(), "n=" .. partyCount())
  F.check("setup: a save exists before the first induction", driveSave() == "done")

  -- Each member's room, armed to its own rung, played and then thrown away.
  for i, m in ipairs(MEMBERS) do
    if not want("losses") then break end
    F.L("-- loss " .. m.tag)
    arm(i)
    if enterRoom(m, "loss " .. m.tag) then
      F.shot("loss_" .. m.tag)
      local _, backY = walkUntilBlocked("Down")
      F.check("loss " .. m.tag .. ": the way back out is sealed behind the player", backY < m.backY,
        string.format("stopped at y=%d, the entry is y=%d", backY, m.backY))
      F.route(m.door, "loss_" .. m.tag .. "_door")
      local bx, by = F.pos()
      if F.check("loss " .. m.tag .. ": the tile below the north door is reachable",
        bx == m.belowDoor[1] and by == m.belowDoor[2], where()) then
        local stepped = F.step("Up")
        for _ = 1, 100 do if not on(m.map) then break end F.idle(2) end
        F.check("loss " .. m.tag .. ": the north door is shut before the fight",
          not stepped and on(m.map), string.format("stepped=%s at %s", tostring(stepped), where()))
      end
      talkTo(m, "loss " .. m.tag)
      if F.check("loss " .. m.tag .. ": the battle starts", awaitBattle("loss_" .. m.tag), where()) then
        F.check("loss " .. m.tag .. ": the thrown fight ends", bailOut("loss_" .. m.tag), where())
        F.check("loss " .. m.tag .. ": control returns after the whiteout", free(300), where())
        F.shot("loss_" .. m.tag .. "_after")
        F.check("loss " .. m.tag .. ": the whiteout left the league rooms", not on(m.map), where())
        F.check("loss " .. m.tag .. ": the ladder is back to the bottom", scene() == 0, "scene=" .. scene())
        F.check("loss " .. m.tag .. ": every DEFEATED flag was cleared", ladderClear())
      end
    end
    sweepers()
  end

  -- The ladder played for real, each door walked through.
  if want("ladder") then F.L("-- win"); arm(LADDER_FROM) end
  for i, m in ipairs(MEMBERS) do
    if not want("ladder") or i < LADDER_FROM then goto nextMember end
    if i > LADDER_TO then break end
    local tag = "win " .. m.tag
    -- `gsub` returns the count as a second value, so parenthesise it before it lands in an
    -- argument list and silently becomes someone's frame budget.
    local slug = (tag:gsub(" ", "_"))
    if i == LADDER_FROM then
      if not enterRoom(m, tag) then F.finish(); return end
    else
      -- Arrived through the door the previous member opened; the scene runs on its own.
      for _ = 1, 600 do if hasControl() then break end F.idle(4) end
      F.idle(30)
      local x, y = F.pos()
      F.check(tag .. ": the door led into the next room", x == m.stand[1] and y == m.stand[2], where())
      F.check(tag .. ": the scene var moved on", scene() == m.scene + 1, "scene=" .. scene())
    end
    F.check(tag .. ": a party this room can be swept with", sweepers(m.move), "n=" .. partyCount())
    talkTo(m, tag)
    if not F.check(tag .. ": the battle starts", awaitBattle(slug), where()) then
      F.shot("win_" .. m.tag .. "_nobattle"); F.finish(); return
    end
    F.check(tag .. ": the member goes down", sweep(slug) and F.outcome() == 1, "outcome=" .. F.outcome())
    F.check(tag .. ": control returns in the room", free(400), where())
    F.check(tag .. ": the member is recorded as beaten", flag(FLAG_DEFEATED_LORELEI + i - 1))
    F.shot("win_" .. m.tag)
    -- The door the win opened is the only way on, and it is reached around the side aisle.
    F.route(m.door, "win_" .. m.tag .. "_door")
    for _ = 1, 8 do
      if not on(m.map) then break end
      F.step("Up"); F.idle(20)
    end
    for _ = 1, 400 do if on(m.next_) then break end F.idle(4) end
    if not F.check(tag .. ": the door she opened leads on", on(m.next_), where()) then F.finish(); return end
    ::nextMember::
  end

  if not want("crown") then F.finish(); return end

  -- The CHAMPION's room starts its own battle as the player walks in.
  F.L("-- champion")
  if not on(CHAMPION) then
    -- Walk in the way a ladder-winner does: all four beaten and the scene var at LANCE's rung.
    for k = 0, 3 do setFlag(FLAG_DEFEATED_LORELEI + k, true) end
    setVar(VAR_MAP_SCENE_POKEMON_LEAGUE, 4)
    if not F.check("champion: in the CHAMPION's room", warpToScene(CHAMPION), where()) then
      F.finish(); return
    end
  end
  F.check("champion: the room starts the fight by itself", awaitBattle("champion", 30000), where())
  F.check("champion: the CHAMPION goes down", sweep("champion", 120000) and F.outcome() == 1,
    "outcome=" .. F.outcome())
  local seen = mashToFrontEnd("champion", 120000)
  F.check("champion: the Hall of Fame plays", seen.hof)
  F.check("champion: the ceremony ends at the front end", seen.frontEnd ~= nil, string.format("cb2=%08X", F.cb2()))
  if not F.check("champion: Continue reaches the field", continueFromFrontEnd(), string.format("cb2=%08X", F.cb2())) then
    F.finish(); return
  end
  F.idle(60); free(300)
  F.shot("champion_continued")
  F.check("champion: the KANTO title is set", flag(FLAG_KANTO_CHAMPION))
  F.check("champion: the game-clear bit is set", flag(FLAG_SYS_GAME_CLEAR))
  F.check("champion: the induction reset the ladder", scene() == 0 and ladderClear(), "scene=" .. scene())

  -- A champion who loses the rematch keeps the title and loses only the ladder.
  F.L("-- after")
  instantText()
  sweepers()
  local m = MEMBERS[1]
  if enterRoom(m, "after") then
    talkTo(m, "after")
    if F.check("after: the rematch starts", awaitBattle("after"), where()) then
      F.check("after: the thrown rematch ends", bailOut("after"), where())
      F.check("after: control returns after the whiteout", free(300), where())
      F.shot("after_whiteout")
      F.check("after: the ladder is back to the bottom", scene() == 0, "scene=" .. scene())
      F.check("after: every DEFEATED flag was cleared", ladderClear())
      F.check("after: the KANTO title survives the whiteout", flag(FLAG_KANTO_CHAMPION))
      F.check("after: the game-clear bit survives the whiteout", flag(FLAG_SYS_GAME_CLEAR))
    end
  end
  F.finish()
end)
