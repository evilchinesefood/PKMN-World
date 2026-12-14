-- python3 test/overworld/johto-playthrough/run.py --suite MessageText.lua
local here = (debug.getinfo(1, 'S').source:sub(2)):match('^(.*[/\\])')
package.path = here .. '?.lua;' .. here .. '../lua/?.lua;' .. assert(os.getenv('PW_PLAY_LUA')) .. '/?.lua;' .. package.path
local S = require('symbols')
local F = require('lib').new(S, 'MessageText')
local N = require('nav')(F, S)
local P = require('pwsym')

F.run(function()
  assert(F.boot(100))
  local bruno = N.decode(P.PokemonLeague_BrunosRoom_Text_Intro)
  local agatha = N.decode(P.PokemonLeague_AgathasRoom_Text_Intro)
  F.check('Bruno ends before the music ID', bruno:sub(-8) == 'Hoo hah!', bruno:sub(-32))
  F.check('Agatha ends before the music ID', agatha:sub(-16) == 'TRAINER battles!', agatha:sub(-32))
  local keys = N.decode(P.gText_NextBack)
  F.check('button icons keep their names', keys == '{A_BUTTON}NEXT {B_BUTTON}BACK', keys)
  local emoji = N.decode(P.gText_UnionRoomChatKeyboard_Emoji8)
  F.check('extra symbols keep their names', emoji:find('{EMOJI_HEART}{EMOJI_MOON}', 1, true) ~= nil, emoji)

  -- Control parameters can themselves look like terminators, placeholders or newlines.
  local function check(name, bytes, expected)
    local probe = require('nav')({ r8 = function(i) return assert(bytes[i + 1]) end }, S)
    local got = probe.decode(0, #bytes)
    F.check(name, got == expected, got)
  end
  check('three colors', {0xBB, 0xFC, 0x04, 0xFF, 0xFD, 0xFE, 0xBC}, 'AB')
  check('speaker, wait and sound', {0xBB, 0xFC, 0x19, 1, 0xFC, 0x0A, 0xFC, 0x10, 0xBB, 0, 0xBC}, 'AB')
  check('stop at the byte limit', {0xBB, 0xFC}, 'A')
  check('stop at the icon prefix', {0xBB, 0xF9}, 'A')
  F.finish()
end)
