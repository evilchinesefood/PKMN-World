-- The two game designers must refuse an unfinished dex and must keep showing the diploma on
-- every later visit.
--
-- DiplomaRegionName.lua proves each diploma names its own region on one visit. This suite plays
-- what happens around that visit: the refusal line before the dex is complete, a second talk in
-- the same map visit, and a talk after leaving the map and coming back. The two scripts keep
-- different state, so they behave differently and both need playing:
-- Celadon's designer has none and re-shows the diploma on every talk; Lilycove's holds FLAG_TEMP_2
-- (cleared on every map load), so his first talk of a visit prints "come show me" and the fanfare
-- before the diploma and later talks go straight to it.
--
-- Oracles: the text expanded into gStringVar4, and a step after each diploma to prove control.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/DiplomaRepeatVisits.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "DiplomaRepeatVisits")

local HUB = 100
local CELADON_3F_G, CELADON_3F_M = 44, 9
local LILYCOVE_2F_G, LILYCOVE_2F_M = 13, 1
local CONTEXT_RUNNING = 0
local DEX_BYTES = S.SaveBlock1.dexCaught - S.SaveBlock1.dexSeen
local SPECIES_BULBASAUR, SPECIES_CHIKORITA = 1, 152
local FLAG_HIDE_LILYCOVE_MOTEL_GAME_DESIGNERS = 0x39D

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function clearFlag(n)
  local a = F.sb1() + S.SaveBlock1.flags + n // 8
  F.w8(a, F.r8(a) & ~(1 << (n % 8)))
end

local function clearDex()
  local c, s = F.sb1() + S.SaveBlock1.dexCaught, F.sb1() + S.SaveBlock1.dexSeen
  for i = 0, DEX_BYTES - 1 do F.w8(c + i, 0); F.w8(s + i, 0) end
end
-- Every species caught except `missing`, which the region's own completion check never asks for,
-- so the region is complete and the National Dex is not.
local function catchAllBut(missing)
  local c, s = F.sb1() + S.SaveBlock1.dexCaught, F.sb1() + S.SaveBlock1.dexSeen
  for i = 0, DEX_BYTES - 1 do F.w8(c + i, 0xFF); F.w8(s + i, 0xFF) end
  local a = c + (missing - 1) // 8
  F.w8(a, F.r8(a) & ~(1 << ((missing - 1) % 8)))
end

local function decode(addr, max)
  local out = {}
  for i = 0, (max or 500) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 then out[#out + 1] = " "
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAC then out[#out + 1] = "?"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xAE then out[#out + 1] = "-"
    elseif c == 0xB8 then out[#out + 1] = ","
    elseif c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = " "
    else out[#out + 1] = "?" end
  end
  return (table.concat(out):gsub("%s+", " "))
end

local DESIGNERS = {
  celadon = {
    name = "Celadon's game designer", grp = CELADON_3F_G, map = CELADON_3F_M,
    warp = { 0, 0, 3 }, grpDigits = { 0, 4, 4 }, mapDigits = { 0, 0, 9 },
    route = { { 11, 14 }, { 4, 14 }, { 4, 11 }, { 3, 11 }, { 3, 9 } }, at = { 3, 9 }, face = "Up",
    missing = SPECIES_CHIKORITA, dex = "KANTO", away = "Down",
    refuse = "When you finish", greet = nil,
  },
  lilycove = {
    name = "Lilycove's game designer", grp = LILYCOVE_2F_G, map = LILYCOVE_2F_M,
    warp = { 0, 0, 0 }, grpDigits = { 0, 1, 3 }, mapDigits = { 0, 0, 1 },
    route = { { 2, 2 }, { 5, 2 }, { 5, 6 } }, at = { 5, 6 }, face = "Left",
    missing = SPECIES_BULBASAUR, dex = "HOENN", away = "Right",
    refuse = "please come", greet = "GAME DESIGNER",
  },
}

-- Talk and page the whole scene, collecting every distinct expansion of gStringVar4.
local function talk(d, tag)
  if not F.check(tag .. ": walked to " .. d.name, F.leg(d.at[1], d.at[2]), where()) then return "" end
  F.face(d.face)
  F.w8(S.gStringVar4, 0xFF)
  local seen, order, shot = {}, {}, false
  F.press("A", 2)
  for _ = 1, 180 do if not hasControl() then break end; F.idle(1) end
  local calm = 0
  for i = 1, 4000 do
    if i % 16 == 0 and F.reportCrash(tag) then break end
    local t = decode(S.gStringVar4)
    if #t > 2 and not seen[t] then seen[t] = true; order[#order + 1] = t end
    if t:find("This document certifies", 1, true) and not shot then
      shot = true; F.idle(90); F.shot(tag)
    end
    if hasControl() then calm = calm + 1; F.idle(1)
    else
      calm = 0
      if i % 24 == 0 then F.press("A", 2) else F.idle(1) end
    end
    if calm >= 60 then break end
  end
  joypad.set({})
  local said = table.concat(order, " | ")
  F.L("  " .. tag .. ": " .. said)
  if not shot then F.shot(tag) end
  for _ = 1, 60 do if hasControl() then break end; F.press("B", 2); F.idle(20) end
  F.check(tag .. ": control returns and the player can step", hasControl() and F.step(d.away), where())
  F.leg(d.at[1], d.at[2])
  return said
end

local function dexName(t) return t:match("completed your (%u+) POK") end
local function warpIn(d, tag)
  local g, m = d.grpDigits, d.mapDigits
  local ok = F.warpTo(g[1], g[2], g[3], m[1], m[2], m[3], d.warp[1], d.warp[2], d.warp[3],
    d.grp, d.map, tag)
  if ok then instantText() end
  return ok
end

F.run(function()
  if not F.boot(HUB) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  clearFlag(FLAG_HIDE_LILYCOVE_MOTEL_GAME_DESIGNERS)

  for _, key in ipairs({ "celadon", "lilycove" }) do
    local d = DESIGNERS[key]

    -- 1. An empty dex: the refusal line, and no diploma.
    clearDex()
    F.check(key .. ": warp to " .. d.name, warpIn(d, key .. "_in"))
    F.check(key .. ": walked in from the warp", F.route(d.route, key), where())
    local t = talk(d, key .. "_empty")
    F.check(key .. ": an empty dex gets the come-back line", t:find(d.refuse, 1, true) ~= nil, t)
    F.check(key .. ": an empty dex shows no diploma",
      t:find("This document certifies", 1, true) == nil, t)

    -- 2. The region complete (and the National Dex not): the diploma, naming this region.
    catchAllBut(d.missing)
    t = talk(d, key .. "_first")
    F.check(key .. ": a complete regional dex shows the diploma",
      t:find("This document certifies", 1, true) ~= nil, t)
    F.check(key .. ": the diploma names the " .. d.dex .. " POKeDEX", dexName(t) == d.dex, t)

    -- 3. Straight back to him on the same map visit.
    t = talk(d, key .. "_second")
    F.check(key .. ": a second talk shows the diploma again",
      t:find("This document certifies", 1, true) ~= nil, t)
    F.check(key .. ": the second diploma still names " .. d.dex, dexName(t) == d.dex, t)

    -- 4. Leave the map and come back. Lilycove's FLAG_TEMP_2 is cleared by the map load, so his
    --    greeting comes round again; the diploma must still be there either way.
    F.check(key .. ": left for the hub", F.warpTo(1, 0, 0, 0, 0, 0, 0, 0, 0, HUB, 0, key .. "_out"))
    F.check(key .. ": warped back in", warpIn(d, key .. "_back"))
    F.check(key .. ": walked in again", F.route(d.route, key .. "_back"), where())
    t = talk(d, key .. "_return")
    F.check(key .. ": the diploma survives leaving and returning",
      t:find("This document certifies", 1, true) ~= nil, t)
    F.check(key .. ": the returned diploma still names " .. d.dex, dexName(t) == d.dex, t)
    if d.greet then
      F.check(key .. ": the map load brought his greeting back", t:find(d.greet, 1, true) ~= nil, t)
    end
  end
  F.finish()
end)
