-- Battle Status (L in battle) inside Battle Frontier challenges, with real input: the Arena, the Palace
-- and the Factory (rental Pokemon). Each case takes the challenge at the desk, opens Battle Status at
-- the first command prompt of the first battle, opens the first card's details, backs out, and
-- compares sprite sheet tags, OBJ tiles, palette tags and sprites before and after. It then wins the
-- battle and retires, so the driver's own checks (party restored, status cleared, follower back) run
-- on a challenge that had the screen opened in it. The driver is shared with FrontierFacilityStress.lua.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/FrontierBattleStatus.lua <rom.gba>
-- Knob: PW_CASE=<text> runs the cases whose name contains the text.

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path

local done = {}
local function onTurn(F, S, tag, battles)
  if done[tag] or battles ~= 1 then return end
  local function cb2() return F.cb2() end
  local function inBattle() return cb2() == (S.BattleMainCB2 & ~1) end
  local function inInfo() return cb2() == (S.BattleInfoMainCB & ~1) end
  local function infoInput() return inInfo() and F.taskLive(S.Task_BattleMenuStatus_HandleInput) end
  local function fading() return (F.r32(S.gPaletteFade + S.PaletteFade.activeWord) & 0x80000000) ~= 0 end
  local function ready()
    local fn = F.r32(S.gBattlerControllerFuncs) & ~1
    for _, p in ipairs(S.ActionInputFunctions) do if fn == p then return true end end
    return false
  end
  local function res()
    local tags, tiles, pals, sprites = 0, 0, 0, 0
    for i = 0, 63 do if F.r16(S.sSpriteTileRangeTags + 2 * i) ~= 0xFFFF then tags = tags + 1 end end
    for i = 0, 127 do
      local v = F.r8(S.sSpriteTileAllocBitmap + i)
      while v > 0 do tiles = tiles + (v & 1); v = v >> 1 end
    end
    for i = 0, 15 do if F.r16(S.sSpritePaletteTags + 2 * i) ~= 0xFFFF then pals = pals + 1 end end
    for i = 0, S.Sprite.count - 1 do
      if F.r8(S.gSprites + i * S.Sprite.stride + S.Sprite.inUse) & 1 ~= 0 then sprites = sprites + 1 end
    end
    return string.format("tags=%d tiles=%d pals=%d sprites=%d", tags, tiles, pals, sprites)
  end
  local function waitFor(fn, frames)
    for _ = 1, frames do
      if fn() then return true end
      if F.crashScreen() then return false end
      F.idle(1)
    end
    return false
  end
  if not (inBattle() and ready() and not fading()) then return end
  done[tag] = true
  F.idle(30)
  local before = res()
  F.shot(tag .. "_prompt")
  F.press("L", 2)
  local opened = waitFor(function() return infoInput() and not fading() end, 300)
  F.check(tag .. ": L opens Battle Status in the facility", opened, string.format("cb2=%08X", cb2()))
  if opened then
    F.idle(20); F.shot(tag .. "_status")
    F.press("A", 2); F.idle(60); F.shot(tag .. "_details")
    F.press("R", 2); F.idle(40); F.shot(tag .. "_details_page")
    for _ = 1, 8 do
      if not inInfo() then break end
      if infoInput() and not fading() then F.press("B", 2) end
      F.idle(20)
    end
  end
  local back = waitFor(function() return inBattle() and ready() and not fading() end, 400)
  F.check(tag .. ": the command prompt is back", back, string.format("cb2=%08X", cb2()))
  F.idle(20)
  local after = res()
  F.check(tag .. ": Battle Status leaves no sprite, tile or palette behind", before == after, before .. " -> " .. after)
  F.check(tag .. ": no crash screen after Battle Status", not F.crashScreen())
  F.shot(tag .. "_after")
end

require("frontier_facility")("FrontierBattleStatus", {
  { name = "arena_status", fac = "arena", mode = "retire", onTurn = onTurn },
  { name = "palace_status", fac = "palace", mode = "retire", onTurn = onTurn },
  { name = "factory_status", fac = "factory", mode = "retire", onTurn = onTurn },
})
