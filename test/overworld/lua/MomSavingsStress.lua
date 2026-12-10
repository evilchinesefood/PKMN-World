-- Mom's savings account in New Bark Town (src/mom_savings.c, #992), which no suite had driven.
--
-- FLAG_MOM_VISITED is set by script so Mom is in her after-the-errand state. From there everything
-- is real input: she is talked to, her offer is answered, her menus are walked, and the amount picker
-- is driven with the D-pad, A and B. Prize money comes from a real trainer battle started through
-- the debug Trainers menu (the opposing party is fainted the way EconomyStress does it), so the share
-- runs through Cmd_getmoneyreward and the battle message.
--
-- Checked: the first talk offers the account once and NO leaves saving off; DEPOSIT with an empty
-- wallet and WITHDRAW with an empty account are refused in her words; the picker starts at 0, cannot
-- pass the wallet, the balance, or the room left on the other side, and never goes below 0; A at 0
-- and B both move nothing; a deposit and a withdrawal move exactly the dialled amount; the account
-- stops at 999,999 and the wallet at 999,999; STOP SAVING and START SAVING flip the flag only on
-- YES; with saving on a won trainer battle sends a quarter home and says so, with saving off it says
-- nothing, and at the account limit only the room left is taken; a seeded mash of every key through
-- the whole conversation keeps wallet plus account constant. After every talk the field must be
-- walkable with no window or task left behind.
--
-- PW_MOM_SEED=<n> reseeds the mash, PW_MOM_ONLY=<text> runs matching scenarios.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/MomSavingsStress.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "MomSavingsStress")

local CONTEXT_SHUTDOWN = 2
local HUB = 100
local MOM_HOUSE = { 76, 3, 2, 3 }   -- stand south of Mom (2,2), face Up
local FLAG_MOM_VISITED, FLAG_OFFERED, FLAG_ON = 0x6024, 0x6269, 0x626A
local VAR_LO, VAR_HI = 0xA0E2, 0xA0E3
local MAX_MONEY, MAX_SAVINGS = 999999, 999999
local BUF = S.gStringVar4 + 900
local SEED = tonumber(os.getenv("PW_MOM_SEED") or "") or 2992
local ONLY = os.getenv("PW_MOM_ONLY")
local KEYS = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
local PKMN_SIZE, OFF_HP = S.Pokemon.size, S.Pokemon.hp
local BP_STRIDE, BP_HP = S.BattlePokemon.size, S.BattlePokemon.hp

local function wanted(tag) return not ONLY or tag:find(ONLY, 1, true) ~= nil end
local rngState = SEED
local function rnd(n)
  rngState = (rngState * 1103515245 + 12345) & 0x7FFFFFFF
  return (rngState >> 8) % n
end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function runScript(bytes)
  for i, v in ipairs(bytes) do F.w8(BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
end
local function scriptDone()
  for _ = 1, 300 do F.idle(1); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then return end end
end
local function setFlagByScript(id) runScript({ 0x29, id & 0xFF, id >> 8, 0x02 }); scriptDone() end
local function warp(at)
  local g, n, x, y = at[1], at[2], at[3], at[4]
  runScript({ 0x39, g, n, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and hasControl() then F.idle(30); return true end
  end
  return false
end

local function key32() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ key32()) end
local function johtoFlag(id) return (F.r8(F.sb3() + S.SaveBlock3.johtoFlags + ((id - 0x6000) // 8)) >> (id % 8)) & 1 == 1 end
local function regionVar(id) return F.sb3() + S.SaveBlock3.regionVars + (id - 0xA000) * 2 end
local function balance() return F.r16(regionVar(VAR_LO)) | (F.r16(regionVar(VAR_HI)) << 16) end
local function setBalance(v) F.w16(regionVar(VAR_LO), v & 0xFFFF); F.w16(regionVar(VAR_HI), v >> 16) end

local CH = {}
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
CH[0x00] = " "; CH[0xAB] = "!"; CH[0xAC] = "?"; CH[0xAD] = "."; CH[0xB4] = "'"; CH[0xB8] = ","; CH[0xAE] = "-"
CH[0xFE] = " "; CH[0xFA] = " "; CH[0xFB] = " "; CH[0xB7] = "$"; CH[0x5B] = "%"; CH[0xF0] = ":"
local function decode(addr, n)
  local s = {}
  for i = 0, n - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    s[#s + 1] = CH[c] or " "
  end
  return table.concat(s)
end
local function shownText() return decode(S.gStringVar4, 300) end

local function taskAddr(fn)
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == fn then return a end
  end
end
local function windowsUsed()
  local n = 0
  for i = 0, 31 do if F.r8(S.gWindows + i * S.Window.stride + S.Window.bg) ~= 0xFF then n = n + 1 end end
  return n
end
local function tasksUsed()
  local n = 0
  for i = 0, S.Task.count - 1 do if F.r8(S.gTasks + i * S.Task.stride + S.Task.isActive) ~= 0 then n = n + 1 end end
  return n
end

local function menuUp() return taskAddr(S.Task_HandleScrollingMultichoiceInput) ~= nil end
local function yesNoUp() return taskAddr(S.Task_HandleYesNoInput) ~= nil or taskAddr(S.Task_CallYesOrNoCallback) ~= nil end
local function picker() return taskAddr(S.Task_AmountInput) end
local function amount() return F.r32(S.sAmount) end
local function maxAmount() return F.r32(S.sMaxAmount) end
local function digit() return F.r16(picker() + S.Task.data + 2) end

local function frame(keys) joypad.set(keys or {}); emu.frameadvance() end
local function idle(n) for _ = 1, n do frame() end end
local function press(k, n) for _ = 1, n or 2 do frame({ [k] = true }) end; frame() end

-- Dial `target` on the amount picker one place at a time, the way a player would.
local function dial(target)
  for place = 5, 0, -1 do
    for _ = 1, 8 do
      if not picker() or digit() == place then break end
      press(digit() < place and "Left" or "Right"); idle(2)
    end
    local unit = 10 ^ place
    local want = (target // unit) % 10
    for _ = 1, want do press("Up"); idle(2) end
  end
  return amount()
end

-- One talk with Mom. `steps` are consumed one per prompt: "row:N" on a list menu, "yes"/"no" on a
-- Yes/No, and on the amount picker "dial:<n>:A", "dial:<n>:B", "keys:Up,Down,..." or "probe".
-- With no step left, B is pressed. Returns what was said and what the picker reported.
local session
local function talk(tag, steps, opts)
  opts = opts or {}
  session = { said = {}, pick = {}, shots = 0 }
  if not F.check(tag .. ": stand before Mom", warp(MOM_HOUSE)) then return session end
  local base = { win = windowsUsed(), task = tasksUsed() }
  local total0 = F.money() + balance()
  F.face("Up")
  F.w8(S.gStringVar4, 0xFF)
  press("A")
  local last, step, crashed = nil, 1, false
  for i = 1, 30000 do
    local s = shownText()
    if s ~= last then last = s; if #s > 0 then session.said[#session.said + 1] = s; F.L("  " .. tag .. ": " .. s) end end
    if i > 30 and hasControl() then break end
    if F.crashScreen() then crashed = true; break end
    if opts.mash and F.money() + balance() ~= total0 then session.totalMoved = F.money() + balance() end
    if opts.mash and opts.mash > 0 then
      opts.mash = opts.mash - 1
      local k = KEYS[rnd(#KEYS) + 1]
      for _ = 1, 1 + rnd(3) do frame({ [k] = true }) end
      if rnd(3) == 0 then frame() end
    elseif picker() then
      idle(20)
      local act = steps[step] or "keys:B"; step = step + 1
      local rec = { max = maxAmount(), start = amount(), startDigit = digit() }
      session.pick[#session.pick + 1] = rec
      if opts.shots then F.shot(tag .. "_picker" .. #session.pick) end
      if act == "probe" then
        -- Up past the limit, Down past zero, on every place.
        rec.neverOver, rec.neverUnder = true, true
        for _ = 1, 6 do press("Left"); idle(2) end
        rec.leftmost = digit()
        for _ = 1, 12 do press("Up"); idle(2); if amount() > rec.max then rec.neverOver = false end end
        rec.top = amount()
        for place = 5, 0, -1 do
          for _ = 1, 11 do press("Down"); idle(2); if amount() > rec.max then rec.neverUnder = false end end
          press("Right"); idle(2)
        end
        rec.bottom = amount()
        rec.rightmost = digit()
        for _ = 1, 3 do press("Right"); idle(2) end
        rec.rightStays = digit() == 0
        press("A"); idle(10)             -- A at 0 moves nothing
      else
        local kind, arg, fin = act:match("^(%a+):([^:]*):?(%a*)$")
        if kind == "dial" then
          rec.dialled = dial(tonumber(arg))
          if opts.shots then F.shot(tag .. "_dialled" .. #session.pick) end
          press(fin ~= "" and fin or "A")
        else
          for k in arg:gmatch("[^,]+") do press(k); idle(3) end
        end
        idle(10)
      end
    elseif menuUp() then
      idle(30)
      if opts.shots and session.shots < 3 then session.shots = session.shots + 1; F.shot(tag .. "_menu" .. session.shots) end
      local act = steps[step]; step = step + 1
      local row = act and tonumber(act:match("^row:(%d+)$"))
      if row then for _ = 1, row do press("Down"); idle(10) end; press("A") else press("B") end
      idle(20)
    elseif yesNoUp() then
      idle(20)
      local act = steps[step]; step = step + 1
      press(act == "yes" and "A" or "B"); idle(20)
    elseif i % 20 == 0 then
      press("A")
    else
      frame()
    end
  end
  idle(40)
  F.shot(tag .. "_end")
  if crashed then F.check(tag .. ": no crash screen", false, tostring(F.crashScreen())); return session end
  F.check(tag .. ": control returns", hasControl(), "")
  F.check(tag .. ": the field is walkable", F.step("Down"), "")
  F.check(tag .. ": no window left open", windowsUsed() == base.win, string.format("%d -> %d", base.win, windowsUsed()))
  F.check(tag .. ": no task left behind", tasksUsed() == base.task, string.format("%d -> %d", base.task, tasksUsed()))
  return session
end
local function saidAny(pattern)
  for _, s in ipairs(session.said) do if s:lower():find(pattern:lower(), 1, true) then return true end end
  return false
end
local function allSaid() return table.concat(session.said, " | ") end
local function sums() return string.format("wallet=%d account=%d", F.money(), balance()) end

-- ---- battles (the EconomyStress recipe) --------------------------------------------------------
local function tapDown(n) for _ = 1, n do F.press("Down", 3); F.idle(16) end end
local function pump(pred, frames)
  for _ = 1, frames do if pred() then return true end; F.idle(1) end
  return pred()
end
local function setParty()
  F.dbg(); F.idle(60)
  tapDown(2); F.press("A", 3); F.idle(60)
  tapDown(9); F.press("A", 3); F.idle(180)
  for _ = 1, 16 do F.press("B", 3); F.idle(20) end
  return F.r8(S.gPartiesCount)
end
local function healParty()
  for i = 0, 5 do
    local b = S.gParties + i * PKMN_SIZE
    F.w16(b + OFF_HP, F.r16(b + S.Pokemon.maxHP))
  end
end
local function battleText() return decode(S.gDisplayedStringBattle, 400) end
-- Start debug trainer 1, faint its party, and A through to the field. Returns the prize the game
-- buffered, the share it buffered, and every battle line shown.
local function wonTrainerBattle(tag)
  F.dbg(); F.idle(60)
  tapDown(6); F.press("A", 3); F.idle(60)
  tapDown(1); F.press("A", 3); F.idle(40)
  F.press("Up", 3); F.idle(20); F.press("A", 3); F.idle(60)
  tapDown(5); F.press("A", 3); F.idle(30)
  if not pump(function() return not F.ow() end, 2400) then return nil end
  pump(function() return F.battlers() > 0 end, 600)
  F.idle(240)
  for i = 0, 5 do F.w16(S.gParties + 6 * PKMN_SIZE + i * PKMN_SIZE + OFF_HP, 0) end
  F.w16(S.gBattleMons + BP_STRIDE + BP_HP, 0)
  local lines, last, left = {}, nil, false
  for f = 1, 8000 do
    local t = battleText()
    if t ~= last then last = t; lines[#lines + 1] = t; F.L("  " .. tag .. " battle: " .. t) end
    if t:find("sent home") and not lines.shot then lines.shot = true; F.idle(40); F.shot(tag .. "_sent_home") end
    if f % 20 == 0 then F.press(left and F.ow() and "B" or "A", 2) else F.idle(1) end
    if not F.ow() then left = true end
    if left and F.ow() and f % 10 == 0 and hasControl() then F.idle(30); if hasControl() then break end end
  end
  return F.r32(S.gBattleTextBuff1 + 4), F.r32(S.gBattleTextBuff2 + 4), table.concat(lines, " | ")
end

-- ---- scenarios ---------------------------------------------------------------------------------
F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  F.L("seed " .. SEED)
  setFlagByScript(FLAG_MOM_VISITED)
  F.check("setup: the account starts empty and unoffered", balance() == 0 and not johtoFlag(FLAG_OFFERED) and not johtoFlag(FLAG_ON), sums())

  if wanted("offer") then
    setMoney(3000)
    talk("offer_no", { "no", "row:2" }, { shots = true })
    F.check("offer_no: Mom offers the account at 25%", saidAny("put aside 25% of the prize"), allSaid())
    F.check("offer_no: NO leaves saving off but marks the offer made", johtoFlag(FLAG_OFFERED) and not johtoFlag(FLAG_ON), "")
    F.check("offer_no: she accepts the answer", saidAny("Just ask if you change your mind"), allSaid())
    F.check("offer_no: nothing moves", F.money() == 3000 and balance() == 0, sums())

    talk("offer_once", { "row:2" })
    F.check("offer_once: the offer is not repeated", not saidAny("shall I look after") and saidAny("What do you need"), allSaid())
  end

  if wanted("empty") then
    setMoney(0); setBalance(0)
    talk("empty", { "row:1", "row:0", "row:1", "row:3" }, { shots = true })
    F.check("empty: she reports the balance", saidAny("I'm holding $0 for you"), allSaid())
    F.check("empty: DEPOSIT with no money is refused", saidAny("You don't have any money"), allSaid())
    F.check("empty: WITHDRAW with nothing held is refused", saidAny("I'm not holding any money"), allSaid())
    F.check("empty: no picker opened", #session.pick == 0, "pickers=" .. #session.pick)
    F.check("empty: EXIT says goodbye", saidAny("Take care, honey"), allSaid())
  end

  if wanted("picker") then
    setMoney(1234); setBalance(0)
    talk("picker", { "row:1", "row:0", "probe", "row:0", "keys:Up,B", "row:0", "dial:1234:B", "row:0", "dial:1034:A", "row:3" }, { shots = true })
    local p1, p3, p4 = session.pick[1] or {}, session.pick[3] or {}, session.pick[4] or {}
    F.L(string.format("  picker: max=%s start=%s startDigit=%s leftmost=%s top=%s bottom=%s", tostring(p1.max), tostring(p1.start),
      tostring(p1.startDigit), tostring(p1.leftmost), tostring(p1.top), tostring(p1.bottom)))
    F.check("picker: opens at 0 on the wallet's top place", p1.start == 0 and p1.max == 1234 and p1.startDigit == 3, "")
    F.check("picker: Up stops at the wallet", p1.neverOver and p1.top == 1234, "top=" .. tostring(p1.top))
    F.check("picker: Down stops at 0", p1.neverUnder and p1.bottom == 0, "bottom=" .. tostring(p1.bottom))
    F.check("picker: the cursor stops at both ends", p1.leftmost == 5 and p1.rightmost == 0 and p1.rightStays, "")
    F.check("picker: A at 0, B, and B on a dialled amount move nothing", p3.dialled == 1234 and p4.start == 0, "dialled=" .. tostring(p3.dialled))
    F.check("picker: the dialled deposit moves exactly", p4.dialled == 1034 and F.money() == 200 and balance() == 1034, sums())
    F.check("picker: she names the amount", saidAny("$1,034. It's safe with me") and saidAny("I'm holding $1,034 for you"), allSaid())
  end

  if wanted("withdraw") then
    setMoney(200); setBalance(1034)
    talk("withdraw", { "row:1", "row:1", "probe", "row:1", "dial:34:A", "row:3" }, { shots = true })
    local p1, p2 = session.pick[1] or {}, session.pick[2] or {}
    F.check("withdraw: Up stops at the balance", p1.max == 1034 and p1.neverOver and p1.top == 1034, "top=" .. tostring(p1.top))
    F.check("withdraw: the dialled withdrawal moves exactly", p2.dialled == 34 and F.money() == 234 and balance() == 1000, sums())
    F.check("withdraw: she names the amount", saidAny("Here you are, $34"), allSaid())
  end

  if wanted("limits") then
    setMoney(MAX_MONEY); setBalance(500)
    talk("wallet_full", { "row:1", "row:1", "row:3" })
    F.check("wallet_full: a withdrawal into a full wallet is refused", saidAny("Your wallet can't hold any") and #session.pick == 0, allSaid())
    F.check("wallet_full: nothing moves", F.money() == MAX_MONEY and balance() == 500, sums())

    setMoney(5000); setBalance(MAX_SAVINGS)
    talk("account_full", { "row:1", "row:0", "row:3" })
    F.check("account_full: a deposit into a full account is refused", saidAny("I can't keep any more") and #session.pick == 0, allSaid())
    F.check("account_full: she shows six digits", saidAny("I'm holding $999,999 for you"), allSaid())

    setMoney(5000); setBalance(MAX_SAVINGS - 7)
    talk("account_room_7", { "row:1", "row:0", "probe", "row:0", "keys:Up,Up,Up,Up,Up,Up,Up,Up,Up,A", "row:3" }, { shots = true })
    local p1 = session.pick[1] or {}
    F.check("account_room_7: the picker stops at the room left", p1.max == 7 and p1.top == 7 and p1.startDigit == 0, "max=" .. tostring(p1.max))
    F.check("account_room_7: the account fills exactly", balance() == MAX_SAVINGS and F.money() == 4993, sums())

    setMoney(MAX_MONEY - 3); setBalance(MAX_SAVINGS)
    talk("wallet_room_3", { "row:1", "row:1", "keys:Left,Left,Left,Left,Left,Up,Up,A", "row:3" }, { shots = true })
    local p = session.pick[1] or {}
    F.check("wallet_room_3: the picker stops at the room left", p.max == 3, "max=" .. tostring(p.max))
    F.check("wallet_room_3: the wallet fills exactly", F.money() == MAX_MONEY and balance() == MAX_SAVINGS - 3, sums())
  end

  if wanted("toggle") then
    setMoney(100); setBalance(100)
    local on0 = johtoFlag(FLAG_ON)
    talk("toggle_no", { "row:1", "row:2", "no", "row:3" }, { shots = true })
    F.check("toggle_no: NO keeps the arrangement", johtoFlag(FLAG_ON) == on0, "")
    talk("toggle_yes", { "row:1", "row:2", "yes", "row:3" })
    F.check("toggle_yes: YES flips the arrangement", johtoFlag(FLAG_ON) ~= on0, "")
    F.check("toggle_yes: she confirms it", saidAny(on0 and "all yours from now on" or "comes home to me from now on"), allSaid())
    talk("toggle_back", { "row:1", "row:2", "yes", "row:3" })
    F.check("toggle_back: YES flips it back", johtoFlag(FLAG_ON) == on0, "")
    F.check("toggle: the balance is untouched", F.money() == 100 and balance() == 100, sums())
  end

  if wanted("battle") then
    F.check("battle: debug Set Party gave a party", setParty() > 0, "")
    local function ensure(on)
      if johtoFlag(FLAG_ON) ~= on then talk(on and "saving_on" or "saving_off", { "row:1", "row:2", "yes", "row:3" }) end
      return johtoFlag(FLAG_ON) == on
    end
    for _, c in ipairs({
      { "battle_on", true, 1000, 0 },
      { "battle_off", false, 1000, 400 },
      { "battle_on_wallet_cap", true, MAX_MONEY, 0 },
      { "battle_on_account_room_5", true, 0, MAX_SAVINGS - 5 },
      { "battle_on_account_full", true, 0, MAX_SAVINGS },
    }) do
      local tag, on, wallet, acct = c[1], c[2], c[3], c[4]
      if F.check(tag .. ": the arrangement is " .. (on and "on" or "off"), ensure(on), "") then
        F.warpTo(1, 0, 0, 0, 0, 0, 0, 0, 0, HUB, 0, tag); healParty()
        setMoney(wallet); setBalance(acct)
        local prize, sent, lines = wonTrainerBattle(tag)
        if F.check(tag .. ": the battle ran", prize ~= nil, "") then
          local share = on and math.min(prize * 25 // 100, MAX_SAVINGS - acct) or 0
          F.L(string.format("  %s: prize=%d share=%d buffered=%d %s", tag, prize, share, sent, sums()))
          F.check(tag .. ": battle won with a prize", F.outcome() == 1 and prize > 0, "outcome=" .. F.outcome())
          F.check(tag .. ": the account gains the share", balance() == acct + share, sums())
          F.check(tag .. ": the wallet gains the rest", F.money() == math.min(MAX_MONEY, wallet + prize - share), sums())
          F.check(tag .. ": the message matches", (share > 0) == (lines:find("sent home to MOM") ~= nil)
            and (share == 0 or lines:find("$" .. share .. " of it was sent home", 1, true) ~= nil), lines)
        end
      end
    end
  end

  if wanted("mash") then
    for r = 1, 4 do
      local tag = "mash" .. r
      setMoney(({ 0, 54321, MAX_MONEY, 777 })[r]); setBalance(({ 60000, 0, 999, MAX_SAVINGS - 50 })[r])
      local total = F.money() + balance()
      F.L(string.format("  %s: %s rng %d", tag, sums(), rngState))
      talk(tag, {}, { mash = 2500 })
      F.check(tag .. ": wallet plus account is unchanged", F.money() + balance() == total and not session.totalMoved,
        sums() .. " want total " .. total)
      F.check(tag .. ": both stay inside their limits", F.money() <= MAX_MONEY and balance() <= MAX_SAVINGS, sums())
    end
  end

  F.finish()
end)
