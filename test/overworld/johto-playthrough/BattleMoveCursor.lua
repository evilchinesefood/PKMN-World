-- python3 test/overworld/johto-playthrough/run.py --suite BattleMoveCursor.lua
-- The playthrough must reach Defense Curl from Rock Polish without using an empty fourth box.
local here = (debug.getinfo(1, 'S').source:sub(2)):match('^(.*[/\\])')
package.path = here .. '?.lua;' .. here .. '../lua/?.lua;' .. assert(os.getenv('PW_PLAY_LUA')) .. '/?.lua;' .. package.path
local S, C, P = require('symbols'), require('pwconst'), require('pwsym')
local F = require('lib').new(S, 'BattleMoveCursor')
local N = require('nav')(F, S)

-- Start a wild encounter with a Magikarp that knows only Splash.
local function encounter()
  local addr = S.gStringVar4 + 960
  local fish = C.SPECIES_MAGIKARP
  local script = { 0xB6, fish & 255, fish >> 8, 3, 0, 0, 0, 0, 0, 0, 0, 0xB7, 0x02 }
  for i, b in ipairs(script) do F.w8(addr + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, addr)
  F.w8(S.sGlobalScriptContextStatus, 0)
  for _ = 1, 1200 do if N.inBattle() then return end; F.idle(1) end
  error('wild battle did not start')
end

F.run(function()
  assert(F.boot(100))
  local moves = { C.MOVE_TACKLE, C.MOVE_DEFENSE_CURL, C.MOVE_ROCK_POLISH }
  assert(N.giveMon({ species = C.SPECIES_GEODUDE, level = 9, moves = moves }))
  encounter()
  local choices = { 3, 2, 3, 1 }
  local turns = 0
  N.foeHook = function()
    turns = turns + 1
    local want = choices[turns] or 1
    N.avoidMoves = {}
    for i, move in ipairs(moves) do if i ~= want then N.avoidMoves[move] = true end end
    if turns >= 2 and turns <= 4 then
      local last = F.r16(P.gLastMoves)
      F.check('Geodude used the intended move on turn ' .. (turns - 1),
        last == moves[choices[turns - 1]], last)
    end
  end
  -- Record the cursor immediately before the driver commits to each move.
  local press = F.press
  F.press = function(key, n)
    if key == 'A' and choices[turns] and (F.r32(P.gBattlerControllerFuncs) & ~1) == (P.HandleInputChooseMove & ~1) then
      local slot = F.r8(P.gMoveSelectionCursor)
      if turns == 1 then F.check('only three moves', F.r8(P.gNumberOfMovesToChoose) == 3) end
      F.check('cursor on the requested move on turn ' .. turns, slot + 1 == choices[turns], slot)
      F.shot('move_' .. turns)
    end
    return press(key, n)
  end
  N.battle({ fight = true })
  F.press = press
  F.check('the battle went through both diagonal choices', turns >= #choices, turns)
  F.finish()
end)
