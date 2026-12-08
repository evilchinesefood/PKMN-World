-- ShopMapViewPalettes.lua -- stress pass 21, lane bagmart2, issue #1222.
--
-- A Poke Mart's buy view redraws the map around the player (BuyMenuDrawMapBg: BG2, BG3, and the top
-- layer on BG1) beside the item list's frame (BG1, tiles 0x3E3 and up), and the map must keep the
-- colours it had in the field. The menu's palette goes into a BG slot of its own
-- (SHOP_MENU_PALETTE_ID), so that slot must be one the map never references. Johto layouts took
-- Emerald's slot 12, which the Johto Mart floor uses, so the floor turned the menu's yellow;
-- pokemonHnS loads the menu into slot 6 for this reason.
--
-- One Mart per region: Oldale (Hoenn), Pewter (Kanto), Cherrygrove (Johto). At the counter the suite
-- copies BG palette slots 0 to 12 out of palette RAM, then talks to the clerk and picks Buy. In the
-- buy view it reads the BG1, BG2 and BG3 tilemaps out of VRAM and checks:
--   * the menu frame's tiles and the map's tiles share no palette slot;
--   * every slot the map references holds the same 16 colours it held in the field.
-- Then B twice leaves the shop. The warps and the money are setup; the talking and the menu are real
-- input.

local S = require("symbols")
local F = require("lib").new(S, "ShopMapViewPalettes")

local HUB = 100
local CONTEXT_SHUTDOWN = 2
local VRAM, PLTT_BG = 0x06000000, 0x05000000
local MAP_SLOTS = 13              -- 0..12 are tileset slots; 13 to 15 are the frame, message box, text

local function key() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ key()) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function drain()
  for _ = 1, 60 do if hasControl() then return true end; F.press("B", 2); F.idle(24) end
  return hasControl()
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function dig(n) return n // 100, (n // 10) % 10, n % 10 end
local function warp(grp, num, tag)
  local a, b, c = dig(grp)
  local d, e, f = dig(num)
  return F.warpTo(a, b, c, d, e, f, 0, 0, 0, grp, num, tag)
end

-- Palette RAM, one 16-colour slot as a string.
local function slot(n)
  local out = {}
  for i = 0, 15 do out[#out + 1] = string.format("%04x", F.r16(PLTT_BG + n * 32 + i * 2)) end
  return table.concat(out)
end
-- The palette slots a background's 32x32 tilemap references (empty entries skipped), split into the
-- menu frame's tiles (BuyMenuDecompressBgGraphics puts them at 0x3E3) and everything else.
local MENU_TILE = 0x3E3
local function slotsOn(bg, menu, map)
  local base = VRAM + ((F.r16(0x04000008 + bg * 2) >> 8) & 31) * 0x800
  for i = 0, 32 * 32 - 1 do
    local e = F.r16(base + i * 2)
    if e ~= 0 then
      if (e & 0x3FF) >= MENU_TILE then menu[e >> 12] = true else map[e >> 12] = true end
    end
  end
end
local function list(set)
  local out = {}
  for n = 0, 15 do if set[n] then out[#out + 1] = tostring(n) end end
  return table.concat(out, ",")
end

local function mart(tag, grp, num, x, y)
  if not F.check(tag .. ": warp", warp(grp, num, tag)) then return end
  F.idle(60); drain()
  if not F.check(tag .. ": reach the counter", F.leg(x, y), where()) then F.shot(tag .. "_walk"); return end
  F.face("Left"); F.idle(20)
  local field = {}
  for n = 0, MAP_SLOTS - 1 do field[n] = slot(n) end
  F.shot(tag .. "_field")

  F.press("A", 2)
  local up = false
  for i = 1, 600 do
    if F.taskLive(S.Task_ShopMenu) then up = true; break end
    if i > 30 and hasControl() then break end
    if i % 40 == 0 then F.press("A", 2) else F.idle(1) end
  end
  if not F.check(tag .. ": the shop menu opens", up, where()) then F.shot(tag .. "_nomenu"); drain(); return end
  F.idle(30)
  F.press("A", 2)                                                   -- Buy
  local buy = false
  for _ = 1, 300 do if F.taskLive(S.Task_BuyMenu) then buy = true; break end; F.idle(1) end
  if not F.check(tag .. ": the buy view opens", buy) then drain(); return end
  F.idle(40)
  F.shot(tag .. "_buy")

  local menu, map = {}, {}
  for bg = 1, 3 do slotsOn(bg, menu, map) end
  local shared = {}
  for n in pairs(menu) do if map[n] then shared[n] = true end end
  F.L(string.format("  %s: menu frame slots {%s}, map slots {%s}", tag, list(menu), list(map)))
  F.check(tag .. ": the menu frame uses a palette slot", next(menu) ~= nil)
  F.check(tag .. ": the menu and the map share no palette slot", next(shared) == nil, "shared {" .. list(shared) .. "}")
  local changed = {}
  for n in pairs(map) do
    if n < MAP_SLOTS and slot(n) ~= field[n] then changed[n] = true end
  end
  F.check(tag .. ": the map behind the list keeps its field colours", next(changed) == nil,
          "slots recoloured {" .. list(changed) .. "}")

  F.press("B", 2)
  for _ = 1, 300 do if F.taskLive(S.Task_ShopMenu) then break end; F.idle(1) end
  F.idle(30); F.press("B", 2); F.idle(30)
  F.check(tag .. ": control comes back", drain())
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  F.idle(40)
  setMoney(999999)
  mart("Hoenn Oldale Mart", 2, 3, 3, 3)
  mart("Kanto Pewter Mart", 40, 3, 4, 3)
  mart("Johto Cherrygrove Mart", 77, 1, 4, 3)
  F.check("no crash screen", not F.reportCrash("end"))
  F.finish()
end)
