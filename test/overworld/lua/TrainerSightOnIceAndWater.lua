-- A trainer who spots the player on a tile the player cannot stop on.
--
-- Two states, both reached with real input:
--   ice   Mahogany Town's gym floor is one sheet of MB_ICE. A step onto it is forced movement that
--         only ends at a wall, so the player is slid up column 8 and stopped at (8,4) by the
--         trainer standing on (8,3), who rotates on the spot with a sight range of one tile. The
--         spot therefore lands at the END of a slip, not on an ordinary step.
--   surf  Route 103's two swimmers stand on the water at (36,6) and (36,13) with a sight range of
--         five, so a surfing player crossing column 36 is seen from the water. A land trainer can
--         never do this: CheckPathBetweenTrainerAndPlayer (src/trainer_see.c) walks the tiles
--         between them and water is a collision for an on-foot NPC.
--
-- Each case wins the battle and then reads the player's tile, the avatar flags, the playing song,
-- the trainer's own flag (the trainer must still be on the map and must not re-challenge), and
-- whether the field still behaves (the ice still slips, the water is still surfable).
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/TrainerSightOnIceAndWater.lua
-- (PW_TSIW_CASE=name,name runs a subset.)

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "TrainerSightOnIceAndWater")

local HUB_GROUP = 100
local GRP_HOENN, MAP_ROUTE103 = 0, 18
local GRP_MAHOGANY_GYM, MAP_MAHOGANY_GYM = 92, 0

-- Column 8 of the gym is ten unbroken MB_ICE tiles from (8,14) up to (8,4); Clarissa stands on
-- (8,3) and blocks the eleventh, so a single Up ends the slip on the one tile she can see.
local ICE_START = { 8, 14 }
local CLARISSA = { 8, 3 }
local SHORE = { 21, 9 }               -- Route 103 land tile, water to the east
local WATER_LANE_Y = 9
local SWIM_TO_X = 36                  -- the swimmers' column

local TRAINER_FLAGS_START = 0x500
local TRAINER_ISABELLE = 736          -- the northern Route 103 swimmer

local AVATAR_ON_FOOT, AVATAR_SURFING = 1 << 0, 1 << 3
local BATTLE_TYPE_TRAINER = 1 << 3
local CONTEXT_RUNNING = 0
local MAP_OFFSET = 7
local SPECIES_LAPRAS = 131
local ITEM_SURF_TOOL = 876
local SCRIPT_BUF = 0x02020000
local B_OUTCOME_WON = 1

-- ---- readers ---------------------------------------------------------------------------------
local function avatar() return F.r8(S.gPlayerAvatar) end
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function where()
  local x, y = F.pos()
  return string.format("grp=%d map=%d (%d,%d) avatar=0x%02X", F.grp(), F.mapn(), x, y, avatar())
end
local function playingSong()
  local hdr = F.r32(S.gMPlayInfo_BGM)
  if hdr == 0 then return 0 end
  for id = 0, 700 do
    if F.r32(S.gSongTable + id * 8) == hdr then return id end
  end
  return -1
end
-- An object event is at map coord + MAP_OFFSET; localId identifies the map's own object.
local function objAt(x, y)
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1
      and F.rs16(b + S.ObjectEvent.x) - MAP_OFFSET == x
      and F.rs16(b + S.ObjectEvent.y) - MAP_OFFSET == y then
      return b, F.r8(b + S.ObjectEvent.localId)
    end
  end
  return nil, -1
end
local function objAlive(localId)
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 and F.r8(b + S.ObjectEvent.localId) == localId then
      return true, (F.r8(b + S.ObjectEvent.flags1) & (1 << 5)) == 0
    end
  end
  return false, false
end

-- ---- setup -----------------------------------------------------------------------------------
local function flagAddr(id) return F.sb1() + S.SaveBlock1.flags + id // 8, 1 << (id % 8) end
local function setFlag(id) local a, bit = flagAddr(id); F.w8(a, F.r8(a) | bit) end

local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  F.idle(20)
end
local function addItem(id, qty) runScript({ 0x44, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }) end
local function options() return F.sb2() + S.SaveBlock2.optionsU16 end
local function instantText() F.w16(options(), (F.r16(options()) & ~7) | 3) end
local function tapDown(n) for _ = 1, n do F.press("Down", 3); F.idle(16) end end

local function giveMon(species, level)
  local v = species - 1
  F.dbg(); F.idle(50); tapDown(3); F.press("A", 3); F.idle(50)
  tapDown(1); F.press("A", 3); F.idle(40)
  F.spin(d(v)); F.idle(20)
  F.spin(d(level)); F.idle(60)
  F.bOut(6)
end

local function warpAway(grp, map)
  if not (F.grp() == grp and F.mapn() == map) then return end
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(GRP_HOENN)); F.spin(d(MAP_ROUTE103))
    F.press("A", 2)
    for _ = 1, 400 do
      F.idle(1)
      if F.ow() and F.grp() == GRP_HOENN and F.mapn() == MAP_ROUTE103 then F.idle(90); return end
    end
    F.bOut(5)
  end
end

local function warpToCoords(grp, map, x, y, tag)
  warpAway(grp, map)
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(grp)); F.spin(d(map))
    F.press("A", 2)
    for _ = 1, 600 do
      F.w8(S.sWarpDestination + 2, 0xFF)
      F.w16(S.sWarpDestination + 4, x)
      F.w16(S.sWarpDestination + 6, y)
      F.idle(1)
      local px, py = F.pos()
      if F.ow() and F.grp() == grp and F.mapn() == map and px == x and py == y then F.idle(150); return true end
    end
    F.bOut(5)
  end
  F.shot(tag .. "_warpfail")
  return false
end

-- ---- battle -----------------------------------------------------------------------------------
-- How the battle is won is not under test, only the field it hands back. The cursor is parked on
-- whichever slot holds a damaging move, and that slot's PP and the lead's HP are topped up so a
-- run of back-to-back challenges cannot end in a whiteout and lose the field state under test.
local HITTERS = { [56] = true, [58] = true, [57] = true, [362] = true, [34] = true, [352] = true }
local function hitterSlot(b)
  local mon = S.gBattleMons + b * S.BattlePokemon.size
  for i = 0, 3 do
    if HITTERS[F.r16(mon + S.BattlePokemon.moves + 2 * i)] then return i end
  end
  return 0
end
local function ctrl(b) return F.r32(S.gBattlerControllerFuncs + b * 4) & ~1 end
local function isAction()
  for _, p in ipairs(S.ActionInputFunctions) do if ctrl(0) == (p & ~1) then return true end end
  return false
end
local function steer(want)
  for _ = 1, 8 do
    local cur = F.r8(S.gActionSelectionCursor)
    if cur == want then return true end
    local key
    if (cur & 1) ~= (want & 1) then key = (cur & 1) < (want & 1) and "Right" or "Left"
    else key = (cur & 2) < (want & 2) and "Down" or "Up" end
    F.press(key, 2); F.idle(10)
  end
  return F.r8(S.gActionSelectionCursor) == want
end
-- Route 103's water has wild encounters; the swim leaves them behind rather than fighting them.
local function runFromWild(tag)
  for _ = 1, 12 do
    if not inBattle() then break end
    if isAction() then
      F.w16(S.gBattleMons + 32, 50)       -- Run Away, so the escape never fails
      if steer(3) then F.press("A", 2) end
    end
    for i = 1, 400 do
      if not inBattle() or (i > 60 and isAction()) then break end
      F.idle(1)
      if i % 30 == 0 then F.press("B", 2) end
    end
  end
  for i = 1, 3000 do
    if hasControl() then break end
    F.idle(1)
    if i % 30 == 0 then F.press("B", 2) end
  end
  F.idle(60)
end

local function winBattle(tag)
  local slot = { [0] = 0, [2] = 0 }
  for i = 1, 40000 do
    if not inBattle() then break end
    local atAction = isAction()
    for _, b in ipairs({ 0, 2 }) do
      if b < F.r8(S.gBattlersCount) then
        if i == 1 or i % 300 == 0 then slot[b] = hitterSlot(b) end
        local mon = S.gBattleMons + b * S.BattlePokemon.size
        F.w8(S.gMoveSelectionCursor + b, slot[b])
        F.w8(mon + S.BattlePokemon.pp + slot[b], 5)
        -- The field hand-back is under test, not the battle: the player's side cannot be allowed
        -- to white out, which would warp away the tile the assertions read. Only between turns,
        -- so the write never lands inside a damage or faint sequence.
        if atAction then F.w16(mon + S.BattlePokemon.hp, F.r16(mon + S.BattlePokemon.maxHP)) end
      end
    end
    if i % 10 == 0 then F.press("A", 2) end
    if i % 600 == 0 then
      F.L(string.format("    %s t=%d battlers=%d hp0=%d hp2=%d hp1=%d hp3=%d", tag, i,
        F.r8(S.gBattlersCount),
        F.r16(S.gBattleMons + S.BattlePokemon.hp),
        F.r16(S.gBattleMons + 2 * S.BattlePokemon.size + S.BattlePokemon.hp),
        F.r16(S.gBattleMons + 1 * S.BattlePokemon.size + S.BattlePokemon.hp),
        F.r16(S.gBattleMons + 3 * S.BattlePokemon.size + S.BattlePokemon.hp)))
    end
    F.idle(1)
    if F.reportCrash(tag .. "_battle") then return false end
  end
  F.L(string.format("  %s: move slots %d/%d, outcome %d", tag, slot[0], slot[2], F.outcome()))
  F.check(tag .. ": the trainer battle ends in a win", not inBattle() and F.outcome() == B_OUTCOME_WON,
    string.format("cb2=%08X outcome=%d", F.cb2(), F.outcome()))
  for i = 1, 5000 do
    if hasControl() then break end
    F.idle(1)
    if i % 12 == 0 then F.press("A", 2) end
  end
  for _ = 1, 40 do
    if hasControl() and F.ow() then break end
    F.press("B", 2); F.idle(20)
  end
  F.idle(90)
  return true
end

-- Press `dir` and wait for the whole forced slide to settle, then report where it ended.
local function slide(dir, maxFrames)
  local x0, y0 = F.pos()
  for _ = 1, 10 do F.press(dir, 2); F.idle(2) end
  local last, still = { F.pos() }, 0
  for _ = 1, (maxFrames or 400) do
    if inBattle() then return F.pos() end
    F.idle(1)
    local x, y = F.pos()
    if x == last[1] and y == last[2] then
      still = still + 1
      if still > 30 then break end
    else
      last, still = { x, y }, 0
    end
  end
  local x, y = F.pos()
  F.L(string.format("    slide %s (%d,%d) -> (%d,%d)", dir, x0, y0, x, y))
  return x, y
end

-- ---- cases -----------------------------------------------------------------------------------
local function caseIce()
  local tag = "ice"
  if not F.check(tag .. ": reaches the Mahogany gym's ice floor",
    warpToCoords(GRP_MAHOGANY_GYM, MAP_MAHOGANY_GYM, ICE_START[1], ICE_START[2], tag)) then return end
  instantText(); F.idle(120)
  F.L(string.format("%s: on arrival %s", tag, where()))
  F.shot(tag .. "_arrival")

  -- One Up: the slip runs the whole column and ends on the tile she can see.
  local spotted = inBattle()
  if not spotted then
    local sx, sy = slide("Up")
    F.check(tag .. ": the slip runs the whole ice column", sy <= 4,
      string.format("ended at (%d,%d)", sx, sy))
    spotted = inBattle()
  end
  local _, claraId = objAt(CLARISSA[1], CLARISSA[2])
  F.check(tag .. ": the gym trainer stands at the top of column 8", claraId >= 0, "localId=" .. claraId)
  -- She rotates on the spot, so wait for her to come round to facing down, then through her
  -- approach and challenge text.
  for i = 1, 3000 do
    if inBattle() then spotted = true; break end
    F.idle(1)
    if i % 20 == 0 and F.r8(S.sLockFieldControls) ~= 0 then F.press("A", 2) end
    if F.reportCrash(tag .. "_wait") then return end
  end
  local bx, by = F.pos()
  F.L(string.format("%s: battle starts %s flags=0x%08X", tag, where(), F.battleFlags()))
  F.shot(tag .. "_spotted")
  if not F.check(tag .. ": a gym trainer spots the player off the ice", spotted, where()) then return end
  F.check(tag .. ": it is a trainer battle", (F.battleFlags() & BATTLE_TYPE_TRAINER) ~= 0,
    string.format("gBattleTypeFlags=0x%08X", F.battleFlags()))
  if not winBattle(tag) then F.shot(tag .. "_stuck"); return end

  local x, y = F.pos()
  F.L(string.format("%s: after the battle %s", tag, where()))
  F.shot(tag .. "_after")
  F.check(tag .. ": control returns to the field", hasControl(), where())
  F.check(tag .. ": the player is still in the gym",
    F.grp() == GRP_MAHOGANY_GYM and F.mapn() == MAP_MAHOGANY_GYM, where())
  F.check(tag .. ": the player is on foot on a whole tile",
    (avatar() & AVATAR_ON_FOOT) ~= 0, string.format("avatar=0x%02X", avatar()))
  local alive, visible = objAlive(claraId)
  F.check(tag .. ": the beaten trainer is still standing there", alive and visible,
    string.format("alive=%s visible=%s", tostring(alive), tostring(visible)))

  -- The ice still slips: one press must carry the player more than one tile.
  local sx, sy = F.pos()
  local ex, ey = slide("Down")
  F.check(tag .. ": the ice still slides the player", math.abs(ey - sy) + math.abs(ex - sx) >= 2,
    string.format("(%d,%d) -> (%d,%d)", sx, sy, ex, ey))
  -- And she does not challenge a second time.
  local again = false
  for _ = 1, 6 do
    slide("Up")
    if inBattle() then again = true; break end
  end
  F.check(tag .. ": the beaten trainer does not challenge again", not again, where())
  if again then winBattle(tag .. "_again") end
  F.shot(tag .. "_rewalk")
end

local function caseSurf()
  local tag = "surf"
  -- Both swimmers see the same water tile, so an untouched save opens a two-trainer double there.
  -- The field hand-back is what is under test, not the battle, so the northern one is marked
  -- already beaten and the southern one challenges alone.
  setFlag(TRAINER_FLAGS_START + TRAINER_ISABELLE)
  if not F.check(tag .. ": reaches the Route 103 shore",
    warpToCoords(GRP_HOENN, MAP_ROUTE103, SHORE[1], SHORE[2], tag)) then return end
  instantText(); F.idle(90)
  F.face("Right"); F.idle(20)
  F.shot(tag .. "_shore")
  for _ = 1, 8 do
    F.press("A", 2); F.idle(45)
    if (avatar() & AVATAR_SURFING) ~= 0 then break end
    if F.reportCrash(tag .. "_mount") then return end
  end
  if not F.check(tag .. ": A on the shore starts Surf", (avatar() & AVATAR_SURFING) ~= 0, where()) then
    F.shot(tag .. "_nosurf"); return
  end
  F.idle(120)
  local songBefore = playingSong()
  F.shot(tag .. "_surfing")

  local spotted, wilds = false, 0
  local function handleWild()
    if inBattle() and (F.battleFlags() & BATTLE_TYPE_TRAINER) ~= 0 then spotted = true; return true end
    if inBattle() then wilds = wilds + 1; runFromWild(tag) end
    return spotted
  end
  for _ = 1, 160 do
    if handleWild() then break end
    if F.reportCrash(tag .. "_swim") then return end
    local x, y = F.pos()
    if x == SWIM_TO_X and y == WATER_LANE_Y then break end
    local dir
    if y ~= WATER_LANE_Y then dir = y > WATER_LANE_Y and "Up" or "Down"
    elseif x < SWIM_TO_X then dir = "Right"
    else dir = "Left" end
    if not F.step(dir) then F.step(y < WATER_LANE_Y and "Down" or "Up") end
  end
  local px, py = F.pos()
  F.L(string.format("  %s: holding (%d,%d) after %d wild battles run from", tag, px, py, wilds))
  -- The swimmers patrol their column, so wait on it for one to face the player.
  for i = 1, 4000 do
    if handleWild() then break end
    F.idle(1)
    if i % 20 == 0 and F.r8(S.sLockFieldControls) ~= 0 then F.press("A", 2) end
    if F.reportCrash(tag .. "_wait") then return end
    local x, y = F.pos()
    if not inBattle() and hasControl() and (x ~= SWIM_TO_X or y ~= WATER_LANE_Y) then
      local dir
      if y ~= WATER_LANE_Y then dir = y > WATER_LANE_Y and "Up" or "Down"
      elseif x < SWIM_TO_X then dir = "Right" else dir = "Left" end
      F.step(dir)
    end
  end
  F.L(string.format("%s: battle starts %s flags=0x%08X", tag, where(), F.battleFlags()))
  F.shot(tag .. "_spotted")
  if not F.check(tag .. ": a swimmer spots the surfing player", spotted, where()) then return end
  F.check(tag .. ": it is a trainer battle", (F.battleFlags() & BATTLE_TYPE_TRAINER) ~= 0,
    string.format("gBattleTypeFlags=0x%08X", F.battleFlags()))
  local bx, by = F.pos()
  if not winBattle(tag) then F.shot(tag .. "_stuck"); return end
  -- Nothing should follow, but absorb a second challenge rather than read the field mid-script.
  local extra = 0
  for _ = 1, 4 do
    if hasControl() then break end
    for i = 1, 600 do
      if inBattle() or hasControl() then break end
      F.idle(1)
      if i % 15 == 0 then F.press("A", 2) end
    end
    if inBattle() then
      extra = extra + 1
      if not winBattle(tag .. "_next" .. extra) then F.shot(tag .. "_stuck"); return end
    end
  end
  F.L(string.format("  %s: %d further trainers challenged from the same tile", tag, extra))

  local x, y = F.pos()
  F.L(string.format("%s: after the battle %s song=%d", tag, where(), playingSong()))
  F.shot(tag .. "_after")
  F.check(tag .. ": control returns to the field", hasControl(), where())
  F.check(tag .. ": the player is still surfing", (avatar() & AVATAR_SURFING) ~= 0,
    string.format("avatar=0x%02X", avatar()))
  F.check(tag .. ": the player stands where the battle started", x == bx and y == by,
    string.format("(%d,%d) want (%d,%d)", x, y, bx, by))
  F.check(tag .. ": the surf theme is playing again", playingSong() == songBefore,
    string.format("%d -> %d", songBefore, playingSong()))
  local moved = F.step("Left")
  if moved then F.step("Right") else moved = F.step("Up") end
  F.check(tag .. ": the water is still surfable", moved, where())
end

local CASES = { ice = caseIce, surf = caseSurf }
local ORDER = { "ice", "surf" }

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot", false); F.finish(); return end
  if F.reportCrash("post_boot") then F.check("boot survived", false); F.finish(); return end
  instantText()

  -- Two usable Pokemon, so the pair of Route 103 swimmers that both see the same water tile open
  -- one two-trainer double battle instead of challenging back to back.
  giveMon(SPECIES_LAPRAS, 100)
  giveMon(SPECIES_LAPRAS, 100)
  local n = F.r8(S.gPartiesCount)
  if not F.check("two Lapras are in the party", n >= 2, "gPartiesCount=" .. n) then F.finish(); return end
  addItem(ITEM_SURF_TOOL, 1)
  F.check("the Surf tool is in KEY ITEMS", F.keyItemSlot(ITEM_SURF_TOOL) >= 0)

  local pick = os.getenv and os.getenv("PW_TSIW_CASE") or nil
  local run = {}
  if pick and pick ~= "" then
    for name in pick:gmatch("[^,]+") do run[#run + 1] = name end
  else
    run = ORDER
  end
  for _, name in ipairs(run) do
    if CASES[name] then
      F.L("== case " .. name .. " ==")
      CASES[name]()
      if F.reportCrash(name .. "_end") then break end
    end
  end
  F.finish()
end)
