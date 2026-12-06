-- Rematch offers carried across region travel, played with real input.
--
-- Hoenn's Calvin (beaten, registered) asks for a rematch by the real roll: Petalburg fills the
-- Match Call step count (trainerRematchStepCounter's low byte) to 255 and a crossing into Route 102
-- rolls for him. Roxanne's champion request is posted as UpdateGymLeaderRematch leaves it. The
-- player then leaves by the Hub Pass, walks in the hub, crosses to Kanto through the attendant,
-- charges the VS Seeker on Route 3 and uses it (Ben, Colton and Janice offer), fights Ben, and
-- walks 60 steps more so the seeker holds a part charge with two offers pending. Next the hub and
-- Johto: Route 30 steps, a first battle with Youngster Mikey, a Start-menu save, a soft reset and
-- Continue. Back in Hoenn the Match Call count is walked full again in Petalburg and Route 102
-- entered (where Calvin is still asking, so the roll runs), Calvin's rematch fields CALVIN_2 and
-- Roxanne's fields ROXANNE_1. Last, back in Kanto, the seeker is used one step short of the charge
-- it left Kanto with and again on the next step.
--
-- Oracle, after every leg: the two Hoenn requests are exactly as posted and no other Hoenn entry
-- changes; the Kanto offers are cleared by the first map load (FireRed's MapResetTrainerRematches)
-- and never come back on another map; the battles field the right parties; control returns and no
-- crash screen shows. The two step counts keep apart (#1146): Kanto's seeker steps and its use leave
-- Hoenn's Match Call count alone, and the hub, Johto and Hoenn (with its roll) leave the seeker's
-- charge alone, so back in Kanto it needs exactly the steps it lacked when it left.
--
-- Knobs: PW_SEED=<n> reseeds the seeker mash.
-- Run via test/overworld/mgba-run.sh test/overworld/lua/RematchOffersRegionTravel.lua <rom> --timeout 1800

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "RematchOffersRegionTravel")

local HUB = { g = 100, m = 0 }
local CONTEXT_RUNNING = 0
local ITEM_VS_SEEKER, ITEM_HUB_PASS = 714, 893
local FLAG_SYS_POKENAV_GET, FLAG_HAS_MATCH_CALL, FLAG_ADDED_MATCH_CALL_TO_POKENAV = 0x94A, 0x12F, 0x130
local FLAG_BADGE01_GET = 0x94F
local FLAG_VISITED_SLATEPORT = 0x95F
local FLAG_KANTO_BASE = 0xA40
local FLAG_KANTO_BADGE_1 = FLAG_KANTO_BASE + 0x0B
local FLAG_HOENN_CHAMPION = FLAG_KANTO_BASE + 0x0A
local FLAG_SYS_VS_SEEKER_CHARGING = 0x20
local FLAG_JOHTO_BADGE_1 = 0x6000 + 0x3F8
local FLAG_RECEIVED_TM_ROCK_TOMB, FLAG_ENABLE_ROXANNE_MATCH_CALL, FLAG_DEFEATED_RUSTBORO_GYM = 0xA5, 0x1D3, 0x4F0
local TRAINER_FLAGS_START, TRAINER_REGISTERED_FLAGS_START = 0x500, 0x15C
local VAR_REPEL_STEP_COUNT = 0x4021
local KANTO_TRAINER_ID_OFFSET = 1096
local REMATCH_CALVIN, REMATCH_ROXANNE, REMATCH_KANTO_START, MAX_REMATCH_ENTRIES = 34, 65, 78, 100
local VSSEEKER_RECHARGE_STEPS = 100
local T = {
  CALVIN_1 = 318, CALVIN_2 = 328, ROXANNE_1 = 265, MIKEY = 1070,
  BEN = 1097, BEN_2 = 1109, COLTON = 1113, JANICE = 1123, K_CALVIN = 1098, GREG = 1114, SALLY = 1124, JAMES = 1115, ROBIN = 1125,
}
local FAMILY = { BEN = REMATCH_KANTO_START + 0, COLTON = REMATCH_KANTO_START + 1, JANICE = REMATCH_KANTO_START + 2 }

local PETALBURG, ROUTE102, RUSTBORO_GYM = { g = 0, m = 0 }, { g = 0, m = 17 }, { g = 11, m = 3 }
local ROUTE3, ROUTE30 = { g = 37, m = 21 }, { g = 75, m = 3 }
local ATTENDANT_X = { 11, 16, 21 } -- Kanto, Johto, Hoenn
-- Standard arrivals: Vermilion, Goldenrod station (New Bark bedroom before Goldenrod), Slateport harbor.
local LANDING = { { { g = 37, m = 5 } }, { { g = 84, m = 23 }, { g = 76, m = 4 } }, { { g = 9, m = 9 } } }

local seed = tonumber(os.getenv("PW_SEED") or "") or 1919
local rng = seed
local function rand(n) rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF; return (rng >> 16) % n end
local MASH = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }

local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function mapIs(t) return F.grp() == t.g and F.mapn() == t.m end
local function bitIn(base, id, on)
  local a, m = base + id // 8, 1 << (id % 8)
  if on == nil then return (F.r8(a) & m) ~= 0 end
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function flag(id, on) return bitIn(F.sb1() + S.SaveBlock1.flags, id, on) end
local function johtoFlag(id, on) return bitIn(F.sb3() + S.SaveBlock3.johtoFlags, id - 0x6000, on) end
local function kantoBeaten(id, on) return bitIn(F.sb3() + S.SaveBlock3.kantoTrainerFlags, id - KANTO_TRAINER_ID_OFFSET, on) end
local function var(id, v)
  local a = F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2
  if v == nil then return F.r16(a) end
  F.w16(a, v)
end
local function counter() return F.r16(F.sb1() + S.SaveBlock1.trainerRematchStepCounter) end
local function charge() return F.seekerCharge() end
local function matchCall() return F.matchCallSteps() end
local function rematchState(id, v)
  local a = F.sb1() + S.SaveBlock1.trainerRematches + id
  if v == nil then return F.r8(a) end
  F.w8(a, v)
end
local function block(lo, hi)
  local t = {}
  for i = lo, hi - 1 do t[#t + 1] = string.format("%02X", rematchState(i)) end
  return table.concat(t)
end
local function hoennBlock() return block(0, REMATCH_KANTO_START) end
local function kantoSaved() return block(REMATCH_KANTO_START, MAX_REMATCH_ENTRIES) end
local function kantoClear() return not kantoSaved():find("[^0]") end
local function states()
  return string.format("calvin=%d roxanne=%d ben=%d colton=%d janice=%d counter=0x%04X charging=%s", rematchState(REMATCH_CALVIN),
    rematchState(REMATCH_ROXANNE), rematchState(FAMILY.BEN), rematchState(FAMILY.COLTON), rematchState(FAMILY.JANICE), counter(),
    tostring(flag(FLAG_SYS_VS_SEEKER_CHARGING)))
end
local function opponentA() return F.r16(S.gTrainerBattleParameter + 2) end
local function partyCount() return F.r8(S.gPartiesCount) end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function awaitControl(budget, key)
  local calm = 0
  for i = 1, budget or 3000 do
    calm = hasControl() and calm + 1 or 0
    if calm >= 30 then return true end
    if calm == 0 and i % 20 == 0 then F.press(key or "B", 2) else F.idle(1) end
  end
  return hasControl()
end

-- Setup only: an injected giveitem, the same command the game's own scripts run.
local SCRIPT_BUF = S.gStringVar4 + 960
local function addItem(id, qty)
  local bytes = { 0x44, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }
  for i, v in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  F.idle(20)
end

local function setParty()
  F.dbg(); F.idle(60)
  for _ = 1, 2 do F.press("Down", 3); F.idle(16) end
  F.press("A", 3); F.idle(60)
  for _ = 1, 9 do F.press("Down", 3); F.idle(16) end
  F.press("A", 3); F.idle(180)
  for _ = 1, 6 do F.press("B", 3); F.idle(20) end
  awaitControl(600)
end
local function ensureParty(tag)
  if partyCount() == 0 then
    F.L("  " .. tag .. ": the crossing left no party, setting one")
    setParty()
  end
  return partyCount() > 0
end

local function warpToCoords(g, m, x, y, tag)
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
        F.L(string.format("  WARP %s ok (%d,%d)", tag, px, py))
        return true
      end
    end
    F.bOut(5)
  end
  F.shot(tag .. "_warpfail")
  return false
end

local function koFoes()
  for i = 0, 5 do F.w16(S.gParties + 6 * S.Pokemon.size + i * S.Pokemon.size + S.Pokemon.hp, 0) end
  F.w16(S.gBattleMons + S.BattlePokemon.size + S.BattlePokemon.hp, 0)
  F.w16(S.gBattleMons + 3 * S.BattlePokemon.size + S.BattlePokemon.hp, 0)
end

-- Run whatever has started (a talk, an approach) to a field with control, fighting any battle.
local function playOut(tag, budget)
  local battled, inBattle, outcome, opp, calm = false, 0, nil, nil, 0
  for f = 1, budget or 15000 do
    if not F.ow() and F.battlers() > 0 then
      if not battled then opp = opponentA() end
      battled = true
      inBattle = inBattle + 1
      if inBattle > 240 and inBattle % 60 == 0 then koFoes() end
      F.w8(S.gActionSelectionCursor, 0)
    end
    if battled and F.ow() and not outcome then outcome = F.outcome() end
    calm = hasControl() and calm + 1 or 0
    if f > 30 and calm >= 30 then break end
    if f % 600 == 0 and F.reportCrash(tag .. f) then break end
    if calm == 0 and f % 20 == 0 then F.press((battled and F.ow()) and "B" or "A", 2) else F.idle(1) end
  end
  return battled, outcome or 0, opp
end
local function talk(dir, tag)
  F.face(dir)
  F.press("A", 2)
  return playOut(tag)
end

local function walkSteps(n, xa, xb, tag)
  local done, dir, stuck = 0, "Right", 0
  while done < n do
    local x = select(1, F.pos())
    if dir == "Right" and x >= xb then dir = "Left" elseif dir == "Left" and x <= xa then dir = "Right" end
    if F.step(dir) then done = done + 1; stuck = 0 else
      stuck = stuck + 1
      if F.reportCrash("walk_" .. tag) or stuck > 20 or not awaitControl(600) then F.L("  walk " .. tag .. " stuck at " .. where()); return done end
    end
  end
  return done
end
-- A few steps on a landing map, left and right (never down onto a harbor or door tile).
local function jiggle(n, tag)
  local done = 0
  for i = 1, n * 3 do
    if done >= n then break end
    if F.step((done % 2 == 0) and "Left" or "Right") or F.step((done % 2 == 0) and "Right" or "Left") or F.step("Up") then done = done + 1 end
  end
  F.L(string.format("  %s: %d steps, %s", tag, done, states()))
  return done
end

-- Hub crossings through the real attendants and the real Hub Pass (RegionalTravel.lua's drivers).
local function scriptMenuActive()
  return F.taskLive(S.Task_HandleYesNoInput) or F.taskLive(S.Task_HandleMultichoiceInput) or F.taskLive(S.Task_CallYesOrNoCallback)
end
local function menu(want, tag, maxA)
  for _ = 1, (maxA or 65) do
    if F.reportCrash(tag) then return false end
    if scriptMenuActive() then
      F.idle(12)
      for _ = 1, 10 do
        local c = F.mcur()
        if c == want then F.shot(tag); F.press("A", 2); F.idle(45); return true end
        F.press(c > want and "Up" or "Down", 2); F.idle(12)
      end
      return false
    end
    F.press("A", 2); F.idle(25)
  end
  return false
end
local function awaitMap(t, tag)
  local list = t.g and { t } or t
  for _ = 1, 260 do
    for _, m in ipairs(list) do if mapIs(m) then F.idle(100); awaitControl(900); return true end end
    if F.reportCrash(tag) then return false end
    F.press("A", 2); F.idle(14)
  end
  F.shot(tag .. "_failed")
  return false
end
local function passToHub(tag)
  awaitControl(600)
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_HUB_PASS)
  F.press("Select", 2); F.idle(90)
  if not menu(0, tag .. "_confirm") then return false end
  local ok = awaitMap(HUB, tag)
  F.L(string.format("  %s: hub reached=%s party=%d %s", tag, tostring(ok), partyCount(), states()))
  return ok
end
local function cross(region, tag)
  local x = ATTENDANT_X[region]
  if not F.route({ { 16, 4 }, { x, 4 }, { x, 3 } }, tag .. "_walk") then return false end
  F.face("Up"); F.press("A", 3); F.idle(60)
  if not menu(1, tag .. "_team") then return false end     -- keep the party carried
  if not menu(1, tag .. "_arrival") then return false end  -- the region's standard arrival
  if not menu(0, tag .. "_confirm") then return false end
  local ok = awaitMap(LANDING[region], tag)
  F.L(string.format("  %s: landed=%s at %s party=%d %s", tag, tostring(ok), where(), partyCount(), states()))
  return ok
end

local function selectSeeker()
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_VS_SEEKER)
  F.press("Select", 2)
end
local function useSeeker(tag, mash)
  awaitControl(300)
  selectSeeker()
  if mash then
    for f = 1, 600 do
      if f > 30 and not F.taskLive(S.Task_InitVsSeekerAndCheckForTrainersOnScreen)
        and not F.taskLive(S.Task_VsSeeker_ShowResponseToPlayer) and hasControl() then break end
      if f % 6 < 2 then joypad.set({ [MASH[rand(#MASH) + 1]] = true }) else joypad.set({}) end
      emu.frameadvance()
    end
    joypad.set({})
  else
    F.idle(100)
  end
  F.shot(tag)
  local ok = awaitControl(1500, "A")
  F.L(string.format("  seeker %s at %s: %s", tag, where(), states()))
  return ok
end

-- A use, and the step count its "battery isn't charged" line showed ({STR_VAR_1}), nil for none.
local function batteryLine(tag)
  F.w8(S.gStringVar1, 0xFF)
  local ok = useSeeker(tag)
  local digits = ""
  for i = 0, 2 do
    local c = F.r8(S.gStringVar1 + i)
    if c < 0xA1 or c > 0xAA then break end
    digits = digits .. (c - 0xA1)
  end
  return ok, tonumber(digits)
end

local USM_ICO_SAVE = 7
local function driveSave()
  awaitControl(300)
  F.w16(S.gSaveAttemptStatus, 0xFFFF)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= 0xFFFF then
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

-- The two Hoenn requests, the rest of the Hoenn block, and the Kanto offers after a leg.
local hoenn0, calvin0, roxanne0
local function hoennKept(tag)
  F.check(tag .. ": Calvin and Roxanne still ask, no other Hoenn entry moved",
    rematchState(REMATCH_CALVIN) == calvin0 and rematchState(REMATCH_ROXANNE) == roxanne0 and hoennBlock() == hoenn0,
    states() .. " hoenn=" .. hoennBlock())
end

F.run(function()
  if not F.boot(HUB.g) then F.check("boot to the hub", false); F.finish(); return end
  F.L("seed " .. seed)
  F.idle(40)
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, 7)
  setParty()
  F.check("setup: a party", partyCount() >= 1, "count=" .. partyCount())
  for _, id in ipairs({ FLAG_SYS_POKENAV_GET, FLAG_HAS_MATCH_CALL, FLAG_ADDED_MATCH_CALL_TO_POKENAV, FLAG_HOENN_CHAMPION,
    FLAG_VISITED_SLATEPORT, FLAG_RECEIVED_TM_ROCK_TOMB, FLAG_ENABLE_ROXANNE_MATCH_CALL, FLAG_DEFEATED_RUSTBORO_GYM,
    TRAINER_FLAGS_START + T.CALVIN_1, TRAINER_FLAGS_START + T.ROXANNE_1, TRAINER_REGISTERED_FLAGS_START + REMATCH_CALVIN }) do
    flag(id, true)
  end
  for i = 0, 4 do flag(FLAG_BADGE01_GET + i, true) end
  for i = 0, 2 do flag(FLAG_KANTO_BADGE_1 + i, true) end
  johtoFlag(FLAG_JOHTO_BADGE_1, true)
  for _, k in ipairs({ "BEN", "COLTON", "JANICE", "K_CALVIN", "GREG", "SALLY", "JAMES", "ROBIN" }) do kantoBeaten(T[k], true) end
  var(VAR_REPEL_STEP_COUNT, 999)
  addItem(ITEM_VS_SEEKER, 1)
  addItem(ITEM_HUB_PASS, 1)
  awaitControl(300)
  F.check("setup: the VS Seeker and the Hub Pass are in the Bag", F.itemCount(ITEM_VS_SEEKER) == 1 and F.itemCount(ITEM_HUB_PASS) == 1)

  -- Hoenn: Calvin asks for a rematch by the real roll.
  if not F.check("Petalburg reached", warpToCoords(PETALBURG.g, PETALBURG.m, 27, 17, "petal"), where()) then F.finish(); return end
  walkSteps(math.max(0, 255 - matchCall()), 22, 27, "petal255")
  F.L("  Petalburg full: " .. states())
  local wanted = false
  for c = 1, 25 do
    for _ = 1, 6 do if mapIs(ROUTE102) then break end; if not F.step("Right") then awaitControl(300) end end
    F.L(string.format("  crossing %d into %s: %s", c, where(), states()))
    if rematchState(REMATCH_CALVIN) ~= 0 then wanted = true; break end
    for _ = 1, 6 do if mapIs(PETALBURG) then break end; if not F.step("Left") then awaitControl(300) end end
  end
  if not F.check("Calvin asks for a rematch on entering Route 102", wanted, states()) then F.finish(); return end
  rematchState(REMATCH_ROXANNE, 1) -- the request UpdateGymLeaderRematch posts for a Hoenn champion
  calvin0, roxanne0, hoenn0 = rematchState(REMATCH_CALVIN), rematchState(REMATCH_ROXANNE), hoennBlock()
  F.L("  Hoenn requests posted: " .. states())

  -- The hub, then Kanto by the attendant: charge the seeker, use it, fight Ben.
  if not F.check("Hub Pass from Route 102 reaches the hub", passToHub("hub1"), where()) then F.finish(); return end
  jiggle(4, "hub1 steps")
  hoennKept("hub")
  if not F.check("the Kanto attendant lands in Vermilion", cross(1, "kanto"), where()) then F.finish(); return end
  jiggle(6, "vermilion steps")
  ensureParty("kanto")
  hoennKept("Vermilion")
  if not F.check("Route 3 reached", warpToCoords(ROUTE3.g, ROUTE3.m, 21, 5, "route3"), where()) then F.finish(); return end
  local mc0 = matchCall()
  local walked = walkSteps(VSSEEKER_RECHARGE_STEPS, 19, 23, "charge")
  F.check("Route 3: 100 Kanto steps to charge the seeker", walked == VSSEEKER_RECHARGE_STEPS, string.format("walked %d, %s", walked, states()))
  F.route({ { 18, 5 } }, "toTrainers")
  F.check("seeker among the Route 3 trainers: control returns", useSeeker("route3_use", true), where())
  F.check("Ben, Colton and Janice are offered rematches",
    rematchState(FAMILY.BEN) ~= 0 and rematchState(FAMILY.COLTON) ~= 0 and rematchState(FAMILY.JANICE) ~= 0, states())
  hoennKept("seeker use")
  F.route({ { 17, 5 } }, "toBen")
  local m0 = F.money()
  local battled, outcome, opp = talk("Up", "ben")
  F.check("Ben's rematch fields BEN_2 and is won", opp == T.BEN_2 and outcome == 1, string.format("opp=%s outcome=%d", tostring(opp), outcome))
  F.check("Ben's rematch pays", F.money() > m0, string.format("%d -> %d", m0, F.money()))
  F.check("Ben's battle leaves Colton's and Janice's offers", rematchState(FAMILY.BEN) == 0 and rematchState(FAMILY.COLTON) ~= 0
    and rematchState(FAMILY.JANICE) ~= 0, states())
  hoennKept("Kanto battle")
  F.route({ { 17, 5 }, { 19, 5 } }, "back")
  walkSteps(60, 19, 23, "part")
  local departure = charge()
  F.L(string.format("  leaving Kanto with charge %d: %s", departure, states()))
  F.check("leaving Kanto: a part charge and two offers pending", departure > 0 and departure < VSSEEKER_RECHARGE_STEPS
    and rematchState(FAMILY.COLTON) ~= 0 and rematchState(FAMILY.JANICE) ~= 0 and flag(FLAG_SYS_VS_SEEKER_CHARGING), states())
  F.check("Kanto: the seeker's steps and its use leave Hoenn's Match Call count alone", matchCall() == mc0,
    string.format("%d on reaching Route 3, %d leaving: %s", mc0, matchCall(), states()))

  -- The hub and Johto: steps, a Johto trainer, a save and Continue.
  if not F.check("Hub Pass from Route 3 reaches the hub", passToHub("hub2"), where()) then F.finish(); return end
  F.check("hub: the Kanto offers and the charging window are gone", kantoClear() and not flag(FLAG_SYS_VS_SEEKER_CHARGING), states())
  hoennKept("hub again")
  jiggle(4, "hub2 steps")
  if not F.check("the Johto attendant lands in Johto", cross(2, "johto"), where()) then F.finish(); return end
  jiggle(4, "goldenrod steps")
  ensureParty("johto")
  if not F.check("Johto Route 30 reached", warpToCoords(ROUTE30.g, ROUTE30.m, 20, 32, "route30"), where()) then F.finish(); return end
  walkSteps(30, 20, 23, "route30")
  F.check("Route 30: no Kanto offer comes back", kantoClear(), states())
  hoennKept("Route 30 steps")
  if not F.check("beside Youngster Mikey", warpToCoords(ROUTE30.g, ROUTE30.m, 22, 23, "mikey"), where()) then F.finish(); return end
  F.step("Up")
  m0 = F.money()
  battled, outcome, opp = talk("Right", "mikey")
  F.check("Mikey's first battle is fought and won", battled and opp == T.MIKEY and outcome == 1 and F.money() > m0,
    string.format("battled=%s opp=%s outcome=%d", tostring(battled), tostring(opp), outcome))
  hoennKept("Johto battle")
  local savedCounter = counter()
  F.check("saved in Johto from the Start menu", driveSave() == "done")
  softReset(); F.idle(60)
  if not F.check("Continue reaches the field after the reset", F.boot(nil, true)) then F.finish(); return end
  F.check("Continue: control returns on Route 30", awaitControl(1200) and mapIs(ROUTE30), where())
  F.check("Continue: the step counter is the one saved", counter() == savedCounter, string.format("0x%04X vs 0x%04X", counter(), savedCounter))
  F.check("Continue: no Kanto offer is restored", kantoClear(), states())
  hoennKept("Continue")

  -- Back to Hoenn: walk the shared byte full again, enter Route 102, fight both requests.
  if not F.check("Hub Pass from Johto reaches the hub", passToHub("hub3"), where()) then F.finish(); return end
  if not F.check("the Hoenn attendant lands in Slateport", cross(3, "hoenn"), where()) then F.finish(); return end
  jiggle(4, "slateport steps")
  ensureParty("hoenn")
  hoennKept("Slateport")
  if not F.check("Petalburg reached again", warpToCoords(PETALBURG.g, PETALBURG.m, 27, 17, "petal2"), where()) then F.finish(); return end
  walkSteps(math.max(0, 255 - matchCall()), 22, 27, "petal255b")
  F.L("  Petalburg full again: " .. states())
  for _ = 1, 12 do if mapIs(ROUTE102) then break end; if not F.step("Right") then awaitControl(300) end end
  F.L("  Route 102 entered: " .. where() .. " " .. states())
  F.check("Route 102: Calvin still asks and nobody else on the route does", mapIs(ROUTE102) and rematchState(REMATCH_CALVIN) == calvin0
    and rematchState(REMATCH_ROXANNE) == roxanne0 and hoennBlock() == hoenn0, states())
  F.check("Route 102: the roll ran on the full count and restarted it", mapIs(ROUTE102) and matchCall() <= 1, states())
  if F.check("Calvin reached", warpToCoords(ROUTE102.g, ROUTE102.m, 33, 15, "calvin"), where()) then
    m0 = F.money()
    battled, outcome, opp = talk("Up", "calvin")
    F.check("Calvin's rematch fields CALVIN_2, is won and pays", opp == T.CALVIN_2 and outcome == 1 and F.money() > m0,
      string.format("opp=%s outcome=%d money %d -> %d", tostring(opp), outcome, m0, F.money()))
    F.check("Calvin's request is consumed and he stays registered", rematchState(REMATCH_CALVIN) == 0
      and flag(TRAINER_REGISTERED_FLAGS_START + REMATCH_CALVIN), states())
  end
  if F.check("Rustboro Gym reached", warpToCoords(RUSTBORO_GYM.g, RUSTBORO_GYM.m, 5, 3, "gym"), where()) then
    battled, outcome, opp = talk("Up", "roxanne")
    F.check("Roxanne's champion rematch fields ROXANNE_1 and is won", opp == T.ROXANNE_1 and outcome == 1,
      string.format("opp=%s outcome=%d", tostring(opp), outcome))
    F.check("Roxanne's request is consumed", rematchState(REMATCH_ROXANNE) == 0, states())
  end

  -- Back to Kanto: the seeker still holds the charge it left Kanto with. One step short of full it
  -- refuses and needs one step; the next step charges it and it finds the Route 3 trainers.
  if not F.check("Hub Pass from Rustboro reaches the hub", passToHub("hub4"), where()) then F.finish(); return end
  if not F.check("the Kanto attendant lands in Vermilion again", cross(1, "kanto2"), where()) then F.finish(); return end
  ensureParty("kanto2")
  if not F.check("Route 3 reached again", warpToCoords(ROUTE3.g, ROUTE3.m, 18, 5, "route3b"), where()) then F.finish(); return end
  F.L(string.format("  back in Kanto: charge %d, left Kanto with %d", charge(), departure))
  F.check("back in Kanto: no offer is pending before a use", kantoClear(), states())
  walkSteps(VSSEEKER_RECHARGE_STEPS - departure - 1, 18, 19, "short")
  local ok, need = batteryLine("route3_short")
  F.check("one step short of the charge it left Kanto with, the seeker needs 1 step", ok and need == 1 and kantoClear(),
    string.format("needs %s, left Kanto with %d: %s", tostring(need), departure, states()))
  walkSteps(1, 18, 19, "full")
  ok, need = batteryLine("route3_full")
  F.check("the next step charges it: Colton and Janice are offered rematches", ok and need == nil
    and rematchState(FAMILY.COLTON) ~= 0 and rematchState(FAMILY.JANICE) ~= 0 and flag(FLAG_SYS_VS_SEEKER_CHARGING),
    string.format("needs %s: %s", tostring(need), states()))
  F.check("no crash screen", not F.reportCrash("end"))
  F.shot("end")
  F.L("  frames " .. emu.framecount())
  F.finish()
end)
