-- Lorelei's Lapras in the back of Icefall Cave (PR #970), played through the real scene.
--
-- Setup builds the party, the options and the player's gender, and warps to (12,21) inside the back
-- room. From there everything is real input: the walk north onto the trigger at (12,18), the
-- scene's messages, the battle with the Rocket grunt on the battle menus, the Start-menu save, the
-- soft reset and Continue.
--
-- While the scene runs the suite samples the live objects every other frame: when the Lapras is on
-- the floor, where, whether it is visible, which message is on screen, who else stands where, and
-- what the follower is doing. After every play it asserts no crash, control back, a walkable
-- field, the party intact, the scene var and the five flags as the script leaves them, and the
-- object list.
--
-- Cases: a small follower at Mid text; a full party led by a Lapras (the same species as the
-- scene's) at Instant text as the girl; a big follower (Onix); a loss to the grunt with a lone
-- Lv. 2 Magikarp (whiteout, come back, the scene plays again); a save one step before the trigger,
-- a soft reset while the Lapras is on the floor, Continue, and the scene again; a save in the room
-- after the scene and Continue; leaving and coming back; a save in the room in the layout a ROM
-- from before #970 wrote (no Lapras template), continued, before and after the scene; wild
-- Pokemon let into the room before the scene; and seeded mashes of every button through the whole
-- scene.
--
-- Party moves are distinct on purpose: createmon given the same move twice never returns.
--
-- The trigger row has three coord events, (11,18), (12,18) and (13,18), as in FireRed. (11,18) is
-- wall and (13,18) is only reachable from the north, past (12,18), so every play enters at (12,18).
-- A Pokemon always follows the player in this cave (nothing turns followers off and the map is not
-- indoors), so there is no play without one.
--
-- PW_IL_ONLY=<text> runs the cases whose tag contains <text>. PW_IL_SEED=<n> reseeds the mashes.
-- PW_IL_REAL=1 skips the setup: the save passed to the runner is a real one from an older ROM,
-- standing in the room before the scene, and the suite continues it and plays the scene.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "IcefallLoreleiLapras")

local ONLY = os.getenv("PW_IL_ONLY")

-- Wild Pokemon walk this room in the open and start a battle on touch, and a step can start one
-- unseen. One standing on (12,18) turns the step onto the trigger into a wild battle, so every
-- case but "wild" holds a repel and their spawn timer up on each frame and plays in an empty room.
local QUIET = true
local VAR_REPEL_STEP_COUNT = 0x4021
local rawAdvance = emu.frameadvance
emu.frameadvance = function()
  if QUIET and F.ow() then
    F.w8(S.sOWESpawnCountdown, 200)
    F.w16(F.sb1() + S.SaveBlock1.vars + (VAR_REPEL_STEP_COUNT - 0x4000) * 2, 250)
  end
  return rawAdvance()
end
local SEED = tonumber(os.getenv("PW_IL_SEED") or "") or 97012
local REAL = os.getenv("PW_IL_REAL")

local PARTY_SIZE, BOX_SLOTS = 6, 14 * 30
local GRP, MAP = 35, 113                                    -- MAP_FOUR_ISLAND_ICEFALL_CAVE_BACK
local REGION_KANTO = 1
local ENTRY, BEFORE_TRIGGER, TRIGGER = { 12, 21 }, { 12, 19 }, { 12, 18 }
local LID = { ROCKET1 = 1, ROCKET2 = 2, LORELEI = 3, ROCKET3 = 4, LAPRAS = 5, FOLLOWER = 0xFE, PLAYER = 0xFF }
local HOME = { [1] = { 11, 14 }, [2] = { 13, 14 }, [3] = { 12, 16 }, [4] = { 10, 15 }, [5] = { 12, 15 } }
local VAR_SCENE = 0xA059                                    -- VAR_MAP_SCENE_ICEFALL_CAVE_BACK
local REGION_VARS_START = 0xA000
local FLAG_TEMP_1 = 0x1
local FLAG_HIDE_LORELEI, FLAG_HIDE_LORELEI_HOUSE, FLAG_HIDE_ROCKETS, FLAG_HIDE_SCIENTIST = 0xACB, 0xACC, 0xACD, 0xACE
local TEMPLATES, TEMPLATE_STRIDE = 3988, 24                 -- SaveBlock1.objectEventTemplates
local USM_ICO_SAVE, SENTINEL = 7, 0xFFFF
local SP = { MEWTWO = 150, PIDGEY = 16, LAPRAS = 131, ONIX = 95, MAGIKARP = 129, RATTATA = 19, ZIGZAGOON = 263,
             POOCHYENA = 261, WEEDLE = 13 }
local MV = { SWIFT = 129, PSYCHIC = 94, SPLASH = 150, TACKLE = 33, SURF = 57 }
local OUT = { WON = 1, LOST = 2 }
local DIR_WEST = 3

local rng = SEED
local function rnd(n) rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF; return (rng >> 8) % n end

-- ---- Pokemon -----------------------------------------------------------------------------------
local function monAt(a)
  local fl = F.r8(a + 19)
  local m = { present = (fl & 2) ~= 0, bad = (fl & 1) ~= 0, pid = F.r32(a) }
  if not m.present then return m end
  local key = F.r32(a) ~ F.r32(a + 4)
  local sum = 0
  for i = 0, 11 do
    local w = F.r32(a + 32 + i * 4) ~ key
    sum = (sum + (w & 0xFFFF) + (w >> 16)) & 0xFFFF
  end
  m.checksumOk = sum == F.r16(a + 28)
  return m
end
local function partyAddr(s) return S.gParties + s * S.Pokemon.size end
local function boxAddr(s) return F.r32(S.gPokemonStoragePtr) + 4 + s * S.BoxPokemon.size end
local function census()
  local c = { total = 0, bad = 0, pids = {}, list = {} }
  local function add(a)
    local m = monAt(a)
    if m.present then
      c.total = c.total + 1
      c.pids[m.pid] = (c.pids[m.pid] or 0) + 1
      if not m.checksumOk or m.bad then c.bad = c.bad + 1 end
    end
  end
  for s = 0, PARTY_SIZE - 1 do add(partyAddr(s)) end
  for s = 0, BOX_SLOTS - 1 do add(boxAddr(s)) end
  return c
end
local function sameMons(a, b)
  if a.total ~= b.total or b.bad ~= 0 then return false end
  for pid, n in pairs(a.pids) do if b.pids[pid] ~= n then return false end end
  return true
end

-- ---- setup helpers -----------------------------------------------------------------------------
local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function scriptStatus() return F.r8(S.sGlobalScriptContextStatus) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
end
local function giveMon(species, lv, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, lv)
  if moves then
    le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
    for k = 1, 4 do le16(b, moves[k] or 0) end
  else
    le32(b, 0)
  end
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
end
local function clearParty()
  for off = 0, PARTY_SIZE * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function party(list)
  clearParty()
  for _, m in ipairs(list) do giveMon(m[1], m[2], m[3]) end
end
local function flagAddr(id) return F.sb1() + S.SaveBlock1.flags + (id // 8) end
local function flagGet(id) return (F.r8(flagAddr(id)) & (1 << (id % 8))) ~= 0 end
local function flagSet(id, on)
  local a, m = flagAddr(id), 1 << (id % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function sceneVarAddr() return F.sb3() + S.SaveBlock3.regionVars + (VAR_SCENE - REGION_VARS_START) * 2 end
local function sceneVar() return F.r16(sceneVarAddr()) end
local function options() return F.sb2() + S.SaveBlock2.optionsU16 end
local function setTextSpeed(v) F.w16(options(), (F.r16(options()) & ~7) | v) end
local function setBattleStyleSet() F.w16(options(), F.r16(options()) | (1 << 9)) end
local function setGender(g) F.w8(F.sb2() + 8, g) end

-- ---- field -------------------------------------------------------------------------------------
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function hasControl() return F.ow() and F.r8(S.sLockFieldControls) == 0 and scriptStatus() ~= 0 end
local function waitControl(frames)
  for _ = 1, frames or 1200 do
    if hasControl() then F.idle(8); if hasControl() then return true end end
    F.idle(1)
  end
  return false
end
local function warp(group, num, x, y, tag)
  local b = { 0x39, group, num, 0xFF }; le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 900 do
    F.idle(1)
    local px, py = F.pos()
    if F.ow() and F.grp() == group and F.mapn() == num and px == x and py == y and scriptStatus() ~= 0 then break end
  end
  F.idle(60)
  F.w32(S.gCurrentRegion, REGION_KANTO)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_KANTO)
  local px, py = F.pos()
  local ok = F.grp() == group and F.mapn() == num and px == x and py == y
  if not ok then F.L(string.format("  warp %s landed grp=%d map=%d (%d,%d) status=%d lock=%d ow=%s party=%d ptr=%08X", tag or "", F.grp(), F.mapn(), px, py, scriptStatus(), F.r8(S.sLockFieldControls), tostring(F.ow()), F.r8(S.gPartiesCount), F.r32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr))) end
  return ok
end
local function objects()
  local out = {}
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 then
      out[F.r8(b + S.ObjectEvent.localId)] = {
        x = F.rs16(b + S.ObjectEvent.x) - 7, y = F.rs16(b + S.ObjectEvent.y) - 7,
        invisible = (F.r8(b + S.ObjectEvent.flags1) & 0x20) ~= 0, facing = F.r8(b + S.ObjectEvent.facing) & 0xF,
        gfx = F.r16(b + S.ObjectEvent.graphicsId) }
    end
  end
  return out
end
local function describe(objs)
  local ids, parts = {}, {}
  for id in pairs(objs) do ids[#ids + 1] = id end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local o = objs[id]
    parts[#parts + 1] = string.format("%d@(%d,%d)%s", id, o.x, o.y, o.invisible and "h" or "")
  end
  return table.concat(parts, " ")
end
local function at(o, xy) return o ~= nil and o.x == xy[1] and o.y == xy[2] end
local function templateAddr(slot) return F.sb1() + TEMPLATES + slot * TEMPLATE_STRIDE end

local function decode(addr, max)
  local t = {}
  for i = 0, (max or 300) - 1 do
    local b = F.r8(addr + i)
    if b == 255 then break end
    if b >= 161 and b <= 170 then t[#t + 1] = string.char(48 + b - 161)
    elseif b >= 187 and b <= 212 then t[#t + 1] = string.char(65 + b - 187)
    elseif b >= 213 and b <= 238 then t[#t + 1] = string.char(97 + b - 213)
    elseif b == 0 or b == 254 or b == 250 or b == 251 then t[#t + 1] = " "
    elseif b == 0xAB then t[#t + 1] = "!" elseif b == 0xAC then t[#t + 1] = "?"
    elseif b == 0x1B then t[#t + 1] = "e" end
  end
  return table.concat(t)
end
local function ctl(b) return F.r32(S.gBattlerControllerFuncs + 4 * (b or 0)) & ~1 end
local function actionReady()
  local fn = ctl(0)
  for _, p in ipairs(S.ActionInputFunctions) do if fn == (p & ~1) then return true end end
  return false
end
local function moveMenu() return ctl(0) == (S.HandleInputChooseMove & ~1) end
local function yesNoUp() return ctl(0) == (S.PlayerHandleYesNoInput & ~1) end
local function inBag() local c = F.cb2(); return c == (S.CB2_Bag & ~1) or c == (S.CB2_BagMenuRun & ~1) end
local function vblank() return F.r32(S.gMain + 0x20) end
local function actionKey(want)
  local cur = F.r8(S.gActionSelectionCursor)
  if cur == want then return "A" end
  if ((cur ~ want) & 1) ~= 0 then return (want & 1) ~= 0 and "Right" or "Left" end
  return (want & 2) ~= 0 and "Down" or "Up"
end
local function moveKey(want)
  local cur = F.r8(S.gMoveSelectionCursor)
  if cur == want then return "A" end
  if ((cur ~ want) & 1) ~= 0 then return (want & 1) ~= 0 and "Right" or "Left" end
  return (want & 2) ~= 0 and "Down" or "Up"
end

local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1 and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end
local function softReset()
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
end

-- ---- the scene ---------------------------------------------------------------------------------
-- Put the story back to "poachers in the cave": the state a new game holds.
local NEW_GAME = nil
local function resetScene()
  F.w16(sceneVarAddr(), 0)
  flagSet(FLAG_HIDE_ROCKETS, NEW_GAME.rockets); flagSet(FLAG_HIDE_LORELEI, NEW_GAME.lorelei)
  flagSet(FLAG_HIDE_LORELEI_HOUSE, NEW_GAME.house); flagSet(FLAG_HIDE_SCIENTIST, NEW_GAME.scientist)
end
local function enter(tag)
  -- Already in the hub: a second warp script would overwrite the one still fading.
  if not (F.grp() == 100 and F.mapn() == 0) then warp(100, 0, 16, 4, tag .. " out") end
  local ok = warp(GRP, MAP, ENTRY[1], ENTRY[2], tag .. " in")
  F.idle(30)
  return ok
end
local function walkTo(xy)
  for _ = 1, 12 do
    local x, y = F.pos()
    if x == xy[1] and y == xy[2] then return true end
    if y > xy[2] then F.step("Up") elseif y < xy[2] then F.step("Down")
    elseif x < xy[1] then F.step("Right") else F.step("Left") end
    if not hasControl() then return false end
  end
  local x, y = F.pos()
  return x == xy[1] and y == xy[2]
end

-- Step north onto the trigger and drive until control returns. `o`: mash (bool), stopAtLapras
-- (return while it is on the floor), tag, maxFrames. Returns the record.
local MASH = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right", "A", "B", "A", "A" }
local function playScene(o)
  local r = { texts = {}, crash = false, frozen = false, field = false, started = false,
              laprasFrames = 0, laprasBad = {}, overlap = {}, maxObjects = 0, followerSeenDuring = false }
  -- The step that fires the coord event.
  for _ = 1, 40 do
    joypad.set({ Up = true }); emu.frameadvance()
    if scriptStatus() == 0 or F.r8(S.sLockFieldControls) ~= 0 then r.started = true; break end
  end
  joypad.set({})
  if not r.started then return r end
  local lastVb, stall, pending, lastText, partyKey = vblank(), 0, nil, "", nil
  local shotAt, laprasWasOut = nil, false
  for i = 1, o.maxFrames or 60000 do
    if i % 30 == 0 then
      if F.reportCrash(o.tag) then r.crash = true; break end
      local vb = vblank()
      if vb == lastVb then stall = stall + 1 else stall = 0 end
      lastVb = vb
      if stall > 6 then r.frozen = true; break end
    end
    local battle = inBattle()
    if battle then
      r.sawBattle = true
      if F.outcome() ~= 0 then r.outcome = F.outcome() end
    elseif F.ow() then
      local t = decode(S.gStringVar4, 200)
      if t ~= lastText then lastText = t; r.texts[#r.texts + 1] = t end
      if i % 2 == 0 and F.grp() == GRP and F.mapn() == MAP then
        local objs = objects()
        local n = 0
        for _ in pairs(objs) do n = n + 1 end
        if n > r.maxObjects then r.maxObjects = n end
        local lap = objs[LID.LAPRAS]
        if lap then
          r.laprasFrames = r.laprasFrames + 1
          if not laprasWasOut then
            laprasWasOut = true
            r.laprasTextIn = lastText
            r.laprasAt = { lap.x, lap.y }
            r.sceneAtCue = describe(objs)
            r.cue = objs
            shotAt = i + 40
            F.L("  Lapras out: " .. r.sceneAtCue)
          end
          if lap.invisible then r.laprasBad[#r.laprasBad + 1] = "invisible" end
          if not at(lap, HOME[LID.LAPRAS]) then r.laprasBad[#r.laprasBad + 1] = string.format("at (%d,%d)", lap.x, lap.y) end
          for id, ob in pairs(objs) do
            if id ~= LID.LAPRAS and not ob.invisible and ob.x == lap.x and ob.y == lap.y then
              r.overlap[#r.overlap + 1] = "object " .. id
            end
          end
        elseif laprasWasOut and not r.laprasTextOut then
          r.laprasTextOut = lastText
          r.sceneAfterRecall = describe(objs)
        end
        local fol = objs[LID.FOLLOWER]
        if fol and not fol.invisible then r.followerSeenDuring = true end
      end
    end
    if shotAt and i == shotAt and laprasWasOut and not r.laprasTextOut then
      F.shot(o.tag .. "_lapras")
      if o.stopAtLapras then r.stopped = true; break end
    end
    if r.sawBattle and not battle and hasControl() then r.field = true; break end
    if i % 10 == 0 then
      local key
      if o.mash then
        key = MASH[rnd(#MASH) + 1]
        -- A mash that walks the battle cursor off FIGHT forever proves nothing about the scene.
        if battle and actionReady() and rnd(3) > 0 then key = actionKey(0) end
        if battle and moveMenu() and rnd(3) > 0 then key = "A" end
        if inBag() and rnd(2) == 0 then key = "B" end
        if F.cb2() == (S.CB2_UpdatePartyMenu & ~1) and rnd(2) == 0 then
          partyKey = partyKey or F.forcedSwitchKeys(); key = partyKey()
        end
      elseif inBag() then
        key = "B"
      elseif F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then
        partyKey = partyKey or F.forcedSwitchKeys()
        key = partyKey()
      elseif not battle then
        key = "A"
      elseif yesNoUp() then
        key = "B"
      elseif actionReady() then
        key = actionKey(0)
      elseif moveMenu() then
        key = moveKey(0)
      else
        key = "B"
      end
      pending = key
    end
    if pending and i % 10 < 2 then joypad.set({ [pending] = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  joypad.set({})
  return r
end

local function said(r, needle)
  for _, t in ipairs(r.texts) do if t:find(needle, 1, true) then return true end end
  return false
end

-- The room before the scene: three grunts and Lorelei in place, no Lapras.
local function checkBefore(tag)
  local objs = objects()
  local ok = at(objs[1], HOME[1]) and at(objs[2], HOME[2]) and at(objs[3], HOME[3]) and at(objs[4], HOME[4])
  F.check(tag .. ": before the scene the grunts and Lorelei stand in place", ok and sceneVar() == 0, describe(objs) .. " var=" .. sceneVar())
  F.check(tag .. ": no Lapras on the floor, its hide flag set", objs[LID.LAPRAS] == nil and objs[0] == nil
    and flagGet(FLAG_TEMP_1), describe(objs) .. " temp1=" .. tostring(flagGet(FLAG_TEMP_1)))
end

-- After a won scene.
local function checkAfter(tag, r, before, o)
  o = o or {}
  F.check(tag .. ": no crash or freeze, control back on the field", not r.crash and not r.frozen and r.field and waitControl(600),
    string.format("crash=%s frozen=%s field=%s last=%s", tostring(r.crash), tostring(r.frozen), tostring(r.field), tostring(r.texts[#r.texts])))
  F.idle(40)
  F.shot(tag .. "_after")
  local objs = objects()
  local x, y = F.pos()
  F.L("  after: " .. describe(objs) .. string.format(" player=(%d,%d) var=%d", x, y, sceneVar()))
  F.check(tag .. ": the grunt was beaten", r.outcome == OUT.WON, "outcome=" .. tostring(r.outcome))
  do
    F.check(tag .. ": the Lapras came out at (12,15) on the ICE BEAM line", r.laprasFrames > 0 and r.laprasAt
      and r.laprasAt[1] == 12 and r.laprasAt[2] == 15 and (r.laprasTextIn or ""):find("ICE BEAM", 1, true) ~= nil,
      string.format("frames=%d at=%s text=%s", r.laprasFrames, r.laprasAt and (r.laprasAt[1] .. "," .. r.laprasAt[2]) or "never",
        tostring(r.laprasTextIn):sub(-40)))
    F.check(tag .. ": it stayed visible, in place and alone on its tile", #r.laprasBad == 0 and #r.overlap == 0,
      table.concat(r.laprasBad, ",") .. " " .. table.concat(r.overlap, ","))
    F.check(tag .. ": Lorelei at (11,15) and the player at (13,15) either side of it", r.cue ~= nil and at(r.cue[LID.LORELEI], { 11, 15 })
      and at(r.cue[LID.PLAYER], { 13, 15 }), tostring(r.sceneAtCue))
    F.check(tag .. ": it was recalled after the grunt's confession, before the grunts ran",
      (r.laprasTextOut or ""):find("Heheheheh", 1, true) ~= nil, tostring(r.laprasTextOut):sub(-40) .. " | " .. tostring(r.sceneAfterRecall))
  end
  F.check(tag .. ": every line of the scene was shown", said(r, "Keep your filthy hands") and said(r, "shut it") and said(r, "kick these poachers")
    and said(r, "Who says we can") and said(r, "despicably weak") and said(r, "not telling you") and said(r, "ICE BEAM")
    and said(r, "ROCKET WAREHOUSE") and said(r, "thank you"), "lines=" .. #r.texts)
  F.check(tag .. ": the grunts and the Lapras are gone, Lorelei stands beside the player",
    objs[1] == nil and objs[2] == nil and objs[4] == nil and objs[LID.LAPRAS] == nil and objs[0] == nil
      and at(objs[LID.LORELEI], { 12, 15 }) and not objs[LID.LORELEI].invisible and x == 13 and y == 15
      and objs[LID.PLAYER].facing == DIR_WEST, describe(objs))
  F.check(tag .. ": scene var 1 and the flags as the script leaves them",
    sceneVar() == 1 and flagGet(FLAG_HIDE_ROCKETS) and flagGet(FLAG_TEMP_1) and flagGet(FLAG_HIDE_SCIENTIST)
      and not flagGet(FLAG_HIDE_LORELEI_HOUSE) and not flagGet(FLAG_HIDE_LORELEI),
    string.format("var=%d rockets=%s temp1=%s scientist=%s house=%s lorelei=%s", sceneVar(), tostring(flagGet(FLAG_HIDE_ROCKETS)),
      tostring(flagGet(FLAG_TEMP_1)), tostring(flagGet(FLAG_HIDE_SCIENTIST)), tostring(flagGet(FLAG_HIDE_LORELEI_HOUSE)),
      tostring(flagGet(FLAG_HIDE_LORELEI))))
  F.check(tag .. ": the party and PC hold the same Pokemon", sameMons(before, census()))
  -- Lorelei answers when spoken to, and the field is walkable: east and back, then up the room.
  F.press("A", 2); F.idle(20)
  local talking = scriptStatus() == 0 or F.r8(S.sLockFieldControls) ~= 0
  for _ = 1, 40 do
    if hasControl() then break end
    F.press("A", 2); F.idle(12)
  end
  F.check(tag .. ": Lorelei talks and lets go", talking and waitControl(300) and decode(S.gStringVar4, 200):find("thank you", 1, true) ~= nil,
    "talking=" .. tostring(talking))
  local moved = F.step("Right") and F.step("Up")
  local px, py = F.pos()
  F.check(tag .. ": the player can walk away", moved and px == 14 and py == 14, string.format("(%d,%d)", px, py))
  F.idle(30)
  local fol = objects()[LID.FOLLOWER]
  F.check(tag .. ": the follower is out again, on a free tile next to the player",
    fol ~= nil and not fol.invisible and math.abs(fol.x - px) + math.abs(fol.y - py) == 1 and not (fol.x == 12 and fol.y == 15),
    fol and string.format("(%d,%d)%s", fol.x, fol.y, fol.invisible and " hidden" or "") or "none")
  F.shot(tag .. "_walk")
end

-- Leave and come back after the scene: nothing plays, nobody is there, the floor is clear.
local function checkReentry(tag)
  if not F.check(tag .. ": came back in", enter(tag)) then return end
  local objs = objects()
  F.check(tag .. ": the room is empty and Lorelei's hide flag is set",
    objs[1] == nil and objs[2] == nil and objs[3] == nil and objs[4] == nil and objs[5] == nil and objs[0] == nil
      and flagGet(FLAG_HIDE_LORELEI) and flagGet(FLAG_TEMP_1) and sceneVar() == 1, describe(objs))
  local ok = walkTo({ 12, 15 })
  F.check(tag .. ": walked over the trigger and onto the Lapras's tile with no scene", ok and hasControl() and sceneVar() == 1,
    string.format("(%d,%d)", F.pos()))
  ok = F.step("Up")
  F.check(tag .. ": and on to (12,14)", ok and select(2, F.pos()) == 14, string.format("(%d,%d)", F.pos()))
  F.shot(tag .. "_empty")
end

local ACE = { SP.MEWTWO, 100, { MV.SWIFT, MV.PSYCHIC } }
local function sceneCase(o)
  if ONLY and not o.tag:find(ONLY, 1, true) then return nil end
  F.L("== " .. o.tag)
  resetScene()
  party(o.party)
  setTextSpeed(o.text or 2)
  setGender(o.gender or 0)
  if not F.check(o.tag .. ": warped into the back room", enter(o.tag)) then return nil end
  checkBefore(o.tag)
  local before = census()
  if not F.check(o.tag .. ": walked to the tile before the trigger", walkTo(BEFORE_TRIGGER)) then return nil end
  local fol = objects()[LID.FOLLOWER]
  F.check(o.tag .. ": a Pokemon follows the player", fol ~= nil and not fol.invisible and fol.x == 12 and fol.y == 20,
    fol and string.format("(%d,%d)", fol.x, fol.y) or "none")
  F.shot(o.tag .. "_before")
  if o.pre then if o.pre(before) == false then return nil end end
  local r = playScene({ tag = o.tag, mash = o.mash })
  F.check(o.tag .. ": the step onto (12,18) starts the scene", r.started)
  if o.custom then o.custom(r, before) else checkAfter(o.tag, r, before) end
  return r
end

F.run(function()
  if REAL then
    -- A real save from a ROM older than #970, made in the room before the scene.
    if not F.check("Continue lands in the back room", F.boot(GRP, true) and F.mapn() == MAP) then F.finish(); return end
    waitControl(600); F.idle(60)
    F.L(string.format("  ROM objects=%d, template slot 4 local id=%d", F.r8(F.r32(S.gMapHeader + 4)), F.r8(templateAddr(4))))
    F.check("real save: Continue reloaded the room, so the Lapras template is back", F.r8(templateAddr(4)) == LID.LAPRAS)
    checkBefore("real save")
    F.shot("real_continue")
    local before = census()
    F.check("real save: walked to the tile before the trigger", walkTo(BEFORE_TRIGGER))
    local r = playScene({ tag = "real" })
    F.check("real save: the step onto (12,18) starts the scene", r.started)
    checkAfter("real save", r, before)
    checkReentry("real save re-entry")
    F.finish(); return
  end

  if not F.boot(100) then F.check("boot to overworld", false); F.finish(); return end
  local fb = F.sb1() + S.SaveBlock1.flags + 0x948 // 8
  F.w8(fb, F.r8(fb) | 3)                                    -- Pokemon and Pokedex menus
  for i = 0, 7 do flagSet(0xA4B + i, true) end              -- Kanto badges: a Lv. 100 lead obeys
  setBattleStyleSet()
  NEW_GAME = { rockets = flagGet(FLAG_HIDE_ROCKETS), lorelei = flagGet(FLAG_HIDE_LORELEI),
               house = flagGet(FLAG_HIDE_LORELEI_HOUSE), scientist = flagGet(FLAG_HIDE_SCIENTIST) }
  F.check("new game: the poachers and Lorelei are in the cave, Lorelei is not at home",
    not NEW_GAME.rockets and not NEW_GAME.lorelei and NEW_GAME.house and not NEW_GAME.scientist,
    string.format("rockets=%s lorelei=%s house=%s scientist=%s", tostring(NEW_GAME.rockets), tostring(NEW_GAME.lorelei),
      tostring(NEW_GAME.house), tostring(NEW_GAME.scientist)))

  local BENCH = { { SP.RATTATA, 50 }, { SP.ZIGZAGOON, 50 }, { SP.POOCHYENA, 50 }, { SP.WEEDLE, 50 } }

  -- 1. Mid text, the boy, a small follower behind a one-Pokemon party... the Mewtwo itself follows.
  sceneCase({ tag = "plain", party = { ACE }, text = 1 })
  checkReentry("plain re-entry")

  -- 2. Instant text, the girl, a full party led by a Lapras: two Lapras sprites share the floor.
  sceneCase({ tag = "lapras_lead", gender = 1, text = 3,
    party = { { SP.LAPRAS, 100, { MV.SURF } }, ACE, BENCH[1], BENCH[2], BENCH[3], BENCH[4] } })

  -- 3. A save in the room after the scene, a soft reset and Continue: Lorelei as saved, no Lapras.
  if not ONLY or ("save_after"):find(ONLY, 1, true) then
    F.L("== save_after")
    if sceneVar() == 1 and F.grp() == GRP then
      local before = census()
      F.check("save_after: saved beside Lorelei", driveSave() == "done")
      softReset()
      if F.check("save_after: Continue lands in the back room", F.boot(GRP, true) and F.mapn() == MAP) then
        waitControl(600); F.idle(60)
        local objs = objects()
        F.shot("save_after_continue")
        F.check("save_after: Lorelei is where she stood, no grunt and no Lapras on the floor",
          at(objs[LID.LORELEI], { 12, 15 }) and objs[1] == nil and objs[2] == nil and objs[4] == nil and objs[5] == nil and objs[0] == nil
            and flagGet(FLAG_TEMP_1) and sceneVar() == 1, describe(objs))
        F.check("save_after: the party and PC hold the same Pokemon", sameMons(before, census()))
        -- From (14,14): round Lorelei, down over (12,18) to (12,19), and back up over it.
        local ok = true
        local trace = {}
        for _, d in ipairs({ "Down", "Down", "Down", "Left", "Left", "Down", "Down", "Up", "Up" }) do
          local moved = F.step(d)
          trace[#trace + 1] = string.format("%s%s(%d,%d)", d, moved and "" or "!", F.pos())
          ok = ok and moved
        end
        F.L("  save_after walk: " .. table.concat(trace, " ") .. " control=" .. tostring(hasControl()) .. " var=" .. sceneVar()
          .. string.format(" status=%d lock=%d ow=%s text=%s", scriptStatus(), F.r8(S.sLockFieldControls), tostring(F.ow()), decode(S.gStringVar4, 60)))
        F.shot("save_after_walk")
        local wx, wy = F.pos()
        F.check("save_after: walked down and back over the trigger with no scene",
          ok and hasControl() and wx == 12 and wy == 17 and sceneVar() == 1, string.format("(%d,%d)", wx, wy))
        checkReentry("save_after re-entry")
      end
    else
      F.check("save_after: the scene before it finished in the room", false, "var=" .. sceneVar())
    end
  end

  -- 4. A big follower.
  sceneCase({ tag = "onix_follower", party = { { SP.ONIX, 100, { MV.TACKLE } }, ACE }, text = 2 })

  -- 5. A loss: whiteout, then back in with a real party; the scene plays again from the start.
  sceneCase({ tag = "loss", party = { { SP.MAGIKARP, 2, { MV.SPLASH } } }, text = 2,
    custom = function(r, before)
      F.check("loss: no crash or freeze, control back after the whiteout", not r.crash and not r.frozen and r.field and waitControl(900))
      F.check("loss: the battle was lost and the player is out of the cave", r.outcome == OUT.LOST and not (F.grp() == GRP and F.mapn() == MAP),
        string.format("outcome=%s grp=%d map=%d", tostring(r.outcome), F.grp(), F.mapn()))
      F.check("loss: the scene var is still 0, the grunts not hidden, no Lapras came out",
        sceneVar() == 0 and not flagGet(FLAG_HIDE_ROCKETS) and r.laprasFrames == 0, "var=" .. sceneVar())
      F.check("loss: the party and PC hold the same Pokemon", sameMons(before, census()))
      F.shot("loss_whiteout")
    end })
  if not ONLY or ("loss"):find(ONLY, 1, true) then
    party({ ACE })
    if F.check("after the loss: back in the room", enter("after loss")) then
      checkBefore("after the loss")
      local before = census()
      F.check("after the loss: walked to the tile before the trigger", walkTo(BEFORE_TRIGGER))
      local r = playScene({ tag = "after_loss" })
      checkAfter("after the loss", r, before)
    end
  end

  -- 6. A save one step before the trigger; the scene is cut by a soft reset while the Lapras is
  --    out; Continue; the scene plays from the start.
  sceneCase({ tag = "save_before", party = { ACE, BENCH[1] }, text = 2,
    pre = function() return F.check("save_before: saved at (12,19)", driveSave() == "done") end,
    custom = function(r)
      F.check("save_before: the first play ran to the end", r.field and waitControl(600) and sceneVar() == 1, "var=" .. sceneVar())
    end })
  if not ONLY or ("save_before"):find(ONLY, 1, true) then
    -- Reset to the save, play up to the Lapras, and cut the power there.
    softReset()
    if F.check("save_before: Continue lands at (12,19)", F.boot(GRP, true) and F.mapn() == MAP and select(2, F.pos()) == 19) then
      waitControl(600); F.idle(60)
      checkBefore("save_before continue 1")
      local r = playScene({ tag = "save_before_cut", stopAtLapras = true })
      F.check("save_before: reached the Lapras cue", r.stopped == true and r.laprasFrames > 0, "frames=" .. r.laprasFrames)
      softReset()
      if F.check("save_before: Continue after the cut lands at (12,19)", F.boot(GRP, true) and select(2, F.pos()) == 19) then
        waitControl(600); F.idle(60)
        checkBefore("save_before continue 2")
        F.shot("save_before_continue")
        local before = census()
        local r2 = playScene({ tag = "save_before_replay" })
        checkAfter("save_before replay", r2, before)
      end
    end
  end

  -- 7. A save in the room in the layout a ROM from before #970 wrote: five object slots became
  --    four, so slot 4 was never filled. Continue reloads a map whose save predates an appended
  --    object (SavedMapPredatesAppendedObjects), so the template and its hide flag come back and
  --    the scene plays in full, with the Lapras and nothing stray from the empty slot.
  if not ONLY or ("old_layout"):find(ONLY, 1, true) then
    F.L("== old_layout")
    resetScene(); party({ ACE }); setTextSpeed(2)
    if F.check("old_layout: warped into the back room", enter("old_layout")) then
      F.check("old_layout: slot 4 holds the Lapras template before the edit", F.r8(templateAddr(4)) == LID.LAPRAS and F.r8(templateAddr(5)) == 0,
        string.format("slot4=%d slot5=%d", F.r8(templateAddr(4)), F.r8(templateAddr(5))))
      for k = 0, TEMPLATE_STRIDE - 1 do F.w8(templateAddr(4) + k, 0) end
      flagSet(FLAG_TEMP_1, false)                            -- an older ROM's ON_TRANSITION never set it
      F.check("old_layout: saved", driveSave() == "done")
      softReset()
      if F.check("old_layout: Continue lands in the back room", F.boot(GRP, true) and F.mapn() == MAP) then
        waitControl(600); F.idle(60)
        F.check("old_layout: Continue reloaded the room, so the Lapras template is back", F.r8(templateAddr(4)) == LID.LAPRAS,
          "slot4=" .. F.r8(templateAddr(4)))
        checkBefore("old_layout")
        F.shot("old_layout_continue")
        local before = census()
        F.check("old_layout: walked to the tile before the trigger", walkTo(BEFORE_TRIGGER))
        local r = playScene({ tag = "old_layout" })
        checkAfter("old_layout", r, before)
        checkReentry("old_layout re-entry")
        F.check("old_layout: the full table loads on the next entry", F.r8(templateAddr(4)) == LID.LAPRAS)
      end
    end
  end

  -- 8. Wild Pokemon let into the room first. One in the way is fought and the trigger stepped on
  --    again; the scene then plays to the end around whatever is still standing there.
  if not ONLY or ("wild"):find(ONLY, 1, true) then
    F.L("== wild")
    resetScene(); party({ ACE }); setTextSpeed(3); setGender(0)
    if F.check("wild: warped into the back room", enter("wild")) then
      QUIET = false
      F.w16(F.sb1() + S.SaveBlock1.vars + (VAR_REPEL_STEP_COUNT - 0x4000) * 2, 0)
      local function wildOnes()
        local n, objs = 0, objects()
        for id = 249, 252 do if objs[id] then n = n + 1 end end
        return n, objs
      end
      for _ = 1, 40 do
        F.w8(S.sOWESpawnCountdown, 0); F.idle(30)
        if wildOnes() >= 3 then break end
      end
      local n, objs = wildOnes()
      F.L("  wild Pokemon out: " .. n .. " | " .. describe(objs))
      F.check("wild: wild Pokemon are walking the room", n >= 1, "count=" .. n)
      F.shot("wild_before")
      local before = census()
      local r, fights = nil, 0
      for _ = 1, 8 do
        if sceneVar() == 1 then break end
        if not waitControl(900) then break end
        local x, y = F.pos()
        if x == 12 and y == 20 then F.step("Up") end
        r = playScene({ tag = "wild" })
        if sceneVar() == 0 and r.sawBattle then fights = fights + 1 end
        if r.crash or r.frozen then break end
      end
      QUIET = true
      F.L(string.format("  wild battles before the scene: %d, at the Lapras cue: %s", fights, tostring(r and r.sceneAtCue)))
      F.check("wild: no crash or freeze, control back on the field", r ~= nil and not r.crash and not r.frozen and waitControl(900))
      F.idle(40)
      F.shot("wild_after")
      objs = objects()
      F.check("wild: the scene played to the end: var 1, the Lapras came out at (12,15) and left, the grunts are gone",
        sceneVar() == 1 and r ~= nil and r.laprasFrames > 0 and #r.laprasBad == 0 and objs[1] == nil and objs[2] == nil
          and objs[4] == nil and objs[5] == nil and at(objs[LID.LORELEI], { 12, 15 }) and flagGet(FLAG_TEMP_1)
          and flagGet(FLAG_HIDE_ROCKETS),
        string.format("var=%d lapras=%d %s | %s", sceneVar(), r and r.laprasFrames or -1, r and table.concat(r.laprasBad, ",") or "", describe(objs)))
      F.check("wild: the party and PC hold the same Pokemon", sameMons(before, census()))
    end
    QUIET = true
  end

  -- 9. Seeded mashes through the whole scene. A lost battle is allowed; a stuck game is not.
  for k = 1, 4 do
    sceneCase({ tag = "mash" .. k, mash = true, text = (k % 2 == 0) and 3 or 1, gender = k % 2,
      party = (k % 2 == 0) and { ACE, { SP.LAPRAS, 100, { MV.SURF } }, BENCH[1], BENCH[2], BENCH[3], BENCH[4] } or { ACE, BENCH[1] },
      custom = function(r, before)
        F.check("mash" .. k .. ": no crash or freeze, control back", not r.crash and not r.frozen and r.field and waitControl(900),
          string.format("crash=%s frozen=%s field=%s last=%s", tostring(r.crash), tostring(r.frozen), tostring(r.field), tostring(r.texts[#r.texts])))
        -- The mash may still be holding a message open (Lorelei talked to again).
        for _ = 1, 30 do if hasControl() then break end; F.press("B", 2); F.idle(12) end
        local objs = objects()
        F.L(string.format("  mash%d seed=%d outcome=%s var=%d lapras=%d frames objs: %s", k, SEED, tostring(r.outcome), sceneVar(), r.laprasFrames, describe(objs)))
        F.check("mash" .. k .. ": the party and PC hold the same Pokemon", sameMons(before, census()))
        if r.outcome == OUT.WON then
          F.check("mash" .. k .. ": won: var 1, grunts and Lapras gone, Lapras was at (12,15), alone and visible",
            sceneVar() == 1 and objs[1] == nil and objs[2] == nil and objs[4] == nil and objs[5] == nil and objs[0] == nil
              and flagGet(FLAG_TEMP_1) and flagGet(FLAG_HIDE_ROCKETS) and r.laprasFrames > 0 and #r.laprasBad == 0 and #r.overlap == 0,
            describe(objs) .. " " .. table.concat(r.laprasBad, ",") .. table.concat(r.overlap, ","))
        else
          F.check("mash" .. k .. ": not won: var 0 and no Lapras came out", sceneVar() == 0 and r.laprasFrames == 0, "var=" .. sceneVar())
        end
        F.shot("mash" .. k .. "_after")
        local x0, y0 = F.pos()
        local moved = F.step("Right") or F.step("Up") or F.step("Down") or F.step("Left")
        F.check("mash" .. k .. ": the player can move", moved, string.format("(%d,%d)", x0, y0))
      end })
  end

  F.finish()
end)
