-- The Route 43 gate Rockets charge a toll while Mahogany's Rocket plot runs. A player who can pay
-- loses 500, one who has less pays everything, and one with nothing is waved through with the
-- "totally broke" line. Neither case may lock the player in the gate or take more than they have.
-- Setup writes only money, the region and the Mahogany story var; the toll runs on real entry.
--
-- Stress pass 16 adds the ends of the range (one yen short of the toll, and the money cap), a
-- second pass through the same gate, and the gate after Team Rocket leaves it: at
-- VAR_MAHOGANY_TOWN_STATE 14 with the hide flags the hideout sets, the Rockets must be gone, the
-- toll must not run, and the policeman who replaces them must hand over his TM -- including with
-- the TM pocket full, where the flag may not be set without the TM. He stands at (3,5), inside the
-- gate's wall band, and is reached across the counter metatile at (4,5) from (5,5).
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "Route43Toll")

local REGION_JOHTO = 2
local GATE_G, GATE_M = 92, 6
local ROUTE43_G, ROUTE43_M = 91, 2
local VAR_MAHOGANY_TOWN_STATE = 0xA080 + 0x11
local VAR_TEMP_0 = 0x4000
local FLAG_HIDE_MAHOGANY_ROCKETS = 24946
local FLAG_HIDE_MAHOGANY_COP = 24945
local FLAG_GOT_TM_FROM_MAHOGANY_COP = 24935
local POCKET_TM_HM = 2
local ITEM_TM01, ITEM_TM65 = 582, 646
local ITEM_TM_SLUDGE_BOMB = 617
local LOCALID_ROCKET_F, LOCALID_ROCKET_M, LOCALID_COP = 1, 2, 3
local COP_SPOT = { 5, 5 }                -- the counter at (4,5) is what makes (3,5) talkable
local CONTEXT_SHUTDOWN = 2

local function flagAddr(id)
  if id >= 0x6000 then return F.sb3() + S.SaveBlock3.johtoFlags + (id - 0x6000) // 8, 1 << (id % 8) end
  return F.sb1() + S.SaveBlock1.flags + id // 8, 1 << (id % 8)
end
local function flagGet(id) local a, m = flagAddr(id); return (F.r8(a) & m) ~= 0 end
local function flagSet(id, on)
  local a, m = flagAddr(id)
  if on then F.w8(a, F.r8(a) | m) else F.w8(a, F.r8(a) & ~m) end
end
local function key16() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function setSlot(p, s, id, n)
  local ptr = pocketPtr(p)
  F.w16(ptr + s * 4, id); F.w16(ptr + s * 4 + 2, n ~ key16())
end
local function qty(p, id)
  local ptr, cap, n = pocketPtr(p), F.pocketCap(p), 0
  for s = 0, cap - 1 do
    if F.r16(ptr + s * 4) == id then n = n + (F.r16(ptr + s * 4 + 2) ~ key16()) end
  end
  return n
end
local function objAlive(localId)
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 and F.r8(b + S.ObjectEvent.localId) == localId then return true end
  end
  return false
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function decode(addr, max)
  local out = {}
  for i = 0, (max or 220) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = " "
    else out[#out + 1] = "~" end
  end
  return table.concat(out)
end
local function interact(tag)
  F.w8(S.gStringVar4, 0xFF)
  local seen, last = {}, nil
  F.press("A", 2)
  for i = 1, 900 do
    local t = decode(S.gStringVar4)
    if t ~= last and t ~= "" then seen[#seen + 1] = t; last = t; F.L("  " .. tag .. ": " .. t) end
    if i > 40 and hasControl() then break end
    if i % 8 == 0 and F.reportCrash(tag) then break end
    joypad.set((i % 30 < 2) and { A = true } or {})
    emu.frameadvance()
  end
  joypad.set({})
  F.idle(20)
  F.shot(tag)
  return table.concat(seen, " | ")
end
local function atCop()
  if not F.route({ { 6, 9 }, { 6, 5 }, { COP_SPOT[1], COP_SPOT[2] } }, "cop") then return false end
  F.face("Left")
  return true
end

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ F.r32(F.sb2() + S.SaveBlock2.encryptionKey)) end
local function setVar(id, v)
  if id >= 0xA000 then F.w16(F.sb3() + S.SaveBlock3.regionVars + (id - 0xA000) * 2, v)
  else F.w16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2, v) end
end
local function getVar(id) return F.r16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2) end
local function setJohto()
  F.w32(S.gCurrentRegion, REGION_JOHTO)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_JOHTO)
end

local function enterGate(tag)
  if not F.warpTo(0, 9, 2, 0, 0, 6, 0, 0, 0, GATE_G, GATE_M, tag) then return false end
  for _ = 1, 40 do
    F.press("A", 2); F.idle(24)
    if getVar(VAR_TEMP_0) == 1 and F.ensureFree() then return true end
  end
  for _ = 1, 20 do F.press("B", 2); F.idle(24) end
  return F.ensureFree()
end

local function toll(start, want, tag)
  setVar(VAR_MAHOGANY_TOWN_STATE, 1)
  setMoney(start)
  local free = enterGate(tag)
  F.shot(tag)
  F.check(string.format("toll with %d leaves %d", start, want), F.money() == want,
    string.format("money=%d at %s", F.money(), where()))
  F.check(string.format("player is free to move after the toll with %d", start), free, where())
  return free
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  setJohto()

  toll(2000, 1500, "pays_full")
  toll(300, 0, "pays_all")
  if toll(0, 0, "broke") then
    F.leg(6, 2)
    F.leg(7, 2)
    F.step("Up")
    for _ = 1, 120 do F.idle(2); if F.grp() == ROUTE43_G and F.mapn() == ROUTE43_M and F.ow() then break end end
    F.idle(60)
    F.check("a broke player walks through to Route 43", F.grp() == ROUTE43_G and F.mapn() == ROUTE43_M, where())
  end

  -- The two ends of the range: one yen short of the toll, and the money cap.
  toll(499, 0, "one_short")
  toll(999999, 999499, "money_cap")

  -- The toll is charged per entry, so a second pass costs a second 500.
  toll(1200, 700, "pass_one")
  enterGate("pass_two")
  F.shot("pass_two")
  F.check("a second pass through the gate costs a second 500", F.money() == 200,
    string.format("money=%d at %s", F.money(), where()))

  -- After Team Rocket leaves: the hideout sets VAR_MAHOGANY_TOWN_STATE 14, hides the Rockets and
  -- shows the policeman. The flags must be written before the warp that rebuilds the object set.
  setVar(VAR_MAHOGANY_TOWN_STATE, 14)
  flagSet(FLAG_HIDE_MAHOGANY_ROCKETS, true)
  flagSet(FLAG_HIDE_MAHOGANY_COP, false)
  flagSet(FLAG_GOT_TM_FROM_MAHOGANY_COP, false)
  setMoney(999999)
  local free = enterGate("after_rockets")
  F.shot("after_rockets")
  F.check("the gate takes nothing once the Rockets have gone", F.money() == 999999,
    string.format("money=%d at %s", F.money(), where()))
  F.check("both Rockets are gone from the gate",
    not objAlive(LOCALID_ROCKET_F) and not objAlive(LOCALID_ROCKET_M))
  F.check("the policeman stands in the gate", objAlive(LOCALID_COP))
  F.check("the player is free after the Rockets have gone", free, where())

  -- His TM with the TM pocket full: the flag may not be set without the TM.
  local tmCap = F.pocketCap(POCKET_TM_HM)
  for s = 0, tmCap - 1 do
    local id = ITEM_TM01 + s
    if id == ITEM_TM_SLUDGE_BOMB then id = ITEM_TM65 end
    setSlot(POCKET_TM_HM, s, id, 1)
  end
  F.check("stand across the counter from the policeman", atCop(), where())
  local said = interact("cop_tm_full")
  F.check("cop_tm_full: the policeman is reached", said ~= "", said)
  F.check("cop_tm_full: the bag is called full", said:find("full", 1, true) ~= nil, said)
  F.check("cop_tm_full: no SLUDGE BOMB in the bag", qty(POCKET_TM_HM, ITEM_TM_SLUDGE_BOMB) == 0,
    string.format("sludge=%d", qty(POCKET_TM_HM, ITEM_TM_SLUDGE_BOMB)))
  F.check("cop_tm_full: the gift flag is clear", not flagGet(FLAG_GOT_TM_FROM_MAHOGANY_COP))

  -- With one slot free the same talk hands it over, and he never hands over a second.
  setSlot(POCKET_TM_HM, tmCap - 1, 0, 0)
  F.face("Left")
  said = interact("cop_tm_room")
  F.check("cop_tm_room: SLUDGE BOMB reaches the bag", qty(POCKET_TM_HM, ITEM_TM_SLUDGE_BOMB) == 1,
    string.format("sludge=%d -- %s", qty(POCKET_TM_HM, ITEM_TM_SLUDGE_BOMB), said))
  F.check("cop_tm_room: the gift flag is set", flagGet(FLAG_GOT_TM_FROM_MAHOGANY_COP))
  F.face("Left")
  said = interact("cop_again")
  F.check("cop_again: he talks about the grass instead", said:find("grass", 1, true) ~= nil, said)
  F.check("cop_again: still exactly one SLUDGE BOMB", qty(POCKET_TM_HM, ITEM_TM_SLUDGE_BOMB) == 1,
    string.format("sludge=%d", qty(POCKET_TM_HM, ITEM_TM_SLUDGE_BOMB)))
  F.check("the field is walkable after the policeman", F.ensureFree(), where())

  F.check("no crash", not F.crashScreen())
  F.finish()
end)
