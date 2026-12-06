-- The VS Seeker used on every kind of map in the three regions, played with real input.
--
-- Kanto, Route 3 east with nobody on screen: the seeker is used at 0, 99 and 100 charge steps
-- (charged by real steps) and mashed at 100. Then among beaten trainers who have no rematch party,
-- in Pewter City, in Mt. Moon (a cave, unbeaten Iris on screen) and in the Safari Zone. Then the
-- four route-typed maps FireRed keeps the seeker off (pokefirered FieldUseFunc_VsSeeker): Mt. Ember
-- Exterior, Three Island's Berry Forest, Six Island's Pattern Bush and Viridian Forest (unbeaten Rick
-- on screen). Back on Route 3, among unbeaten trainers only: they answer with "!", the charge is
-- spent as in FireRed, nobody is offered, and Ben's first battle still starts by sight. Then 100
-- surf steps on Route 19 and a use while surfing among Tony (rematch family) and David, a rematch
-- with Tony on the water; bike steps on Route 3 and a use on the bicycle among Ben, Colton, Janice
-- and Greg; bike steps again and a use at the top of the Route 17 cycling road, braking with B,
-- among Isaiah's group. Last, the hub, Johto (Union Cave, Cherrygrove, the Safari Zone) and Hoenn
-- (Granite Cave, underwater on Route 124 with a mash, Rustboro Gym, the Battle Frontier, the Battle
-- Tower lobby, the Safari Zone).
--
-- Oracle: FireRed's rules in Kanto. Route, town and city maps run the seeker, other map types and
-- the four maps above give OAK's "not the time" line and keep the charge. Under 100 steps the
-- battery line names the steps still needed; at 100 with nobody fightable it says no Trainers are in
-- range and keeps the charge. Outside Kanto a usable map only says nobody is in range and a refused
-- one gives that region's advice line; neither touches the step byte or any offer. Control returns
-- after every use, and the player's surf or bike state and graphics come back.
--
-- Setup gives the seeker, a bicycle and a Pokemon, sets trainers beaten and warps to each spot (a
-- scripted warp leaves the bike, so the bike is mounted again with SELECT); every use is a real
-- SELECT press and every charge step a real step.
--
-- Knobs: PW_SEED=<n> reseeds the mashes.
-- Run via test/overworld/mgba-run.sh test/overworld/lua/VsSeekerEverywhere.lua <rom> --timeout 1800

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "VsSeekerEverywhere")

local CONTEXT_RUNNING = 0
local PARTY_SIZE = 6
local ITEM_VS_SEEKER, ITEM_BICYCLE = 714, 706
local SPECIES_RATTATA = 19
local FLAG_KANTO_BADGE_1 = 0xA40 + 0x0B
local FLAG_SYS_VS_SEEKER_CHARGING = 0x20
local VAR_REPEL_STEP_COUNT = 0x4021
local KANTO_TRAINER_ID_OFFSET = 1096
local REMATCH_KANTO_START, MAX_REMATCH_ENTRIES, REMATCH_TABLE_ENTRIES = 78, 100, 163
local AVATAR_BIKE, AVATAR_SURFING, AVATAR_UNDERWATER = (1 << 1) | (1 << 2), 1 << 3, 1 << 4
local RESP_UNFOUGHT, RESP_FOUND = 1, 2

local T = {
  BEN = 1097, COLTON = 1113, JANICE = 1123, GREG = 1114, SALLY = 1124, K_CALVIN = 1098, JAMES = 1115, ROBIN = 1125,
  RICK = 1110, IRIS = 1128, NASH = 1591, LOGAN = 1572,
  TONY = 1237, TONY_2 = 1710, DAVID = 1236, DOUGLAS = 1235,
  ISAIAH = 1250, VIRGIL = 1458, RAUL = 1249, BILLY = 1204, NIKOLAS = 1205, JAMAL = 1252, ZEEK = 1251,
}
local FAMILY_TONY, FAMILY_ISAIAH = 123, 119

local seed = tonumber(os.getenv("PW_SEED") or "") or 1919
local rng = seed
local function rand(n) rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF; return (rng >> 16) % n end
local MASH = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function bitIn(base, id, on)
  local a, m = base + id // 8, 1 << (id % 8)
  if on == nil then return (F.r8(a) & m) ~= 0 end
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function flag(id, on) return bitIn(F.sb1() + S.SaveBlock1.flags, id, on) end
local function kantoBeaten(id, on) return bitIn(F.sb3() + S.SaveBlock3.kantoTrainerFlags, id - KANTO_TRAINER_ID_OFFSET, on) end
local function counter() return F.r16(F.sb1() + S.SaveBlock1.trainerRematchStepCounter) end
local function charge() return F.seekerCharge() end
local function offer(id)
  if id < MAX_REMATCH_ENTRIES then return F.r8(F.sb1() + S.SaveBlock1.trainerRematches + id) end
  return F.r8(S.sKantoRematches + id - MAX_REMATCH_ENTRIES)
end
local function offers()
  local t = {}
  for i = 0, REMATCH_TABLE_ENTRIES - 1 do t[#t + 1] = string.format("%02X", offer(i)) end
  return table.concat(t)
end
local function kantoOffered()
  local t = {}
  for i = REMATCH_KANTO_START, REMATCH_TABLE_ENTRIES - 1 do if offer(i) ~= 0 then t[#t + 1] = i end end
  return t
end
local function avatar() return F.r8(S.gPlayerAvatar) end
local function playerObj() return S.gObjectEvents + F.r8(S.gPlayerAvatar + 5) * S.ObjectEvent.stride end
local function playerGfx() return F.r16(playerObj() + S.ObjectEvent.graphicsId) end
local function opponentA() return F.r16(S.gTrainerBattleParameter + 2) end
local function state()
  return string.format("charge=%d counter=0x%04X charging=%s offered={%s} avatar=0x%02X", charge(), counter(),
    tostring(flag(FLAG_SYS_VS_SEEKER_CHARGING)), table.concat(kantoOffered(), ","), avatar())
end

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

-- Setup only: injected script commands, the same ones the game's own scripts run.
local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, v in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, 0)
  for _ = 1, 4 do le16(b, 0) end
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
end
local function addItem(id, qty) runScript({ 0x44, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }); F.idle(10) end
local function warp(g, n, x, y, tag)
  awaitControl(300)
  runScript({ 0x39, g, n, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and F.ow() then
      awaitControl(1500, "B")
      F.idle(20)
      return F.check(tag .. ": reached", hasControl(), where())
    end
  end
  return F.check(tag .. ": reached", false, where())
end

-- Game text decoder for gStringVar4 (letters, digits, the punctuation these lines use).
local CH = { [0x00] = " ", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xB0] = "...", [0xB8] = ",", [0xB4] = "'",
             [0xF0] = ":", [0xFE] = " ", [0xFA] = " ", [0xFB] = " " }
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
local function text()
  local t = {}
  for i = 0, 300 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    t[#t + 1] = CH[c] or "#"
  end
  return (table.concat(t):gsub("%s+", " "))
end

local function responseCode()
  for i = 0, S.Task.count - 1 do
    local t = S.gTasks + i * S.Task.stride
    if F.r8(t + S.Task.isActive) ~= 0 and (F.r32(t + S.Task.func) & ~1) == (S.Task_VsSeeker_ShowResponseToPlayer & ~1) then
      return F.rs16(t + S.Task.data + 6)
    end
  end
end

-- One SELECT use of the registered seeker. Returns control, the lines shown, the response code
-- (nil when the seeker never ran) and the player graphics seen during the use.
local function with(hold, keys)
  local t = {}
  for k, v in pairs(hold or {}) do t[k] = v end
  for k, v in pairs(keys) do t[k] = v end
  return t
end
local function use(tag, mash, hold)
  if not hold then awaitControl(300) end
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_VS_SEEKER)
  F.w8(S.gStringVar4, 0xFF)
  local lines, seen, resp, gfx, gfxSet = {}, "", nil, {}, {}
  for _ = 1, 2 do joypad.set(with(hold, { Select = true })); emu.frameadvance() end
  for f = 1, 900 do
    local t = text()
    if t ~= seen and t ~= "" then seen = t; lines[#lines + 1] = t end
    resp = responseCode() or resp
    local g = playerGfx()
    if not gfxSet[g] then gfxSet[g] = true; gfx[#gfx + 1] = string.format("%04X", g) end
    if f > 60 and hasControl() then break end
    if mash then
      if f % 6 < 2 then joypad.set({ [MASH[rand(#MASH) + 1]] = true }) else joypad.set({}) end
    else
      if f % 40 == 39 then joypad.set(with(hold, { A = true })) else joypad.set(with(hold, {})) end
    end
    emu.frameadvance()
    if f == 45 then F.shot(tag:gsub("%W", "_")) end
  end
  local ctl
  if hold then
    local calm = 0
    for _ = 1, 600 do
      joypad.set(hold); emu.frameadvance()
      calm = hasControl() and calm + 1 or 0
      if calm >= 30 then break end
    end
    ctl = calm >= 30
  else
    joypad.set({})
    ctl = awaitControl(1500, "B")
  end
  local all = table.concat(lines, " | ")
  F.L(string.format("  %s at %s: resp=%s gfx=%s text: %s -- %s", tag, where(), tostring(resp), table.concat(gfx, ","), all, state()))
  return ctl, all, resp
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
local function chargeUp(xa, xb, tag)
  local walked = 0
  while charge() < 100 and walked < 140 do
    if walkSteps(1, xa, xb, tag) == 0 then break end
    walked = walked + 1
  end
  return walked
end

-- Mount the registered bicycle with a real SELECT press (a scripted warp leaves the player on foot).
local function mount(hold)
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_BICYCLE)
  for _ = 1, 2 do joypad.set(with(hold, { Select = true })); emu.frameadvance() end
  local calm = 0
  for _ = 1, 600 do
    joypad.set(with(hold, {})); emu.frameadvance()
    calm = (hasControl() and (avatar() & AVATAR_BIKE) ~= 0) and calm + 1 or 0
    if calm >= 30 then break end
  end
  if not hold then joypad.set({}) end
  return calm >= 30
end

local function koFoes()
  for i = 0, 5 do F.w16(S.gParties + 6 * S.Pokemon.size + i * S.Pokemon.size + S.Pokemon.hp, 0) end
  F.w16(S.gBattleMons + S.BattlePokemon.size + S.BattlePokemon.hp, 0)
  F.w16(S.gBattleMons + 3 * S.BattlePokemon.size + S.BattlePokemon.hp, 0)
end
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

local OAK, ELM, DAD = "OAK: ", "ELM's advice", "DAD's advice"
local NOBODY = "no Trainers within range"

-- A use the region's rules refuse: the advice line, nothing spent or offered.
local function refused(tag, line)
  local c0, o0 = counter(), offers()
  local ctl, lines, resp = use(tag)
  F.check(tag .. ": the advice line, the seeker does not run", lines:find(line, 1, true) ~= nil and resp == nil, lines)
  F.check(tag .. ": the step byte and every offer are untouched", counter() == c0 and offers() == o0,
    string.format("0x%04X -> 0x%04X", c0, counter()))
  F.check(tag .. ": control returns", ctl and not F.reportCrash(tag), where())
end
-- A use that says nobody is in range: nothing spent or offered.
local function nobody(tag, mash)
  local c0, o0 = counter(), offers()
  local ctl, lines, resp = use(tag, mash)
  if not mash then F.check(tag .. ": says nobody is in range", lines:find(NOBODY, 1, true) ~= nil and resp == nil, lines) end
  F.check(tag .. ": the step byte and every offer are untouched", counter() == c0 and offers() == o0,
    string.format("0x%04X -> 0x%04X", c0, counter()))
  F.check(tag .. ": control returns", ctl and not F.reportCrash(tag), where())
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  F.L("seed " .. seed)
  createMon(SPECIES_RATTATA, 100)
  addItem(ITEM_VS_SEEKER, 1)
  addItem(ITEM_BICYCLE, 1)
  for i = 0, 2 do flag(FLAG_KANTO_BADGE_1 + i, true) end
  for _, k in ipairs({ "COLTON", "SALLY", "K_CALVIN", "JAMES", "ROBIN", "NASH", "LOGAN", "TONY", "DAVID", "DOUGLAS",
    "ISAIAH", "VIRGIL", "RAUL", "BILLY", "NIKOLAS", "JAMAL", "ZEEK" }) do kantoBeaten(T[k], true) end
  F.w16(F.sb1() + S.SaveBlock1.vars + (VAR_REPEL_STEP_COUNT - 0x4000) * 2, 999)
  awaitControl(300)
  F.check("setup: a party, the seeker and a bicycle", F.r8(S.gPartiesCount) >= 1 and F.itemCount(ITEM_VS_SEEKER) == 1
    and F.itemCount(ITEM_BICYCLE) == 1, state())

  -- Kanto, Route 3 east, nobody on screen: 0, 99 and 100 charge steps.
  if not warp(37, 21, 62, 12, "route3 east") then F.finish(); return end
  F.check("Route 3: the seeker starts uncharged", charge() == 0, state())
  local ctl, lines, resp = use("charge 0")
  F.check("charge 0: the battery needs 100 steps", lines:find("battery: 100", 1, true) ~= nil and resp == nil, lines)
  F.check("charge 0: control returns, the charge stays 0", ctl and charge() == 0, state())
  walkSteps(99, 58, 66, "to99")
  F.check("99 real steps charge it to 99", charge() == 99, state())
  ctl, lines, resp = use("charge 99")
  F.check("charge 99: the battery needs 1 step", lines:find("battery: 1#", 1, true) ~= nil and resp == nil, lines)
  F.check("charge 99: control returns, the charge stays 99", ctl and charge() == 99, state())
  walkSteps(1, 58, 66, "to100")
  F.check("one more step charges it to 100", charge() == 100, state())
  nobody("charge 100, nobody on screen")
  F.check("charge 100, nobody on screen: still charged", charge() == 100, state())
  nobody("charge 100 mashed", true)
  F.check("charge 100 mashed: still charged", charge() == 100, state())

  -- Only beaten trainers with no rematch party on screen (Calvin, James, Robin).
  if warp(37, 21, 34, 9, "route3 beaten") then
    nobody("beaten trainers without a rematch party")
    F.check("beaten trainers: still charged, nobody offered", charge() == 100 and #kantoOffered() == 0, state())
  end
  if warp(37, 2, 24, 20, "pewter") then nobody("Pewter City (town)") end
  if warp(35, 1, 24, 24, "mt moon") then refused("Mt. Moon 1F (cave, unbeaten Iris on screen)", OAK) end
  if warp(35, 63, 25, 22, "safari") then nobody("Kanto Safari Zone center") end

  -- The four route-typed maps FireRed refuses (pokefirered src/item_use.c FieldUseFunc_VsSeeker).
  if warp(35, 97, 13, 30, "mt ember") then refused("Mt. Ember Exterior", OAK) end
  if warp(35, 109, 28, 20, "berry forest") then refused("Three Island Berry Forest", OAK) end
  if warp(35, 121, 35, 9, "pattern bush") then refused("Six Island Pattern Bush", OAK) end
  if warp(35, 0, 40, 40, "viridian forest") then refused("Viridian Forest (unbeaten Rick on screen)", OAK) end

  -- Route 3 among unbeaten trainers only (Ben, Janice, Greg): "!" answers, the charge is spent.
  if warp(37, 21, 20, 5, "route3 unbeaten") then
    local walked = chargeUp(20, 23, "recharge")
    if walked > 0 then
      F.L(string.format("  recharged with %d steps", walked))
      F.route({ { 20, 5 } }, "back")
    end
    ctl, lines, resp = use("unbeaten trainers only")
    F.check("unbeaten only: the seeker runs and they answer unfought", resp == RESP_UNFOUGHT, tostring(resp))
    F.check("unbeaten only: the charge is spent, nobody offered, no charging window",
      charge() == 0 and #kantoOffered() == 0 and not flag(FLAG_SYS_VS_SEEKER_CHARGING), state())
    F.check("unbeaten only: control returns", ctl, where())
    F.route({ { 18, 5 } }, "toBen")
    F.face("Left")
    F.step("Left")
    local battled, outcome, opp = playOut("ben")
    F.check("Ben still starts his first battle by sight", battled and opp == T.BEN and outcome == 1,
      string.format("battled=%s opp=%s outcome=%d", tostring(battled), tostring(opp), outcome))
  end

  -- Route 19 surfing: 100 surf steps, a use among Tony (rematch family) and David, a water rematch.
  if warp(37, 37, 14, 21, "route19") then
    F.check("Route 19: arrives surfing", (avatar() & AVATAR_SURFING) ~= 0, state())
    local walked = chargeUp(8, 16, "surf")
    F.check("surf steps charge the seeker", charge() == 100, string.format("walked %d %s", walked, state()))
    F.route({ { 14, 21 } }, "surfBack")
    local gfx0 = playerGfx()
    ctl, lines, resp = use("surfing among swimmers")
    F.check("surfing: Tony is offered a rematch", resp == RESP_FOUND and offer(FAMILY_TONY) ~= 0, state())
    F.check("surfing: control returns still surfing, graphics restored", ctl and (avatar() & AVATAR_SURFING) ~= 0
      and playerGfx() == gfx0, string.format("gfx %04X vs %04X %s", playerGfx(), gfx0, state()))
    -- Tony, wanting his rematch, challenges by sight once the player surfs into his row.
    F.route({ { 14, 18 } }, "toTony")
    F.step("Up")
    local battled, outcome, opp = playOut("tony")
    if not battled and F.route({ { 13, 18 }, { 13, 17 } }, "besideTony") then
      F.face("Left"); F.press("A", 2)
      battled, outcome, opp = playOut("tony talk")
    end
    F.check("Tony's rematch on the water fields TONY_2 and is won", battled and opp == T.TONY_2 and outcome == 1,
      string.format("battled=%s opp=%s outcome=%d", tostring(battled), tostring(opp), outcome))
    F.check("after Tony's rematch: still surfing, his offer consumed", hasControl() and (avatar() & AVATAR_SURFING) ~= 0
      and offer(FAMILY_TONY) == 0, state())
  end

  -- On the bicycle: 100 bike steps on Route 3, a use among Ben and Colton (beaten, rematch
  -- families) and Janice and Greg (unbeaten).
  if warp(37, 21, 62, 12, "route3 bike") then
    F.check("Route 3: on the bicycle", mount(), state())
    local walked = chargeUp(58, 66, "bike")
    F.check("bike steps charge the seeker", charge() == 100, string.format("walked %d %s", walked, state()))
    if warp(37, 21, 18, 5, "route3 bike trainers") and F.check("Route 3 trainers: back on the bicycle", mount(), state()) then
      local gfx0 = playerGfx()
      ctl, lines, resp = use("on the bicycle among Route 3 trainers")
      F.check("bicycle: Ben and Colton are offered, the charge is spent", resp == RESP_FOUND and offer(78) ~= 0
        and offer(79) ~= 0 and charge() == 0, state())
      F.check("bicycle: control returns still riding, graphics restored", ctl and (avatar() & AVATAR_BIKE) ~= 0
        and playerGfx() == gfx0, string.format("gfx %04X vs %04X %s", playerGfx(), gfx0, state()))
    end
  end

  -- The cycling road (Route 17) pulls the bike downhill unless B is held: charge on Route 3, then
  -- use the seeker at the top holding B, among Isaiah (rematch family), Virgil and Raul.
  if warp(37, 21, 62, 12, "route3 bike again") and mount() then
    local walked = chargeUp(58, 66, "bike2")
    F.check("bike steps charge the seeker again", charge() == 100 and (avatar() & AVATAR_BIKE) ~= 0,
      string.format("walked %d %s", walked, state()))
  end
  if warp(37, 35, 10, 15, "route17 top") then
    F.check("Route 17 top: on the bicycle, braking with B", mount({ B = true }), where() .. " " .. state())
    local x0, y0 = F.pos()
    local gfx0 = playerGfx()
    ctl, lines, resp = use("on the cycling road holding B", false, { B = true })
    F.check("cycling road: Isaiah is offered, the charge is spent", resp == RESP_FOUND and offer(FAMILY_ISAIAH) ~= 0
      and charge() == 0, state())
    local x1, y1 = F.pos()
    F.check("cycling road: control returns riding where the seeker was used", ctl and (avatar() & AVATAR_BIKE) ~= 0
      and playerGfx() == gfx0 and x1 == x0 and y1 == y0, string.format("(%d,%d) -> (%d,%d) gfx %04X vs %04X %s", x0, y0,
      x1, y1, playerGfx(), gfx0, state()))
    joypad.set({})
  end

  -- The hub (indoor): refused with the current campaign's (Kanto's) line.
  if warp(100, 0, 12, 13, "hub") then refused("World Transit hub", OAK) end

  -- Johto: a cave refuses with ELM's line; a city and the Safari Zone say nobody is in range.
  if warp(82, 2, 25, 27, "union cave") then refused("Union Cave 1F (cave, trainer on screen)", ELM) end
  if warp(75, 1, 32, 18, "cherrygrove") then nobody("Cherrygrove City (city)") end
  if warp(96, 7, 15, 15, "johto safari") then nobody("Johto Safari Zone (ocean route)") end

  -- Hoenn: a cave and a facility lobby refuse with DAD's line; underwater, a gym on the seeker's
  -- list, the Frontier and the Safari Zone say nobody is in range.
  if warp(24, 7, 21, 7, "granite cave") then refused("Granite Cave 1F (cave)", DAD) end
  if warp(0, 50, 40, 48, "underwater") then
    F.check("Route 124 underwater: diving", (avatar() & AVATAR_UNDERWATER) ~= 0, state())
    nobody("underwater on Route 124")
    nobody("underwater mashed", true)
    F.check("underwater: still diving", (avatar() & AVATAR_UNDERWATER) ~= 0, state())
  end
  if warp(11, 3, 5, 4, "rustboro gym") then nobody("Rustboro Gym (trainers on screen)") end
  if warp(26, 4, 27, 36, "frontier") then nobody("Battle Frontier west (route)") end
  if warp(26, 5, 12, 7, "tower lobby") then refused("Battle Tower lobby (facility)", DAD) end
  if warp(26, 3, 20, 18, "hoenn safari") then nobody("Hoenn Safari Zone south") end

  F.check("no crash screen", not F.reportCrash("end"))
  F.L("  frames " .. emu.framecount())
  F.finish()
end)
