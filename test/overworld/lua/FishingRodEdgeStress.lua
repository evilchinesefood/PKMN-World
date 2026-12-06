-- The three rods at the edges the other fishing suites leave: fast water, a waterfall, a bridge,
-- a full party with full boxes in each region, and an A/B mash on the bite prompt.
--
-- FishingFastWaterSeafoam.lua runs fastwater; this file runs the rest. PW_FRE_CASE=name,name picks
-- cases by hand.
--   fastwater  Seafoam Islands B3F and B4F (Kanto, from pokefirered) with the current running: the
--              rock stairs at its edge, facing the MB_FAST_WATER cells in front of them. pokefirered's
--              IsPlayerFacingSurfableFishableWater (src/field_player_avatar.c) takes any tile with
--              the water terrain bit, and the current's tiles have it, so each rod casts there and
--              the map's fishing table answers.
--   waterfall  Surfing at the foot of Route 119's and Icefall Cave's waterfalls, facing up: no cast,
--              the region's adviser line, control back, still surfing (every source game refuses).
--   bridge     On foot on Route 44's bridge and Route 12's Silence Bridge facing the water, and surfing
--              under Route 120's bridge facing it: a Super Rod bite from the map's table.
--   fullstore  New Bark, Vermilion and Route 104 with six in the party and all 420 box slots taken:
--              each rod's bite opens a battle, the ball is refused and not spent, the party and boxes
--              stay the same, the player is back on the shore.
--   abmash     Seeded A/B mashes from SELECT through the bite prompt: every cast ends in a battle or
--              a nibble, the rod goes away, control comes back.
--   follower   New Bark, Vermilion and Route 104 with the lead Lapras walking beside the player: each
--              rod bites from the map's table, the player is back on the shore, a step lands and the
--              follower walks beside the player again.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/FishingRodEdgeStress.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local ROW = PW_FRE_ROW or "FishingRodEdgeStress"
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or ROW)

local HUB_GROUP = 100
local CONTEXT_RUNNING = 0
local PARTY_SIZE, BOXES, PER_BOX = 6, 14, 30
local SPECIES_LAPRAS = 131
local MOVE_SURF, MOVE_ICE_BEAM = 57, 58
local ITEM_MASTER_BALL = 4
local ITEM_OLD_ROD, ITEM_GOOD_ROD, ITEM_SUPER_ROD = 709, 710, 711
local ITEM_SURF_TOOL = 876
local POCKET_BALLS = 1
local AVATAR_SURFING = 1 << 3
local VAR_REPEL_STEP_COUNT = 0x4021
local FLAG_SYS_PC_LANETTE = 0x8AB
local FISHING_WAIT_FOR_A, FISHING_A_PRESS_NO_MINIGAME, FISHING_START_ENCOUNTER = 8, 9, 12
local RODS = { { "old", ITEM_OLD_ROD }, { "good", ITEM_GOOD_ROD }, { "super", ITEM_SUPER_ROD } }
-- The Old Rod bites one cast in four (I_FISHING_BITE_ODDS at GEN_LATEST): ten nibbles in a row
-- happen one run in eighteen, twenty-four one run in a thousand.
local MAX_CASTS = 24

local function set(...) local t = {} for _, v in ipairs({ ... }) do t[v] = true end return t end
local FISH = {
  seafoam = set(130, 116, 98, 129, 54),
  route44 = set(129, 60),
  route12 = set(130, 116, 98, 129, 54),
  route120 = set(339, 118, 129),
  newbark = set(170, 171, 129, 90, 72, 73),
  vermilion = set(130, 116, 98, 129, 54, 90),
  route104 = set(129),
}
-- First four glyphs of each region's "time and place" line: OAK: (FireRed), ELM's (HnS), DAD's.
local OAK, ELM, DAD = { 0xC9, 0xBB, 0xC5, 0xF0 }, { 0xBF, 0xC6, 0xC7, 0xB4 }, { 0xBE, 0xBB, 0xBE, 0xB4 }

-- ---- helpers ---------------------------------------------------------------------------------
local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
  return F.r8(S.gPartiesCount)
end
local function addItem(id, qty)
  runScript({ 0x44, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }); F.idle(10)
end
local function clearParty()
  for off = 0, PARTY_SIZE * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function surfing() return (F.r8(S.gPlayerAvatar) & AVATAR_SURFING) ~= 0 end
local function scriptRunning() return F.r8(S.sGlobalScriptContextStatus) == CONTEXT_RUNNING end
local function hasControl() return F.ow() and F.r8(S.sLockFieldControls) == 0 and not scriptRunning() end
local function playerObj() return S.gObjectEvents + F.r8(S.gPlayerAvatar + 5) * S.ObjectEvent.stride end
local function playerGfx() return F.r16(playerObj() + S.ObjectEvent.graphicsId) end
local function inBattle() return (F.cb2() & ~1) == (S.BattleMainCB2 & ~1) end
local function where()
  local x, y = F.pos()
  return string.format("grp=%d map=%d (%d,%d) surfing=%s", F.grp(), F.mapn(), x, y, tostring(surfing()))
end
local function fishTask()
  for i = 0, S.Task.count - 1 do
    local t = S.gTasks + i * S.Task.stride
    if F.r8(t + S.Task.isActive) ~= 0 and (F.r32(t + S.Task.func) & ~1) == (S.Task_Fishing & ~1) then return t end
  end
end
local function storage() return F.r32(S.gPokemonStoragePtr) end
local function boxSlot(k) return storage() + 4 + k * S.BoxPokemon.size end
local function boxDigest()
  local n, h = 0, 0
  for k = 0, BOXES * PER_BOX - 1 do
    local a = boxSlot(k)
    if F.r32(a) ~= 0 or F.r32(a + 4) ~= 0 then n = n + 1 end
    h = (h * 31 + F.r32(a) + F.r32(a + 4)) & 0xFFFFFFFF
  end
  return n, h
end
local function partyDigest()
  local n = F.r8(S.gPartiesCount)
  local h = n
  for slot = 0, n - 1 do
    local a = S.gParties + slot * S.Pokemon.size
    for off = 0, S.BoxPokemon.size - 4, 4 do h = (h * 33 + F.r32(a + off)) & 0xFFFFFFFF end
    h = (h * 33 + F.r16(a + S.Pokemon.hp)) & 0xFFFFFFFF
  end
  return h
end
local function itemQty(pocket, id)
  local ptr = F.r32(S.gBagPockets + pocket * S.BagPocket.stride)
  local key = F.r16(F.sb2() + S.SaveBlock2.encryptionKey)
  local q = 0
  for i = 0, F.pocketCap(pocket) - 1 do
    if F.r16(ptr + i * 4) == id then q = q + (F.r16(ptr + i * 4 + 2) ~ key) end
  end
  return q
end
local function waitFree(frames)
  for _ = 1, (frames or 120) do
    if hasControl() then return true end
    F.press("B", 2); F.idle(10)
  end
  return hasControl()
end

local function warpToCoords(g, m, x, y, tag)
  waitFree(200)
  if F.grp() == g and F.mapn() == m then
    -- the debug warp to the map the player is on leaves its menu open; hop to the hub first
    F.warpTo(1, 0, 0, 0, 0, 0, 0, 0, 0, HUB_GROUP, 0, tag .. "_hop")
  end
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(g)); F.spin(d(m))
    F.press("A", 2)
    for _ = 1, 400 do
      F.w8(S.sWarpDestination + 2, 0xFF)
      F.w16(S.sWarpDestination + 4, x)
      F.w16(S.sWarpDestination + 6, y)
      F.idle(1)
      local px, py = F.pos()
      if F.ow() and F.grp() == g and F.mapn() == m and px == x and py == y then
        F.idle(120)
        for i = 1, 900 do
          if hasControl() then break end
          if i % 20 == 0 then F.press("B", 2) else F.idle(1) end
        end
        F.L(string.format("  WARP %s ok %s", tag, where()))
        return true
      end
    end
    F.bOut(5)
  end
  F.shot(tag .. "_warpfail")
  return false
end

local function flee(tag)
  local foe = 0
  for _ = 1, 900 do
    foe = F.r16(S.gBattleMons + S.BattlePokemon.size)
    if F.r8(S.gBattlersCount) > 0 and foe ~= 0 then break end
    F.idle(1)
  end
  for i = 1, 6000 do
    if F.ow() and hasControl() then break end
    if inBattle() then F.w8(S.gActionSelectionCursor, 3) end
    if i % 120 == 0 and F.reportCrash(tag .. "_battle") then break end
    if i % 10 == 0 then F.press("A", 2) else F.idle(1) end
  end
  return foe
end

-- One cast through SELECT. Returns outcome ("bite", "nibble", "refused", or a failure), foe, gfx,
-- and the first four glyphs of any field message shown.
-- opts.mash: a key picker called each frame of the cast; opts.battle(tag): runs instead of flee.
local function cast(tag, rod, opts)
  opts = opts or {}
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, rod)
  for k = 0, 6 do F.w16(F.sb1() + S.SaveBlock1.registeredItem + 2 + 2 * k, 0) end
  for k = 0, 7 do F.w8(S.gStringVar4 + k, 0xFF) end
  local gfx = playerGfx()
  F.press("Select", 2)
  local seenTask, bitten, gone, outcome, foe, hooked = false, false, 0, nil, nil, 0
  local msg
  for frame = 1, 3000 do
    local t = fishTask()
    if t then
      seenTask = true
      local st = F.rs16(t + S.Task.data)
      if st == FISHING_WAIT_FOR_A or st == FISHING_A_PRESS_NO_MINIGAME then
        bitten = true
        if not opts.mash then F.press("A", 2) end
      elseif st == FISHING_START_ENCOUNTER and not opts.mash then
        hooked = hooked + 1
        if hooked % 30 == 0 then F.press("A", 2) end
      end
    elseif seenTask then
      gone = gone + 1
    elseif not msg and F.r8(S.gStringVar4) ~= 0xFF and frame > 4 then
      msg = { F.r8(S.gStringVar4), F.r8(S.gStringVar4 + 1), F.r8(S.gStringVar4 + 2), F.r8(S.gStringVar4 + 3) }
      F.idle(60)
      if opts.shot then F.shot(opts.shot) end
    end
    if inBattle() then outcome = "bite"; break end
    if msg and not seenTask then
      for _ = 1, 40 do
        if hasControl() then break end
        F.press("A", 2); F.idle(20)
      end
      return "refused", nil, gfx, msg
    end
    if gone > 400 and hasControl() then break end
    if F.reportCrash(tag .. "_cast") then return "crash" end
    if opts.mash and seenTask and gone == 0 then
      F.press(opts.mash(), 1 + (frame % 3))
    elseif gone > 0 and F.ow() then
      F.press("B", 2); F.idle(6); gone = gone + 8
    else
      F.idle(1)
    end
  end
  if not seenTask then
    F.shot(tag:gsub("%W", "_") .. "_norod")
    return "no rod task", nil, gfx, msg
  end
  if outcome == "bite" then
    if opts.shot then F.idle(90); F.shot(opts.shot) end
    foe = opts.battle and opts.battle(tag) or flee(tag)
  else
    outcome = bitten and "unreeled bite" or "nibble"
  end
  for _ = 1, 900 do
    if hasControl() then break end
    F.press("B", 2); F.idle(8)
  end
  if F.reportCrash(tag .. "_after") then return "crash" end
  if not hasControl() then F.shot(tag:gsub("%W", "_") .. "_stuck"); return "stuck" end
  return outcome, foe, gfx, msg
end

local MB_FAST_WATER = 44
local function behaviorAt(x, y)
  local w = F.r32(S.gBackupMapLayout + S.BackupMapLayout.width)
  local map = F.r32(S.gBackupMapLayout + S.BackupMapLayout.map)
  local id = F.r16(map + ((x + 7) + (y + 7) * w) * 2) & S.Metatiles.idMask
  local layout = F.r32(S.gMapHeader + S.MapHeader.mapLayout)
  local split = (F.r8(layout + S.MapLayout.isFrlg) ~= 0 or F.r8(layout + S.MapLayout.isJohto) ~= 0)
    and S.Metatiles.inPrimaryFrlg or S.Metatiles.inPrimary
  local ts, local_ = F.r32(layout + S.MapLayout.primaryTileset), id
  if id >= split then ts, local_ = F.r32(layout + S.MapLayout.secondaryTileset), id - split end
  local attrs = F.r32(ts + S.Tileset.metatileAttributes)
  if (F.r8(ts + S.Tileset.flags1) & S.Tileset.hasFrlgAttributesBit) ~= 0 then
    return F.r32(attrs + local_ * 4) & S.Metatiles.behaviorMaskFrlg
  end
  return F.r16(attrs + local_ * 2) & S.Metatiles.behaviorMask
end
local function setFlag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
-- Route 20's OnTransition hides the dropped boulders while the currents run; a debug warp skips it.
local FLAG_HIDE_SEAFOAM_B3F_BOULDERS = { 0xA40 + 0x46, 0xA40 + 0x47 }
local FLAG_HIDE_SEAFOAM_B4F_BOULDERS = { 0xA40 + 0x4C, 0xA40 + 0x4D }
local FLAG_STOPPED_SEAFOAM_CURRENTS = { 0xA40 + 0x2D2, 0xA40 + 0x2D3 }
local function seafoamCurrentsRunning()
  for _, f in ipairs(FLAG_HIDE_SEAFOAM_B3F_BOULDERS) do setFlag(f, true) end
  for _, f in ipairs(FLAG_HIDE_SEAFOAM_B4F_BOULDERS) do setFlag(f, true) end
  for _, f in ipairs(FLAG_STOPPED_SEAFOAM_CURRENTS) do setFlag(f, false) end
end

local function glyphs(t)
  if not t then return "none" end
  local o = {}
  for _, c in ipairs(t) do o[#o + 1] = string.format("%02X", c) end
  return table.concat(o, " ")
end

local function case(name, body)
  F.L("== case " .. name .. " ==")
  local ok, err = pcall(body)
  if not ok then F.check(name .. ": ran without a Lua error", false, tostring(err)) end
end

-- ---- cases -----------------------------------------------------------------------------------
local function caseFastWater()
  for _, spot in ipairs({
    { "seafoam_b3f_west", 35, 86, 20, 10 },
    { "seafoam_b3f_east", 35, 86, 27, 11 },
    { "seafoam_b4f", 35, 87, 12, 12 },
  }) do
    local tag, g, m, x, y = table.unpack(spot)
    seafoamCurrentsRunning()
    if not F.check(tag .. ": reaches the stairs above the current", warpToCoords(g, m, x, y, tag), where()) then return end
    F.face("Down")
    F.shot(tag .. "_shore")
    F.check(tag .. ": the cell below the stairs is fast water", behaviorAt(x, y + 1) == MB_FAST_WATER,
      "behaviour=" .. behaviorAt(x, y + 1))
    for _, rod in ipairs(RODS) do
      local outcome, foe, gfx, msg
      for n = 1, rod[1] == "super" and 6 or 2 do
        outcome, foe, gfx, msg = cast(tag .. "_" .. rod[1] .. n, rod[2], { shot = n == 1 and (tag .. "_" .. rod[1]) or nil })
        F.L(string.format("  %s %s rod cast %d -> %s foe=%s msg=%s %s", tag, rod[1], n, tostring(outcome), tostring(foe),
          glyphs(msg), where()))
        if outcome ~= "nibble" then break end
        F.face("Down")
      end
      F.check(string.format("%s: the %s rod casts into the current", tag, rod[1]),
        outcome == "bite" or outcome == "nibble", tostring(outcome) .. " msg=" .. glyphs(msg))
      if outcome == "bite" then
        F.check(string.format("%s: the %s rod's bite is from Seafoam's table", tag, rod[1]), FISH.seafoam[foe] ~= nil,
          tostring(foe))
      end
      F.check(string.format("%s: control comes back after the %s rod", tag, rod[1]), hasControl(), where())
      F.face("Down")
    end
  end
end

local function caseWaterfall()
  for _, spot in ipairs({
    { "route119_falls", 0, 34, 18, 29, DAD },
    { "icefall_falls", 35, 110, 16, 21, OAK },
  }) do
    local tag, g, m, x, y, adviser = table.unpack(spot)
    if F.check(tag .. ": reaches the foot of the falls", warpToCoords(g, m, x, y, tag), where()) then
      F.face("Up")
      for _, rod in ipairs(RODS) do
        local outcome, _, _, msg = cast(tag .. "_" .. rod[1], rod[2], { shot = rod[1] == "old" and (tag .. "_msg") or nil })
        F.L(string.format("  %s %s rod -> %s msg=%s %s", tag, rod[1], tostring(outcome), glyphs(msg), where()))
        F.check(string.format("%s: the %s rod refuses facing the waterfall", tag, rod[1]), outcome == "refused",
          tostring(outcome))
        F.check(string.format("%s: the %s rod shows the region's adviser", tag, rod[1]), glyphs(msg) == glyphs(adviser),
          glyphs(msg) .. " want " .. glyphs(adviser))
        F.check(string.format("%s: still surfing with control after the %s rod", tag, rod[1]), hasControl() and surfing(),
          where())
      end
    end
  end
end

local function caseBridge()
  for _, spot in ipairs({
    { "route44_bridge", 91, 3, 20, 23, "Up", FISH.route44 },
    { "route12_silence_bridge", 37, 30, 16, 14, "Down", FISH.route12 },
    { "route120_under_bridge", 0, 35, 12, 17, "Up", FISH.route120 },
  }) do
    local tag, g, m, x, y, face, fish = table.unpack(spot)
    if F.check(tag .. ": reaches the cell", warpToCoords(g, m, x, y, tag), where()) then
      F.face(face)
      F.shot(tag .. "_stand")
      local outcome, foe, gfx, msg
      for n = 1, 8 do
        outcome, foe, gfx, msg = cast(tag .. n, ITEM_SUPER_ROD, { shot = n == 1 and (tag .. "_cast") or nil })
        F.L(string.format("  %s super rod cast %d -> %s foe=%s msg=%s %s", tag, n, tostring(outcome), tostring(foe),
          glyphs(msg), where()))
        -- A nibble leaves the player facing the water. Pressing toward it again would swim a
        -- surfing player under Route 120's bridge.
        if outcome ~= "nibble" then break end
      end
      F.check(tag .. ": a Super Rod bite within eight casts", outcome == "bite", tostring(outcome) .. " msg=" .. glyphs(msg))
      if outcome == "bite" then F.check(tag .. ": the bite is from the map's table", fish[foe] ~= nil, tostring(foe)) end
      local px, py = F.pos()
      F.check(tag .. ": back on the same cell with control", hasControl() and px == x and py == y, where())
    end
  end
end

-- ---- full storage ------------------------------------------------------------------------------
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
local function waitAction(frames)
  local gone = 0
  for i = 1, (frames or 2000) do
    if isAction() then return true end
    if inBattle() then gone = 0 else gone = gone + 1 end
    if gone > 120 then return false end
    if i % 12 == 0 then F.press("A", 2) else F.idle(1) end
  end
  return isAction()
end
local function inBag()
  local c = F.cb2()
  return c == (S.CB2_BagMenuRun & ~1) or c == (S.CB2_Bag & ~1)
end
-- In the battle: BAG, BALLS, the Master Ball; it must be refused. Then flee.
local function refuseThenFlee(tag)
  local foe = F.r16(S.gBattleMons + S.BattlePokemon.size)
  local r = {}
  if waitAction(4000) then
    foe = F.r16(S.gBattleMons + S.BattlePokemon.size)
    steer(1); F.press("A", 2)
    local opened
    for _ = 1, 1200 do
      if inBag() then
        if F.r8(S.gBagPosition + 5) == POCKET_BALLS then opened = true; break end
        F.press("Right", 2); F.idle(30)
      else
        F.idle(1)
      end
    end
    if opened then
      F.idle(30)
      local q0 = itemQty(POCKET_BALLS, ITEM_MASTER_BALL)
      for i = 1, 900 do
        if not inBag() or itemQty(POCKET_BALLS, ITEM_MASTER_BALL) < q0 then break end
        if i % 20 == 0 then F.press("A", 2) else F.idle(1) end
      end
      r.refused = inBag() and itemQty(POCKET_BALLS, ITEM_MASTER_BALL) == q0
      if r.refused then
        for i = 1, 1800 do
          if isAction() then break end
          if i % 15 == 0 then F.press("B", 2) else F.idle(1) end
        end
      end
    end
  end
  F.L(string.format("  %s: ball refused=%s foe=%d", tag, tostring(r.refused), foe))
  F.check(tag .. ": the full PC refuses the ball", r.refused == true, tostring(r.refused))
  local fled = flee(tag)
  return fled ~= 0 and fled or foe
end

local function fillBoxes(tag)
  if select(1, boxDigest()) >= BOXES * PER_BOX then return true end
  F.dbg(); F.idle(60)
  for i, row in ipairs({ 1, 1, 0 }) do
    for _ = 1, row do F.press("Down", 3); F.idle(16) end
    F.press("A", 3); F.idle(i == 3 and 300 or 60)
  end
  waitFree(60)
  local n = boxDigest()
  F.L(string.format("  %s: box slots used %d/%d", tag, n, BOXES * PER_BOX))
  return n == BOXES * PER_BOX
end

local function caseFullStore()
  for _ = 2, PARTY_SIZE do createMon(SPECIES_LAPRAS, 5, { MOVE_SURF }) end
  F.check("fullstore: the party is six", F.r8(S.gPartiesCount) == PARTY_SIZE, "n=" .. F.r8(S.gPartiesCount))
  if not F.check("fullstore: every box slot is taken", fillBoxes("fullstore")) then return end
  addItem(ITEM_MASTER_BALL, 5)
  for _, spot in ipairs({
    { "fullstore_newbark", 75, 0, 24, 12, "Right", FISH.newbark },
    { "fullstore_vermilion", 37, 5, 22, 31, "Left", FISH.vermilion },
    { "fullstore_route104", 0, 19, 24, 22, "Up", FISH.route104 },
  }) do
    local tag, g, m, x, y, face, fish = table.unpack(spot)
    if F.check(tag .. ": reaches the shore", warpToCoords(g, m, x, y, tag), where()) then
      for _, rod in ipairs(RODS) do
        F.face(face)
        local p0, balls0 = partyDigest(), itemQty(POCKET_BALLS, ITEM_MASTER_BALL)
        local n0, h0 = boxDigest()
        local outcome, foe
        for n = 1, MAX_CASTS do
          outcome, foe = cast(tag .. "_" .. rod[1] .. n, rod[2], { battle = refuseThenFlee })
          if outcome ~= "nibble" then break end
          F.face(face)
        end
        local n1, h1 = boxDigest()
        local px, py = F.pos()
        F.L(string.format("  %s %s rod -> %s foe=%s boxes %d party %s %s", tag, rod[1], tostring(outcome), tostring(foe), n1,
          tostring(partyDigest() == p0), where()))
        F.check(string.format("%s: the %s rod bites within %d casts", tag, rod[1], MAX_CASTS), outcome == "bite", tostring(outcome))
        if outcome == "bite" then
          F.check(string.format("%s: the %s rod's foe is from the map's table", tag, rod[1]), fish[foe] ~= nil, tostring(foe))
        end
        F.check(string.format("%s: party, boxes and balls unchanged after the %s rod", tag, rod[1]),
          partyDigest() == p0 and n1 == n0 and h1 == h0 and itemQty(POCKET_BALLS, ITEM_MASTER_BALL) == balls0,
          string.format("party=%s boxes %d->%d balls %d->%d", tostring(partyDigest() == p0), n0, n1, balls0,
            itemQty(POCKET_BALLS, ITEM_MASTER_BALL)))
        F.check(string.format("%s: back on the shore after the %s rod", tag, rod[1]), hasControl() and px == x and py == y,
          where())
      end
    end
  end
end

-- ---- follower ----------------------------------------------------------------------------------
local OBJ_EVENT_ID_FOLLOWER = 0xFE
local OPP = { Up = "Down", Down = "Up", Left = "Right", Right = "Left" }
local function follower()
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 and F.r8(o + S.ObjectEvent.localId) == OBJ_EVENT_ID_FOLLOWER then
      return { hidden = ((F.r8(o + 1) >> 5) & 1) == 1, x = F.rs16(o + 0x10) - 7, y = F.rs16(o + 0x12) - 7 }
    end
  end
end
local function followerBeside(label)
  local fol = follower()
  local x, y = F.pos()
  local dist = fol and (math.abs(fol.x - x) + math.abs(fol.y - y)) or -1
  return F.check(label, fol ~= nil and not fol.hidden and dist == 1, fol and string.format(
    "follower (%d,%d) hidden=%s player (%d,%d)", fol.x, fol.y, tostring(fol.hidden), x, y) or "no follower")
end

local function caseFollower()
  for _, spot in ipairs({
    { "follower_newbark", 75, 0, 24, 12, "Right", "Left", FISH.newbark },
    { "follower_vermilion", 37, 5, 22, 31, "Left", "Right", FISH.vermilion },
    { "follower_route104", 0, 19, 24, 22, "Up", "Down", FISH.route104 },
  }) do
    local tag, g, m, x, y, face, back, fish = table.unpack(spot)
    if F.check(tag .. ": reaches the shore", warpToCoords(g, m, x, y, tag), where()) then
      for _, rod in ipairs(RODS) do
        -- A follower placed by a warp or a battle stays hidden until the player's first step.
        F.step(back); F.step(OPP[back]); F.face(face)
        followerBeside(string.format("%s: the follower is out before the %s rod", tag, rod[1]))
        local outcome, foe
        for n = 1, MAX_CASTS do
          outcome, foe = cast(tag .. "_" .. rod[1] .. n, rod[2])
          if outcome ~= "nibble" then break end
        end
        F.check(string.format("%s: the %s rod bites within %d casts", tag, rod[1], MAX_CASTS), outcome == "bite", tostring(outcome))
        if outcome == "bite" then
          F.check(string.format("%s: the %s rod's foe is from the map's table", tag, rod[1]), fish[foe] ~= nil, tostring(foe))
        end
        local px, py = F.pos()
        F.check(string.format("%s: back on the shore after the %s rod", tag, rod[1]), hasControl() and px == x and py == y,
          where())
        local moved = F.step(back)
        F.check(string.format("%s: a step %s lands after the %s rod", tag, back, rod[1]), moved, where())
        F.step(OPP[back]); F.face(face)
        followerBeside(string.format("%s: the follower walks beside the player after the %s rod", tag, rod[1]))
      end
    end
  end
end

local function caseAbMash()
  local tag = "abmash"
  if not F.check(tag .. ": reaches New Bark's shore", warpToCoords(75, 0, 24, 12, tag), where()) then return end
  local results, bad = {}, {}
  for _, seed in ipairs({ 7, 99, 1234, 31337, 4096, 65535 }) do
    for _, rod in ipairs(RODS) do
      F.face("Right")
      local rng = seed + rod[2]
      local function pick()
        rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF
        return (rng >> 8) % 2 == 0 and "A" or "B"
      end
      local outcome, foe, gfx = cast(string.format("%s_%d_%s", tag, seed, rod[1]), rod[2], { mash = pick })
      results[#results + 1] = string.format("%d/%s:%s", seed, rod[1], tostring(outcome))
      local ok = (outcome == "bite" and FISH.newbark[foe] ~= nil) or outcome == "nibble" or outcome == "unreeled bite"
      ok = ok and hasControl() and playerGfx() == gfx
      if not ok then bad[#bad + 1] = string.format("%d/%s:%s foe=%s gfx=%04X/%04X", seed, rod[1], tostring(outcome),
        tostring(foe), playerGfx(), gfx or 0) end
    end
  end
  F.L("  abmash: " .. table.concat(results, " "))
  F.check("abmash: every A/B-mashed cast ends cleanly with the rod away", #bad == 0, table.concat(bad, ", "))
end

local CASES = { fastwater = caseFastWater, waterfall = caseWaterfall, bridge = caseBridge, fullstore = caseFullStore,
                abmash = caseAbMash, follower = caseFollower }
local ROWS = { FishingFastWaterSeafoam = { "fastwater" },
               FishingRodEdgeStress = { "waterfall", "bridge", "abmash", "follower", "fullstore" } }

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3)
  clearParty()
  F.check("a Lapras leads", createMon(SPECIES_LAPRAS, 100, { MOVE_SURF, MOVE_ICE_BEAM }) == 1)
  addItem(ITEM_OLD_ROD, 1); addItem(ITEM_GOOD_ROD, 1); addItem(ITEM_SUPER_ROD, 1); addItem(ITEM_SURF_TOOL, 1)
  F.w16(F.sb1() + S.SaveBlock1.vars + (VAR_REPEL_STEP_COUNT - 0x4000) * 2, 0)
  local flags = F.sb1() + S.SaveBlock1.flags
  F.w8(flags + FLAG_SYS_PC_LANETTE // 8, F.r8(flags + FLAG_SYS_PC_LANETTE // 8) | (1 << (FLAG_SYS_PC_LANETTE % 8)))
  local run = ROWS[ROW]
  local pick = os.getenv("PW_FRE_CASE")
  if pick then run = {} for n in pick:gmatch("[^,]+") do run[#run + 1] = n end end
  for _, name in ipairs(run) do
    F.check("case " .. name .. " exists", CASES[name] ~= nil)
    if CASES[name] then case(name, CASES[name]) end
    F.L(string.format("frames after %s: %d", name, emu.framecount()))
    if F.reportCrash(name .. "_end") then break end
  end
  F.finish()
end)
