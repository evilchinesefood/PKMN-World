-- Mart shoppers must call the items on the shelf what the Bag calls them.
--
-- The expansion modernised several item names that the hand-written mart chatter still spells the
-- Gen III way. The Bag sells "X Defense", "X Sp. Atk" and "Paralyze Heal"; the shoppers asked for
-- X DEFEND, X SPECIAL and PARLYZ HEAL. The same lines name ANTIDOTE, ESCAPE ROPE, SUPER POTION and
-- X ATTACK correctly, so the three odd ones out are not a style, they are stale.
--
-- Four shoppers are walked up to and talked to with real input, two in Hoenn and two in Kanto:
--   Mauville Mart's expert  -- "X ATTACK and X DEFENSE"
--   Verdanturf Mart's boy   -- "X SP. ATK is crucial"
--   Lavender Mart's shopper -- all four X items in one list
--   Rustboro Mart's Pokefan -- "PARALYZE HEALS and ANTIDOTES"
-- Oracle: each line, read out of gStringVar4 where the game expands it, names the item the way
-- src/data/items.h names it, and none of the four says X DEFEND, X SPECIAL or PARLYZ.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/MartNpcItemNamesMatchTheBag.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "MartNpcItemNamesMatchTheBag")

local HUB_GROUP = 100
local CONTEXT_SHUTDOWN = 2

-- group, map, the tile to stand on, the way to face, and what the shopper must and must not say.
local SHOPPERS = {
  { tag = "mauville", grp = 10, map = 6, x = 5, y = 5, face = "Up",
    wants = { "X ATTACK", "X DEFENSE" }, stale = { "X DEFEND" }, key = "elevate the stats" },
  { tag = "verdanturf", grp = 6, map = 3, x = 5, y = 5, face = "Up",
    wants = { "X SP. ATK" }, stale = { "X SPECIAL" }, key = "is crucial" },
  { tag = "lavender", grp = 42, map = 1, x = 6, y = 3, face = "Up",
    wants = { "X ATTACK", "X DEFENSE", "X SPEED", "X SP. ATK" }, stale = { "X DEFEND", "X SPECIAL" },
    key = "are what I'm after" },
  { tag = "rustboro", grp = 11, map = 7, x = 9, y = 4, face = "Left", waitFor = { 8, 4 },
    wants = { "PARALYZE HEAL", "ANTIDOTE" }, stale = { "PARLYZ" }, key = "SHROOMISH" },
}

local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end

local function decode(addr, max)
  local out = {}
  for i = 0, (max or 500) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAC then out[#out + 1] = "?"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xAE then out[#out + 1] = "-"
    elseif c == 0xB8 then out[#out + 1] = ","
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = " "
    else out[#out + 1] = "~" end
  end
  return table.concat(out)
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
      if F.ow() and F.grp() == grp and F.mapn() == map and px == x and py == y then
        F.idle(120)
        F.L(string.format("  WARP %s ok (%d,%d)", tag, px, py))
        return true
      end
    end
    F.bOut(5)
  end
  F.shot(tag .. "_warpfail")
  return false
end

-- Rustboro's Pokefan wanders one tile up and down. Her tile has to be occupied before the player
-- turns toward it: F.face holds the key long enough to take a step onto an empty tile, and the
-- player would then be facing the shelf behind her ("The shelves brim with all sorts of POKéMON
-- merchandise.") instead of her. Wait for her to come back before each turn.
local function waitOn(s)
  if not s.waitFor then return true end
  for _ = 1, 300 do
    local px, py = F.pos()
    for _, o in ipairs(F.objdump()) do
      if o.x == s.waitFor[1] and o.y == s.waitFor[2] and not (o.x == px and o.y == py) then return true end
    end
    F.idle(4)
  end
  return false
end

-- Face the shopper and press A until their line is up.
local function talk(s)
  waitOn(s)
  F.face(s.face)
  local said
  for i = 1, 90 do
    F.press("A", 2); F.idle(26)
    local t = decode(S.gStringVar4)
    if t:find(s.key, 1, true) then said = t; break end
    if i % 8 == 0 and F.reportCrash(s.tag) then break end
    local px, py = F.pos()
    if px ~= s.x or py ~= s.y then F.leg(s.x, s.y) end
    waitOn(s)
    F.face(s.face)
  end
  F.idle(30)
  -- gStringVar4 holds the whole message from the first frame, so page through it for the
  -- screenshots: the item names are not on the page the line opens with.
  for page = 1, 3 do
    F.shot(s.tag .. "_page" .. page)
    F.press("A", 2); F.idle(50)
  end
  F.shot(s.tag)
  if said then F.L("  " .. s.tag .. ": " .. said) end
  for _ = 1, 20 do if hasControl() then break end F.press("B", 2); F.idle(20) end
  return said
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  for _, s in ipairs(SHOPPERS) do
    if F.check(s.tag .. ": reach the shopper", warpToCoords(s.grp, s.map, s.x, s.y, s.tag), where()) then
      instantText()
      local said = talk(s)
      if F.check(s.tag .. ": the shopper's line was read", said ~= nil, decode(S.gStringVar4)) then
        for _, want in ipairs(s.wants) do
          F.check(s.tag .. ": names " .. want, said:find(want, 1, true) ~= nil, said)
        end
        for _, bad in ipairs(s.stale) do
          F.check(s.tag .. ": does not say " .. bad, said:find(bad, 1, true) == nil, said)
        end
      end
      F.check(s.tag .. ": control returned", hasControl(),
        "lock=" .. F.r8(S.sLockFieldControls) .. " ctx=" .. F.r8(S.sGlobalScriptContextStatus))
    end
  end
  F.check("no crash screen", not F.crashScreen(), F.crashScreen() or "")
  F.finish()
end)
