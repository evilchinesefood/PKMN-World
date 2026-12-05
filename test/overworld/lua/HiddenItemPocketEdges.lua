-- Hidden items dropped into the two one-stack pockets, the Berry Pouch and the TM Case. #1096
-- showed that `checkitemspace` overstates the room in those pockets, so an item ball could vanish
-- into a refusal. EventScript_HiddenItemScript takes the other route: it calls `additem` first and
-- branches on VAR_RESULT, so the check and the add are the same call and cannot disagree. Nothing
-- had ever played that, so the claim was untested.
--
-- Each scenario drives the real find: the player stands in front of the buried tile and presses A,
-- and the suite reads the bag, the hidden-item flag and the dialogue that came back. What must
-- hold is the pair -- an item that reaches the bag sets its flag, and an item that does not must
-- leave the flag clear so the tile can be dug up again later. A silent loss is the failure.
--
-- SS Anne's kitchen buries three berries at (14,4), (14,6) and (14,8), each in the wall band, so
-- the tile in front of them at x=13 is the only approach and a stray walk into the item is
-- impossible. Route 113 buries the game's only hidden TM at (22,5), out in the open; the approach
-- there turns east of it and reads the player's facing rather than trusting F.face, which walks
-- when the player already faces the way it is asked for.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "HiddenItemPocketEdges")

local HUB_GROUP = 100
local CONTEXT_SHUTDOWN = 2
local REGION_KANTO, REGION_HOENN = 1, 3
local KITCHEN = { g = 35, m = 10 }        -- MAP_SSANNE_KITCHEN
local ROUTE113 = { g = 0, m = 28 }
local POCKET_TM_HM, POCKET_BERRIES = 2, 3
local ITEM_CHERI_BERRY, ITEM_PECHA_BERRY = 514, 516
local ITEM_TM01, ITEM_TM100 = 582, 681
local ITEM_TM_DOUBLE_TEAM = 613
local FLAG_PECHA, FLAG_CHERI = 4072, 4073
local FLAG_TM_DOUBLE_TEAM = 3870
local DIR_SOUTH, DIR_NORTH, DIR_WEST, DIR_EAST = 1, 2, 3, 4
local WANT = { Down = DIR_SOUTH, Up = DIR_NORTH, Left = DIR_WEST, Right = DIR_EAST }

local function flagAddr(id) return F.sb1() + S.SaveBlock1.flags + id // 8, 1 << (id % 8) end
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
local function emptySlots(p)
  local ptr, cap, n = pocketPtr(p), F.pocketCap(p), 0
  for s = 0, cap - 1 do if F.r16(ptr + s * 4) == 0 then n = n + 1 end end
  return n
end
local function clearPocket(p)
  for s = 0, F.pocketCap(p) - 1 do setSlot(p, s, 0, 0) end
end
-- Fill every slot of a one-stack pocket with a distinct id, skipping `avoid` so the pocket is full
-- AND holds nothing the find could stack onto.
local function fillPocket(p, base, avoid, spare)
  local cap = F.pocketCap(p)
  for s = 0, cap - 1 do
    local id = base + s
    if id == avoid then id = spare end
    setSlot(p, s, id, 1)
  end
  return cap
end

-- F.face() holds the d-pad for four frames, which TURNS a player facing elsewhere but WALKS one
-- already facing that way. Route 113's hidden TM sits on a plain walkable tile, so a blind face
-- would stand the player on top of the item instead of in front of it. Read the facing first.
local function playerObj() return S.gObjectEvents + F.r8(S.gPlayerAvatar + 5) * S.ObjectEvent.stride end
local function facing() return F.r8(playerObj() + S.ObjectEvent.facing) & 0xF end
local function turnTo(dir)
  if facing() == WANT[dir] then return true end
  local x0, y0 = F.pos()
  F.face(dir)
  local x1, y1 = F.pos()
  return facing() == WANT[dir] and x1 == x0 and y1 == y0
end

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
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
    if i > 60 and hasControl() then break end
    if i % 8 == 0 and F.reportCrash(tag) then break end
    joypad.set((i % 30 < 2) and { A = true } or {})
    emu.frameadvance()
  end
  joypad.set({})
  F.idle(20)
  F.shot(tag)
  return table.concat(seen, " | ")
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  local opt = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(opt, (F.r16(opt) & ~7) | 3)                           -- instant text

  ---------------------------------------------------------------- SS Anne kitchen: the Berry Pouch
  F.check("warp to the SS Anne kitchen",
    F.warpTo(0, 3, 5, 0, 1, 0, 0, 0, 0, KITCHEN.g, KITCHEN.m, "kitchen"), where())
  F.w32(S.gCurrentRegion, REGION_KANTO)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_KANTO)
  flagSet(FLAG_PECHA, false)
  flagSet(FLAG_CHERI, false)

  -- Row 1 is the doorway wall; row 2 and column 13 are the clear strips past the counters.
  F.step("Down")
  F.check("stand in front of the buried PECHA BERRY",
    F.route({ { 13, 2 }, { 13, 4 } }, "pecha") , where())
  F.face("Right")                                             -- (14,4) is wall, so this cannot walk
  F.check("the player's facing reads east toward the buried tile", facing() == DIR_EAST,
    "facing=" .. facing())

  -- 1. A full Berry Pouch with no PECHA in it: the find must be refused and the tile left buried.
  local berryCap = fillPocket(POCKET_BERRIES, ITEM_CHERI_BERRY, ITEM_PECHA_BERRY, ITEM_PECHA_BERRY + 200)
  F.check("the Berry Pouch is full and holds no PECHA BERRY",
    emptySlots(POCKET_BERRIES) == 0 and qty(POCKET_BERRIES, ITEM_PECHA_BERRY) == 0,
    string.format("cap=%d empty=%d", berryCap, emptySlots(POCKET_BERRIES)))
  local said = interact("berries_full")
  F.check("berries_full: the find is announced", said:find("found one", 1, true) ~= nil, said)
  F.check("berries_full: the bag is called full", said:find("BAG is full", 1, true) ~= nil, said)
  F.check("berries_full: no PECHA BERRY reached the pouch", qty(POCKET_BERRIES, ITEM_PECHA_BERRY) == 0,
    "pecha=" .. qty(POCKET_BERRIES, ITEM_PECHA_BERRY))
  F.check("berries_full: the hidden-item flag stays clear so the tile can be dug again",
    not flagGet(FLAG_PECHA))
  F.check("berries_full: control returns", hasControl(), where())

  -- 2. A 999 stack with the rest of the pouch empty. One-stack pockets cannot spill into a second
  --    slot, so the thousandth berry has nowhere to go and must be refused without changing the
  --    stack. The empty slots are the trap #1096 was about: free space that cannot be used.
  clearPocket(POCKET_BERRIES)
  setSlot(POCKET_BERRIES, 0, ITEM_PECHA_BERRY, 999)
  F.check("the pouch holds 999 PECHA BERRY and nothing else",
    qty(POCKET_BERRIES, ITEM_PECHA_BERRY) == 999 and emptySlots(POCKET_BERRIES) == berryCap - 1,
    string.format("pecha=%d empty=%d", qty(POCKET_BERRIES, ITEM_PECHA_BERRY), emptySlots(POCKET_BERRIES)))
  F.face("Right")
  said = interact("berries_999")
  F.check("berries_999: the bag is called full", said:find("BAG is full", 1, true) ~= nil, said)
  F.check("berries_999: the stack is untouched at 999", qty(POCKET_BERRIES, ITEM_PECHA_BERRY) == 999,
    "pecha=" .. qty(POCKET_BERRIES, ITEM_PECHA_BERRY))
  F.check("berries_999: the hidden-item flag stays clear", not flagGet(FLAG_PECHA))
  F.check("berries_999: no slot was consumed", emptySlots(POCKET_BERRIES) == berryCap - 1,
    "empty=" .. emptySlots(POCKET_BERRIES))

  -- 3. With room the same tile hands the berry over and the flag follows it.
  clearPocket(POCKET_BERRIES)
  F.face("Right")
  said = interact("berries_room")
  F.check("berries_room: the PECHA BERRY reaches the pouch", qty(POCKET_BERRIES, ITEM_PECHA_BERRY) == 1,
    string.format("pecha=%d -- %s", qty(POCKET_BERRIES, ITEM_PECHA_BERRY), said))
  F.check("berries_room: the hidden-item flag is set", flagGet(FLAG_PECHA))

  -- 4. The tile is spent: pressing A again may not mint a second berry.
  F.face("Right")
  said = interact("berries_again")
  F.check("berries_again: still exactly one PECHA BERRY", qty(POCKET_BERRIES, ITEM_PECHA_BERRY) == 1,
    string.format("pecha=%d -- %s", qty(POCKET_BERRIES, ITEM_PECHA_BERRY), said))
  F.check("berries_again: control returns", hasControl(), where())

  -- 5. The CHERI tile with 998 already held and every other slot taken: the find must top the
  --    existing stack up to 999 rather than look for a slot that is not there.
  fillPocket(POCKET_BERRIES, ITEM_CHERI_BERRY, ITEM_CHERI_BERRY, ITEM_CHERI_BERRY + 200)
  setSlot(POCKET_BERRIES, 0, ITEM_CHERI_BERRY, 998)
  F.check("the pouch is full with 998 CHERI BERRY in it",
    emptySlots(POCKET_BERRIES) == 0 and qty(POCKET_BERRIES, ITEM_CHERI_BERRY) == 998,
    string.format("cheri=%d empty=%d", qty(POCKET_BERRIES, ITEM_CHERI_BERRY), emptySlots(POCKET_BERRIES)))
  F.check("stand in front of the buried CHERI BERRY", F.leg(13, 6), where())
  F.face("Right")
  said = interact("cheri_998")
  F.check("cheri_998: the stack tops up to 999", qty(POCKET_BERRIES, ITEM_CHERI_BERRY) == 999,
    string.format("cheri=%d -- %s", qty(POCKET_BERRIES, ITEM_CHERI_BERRY), said))
  F.check("cheri_998: the hidden-item flag is set", flagGet(FLAG_CHERI))
  -- (12,6) and (14,6) are both counter wall, so the Left/Right freedom probe cannot run from this
  -- tile at all; column 13 is the open aisle, so walk along that instead to show the field is live.
  F.check("cheri_998: the player can still walk away", F.step("Up") and select(2, F.pos()) == 5, where())

  ------------------------------------------------------------------- Route 113: the only hidden TM
  F.check("warp to Route 113",
    F.warpTo(0, 0, 0, 0, 2, 8, 0, 0, 0, ROUTE113.g, ROUTE113.m, "route113"), where())
  F.w32(S.gCurrentRegion, REGION_HOENN)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_HOENN)
  flagSet(FLAG_TM_DOUBLE_TEAM, false)

  -- Warp 0 is the glass workshop door at (33,5). Row 6 runs west to the ledge at column 26; the
  -- hop west from (27,5) lands clear of it. This line never touches an ash-grass tile, so no wild
  -- encounter can interrupt the run.
  F.step("Down")
  F.check("reach the ledge above the workshop", F.route({ { 27, 6 }, { 27, 5 } }, "ledge"), where())
  F.step("Left")                                              -- the westward hop over (26,5)
  F.check("the ledge hop lands west of the wall", select(1, F.pos()) <= 25, where())
  F.check("stand east of the buried TM", F.leg(23, 5), where())
  F.check("the player faces the buried TM without stepping onto it", turnTo("Left"),
    string.format("facing=%d at %s", facing(), where()))

  -- 6. A full TM Case with no DOUBLE TEAM in it.
  local tmCap = fillPocket(POCKET_TM_HM, ITEM_TM01, ITEM_TM_DOUBLE_TEAM, ITEM_TM100)
  F.check("the TM Case is full and holds no DOUBLE TEAM",
    emptySlots(POCKET_TM_HM) == 0 and qty(POCKET_TM_HM, ITEM_TM_DOUBLE_TEAM) == 0,
    string.format("cap=%d empty=%d", tmCap, emptySlots(POCKET_TM_HM)))
  said = interact("tm_full")
  F.check("tm_full: the bag is called full", said:find("BAG is full", 1, true) ~= nil, said)
  F.check("tm_full: no TM reached the case", qty(POCKET_TM_HM, ITEM_TM_DOUBLE_TEAM) == 0,
    "tm=" .. qty(POCKET_TM_HM, ITEM_TM_DOUBLE_TEAM))
  F.check("tm_full: the hidden-item flag stays clear", not flagGet(FLAG_TM_DOUBLE_TEAM))
  F.check("tm_full: the player did not walk onto the buried tile", where():find("(22,5)", 1, true) == nil, where())
  F.check("tm_full: control returns", hasControl(), where())

  -- 7. One slot free and the same press hands the TM over.
  setSlot(POCKET_TM_HM, tmCap - 1, 0, 0)
  F.check("the player still faces the buried TM", turnTo("Left"), where())
  said = interact("tm_room")
  F.check("tm_room: the TM reaches the case", qty(POCKET_TM_HM, ITEM_TM_DOUBLE_TEAM) == 1,
    string.format("tm=%d -- %s", qty(POCKET_TM_HM, ITEM_TM_DOUBLE_TEAM), said))
  F.check("tm_room: the hidden-item flag is set", flagGet(FLAG_TM_DOUBLE_TEAM))
  F.check("tm_room: the find names the move it teaches", said:find("found one", 1, true) ~= nil, said)
  F.check("tm_room: control returns", hasControl(), where())
  F.check("the field is walkable", F.ensureFree(), where())
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
