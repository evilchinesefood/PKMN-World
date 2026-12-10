-- MomSavingsMoneyBox.lua -- stress pass 21, lane bagmart3, issue #1233 (the owner chose "Mom keeps the box up").
--
-- Mom's savings (New Bark Town, the only savings script in the game) opens the money box with the
-- amount picker. Like a Poke Mart or a vending machine, the box must stay up through her result line
-- showing the new amount, then close after that line. When the picker is left with B, or she refuses
-- before the picker, no box is left up.
--
-- FLAG_MOM_VISITED and FLAG_MOM_SAVINGS_OFFERED are set by script, and the wallet and the account are
-- set before each talk. Everything else is real input: Mom is talked to, her menus are walked and the
-- picker is dialled with the D-pad and A or B. The box is the BG0 window at 1,1 (10x2, base tile 8):
-- it is "up" when BG0's map shows its tiles. Its look is its own pixel buffer, and VRAM must hold the
-- same pixels. "Shows the new amount" means the box during her line has the same pixels as the box the
-- game draws fresh at the next picker, which opens on the wallet as it is then.
-- Scenarios: a deposit, a withdrawal, a deposit of the whole wallet (the box shows 0), a withdrawal
-- that fills the wallet (the box shows 999,999), B on the picker, and her four refusals.

local S = require("symbols")
local F = require("lib").new(S, "MomSavingsMoneyBox")

local CONTEXT_SHUTDOWN = 2
local HUB = 100
local MOM_HOUSE = { 76, 3, 2, 3 }   -- stand south of Mom (2,2), face Up
local FLAG_MOM_VISITED, FLAG_OFFERED = 0x6024, 0x6269
local VAR_LO, VAR_HI = 0xA0E2, 0xA0E3
local MAX_MONEY, MAX_SAVINGS = 999999, 999999
local BUF = S.gStringVar4 + 900
local VRAM = 0x06000000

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
local function regionVar(id) return F.sb3() + S.SaveBlock3.regionVars + (id - 0xA000) * 2 end
local function balance() return F.r16(regionVar(VAR_LO)) | (F.r16(regionVar(VAR_HI)) << 16) end
local function setBalance(v) F.w16(regionVar(VAR_LO), v & 0xFFFF); F.w16(regionVar(VAR_HI), v >> 16) end
local function sums() return string.format("wallet=%d account=%d", F.money(), balance()) end

local CH = {}
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
CH[0x00] = " "; CH[0xAB] = "!"; CH[0xAC] = "?"; CH[0xAD] = "."; CH[0xB4] = "'"; CH[0xB8] = ","; CH[0xAE] = "-"
CH[0xFE] = " "; CH[0xFA] = " "; CH[0xFB] = " "; CH[0xB7] = "$"; CH[0xF0] = ":"
local function shownText()
  local s = {}
  for i = 0, 299 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    s[#s + 1] = CH[c] or " "
  end
  return table.concat(s)
end

local function taskLive(fn)
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (fn & ~1) then return true end
  end
  return false
end
local function menuUp() return taskLive(S.Task_HandleScrollingMultichoiceInput) end
local function picker() return taskLive(S.Task_AmountInput) end
local function windowsUsed()
  local n = 0
  for i = 0, 31 do if F.r8(S.gWindows + i * S.Window.stride + S.Window.bg) ~= 0xFF then n = n + 1 end end
  return n
end

-- ---------------------------------------------------------------- the money box
local function bgcnt(bg) return F.r16(0x04000008 + bg * 2) end
local function mapTile(bg, x, y) return F.r16(VRAM + ((bgcnt(bg) >> 8) & 31) * 0x800 + 2 * (y * 32 + x)) & 0x3FF end
local function tileAddr(bg, tile) return VRAM + ((bgcnt(bg) >> 2) & 3) * 0x4000 + tile * 32 end

-- The box when it is up: its pixels (from its buffer) and whether VRAM holds them. nil when not up.
local function moneyBox()
  for i = 0, 31 do
    local b = S.gWindows + i * S.Window.stride
    if F.r8(b + S.Window.bg) == 0 and F.r8(b + S.Window.tilemapLeft) == 1 and F.r8(b + S.Window.tilemapTop) == 1
       and F.r8(b + S.Window.width) == 10 and F.r8(b + S.Window.height) == 2 and F.r32(b + S.Window.tileData) ~= 0 then
      local base, data = F.r16(b + S.Window.baseBlock), F.r32(b + S.Window.tileData)
      local shown = 0
      for ty = 0, 1 do for tx = 0, 9 do if mapTile(0, 1 + tx, 1 + ty) == base + ty * 10 + tx then shown = shown + 1 end end end
      if shown == 20 then
        local px, vramOk = {}, true
        for t = 0, 19 do
          for off = 0, 28, 4 do
            local want = F.r32(data + t * 32 + off)
            px[#px + 1] = string.format("%x", want)
            if F.r32(tileAddr(0, base + t) + off) ~= want then vramOk = false end
          end
        end
        return { px = table.concat(px, "."), vramOk = vramOk }
      end
    end
  end
end

-- ---------------------------------------------------------------- one talk
local function frame(keys) joypad.set(keys or {}); emu.frameadvance() end
local function idle(n) for _ = 1, n do frame() end end
local function press(k, n) for _ = 1, n or 2 do frame({ [k] = true }) end; frame() end
local function digit()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (S.Task_AmountInput & ~1) then return F.r16(a + S.Task.data + 2) end
  end
  return 0
end
local function dial(target)
  for place = 5, 0, -1 do
    for _ = 1, 8 do
      if not picker() or digit() == place then break end
      press(digit() < place and "Left" or "Right"); idle(2)
    end
    for _ = 1, (target // (10 ^ place)) % 10 do press("Up"); idle(2) end
  end
end

-- Talks to Mom. `steps` answer each list menu ("row:N") and each picker ("dial:N" then A, or "B").
-- Every message is sampled just before it is advanced: { text, box }. Each picker: { box }.
local function talk(tag, steps)
  local log = { msgs = {}, picks = {} }
  if not F.check(tag .. ": stand before Mom", warp(MOM_HOUSE)) then return log end
  local win0 = windowsUsed()
  F.face("Up")
  F.w8(S.gStringVar4, 0xFF)
  press("A")
  local step = 1
  local function sample(kind)
    local t = shownText()
    if #t > 0 then log.msgs[#log.msgs + 1] = { text = t, box = moneyBox(), kind = kind } end
  end
  for i = 1, 20000 do
    if i > 30 and hasControl() then break end
    if picker() then
      idle(20)
      log.picks[#log.picks + 1] = { box = moneyBox() }
      F.shot(tag .. "_picker" .. #log.picks)
      local act = steps[step] or "B"; step = step + 1
      local n = tonumber(act:match("^dial:(%d+)$") or "")
      if n then dial(n); press("A") else press("B") end
      idle(10)
    elseif menuUp() then
      idle(30)
      sample("menu")
      local act = steps[step]; step = step + 1
      local row = act and tonumber(act:match("^row:(%d+)$"))
      if row then for _ = 1, row do press("Down"); idle(10) end; press("A") else press("B") end
      idle(20)
    elseif i % 30 == 0 then
      sample("msg")
      press("A")
    else
      frame()
    end
  end
  idle(40)
  F.check(tag .. ": control returns", hasControl())
  F.check(tag .. ": no window left open", windowsUsed() == win0, string.format("%d -> %d", win0, windowsUsed()))
  F.check(tag .. ": no box left up", moneyBox() == nil)
  return log
end

-- The last sample of the message that contains `pattern`, and the first sample after it that is a
-- different message.
local function findMsg(log, pattern)
  local at
  for i, m in ipairs(log.msgs) do if m.text:find(pattern, 1, true) then at = i end end
  if not at then return nil, nil end
  for j = at + 1, #log.msgs do if log.msgs[j].text ~= log.msgs[at].text then return log.msgs[at], log.msgs[j] end end
  return log.msgs[at], nil
end

-- A transaction: the box at the picker, during her result line, after it, and the fresh box at the
-- reference picker (the next one opened). `named` is her line with the amount she moved: the box
-- prints the wallet through STR_VAR_1 too, so a box update must not change the amount she names.
local function transaction(tag, log, line, named, refPick)
  local pick = log.picks[1] or {}
  F.check(tag .. ": the box is up at the picker", pick.box ~= nil)
  local m, after = findMsg(log, line)
  if not F.check(tag .. ": she says \"" .. line .. "\"", m ~= nil) then return end
  F.check(tag .. ": she names the amount she moved", m.text:find(named, 1, true) ~= nil,
          "want \"" .. named .. "\", got \"" .. m.text .. "\"")
  F.check(tag .. ": the box stays up through her line", m.box ~= nil)
  if m.box then
    F.check(tag .. ": VRAM holds the box's own pixels", m.box.vramOk)
    F.check(tag .. ": the box changed from the picker's amount", pick.box == nil or m.box.px ~= pick.box.px)
    local ref = log.picks[refPick]
    if F.check(tag .. ": the reference picker opened", ref ~= nil and ref.box ~= nil) then
      F.check(tag .. ": the box shows the new amount", m.box.px == ref.box.px)
    end
  end
  F.check(tag .. ": the box closes after her line", after ~= nil and after.box == nil,
          after and after.text or "no later message")
end

local function refusal(tag, log, line)
  local m = findMsg(log, line)
  if not F.check(tag .. ": she says \"" .. line .. "\"", m ~= nil) then return end
  F.check(tag .. ": no box is up while she refuses", m.box == nil)
  F.check(tag .. ": no picker opened", #log.picks == 0, "pickers=" .. #log.picks)
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  setFlagByScript(FLAG_MOM_VISITED)
  setFlagByScript(FLAG_OFFERED)

  -- Rows: SAVINGS is 1 in her first menu; DEPOSIT 0, WITHDRAW 1, EXIT 3 in the savings menu.
  setMoney(5000); setBalance(0)
  local log = talk("deposit", { "row:1", "row:0", "dial:1200", "row:0", "B", "row:3" })
  transaction("deposit", log, "It's safe with me", "$1,200. It's safe", 2)
  F.check("deposit: the money moved", F.money() == 3800 and balance() == 1200, sums())
  local back = findMsg(log, "I'm holding $1,200")   -- her menu line after B on the second picker
  F.check("deposit: B on the picker leaves no box", log.picks[2] ~= nil and back ~= nil and back.box == nil)

  setMoney(3800); setBalance(1200)
  log = talk("withdraw", { "row:1", "row:1", "dial:200", "row:1", "B", "row:3" })
  transaction("withdraw", log, "Here you are", "Here you are, $200.", 2)
  F.check("withdraw: the money moved", F.money() == 4000 and balance() == 1000, sums())

  setMoney(777); setBalance(1000)
  log = talk("deposit_all", { "row:1", "row:0", "dial:777", "row:1", "B", "row:0", "row:3" })
  transaction("deposit_all", log, "It's safe with me", "$777. It's safe", 2)
  F.check("deposit_all: the wallet is empty", F.money() == 0 and balance() == 1777, sums())
  refusal("deposit_all (then deposit)", { msgs = log.msgs, picks = {} }, "You don't have any money")

  setMoney(MAX_MONEY - 500); setBalance(2000)
  log = talk("withdraw_to_cap", { "row:1", "row:1", "dial:500", "row:0", "B", "row:1", "row:3" })
  transaction("withdraw_to_cap", log, "Here you are", "Here you are, $500.", 2)
  F.check("withdraw_to_cap: the wallet is full", F.money() == MAX_MONEY and balance() == 1500, sums())
  refusal("withdraw_to_cap (then withdraw)", { msgs = log.msgs, picks = {} }, "Your wallet can't hold any")

  setMoney(0); setBalance(0)
  log = talk("refuse_empty", { "row:1", "row:0", "row:1", "row:3" })
  refusal("refuse_empty deposit", log, "You don't have any money")
  refusal("refuse_empty withdraw", log, "I'm not holding any money")

  setMoney(5000); setBalance(MAX_SAVINGS)
  log = talk("refuse_account_full", { "row:1", "row:0", "row:3" })
  refusal("refuse_account_full", log, "I can't keep any more")

  F.check("no crash screen", not F.reportCrash("end"))
  F.L("  frames: " .. emu.framecount())
  F.finish()
end)
