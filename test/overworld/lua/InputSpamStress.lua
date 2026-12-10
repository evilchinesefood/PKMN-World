-- Mashing every button during transitions, menus and battles must never crash or strand the game.
--
-- Each scenario starts from a free hub, drives a seeded pseudo-random mash (never the full
-- A+B+Start+Select soft-reset chord) through one transition or screen at Instant text, then
-- backs out with B and A until the player can walk again. A crash screen or a game that never
-- returns to a walkable field fails the scenario; the log names the callback and live tasks.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/InputSpamStress.lua <rom>
--
-- Exploring and replaying (pass with the runner's --env): PW_SPAM_BASE=<n> seeds a different
-- mash (each scenario derives its seed from it and its name); PW_SPAM_ONLY=<text> runs only matching scenarios; PW_SPAM_SAVE=<dir> keeps a savestate
-- before and after each scenario's mash; PW_SPAM_LOAD=<state> with PW_SPAM_SEED, PW_SPAM_ONLY,
-- and optionally PW_SPAM_ICON (a Start-menu icon to open first) replays one mash from a kept
-- state; PW_SPAM_TRACE=1 logs every mashed frame. PW_SPAM_GENDER=1 plays as the girl,
-- PW_SPAM_OUTFIT=<n> sets VAR_PLAYER_PALETTE (style * 6 + color), and PW_SPAM_TEXT=<0..3> mashes
-- at that text speed instead of Instant (backing out stays at Instant). Each takes effect from
-- the first warp.

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "InputSpamStress")

local HUB_GROUP = 100
local ONLY = os.getenv("PW_SPAM_ONLY")
local TRACE = os.getenv("PW_SPAM_TRACE")

local BASE = tonumber(os.getenv("PW_SPAM_BASE") or "") or 0x5EED
local seed = BASE
-- Each scenario seeds from BASE and its own name, so a frame-count change in one scenario never
-- re-rolls the mash of every scenario after it.
local function scenarioSeed(tag)
  local h = BASE & 0x7FFFFFFF
  for i = 1, #tag do h = ((h ~ tag:byte(i)) * 16777619) & 0x7FFFFFFF end
  return h
end
local function rnd()
  seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF
  return seed >> 8
end

local DIRS = { "Up", "Down", "Left", "Right" }
local DEFAULT = { A = 30, B = 30, Start = 8, Select = 6, dir = 50 }

local function mashFrame(w)
  local t = {}
  for _, b in ipairs({ "A", "B", "Start", "Select", "L", "R" }) do
    if rnd() % 100 < (w[b] or 0) then t[b] = true end
  end
  if t.A and t.B and t.Start and t.Select then t.Select = nil end
  if rnd() % 100 < (w.dir or 0) then t[DIRS[rnd() % 4 + 1]] = true end
  if TRACE then
    local k = {}
    for b in pairs(t) do k[#k + 1] = b end
    table.sort(k)
    F.L(string.format("  f%d cb2=%08X %s", emu.framecount(), F.cb2(), table.concat(k, "+")))
  end
  joypad.set(t)
  emu.frameadvance()
end

local function tasks()
  local t = {}
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 then t[#t + 1] = string.format("%08X", F.r32(a + S.Task.func)) end
  end
  return table.concat(t, ",")
end

local function state()
  return string.format("cb2=%08X tasks=[%s] grp=%d map=%d battle=%08X printer=%08X",
    F.cb2(), tasks(), F.grp(), F.mapn(), F.battleFlags(), F.r32(S.sFirstTextPrinter))
end

local function mash(tag, frames, w, stop)
  w = w or DEFAULT
  for i = 1, frames do
    if F.reportCrash(tag) then return "crash", i end
    if stop and stop(i) then return "stop", i end
    mashFrame(w)
  end
  return "ok", frames
end

local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end

-- Drop each opponent on the field to 1 HP and keep the player's side topped up, so mashed moves
-- end a battle through the engine's own faint and switch-in path instead of trading blows for
-- minutes or stranding the mash on a forced switch.
local function assistBattle(i)
  for b = 0, F.battlers() - 1 do
    local a = S.gBattleMons + b * S.BattlePokemon.size
    local hp = F.r16(a + S.BattlePokemon.hp)
    if b % 2 == 1 and hp > 1 and i % 60 == 0 then F.w16(a + S.BattlePokemon.hp, 1) end
    if b % 2 == 0 and hp > 0 then F.w16(a + S.BattlePokemon.hp, F.r16(a + S.BattlePokemon.maxHP)) end
  end
end

-- lib's ensureFree steps Left first, and on the hub's escalator apron that rides the escalator,
-- whose arrival walk lands back on the apron: the check itself kept the player cycling between
-- floors. Try Right first, then the other directions; the step back returns to a tile the player
-- already stood on.
local BACK = { Right = "Left", Left = "Right", Down = "Up", Up = "Down" }
local function free()
  local x0, y0 = F.pos()
  for _, dir in ipairs({ "Right", "Left", "Down", "Up" }) do
    if F.step(dir) then
      F.step(BACK[dir])
      local x, y = F.pos()
      return x == x0 and y == y0
    end
  end
  return false
end

local function controller(b) return F.r32(S.gBattlerControllerFuncs + b * 4) & ~1 end

local function actionMenu(b)
  local fn = controller(b)
  for _, p in ipairs(S.ActionInputFunctions) do if fn == (p & ~1) then return true end end
  return false
end

local function absent(b) return (F.r8(S.gAbsentBattlerFlags) >> b) & 1 ~= 0 end

-- The key that walks a battle toward its end: on the action menu, Right and Down steer the cursor
-- to RUN (flee a wild battle, or the forfeit prompt in a trainer battle), the prompt takes Up to
-- Yes and then A, B leaves the move list, and A advances text. Off the battle screen (Bag, party,
-- summary) B backs out, with Down and A for the forced switch after a faint, which refuses B.
-- Both menus steer by their cursor: a key picked by count alone locked into pressing A on POKEMON
-- every turn when each trip through the party screen took a multiple of three keys.
-- In a double the menu may belong to the right-hand Pokemon (battler 2), which cannot run: B there
-- hands the choice back to the left one, unless the left one is gone. Reading battler 0 alone
-- pressed A on battler 2's menu wherever its cursor sat, and on BAG that reopened the Bag forever.
local function battleKey(n)
  if inBattle() then
    for b = 0, math.min(F.battlers() - 1, 2), 2 do
      local fn = controller(b)
      if fn == (S.PlayerHandleYesNoInput & ~1) then return F.r8(S.gMultiUsePlayerCursor) == 0 and "A" or "Up" end
      if actionMenu(b) then
        if b == 2 and not absent(0) then return "B" end
        local cur = F.r8(S.gActionSelectionCursor + b)
        return cur == 3 and "A" or (cur % 2 == 0 and "Right" or "Down")
      end
      if fn == (S.HandleInputChooseMove & ~1) then return "B" end
    end
    return "A"
  end
  return ({ "B", "B", "Down", "A", "A" })[n % 5 + 1]
end

-- Back out to a walkable field: mostly B, with A to advance text.
local function recover(tag, budget)
  for i = 1, budget or 4000 do
    if F.reportCrash(tag) then return false, "crash" end
    if F.ow() and i % 90 == 0 and free() then return true, "free after " .. i end
    local p = i % 24
    if p < 2 then
      -- Down now and then lets a held PC Pokemon reach a slot where B can put it down, and Start
      -- moves a naming screen's cursor to OK, where B only deletes letters.
      local n = i // 24
      local key = (n % 10 == 9) and "Start" or ((n % 6 == 5) and "Down" or ((n % 4 == 3) and "A" or "B"))
      -- gBattleTypeFlags outlives a battle; an undecided outcome marks one still running.
      if not F.ow() and F.battleFlags() ~= 0 and F.outcome() == 0 then key = battleKey(n) end
      joypad.set({ [key] = true })
    else
      joypad.set({})
    end
    emu.frameadvance()
  end
  return false, state()
end

local SAVE_DIR = os.getenv("PW_SPAM_SAVE")
local function keepState(name)
  local path = SAVE_DIR .. "/" .. name
  assert(client.savestate(path), "PW_SPAM_SAVE: cannot write " .. path .. " (the directory must exist)")
end

-- A knob that does not parse silently runs the default battery: two settings passed as one --env
-- value, or a seed meant for the replay path.
for _, k in ipairs({ "PW_SPAM_BASE", "PW_SPAM_SEED", "PW_SPAM_TEXT", "PW_SPAM_GENDER", "PW_SPAM_OUTFIT",
                     "PW_SPAM_ICON", "PW_SPAM_FRAMES" }) do
  local v = os.getenv(k)
  assert(v == nil or tonumber(v), k .. " is not a number: " .. tostring(v))
end
assert(not os.getenv("PW_SPAM_SEED") or os.getenv("PW_SPAM_LOAD"),
  "PW_SPAM_SEED replays a PW_SPAM_LOAD state; PW_SPAM_BASE reseeds the battery")

local TEXT = tonumber(os.getenv("PW_SPAM_TEXT") or "")
local GENDER = tonumber(os.getenv("PW_SPAM_GENDER") or "")
local OUTFIT = tonumber(os.getenv("PW_SPAM_OUTFIT") or "")
local VAR_PLAYER_PALETTE = 0x40FC
local SB2_BUTTON_MODE = 0x13   -- SaveBlock2.optionsButtonMode (include/global.h); 0 Normal, 2 L=A

local function instantText(speed)
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | (speed or 3))
end

local function persona()
  if GENDER then F.w8(F.sb2() + S.SaveBlock2.playerGender, GENDER) end
  if OUTFIT then F.w16(F.sb1() + S.SaveBlock1.vars + (VAR_PLAYER_PALETTE - 0x4000) * 2, OUTFIT) end
end

local function scenario(tag, body)
  if ONLY and not tag:find(ONLY, 1, true) then return end
  if not os.getenv("PW_SPAM_LOAD") then seed = scenarioSeed(tag) end
  F.L(string.format("== %s == seed=%d", tag, seed))
  if SAVE_DIR then keepState(tag:gsub("%W", "_") .. ".ss") end
  local result, at = body()
  if SAVE_DIR then keepState(tag:gsub("%W", "_") .. "_after.ss") end
  F.check(tag .. ": the scenario reached its subject", result ~= "skip", state())
  local crashed = result == "crash"
  F.check(tag .. ": no crash while mashing", not crashed, "at frame " .. tostring(at) .. " " .. state())
  if crashed then return false end
  -- Back out at Instant text: the backing-out is not under test, and Slow text outlasts it.
  instantText()
  local ok, how = recover(tag)
  if not ok then F.shot(tag:gsub("%W", "_") .. "_stuck") end
  F.check(tag .. ": control returns", ok, how)
  return ok
end

-- The debug spinners count up from 1, so 3/7/5 gives species 376; a 1/0/0 level spin lands on
-- the cap, 100.
local function giveMon(h, t, o)
  F.dbg(); F.sel(3); F.sel(1); F.idle(20)
  F.spin(h, t, o); F.idle(20); F.spin(1, 0, 0); F.idle(60); F.bOut(4)
end

local function flag(n)
  local a = F.sb1() + S.SaveBlock1.flags + n // 8
  F.w8(a, F.r8(a) | (1 << (n % 8)))
end
local function johtoFlag(n)
  local a = F.sb3() + S.SaveBlock3.johtoFlags + n // 8
  F.w8(a, F.r8(a) | (1 << (n % 8)))
end
local VAR_MAHOGANY_TOWN_STATE = 0xA080 + 0x11
local VAR_DIFFICULTY = 0x40F8
local DIFFICULTY_NORMAL = 1

-- A mash that walks through a hub gate boxes the party (a new region starts empty) and moves
-- the active region; put both back so the next scenario starts from the same footing.
local function setup()
  while F.r8(S.gPartiesCount) < 3 do
    local n = F.r8(S.gPartiesCount)
    if n == 0 then giveMon(3, 7, 5) elseif n == 1 then giveMon(0, 0, 1) else giveMon(1, 4, 9) end
    if F.r8(S.gPartiesCount) == n then return false end
  end
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, 3); F.w32(S.gCurrentRegion, 3)
  instantText(TEXT)
  persona()
  return true
end

local function toHub()
  local ok = F.warpTo(1, 0, 0, 0, 0, 0, 0, 0, 0, HUB_GROUP, 0, "hub")
  setup()
  return ok
end

-- Warp menu up to the final A, so the mash itself confirms the warp and rides its fade.
local function armWarp(g, m)
  F.dbg(); F.sel(0); F.sel(1); F.idle(20)
  F.spin(g[1], g[2], g[3]); F.spin(m[1], m[2], m[3])
  F.press("Right", 2); F.idle(8); F.press("Right", 2); F.idle(8)
  for _ = 1, 6 do F.press("Down", 2); F.idle(8) end
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  F.idle(20)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function addItem(id, qty) runScript({ 0x44, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }) end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end

-- Move the last party member to the front, so a mash on the party screen opens its menu first.
local function leadLast()
  local n = F.r8(S.gPartiesCount)
  local size = S.Pokemon.size
  local a, b = S.gParties, S.gParties + (n - 1) * size
  for i = 0, size - 4, 4 do
    local x, y = F.r32(a + i), F.r32(b + i)
    F.w32(a + i, y); F.w32(b + i, x)
  end
end

local function d3(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function warpMap(g, m, w, tag)
  local gh, gt, go = d3(g)
  local mh, mt, mo = d3(m)
  local wh, wt, wo = d3(w)
  local ok = F.warpTo(gh, gt, go, mh, mt, mo, wh, wt, wo, g, m, tag)
  setup()
  return ok
end

local function terminalMenu(path)
  if not F.route({ { 6, 10 }, { 9, 10 } }, "terminal") then return false end
  F.face("Up"); F.press("A", 2); F.idle(30)
  for _, row in ipairs(path) do
    if not F.pick(row, "terminal_" .. row, 40) then return false end
  end
  return true
end

local statusVisits = 0
-- `openStatus` presses L on the first action menu, so the mash starts inside Battle Status
-- whatever the seed; later visits are the mash's own.
local function battleMash(tag, frames, w, openStatus)
  w = w or { A = 45, B = 20, Start = 4, Select = 4, dir = 40 }
  local entered, inStatus = false, false
  local buttonMode
  statusVisits = 0
  if openStatus then
    -- The options screen mash can leave Button Mode on L=A, where L is A on the command menu (it
    -- picked FIGHT) and the game deliberately never opens Battle Status: seed 20261203 opened it 0
    -- times. Opening it needs the Normal mode a player would pick; the mode comes back afterwards.
    buttonMode = F.r8(F.sb2() + SB2_BUTTON_MODE)
    F.w8(F.sb2() + SB2_BUTTON_MODE, 0)
    for i = 1, 3000 do
      if inBattle() and actionMenu(0) then break end
      if F.reportCrash(tag) then return "crash", 0 end
      joypad.set({}); emu.frameadvance()
      if i % 40 == 0 and not (inBattle() and actionMenu(0)) then F.press("A", 2) end
    end
    F.press("L", 2)
  end
  local function watchStatus()
    local now = F.cb2() == (S.BattleInfoMainCB & ~1)
    if now and not inStatus then statusVisits = statusVisits + 1 end
    inStatus = now
    return now
  end
  local result, at = mash(tag, frames, w, function()
    if inBattle() or watchStatus() then entered = true end
    return entered and F.ow()
  end)
  if result == "ok" and entered and not F.ow() then
    -- Still trading blows: assist the battle to its end and keep mashing through it.
    result, at = mash(tag .. "_end", 4000, w, function(i)
      if not watchStatus() then assistBattle(i) end
      return F.ow()
    end)
  end
  F.L(string.format("  %s: entered=%s result=%s at=%d outcome=%d status screens=%d", tag, tostring(entered), result, at,
    F.outcome(), statusVisits))
  F.check(tag .. ": the battle started", entered)
  if buttonMode then F.w8(F.sb2() + SB2_BUTTON_MODE, buttonMode) end
  return result, at
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  local load = os.getenv("PW_SPAM_LOAD")
  if load then
    client.loadstate(load)
    seed = tonumber(os.getenv("PW_SPAM_SEED"))
    local tag = ONLY
    scenario(tag, function()
      local icon = tonumber(os.getenv("PW_SPAM_ICON") or "")
      if icon then F.press("Start", 2); F.idle(60); F.selectStartIcon(icon); F.press("A", 2) end
      return mash(tag, tonumber(os.getenv("PW_SPAM_FRAMES") or "1500"),
      { A = 40, B = 12, Start = 8, Select = 8, L = 10, R = 10, dir = 60 }) end)
    F.finish(); return
  end
  flag(0xA4A)
  flag(0x949)
  for id = 0x94F, 0x956 do flag(id) end
  setup()
  F.check("setup party", F.r8(S.gPartiesCount) >= 3, "n=" .. F.r8(S.gPartiesCount))

  scenario("hub field mash", function()
    return mash("hub", 2400)
  end)
  toHub()

  scenario("start menu open and close", function()
    return mash("startmenu", 1500, { A = 12, B = 30, Start = 45, dir = 40 })
  end)
  toHub()

  for _, w in ipairs({ { "debug warp fade", { 0, 0, 3 }, { 0, 0, 0 } },
                       { "debug warp to a town", { 0, 0, 0 }, { 0, 0, 2 } } }) do
    scenario(w[1], function()
      armWarp(w[2], w[3])
      return mash(w[1], 400, { A = 50, B = 30, Start = 10, dir = 60 })
    end)
    toHub()
  end

  scenario("hub stairs warp", function()
    if not F.route({ { 6, 4 }, { 6, 12 }, { 3, 12 }, { 3, 13 }, { 2, 13 } }, "stairs") then return "skip", 0 end
    local result, at = mash("stairs", 600, { A = 40, B = 30, Start = 10, dir = 0 })
    if result == "crash" then return result, at end
    return mash("stairs_down", 400, { A = 40, B = 30, Start = 10, dir = 100 })
  end)
  toHub()

  scenario("save prompt mash", function()
    F.press("Start", 2); F.idle(60)
    if not F.selectStartIcon(7) then return "skip", 0 end
    return mash("save", 900, { A = 45, B = 35, Start = 10, dir = 40 })
  end)
  toHub()

  for _, entry in ipairs({ { 0, "pokedex" }, { 1, "party" }, { 2, "bag" }, { 5, "trainer card" },
                           { 6, "story map" }, { 9, "options" } }) do
    local icon, name = entry[1], entry[2]
    scenario(name .. " screen mash", function()
      F.press("Start", 2); F.idle(60)
      if not F.selectStartIcon(icon) then F.L("  no " .. name .. " icon"); return "skip", 0 end
      F.press("A", 2)
      return mash(name, 1500, { A = 40, B = 12, Start = 8, Select = 8, L = 10, R = 10, dir = 60 })
    end)
    toHub()
  end

  scenario("PC mash", function()
    F.dbg(); F.sel(1); F.sel(0)
    return mash("pc", 1800, { A = 40, B = 15, Start = 6, Select = 8, L = 8, R = 8, dir = 60 })
  end)
  toHub()

  scenario("wardrobe outfit picker mash", function()
    if not F.route({ { 6, 4 }, { 6, 8 }, { 7, 8 } }, "wardrobe") then return "skip", 0 end
    F.face("Up")
    return mash("wardrobe", 1500, { A = 40, B = 12, Start = 8, Select = 6, dir = 60 })
  end)
  toHub()

  scenario("trainer single battle mash", function()
    if not terminalMenu({ 1, 0, 0 }) then F.L("  terminal refused"); return "skip", 0 end
    return battleMash("roxanne", 9000)
  end)
  toHub()

  scenario("trainer double battle mash", function()
    if not terminalMenu({ 1, 0, 4, 2 }) then F.L("  terminal refused"); return "skip", 0 end
    return battleMash("tate_liza", 12000)
  end)
  toHub()

  scenario("scripted wild battle mash", function()
    F.dbg(); F.sel(0); F.sel(10)
    return battleMash("wally_tutorial", 9000)
  end)
  toHub()

  scenario("slow text field mash", function()
    local a = F.sb2() + S.SaveBlock2.optionsU16
    F.w16(a, F.r16(a) & ~7)
    if not F.route({ { 6, 8 }, { 7, 8 } }, "wardrobe_sign") then return "skip", 0 end
    F.face("Up")
    return mash("slow_text", 2400, { A = 35, B = 25, Start = 25, Select = 5, dir = 25 })
  end)
  toHub()

  scenario("slow text battle mash", function()
    local a = F.sb2() + S.SaveBlock2.optionsU16
    F.w16(a, F.r16(a) & ~7)
    if not terminalMenu({ 1, 0, 0 }) then F.L("  terminal refused"); return "skip", 0 end
    return battleMash("roxanne_slow", 9000)
  end)
  toHub()

  -- L on the command menu opens Battle Status and Start toggles the opposing HP percentage. The
  -- mashes above never press L or R, so these ride the same two fights with both in the mix: the
  -- overview, a battler's card, L and R between cards, and whatever the turn does once it closes.
  local STATUS_MASH = { A = 34, B = 22, Start = 10, Select = 4, L = 24, R = 12, dir = 45 }
  scenario("battle status mash in a single battle", function()
    if not terminalMenu({ 1, 0, 0 }) then F.L("  terminal refused"); return "skip", 0 end
    local result, at = battleMash("roxanne_status", 9000, STATUS_MASH, true)
    F.check("battle status mash in a single battle: the mash opened Battle Status", statusVisits > 0, "opened " .. statusVisits)
    return result, at
  end)
  toHub()

  scenario("battle status mash in a double battle", function()
    if not terminalMenu({ 1, 0, 4, 2 }) then F.L("  terminal refused"); return "skip", 0 end
    local result, at = battleMash("tate_liza_status", 12000, STATUS_MASH, true)
    F.check("battle status mash in a double battle: the mash opened Battle Status", statusVisits > 0, "opened " .. statusVisits)
    return result, at
  end)
  toHub()

  -- The summary's Move Relearner on the lead (Start on the moves page): L and R switch the move
  -- category inside the list.
  scenario("move relearner category mash", function()
    F.press("Start", 2); F.idle(60)
    if not F.selectStartIcon(1) then return "skip", 0 end
    F.press("A", 3); F.idle(120); F.press("A", 3); F.idle(50); F.press("A", 3); F.idle(150)
    F.press("Right", 2); F.idle(60); F.press("Right", 2); F.idle(60)
    F.press("Start", 2)
    for _ = 1, 300 do if F.taskLive(S.Task_MoveRelearner_HandleInput) then break end; F.idle(1) end
    if not F.taskLive(S.Task_MoveRelearner_HandleInput) then return "skip", 0 end
    F.shot("relearner_before")
    return mash("relearner", 1800, { A = 30, B = 10, Start = 6, Select = 6, L = 22, R = 22, dir = 55 })
  end)
  toHub()

  -- The summary of a lead that holds an earned Champion ribbon with its title equipped, so the
  -- info page offers the Title prompt. Whatever the mash picks, the record keeps a title its
  -- ribbons grant.
  scenario("summary title prompt mash", function()
    local T = require("fixtures.facility_title")
    local mon = T.equip(F, S, S.gParties)
    F.press("Start", 2); F.idle(60)
    if not F.selectStartIcon(1) then return "skip", 0 end
    F.press("A", 3); F.idle(120); F.press("A", 3); F.idle(50); F.press("A", 3); F.idle(150)
    if F.ow() then return "skip", 0 end
    F.shot("summary_title_before")
    local result, at = mash("title", 2400, { A = 45, B = 5, Start = 8, Select = 8, L = 8, R = 8, dir = 40 })
    F.shot("summary_title_after")
    local id
    for i = 0, 5 do
      local a = S.gParties + i * S.Pokemon.size
      if F.r32(a) == mon.pid and F.r32(a + 4) == mon.ot then id = T.id(F, a) end
    end
    F.check("summary title prompt mash: the lead keeps no title or its Champion title", id == 0 or id == 1, "title " .. tostring(id))
    return result, at
  end)
  toHub()

  -- Lance's Rocket HQ multi battle through its real trigger: B2F as the Murkrow gate scene leaves
  -- it (state 12, the gate open, Ariana, her Grunt, Lance and Dragonite hidden), a walk onto
  -- Ariana's trigger, her and Lance's lines and the half-party screen, then the mash rides the
  -- battle and whichever ending follows: the generator cutscene or the white-out.
  scenario("tag battle with a partner mash", function()
    F.w16(F.sb3() + S.SaveBlock3.regionVars + (VAR_MAHOGANY_TOWN_STATE - 0xA000) * 2, 12)
    for _, n in ipairs({ 0x175, 0x176, 0x177, 0x178 }) do johtoFlag(n) end
    if not F.warpTo(0, 9, 2, 0, 1, 4, 0, 0, 0, 92, 14, "rocket_hq") then return "skip", 0 end
    -- The debug warp keeps the saved region, Hoenn, whose champion plays at Hard; a player
    -- reaches B2F through Johto's gate, which syncs Johto's tier.
    F.w16(F.sb1() + S.SaveBlock1.vars + (VAR_DIFFICULTY - 0x4000) * 2, DIFFICULTY_NORMAL)
    instantText()
    if not F.route({ { 3, 25 }, { 10, 25 }, { 10, 23 }, { 14, 23 }, { 14, 18 } }, "rocket_hq_walk") then return "skip", 0 end
    local menu = false
    for _ = 1, 400 do
      if F.cb2() == S.CB2_UpdatePartyMenu then menu = true; break end
      F.press("A", 2); F.idle(20)
    end
    if not menu then F.L("  no half-party screen"); return "skip", 0 end
    -- The first three Pokemon that can battle: A opens a slot's menu, A takes Enter, Start
    -- confirms.
    F.idle(60)
    local picked = 0
    for i = 0, F.r8(S.gPartiesCount) - 1 do
      if picked < 3 and F.r16(S.gParties + i * S.Pokemon.size + S.Pokemon.hp) > 0 then
        F.press("A", 2); F.idle(30); F.press("A", 2); F.idle(40)
        picked = picked + 1
      end
      F.press("Down", 2); F.idle(20)
    end
    F.press("Start", 2)
    if F.r8(S.gSelectedOrderFromParty + 2) == 0 then F.L("  fewer than three picked"); return "skip", 0 end
    return battleMash("lance_multi", 12000)
  end)
  toHub()

  -- The real Fly map from the debug menu: the mash picks a visited town and rides the flight.
  scenario("fly map mash", function()
    for id = 0x957, 0x966 do flag(id) end
    F.dbg(); F.sel(0); F.sel(0)
    local result, at = mash("fly", 2500, { A = 30, Start = 4, Select = 4, L = 6, R = 6, dir = 50 })
    F.L(string.format("  fly: landed at %d/%d", F.grp(), F.mapn()))
    F.check("fly map mash: the mash flew out of the hub", F.grp() ~= HUB_GROUP)
    return result, at
  end)
  toHub()

  -- Granite Cave: the Bag holds an Escape Rope, and the mash uses it and rides the escape warp.
  scenario("escape rope mash", function()
    if not warpMap(24, 7, 0, "granite_cave") then return "skip", 0 end
    addItem(120, 5)
    F.press("Start", 2); F.idle(60)
    if not F.selectStartIcon(2) then return "skip", 0 end
    F.press("A", 2)
    return mash("escape_rope", 1800, { A = 40, B = 10, Start = 4, dir = 30 })
  end)
  toHub()

  -- A lead Abra that knows Teleport and Dig, with the party menu's cursor on Dig.
  scenario("dig mash", function()
    if not warpMap(24, 7, 0, "granite_cave_dig") then return "skip", 0 end
    createMon(63, 50, { 100, 91 })
    leadLast()
    F.press("Start", 2); F.idle(60)
    if not F.selectStartIcon(1) then return "skip", 0 end
    -- Summary heads the action list, so the field moves sit one and two rows down. A confirms Dig
    -- before the mash starts; a mashed Up or Down before the first A picks Teleport or Flash, which
    -- the cave refuses. Dig then asks "Escape from here?", and a mashed Down or B answers NO, so the
    -- arming also takes the YES the prompt rests on.
    F.press("A", 2); F.idle(120); F.press("A", 2); F.idle(60)
    F.press("Down", 2); F.idle(10); F.press("Down", 2); F.idle(10)
    F.check("dig mash: the cursor rests on Dig", F.cb2() == S.CB2_UpdatePartyMenu and F.mcur() == 2, state())
    F.press("A", 2)
    local asked = false
    for _ = 1, 1200 do
      asked = F.taskLive(S.Task_HandleFieldMoveExitAreaYesNoInput)
      if asked then break end
      F.idle(1)
    end
    F.check("dig mash: Dig asks to escape from here", asked, state())
    F.idle(10); F.press("A", 2)
    local result, at = mash("dig", 1800, { A = 40, B = 4, Start = 2, dir = 20 })
    F.L(string.format("  dig: ended at %d/%d", F.grp(), F.mapn()))
    F.check("dig mash: Dig left Granite Cave", not (F.grp() == 24 and F.mapn() == 7))
    return result, at
  end)
  toHub()

  scenario("teleport outdoors mash", function()
    if not warpMap(0, 0, 0, "petalburg_teleport") then return "skip", 0 end
    createMon(63, 50, { 100, 91 })
    leadLast()
    F.press("Start", 2); F.idle(60)
    if not F.selectStartIcon(1) then return "skip", 0 end
    F.press("A", 2); F.idle(120); F.press("A", 2); F.idle(60)
    F.press("Down", 2); F.idle(10)
    local result, at = mash("teleport", 1800, { A = 40, B = 4, Start = 2, dir = 20 })
    F.L(string.format("  teleport: ended at %d/%d", F.grp(), F.mapn()))
    return result, at
  end)
  toHub()

  -- The Hub Pass registered to Select: Select fires it, YES confirms the one-way warp, and the mash
  -- rides the announcement, the warp and the arrival, where Select fires it again. Its Yes/No rests
  -- on NO, so the confirm waits for the menu itself: at Mid text, fixed frame counts pressed Up
  -- while the question was still printing, and every Yes/No the mash then met took NO.
  scenario("registered hub pass mash", function()
    if not warpMap(0, 0, 0, "petalburg_pass") then return "skip", 0 end
    addItem(893, 1)
    F.w16(F.sb1() + S.SaveBlock1.registeredItem, 893)
    F.press("Select", 2)
    local asked = false
    for _ = 1, 120 do
      asked = F.taskLive(S.Task_CallYesOrNoCallback)
      if asked then break end
      F.press("A", 2); F.idle(10)
    end
    F.press("Up", 2); F.idle(4)
    F.check("registered hub pass mash: Select asked to confirm and Up chose YES", asked and F.mcur() == 0, state())
    F.press("A", 2)
    local reached = false
    local result, at = mash("hub_pass", 3000, { A = 35, B = 15, Start = 2, Select = 40, dir = 50 }, function()
      if F.grp() == HUB_GROUP then reached = true end
      return false
    end)
    F.check("registered hub pass mash: the mash reached the hub", reached)
    return result, at
  end)
  toHub()

  -- Lose on purpose: only the lead can fight, it sits at 1 HP with its attacking stats at 1, and
  -- the opponent stays at full HP, so the battle can only end in a defeat and the mash rides the
  -- respawn warp and the nurse's lines.
  scenario("whiteout mash", function()
    for i = 1, F.r8(S.gPartiesCount) - 1 do F.w16(S.gParties + i * S.Pokemon.size + S.Pokemon.hp, 0) end
    if not terminalMenu({ 1, 0, 0 }) then F.L("  terminal refused"); return "skip", 0 end
    local entered, lost = false, false
    local function losing()
      if inBattle() then
        entered = true
        local a = S.gBattleMons
        if F.r16(a + S.BattlePokemon.hp) > 1 then F.w16(a + S.BattlePokemon.hp, 1) end
        F.w16(a + S.BattlePokemon.attack, 1)
        F.w16(a + S.BattlePokemon.spAttack, 1)
        local o = a + S.BattlePokemon.size
        F.w16(o + S.BattlePokemon.hp, F.r16(o + S.BattlePokemon.maxHP))
      end
      -- The mash may pick Run: a trainer battle forfeit (9), like a draw (3), is a defeat that
      -- ends the same way as a loss (2), per IsPlayerDefeated in src/battle_setup.c.
      local out = F.outcome()
      if entered and (out == 2 or out == 3 or out == 9) then lost = true end
      return lost and F.ow()
    end
    local w = { A = 45, B = 20, Start = 4, Select = 4, dir = 40 }
    local result, at = mash("whiteout", 8000, w, losing)
    if result == "ok" and entered and not lost then
      -- The mash can spend its whole budget in the Bag, party and summary screens without
      -- committing a move. Back out and forfeit with the battle keys instead, so the defeat
      -- and the white-out after it still happen.
      for i = 1, 6000 do
        if F.reportCrash("whiteout_forfeit") then result, at = "crash", i; break end
        if losing() then result = "stop"; break end
        joypad.set(i % 24 < 2 and { [battleKey(i // 24)] = true } or {})
        emu.frameadvance()
      end
    end
    if result == "stop" then
      result, at = mash("whiteout_after", 1200, w)
    end
    F.L(string.format("  whiteout: entered=%s lost=%s at %d/%d", tostring(entered), tostring(lost), F.grp(), F.mapn()))
    F.check("whiteout mash: the player was defeated", lost)
    return result, at
  end)
  F.dbg(); F.sel(2); F.sel(2); F.bOut(4)
  toHub()

  -- Pass 14 (p14_): two transitions the battery above never mashed.

  -- The Sky Charm's overworld free flight: Select takes off, the mash rides the takeoff, the
  -- flight itself and whatever landings it asks for, and Select lands at the end. The player must
  -- come back down -- a mash that leaves sFlightActive set hands back a field where the avatar is
  -- airborne at ELEVATION_TRANSITION and the next step walks onto water.
  scenario("p14_sky charm flight mash", function()
    if not warpMap(0, 0, 0, "petalburg_skycharm") then return "skip", 0 end
    addItem(891, 1)
    F.w16(F.sb1() + S.SaveBlock1.registeredItem, 891)
    F.press("Select", 2)
    local airborne = false
    for _ = 1, 200 do
      if F.r8(S.sFlightActive) ~= 0 then airborne = true; break end
      F.press("A", 2); F.idle(8)
    end
    F.check("p14_sky charm flight mash: Select took off", airborne, state())
    if not airborne then return "skip", 0 end
    local result, at = mash("p14_skycharm", 2400, { A = 30, B = 20, Start = 6, Select = 25, L = 6, R = 6, dir = 70 })
    if result == "crash" then return result, at end
    -- Land deliberately if the mash left the player in the air, then say so. The mash can end on
    -- any screen it opened, and the flight outlives all of them: on seed 647645732 it ended in the
    -- Bag on an empty pocket, where Select, A and Up do nothing. So back out with B until the
    -- field has control, press Select, and when the game answers "You can't land here!", fly one
    -- tile on along a widening square spiral (R1 D1 L2 U2 R3 ...) and press Select again.
    local stillFlying = F.r8(S.sFlightActive) ~= 0
    local function flying() return F.r8(S.sFlightActive) ~= 0 end
    local function fieldHasControl()
      return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == 2
    end
    local function backToField()
      for i = 1, 1200 do
        if fieldHasControl() then return true end
        joypad.set(i % 20 < 2 and { B = true } or {}); emu.frameadvance()
      end
      return false
    end
    -- One tile: F.step holds on for 14 frames, which at flight speed carries the flier further.
    local function flyStep(d)
      local x0, y0 = F.pos()
      for _ = 1, 20 do
        joypad.set({ [d] = true }); emu.frameadvance()
        local x, y = F.pos()
        if x ~= x0 or y ~= y0 then break end
      end
      F.idle(16)
    end
    local spiral, leg, dir, done, tries = { "Right", "Down", "Left", "Up" }, 1, 1, 0, 0
    while flying() and tries < 150 and backToField() do
      -- The mash may have registered another key item to Select (the Bag's Register); put the
      -- Sky Charm back alone so Select uses it instead of opening the key item wheel.
      local reg = F.sb1() + S.SaveBlock1.registeredItem
      if F.r16(reg) ~= 891 or F.r16(reg + 2) ~= 0 or F.r16(reg + 4) ~= 0 or F.r16(reg + 6) ~= 0 then
        F.L("  p14_skycharm: the mash changed Select's registration; the Sky Charm goes back on it")
        F.w16(reg, 891); F.w16(reg + 2, 0); F.w16(reg + 4, 0); F.w16(reg + 6, 0)
      end
      tries = tries + 1
      F.press("Select", 2)
      for _ = 1, 60 do if not flying() then break end; F.idle(1) end
      if flying() and backToField() then
        flyStep(spiral[dir])
        done = done + 1
        if done == leg then
          done, dir = 0, dir % 4 + 1
          if dir == 1 or dir == 3 then leg = leg + 1 end
        end
      end
    end
    local x, y = F.pos()
    F.L(string.format("  p14_skycharm: left the mash airborne=%s now=%s at %d/%d (%d,%d) after %d Select presses",
      tostring(stillFlying), tostring(flying()), F.grp(), F.mapn(), x, y, tries))
    F.check("p14_sky charm flight mash: the player is back on the ground", F.r8(S.sFlightActive) == 0, state())
    return result, at
  end)
  toHub()

  -- A World Transit departure: the hub attendant's team pick, arrival pick and confirm, and the
  -- crossing itself, all under the mash. The gate boxes the party on the way through, so the
  -- party is counted before and after and setup() refills it.
  scenario("p14_world transit departure mash", function()
    if not F.route({ { 16, 4 }, { 21, 4 }, { 21, 3 } }, "transit") then return "skip", 0 end
    F.face("Up")
    local result, at = mash("p14_transit", 3000, { A = 40, B = 20, Start = 4, Select = 4, dir = 45 })
    F.L(string.format("  p14_transit: ended at %d/%d party=%d", F.grp(), F.mapn(), F.r8(S.gPartiesCount)))
    return result, at
  end)
  toHub()

  F.finish()
end)
