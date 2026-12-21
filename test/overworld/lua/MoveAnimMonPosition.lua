-- A move's animation leaves both Pokemon where they stood.
--
-- Accelerock moved its user along an ellipse (AnimTask_TranslateMonElliptical, which writes x2 outright
-- and zeroes it at the end) and lunged it twice at the same time (gHorizontalLungeSpriteTemplate, which
-- adds to x2 and later takes the same amount away). The ellipse ended between the two halves of the
-- lunges, so a foe's Pokemon stayed 6 pixels to the right until something else reset it.
--
-- Setup: debug gives two Lv. 5 Pokemon and warps to Route 101; a wild battle starts by walking in grass.
-- From one savestate at the first action menu, each case waits its own number of frames, the suite writes
-- the move under test into one side's slots and Splash into the other's, and the turn is played with real
-- input. Quick Attack, the same animation without the lunges, and Tackle, a lunge alone, are controls.
--
-- Oracle, once the next action menu has been up for 40 frames: the sprite offsets x2 and y2 of both
-- Pokemon are what a turn of Splash against Splash leaves, and the move's user did leave its place while
-- the animation ran (the move was seen).
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/MoveAnimMonPosition.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "MoveAnimMonPosition")

local HUB_GROUP = 100
local CONTEXT_SHUTDOWN = 2
local BM = S.BattlePokemon
local BM_DEFENSE, BM_SPDEF, BM_ABILITY, BM_LEVEL, BM_ITEM = 4, 10, 32, 44, 48
local ABILITY_NO_GUARD, ITEM_FOCUS_SASH = 99, 481
local SPECIES_MARSHTOMP, SPECIES_COMBUSKEN = 259, 256
local MOVE_TACKLE, MOVE_QUICK_ATTACK, MOVE_SPLASH, MOVE_ACCELEROCK = 33, 98, 150, 663
local SPRITE_SIZE, SPRITE_X2, SPRITE_Y2 = 68, 0x24, 0x26
local PLAYER, FOE = 0, 1
local ACTION_FIGHT = 0
local PHASES = 8 -- the wait before the turn, in frames

local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function ctrl(b) return F.r32(S.gBattlerControllerFuncs + b * 4) & ~1 end
local function isActionB(b)
  for _, p in ipairs(S.ActionInputFunctions) do if ctrl(b) == (p & ~1) then return true end end
  return false
end
local function isAction() return isActionB(0) end
local function animating() return F.r8(S.gAnimScriptActive) ~= 0 end
local function options() return F.sb2() + S.SaveBlock2.optionsU16 end
-- Instant text, battle scene on: the animations are the subject.
local function battleOptions() F.w16(options(), (F.r16(options()) & ~(7 | (1 << 10))) | 3) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
-- The debug species field starts at 1, so it yields 1 + the spun value.
local function giveMon(species)
  local v = species - 1
  F.dbg(); F.sel(3); F.sel(1); F.idle(20)
  F.spin(v // 100, (v // 10) % 10, v % 10); F.idle(20); F.spin(0, 0, 5); F.idle(60); F.bOut(4)
end
-- A visible wild Pokemon that wanders into the player between cases starts a battle of its own,
-- which swallows the debug-menu inputs below. Win it outright and let the warp try again.
local function endStrayBattle()
  for _ = 1, 600 do
    if inBattle() or hasControl() then break end
    F.idle(1)
  end
  if not inBattle() then return end
  for i = 1, 1500 do
    if isActionB(0) then break end
    F.idle(1)
    if i % 30 == 0 then F.press("A", 2) end
  end
  F.w8(S.gBattleOutcome, 1)
  for i = 1, 1500 do
    if hasControl() then break end
    F.idle(1)
    if i % 20 == 0 then F.press("A", 2) end
  end
  F.idle(60)
end
local function warpToCoords(grp, map, x, y, tag)
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(grp)); F.spin(d(map))
    F.press("A", 2)
    for _ = 1, 400 do
      F.w8(S.sWarpDestination + 2, 0xFF)
      F.w16(S.sWarpDestination + 4, x)
      F.w16(S.sWarpDestination + 6, y)
      F.idle(1)
      local px, py = F.pos()
      if F.ow() and F.grp() == grp and F.mapn() == map and px == x and py == y then F.idle(90); return true end
    end
    F.bOut(5)
    endStrayBattle()
  end
  F.shot(tag .. "_warpfail")
  return false
end
-- B in the intro can leave the cursor on RUN.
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

local function offsets(b)
  local a = S.gSprites + F.r8(S.gBattlerSpriteIds + b) * SPRITE_SIZE
  return F.rs16(a + SPRITE_X2), F.rs16(a + SPRITE_Y2)
end
local function placed()
  local ax, ay = offsets(PLAYER)
  local bx, by = offsets(FOE)
  return string.format("player %d,%d foe %d,%d", ax, ay, bx, by)
end

-- Both sides survive the turn: full HP, weak attacks that never miss, a Focus Sash.
local function prep(b, move)
  local p = S.gBattleMons + b * BM.size
  for i = 0, 3 do F.w16(p + BM.moves + i * 2, move); F.w8(p + BM.pp + i, 20) end
  F.w16(p + BM.hp, F.r16(p + BM.maxHP)); F.w32(p + BM.status1, 0)
  F.w16(p + BM_ABILITY, ABILITY_NO_GUARD); F.w16(p + BM_ITEM, ITEM_FOCUS_SASH)
  F.w16(p + BM.attack, 1); F.w16(p + BM_DEFENSE, 999); F.w16(p + BM_SPDEF, 999); F.w8(p + BM_LEVEL, 1)
end

-- One turn; returns whether it reached the next action menu and whether `user` moved in an animation.
local function turn(moves, user)
  prep(PLAYER, moves[PLAYER]); prep(FOE, moves[FOE])
  F.press("A", 2); F.idle(20); F.press("A", 2); F.idle(20)
  local moved = false
  for i = 1, 3000 do
    F.idle(1)
    if F.reportCrash("turn") or not inBattle() then return false, moved end
    if animating() then moved = moved or offsets(user) ~= 0
    elseif i > 30 and isAction() then F.idle(40); return true, moved
    elseif i > 150 and i % 40 == 0 then F.press("B", 2) end
  end
  return false, moved
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  giveMon(SPECIES_MARSHTOMP); giveMon(SPECIES_COMBUSKEN)
  if not F.check("arrives on Route 101", warpToCoords(0, 16, 11, 10, "route101")) then F.finish(); return end
  battleOptions(); F.idle(60)
  for i = 1, 800 do if inBattle() then break end; F.step(i % 2 == 0 and "Up" or "Down") end
  for i = 1, 2500 do
    if isAction() then break end
    F.idle(1)
    if i > 300 and i % 30 == 0 then F.press("B", 2) end
  end
  if not F.check("a wild battle reaches its action menu", isAction()) then F.finish(); return end
  F.idle(60)
  if not F.check("the cursor is on FIGHT", steer(ACTION_FIGHT)) then F.finish(); return end
  F.idle(10)
  local anchor = F.out .. "action.ss"
  assert(client.savestate(anchor))
  local ok = turn({ [PLAYER] = MOVE_SPLASH, [FOE] = MOVE_SPLASH }, FOE)
  local rest = placed()
  if not F.check("a turn of Splash against Splash", ok, rest) then F.finish(); return end
  for _, c in ipairs({ { "Accelerock", MOVE_ACCELEROCK }, { "Quick Attack", MOVE_QUICK_ATTACK }, { "Tackle", MOVE_TACKLE } }) do
    for _, side in ipairs({ { "player", PLAYER }, { "foe", FOE } }) do
      local bad, unseen = {}, {}
      for phase = 0, PHASES - 1 do
        assert(client.loadstate(anchor)); F.idle(1 + phase)
        local moves = { [PLAYER] = MOVE_SPLASH, [FOE] = MOVE_SPLASH }
        moves[side[2]] = c[2]
        local done, moved = turn(moves, side[2])
        if not done or placed() ~= rest then
          bad[#bad + 1] = string.format("wait %d: %s", phase, done and placed() or "the turn did not end")
          if #bad == 1 then F.shot(string.format("%s_%s", c[1]:gsub(" ", ""), side[1])) end
        end
        if not moved then unseen[#unseen + 1] = phase end
      end
      F.check(string.format("%s's %s leaves both Pokemon in place (%d turns)", side[1], c[1], PHASES), #bad == 0, table.concat(bad, "; "))
      F.check(string.format("%s's %s moved its user in every turn", side[1], c[1]), #unseen == 0, "waits " .. table.concat(unseen, ","))
    end
  end
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
