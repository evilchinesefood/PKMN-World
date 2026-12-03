-- Kurt names the types each of his BALLS favours before he makes them (PR #991).
--
-- Setup puts Azalea past the Slowpoke Well (the crafting Kurt shown) and gives five of each
-- berry. For every row of his menu the player talks to Kurt, picks the row, reads the line that
-- names the BALL and its types, and answers No: the menu comes back, the berries stay and no BALL
-- is made. The same row is then picked again and answered Yes: five berries become five BALLS.
-- A last talk asks for a BALL with no berries left: Kurt names the missing berries in the plural
-- and the menu is cancelled. Talking, the menu and both answers are real input; every line is
-- read from gStringVar4 and each prompt is screenshotted.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/KurtBallAffinityTalk.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "KurtBallAffinityTalk")

local KURT_FRONT = { 81, 2, 15, 4 }
local VAR_AZALEA_TOWN_STATE = 0xA08C
local FLAG_HIDE_KURT_1, FLAG_HIDE_KURT_2 = 0x607C, 0x607D
local POCKET_POKE_BALLS, POCKET_BERRIES = 1, 3
-- Kurt's menu rows: ball, berry, the ball's name and the types it favours (src/pokeball.c).
local ROWS = {
  { ball = 19, berry = 516, name = "Love Ball", types = "Fairy and Psychic" },
  { ball = 16, berry = 517, name = "Lure Ball", types = "Water and Dragon" },
  { ball = 18, berry = 514, name = "Friend Ball", types = "Bug and Grass" },
  { ball = 21, berry = 520, name = "Heavy Ball", types = "Rock Ground and Steel" },
  { ball = 17, berry = 515, name = "Moon Ball", types = "Dark Ghost and Poison" },
  { ball = 20, berry = 518, name = "Fast Ball", types = "Electric Fighting and Fire" },
  { ball = 15, berry = 521, name = "Level Ball", types = "Normal Flying and Ice" },
}
local CANCEL_ROW = 7
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2

local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function scriptDone() return F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN and F.r8(S.sLockFieldControls) == 0 end
local function settle()
  for _ = 1, 300 do if F.ow() and scriptDone() then return true end F.press("B", 2); F.idle(10) end
  return false
end
local function key() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride + S.BagPocket.itemsPtr) end
local function quantity(p, id)
  local ptr, n = pocketPtr(p), 0
  for s = 0, F.pocketCap(p) - 1 do
    if F.r16(ptr + s * 4) == id then n = n + ((F.r16(ptr + s * 4 + 2) ~ key()) & 0xFFFF) end
  end
  return n
end
local function text()
  local t = {}
  for i = 0, 199 do
    local b = F.r8(S.gStringVar4 + i)
    if b == 0xFF then break end
    if b >= 0xBB and b <= 0xD4 then t[#t + 1] = string.char(65 + b - 0xBB)
    elseif b >= 0xD5 and b <= 0xEE then t[#t + 1] = string.char(97 + b - 0xD5)
    elseif b == 0xB4 then t[#t + 1] = "'"
    elseif b == 0xAB then t[#t + 1] = "!"
    else t[#t + 1] = " " end
  end
  return (table.concat(t):gsub("%s+", " "))
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function runScript(b)
  for i, v in ipairs(b) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  F.idle(20)
end

local function multichoiceLive()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (S.Task_HandleMultichoiceInput & ~1) then return true end
  end
  return false
end

-- Talk to Kurt and pick `row` each time the menu opens, answering the prompt with `answers[n]`
-- ("A" yes, "B" no) on the nth visit; the menu is cancelled once the answers run out.
local function ask(tag, row, answers)
  F.face("Up"); F.press("A", 2); F.idle(20)
  local lines, last, picks, shots = {}, nil, 0, 0
  for _ = 1, 900 do
    local t = text()
    if t ~= last then
      lines[#lines + 1] = t; last = t
      if t:find("don't see", 1, true) then F.idle(16); F.shot(tag .. "_letdown") end
    end
    if multichoiceLive() then
      F.idle(10)
      picks = picks + 1
      local want = answers[picks] and row or CANCEL_ROW
      for _ = 1, 10 do
        if F.mcur() == want then break end
        F.press(F.mcur() < want and "Down" or "Up", 2); F.idle(10)
      end
      F.press("A", 2); F.idle(20)
    elseif scriptDone() then
      break
    else
      local onPrompt = t:find("Shall I make five", 1, true) ~= nil
      if onPrompt and shots < 3 * picks then
        shots = shots + 1
        F.idle(16); F.shot(string.format("%s_pick%d_page%d", tag, picks, ((shots - 1) % 3) + 1))
      end
      F.press(onPrompt and (answers[picks] or "B") or "A", 2); F.idle(14)
    end
  end
  local said = table.concat(lines, " | ")
  F.L("  " .. tag .. ": " .. said)
  settle()
  return said, picks
end

F.run(function()
  if not F.boot(100) then F.finish(); return end
  instantText()
  local b = {}
  b[#b + 1] = 0x2A; le16(b, FLAG_HIDE_KURT_2)
  b[#b + 1] = 0x29; le16(b, FLAG_HIDE_KURT_1)
  b[#b + 1] = 0x16; le16(b, VAR_AZALEA_TOWN_STATE); le16(b, 4)
  for _, r in ipairs(ROWS) do b[#b + 1] = 0x44; le16(b, r.berry); le16(b, 5) end
  b[#b + 1] = 0x02
  runScript(b)

  local warp = { 0x39, KURT_FRONT[1], KURT_FRONT[2], 0xFF }
  le16(warp, KURT_FRONT[3]); le16(warp, KURT_FRONT[4]); warp[#warp + 1] = 0x27; warp[#warp + 1] = 0x02
  runScript(warp)
  for _ = 1, 400 do F.idle(4); if F.grp() == KURT_FRONT[1] and F.mapn() == KURT_FRONT[2] and F.ow() then break end end
  settle(); instantText()
  F.check("in front of Kurt", F.grp() == 81 and F.mapn() == 2, string.format("%d.%d", F.grp(), F.mapn()))

  for row, r in ipairs(ROWS) do
    local tag = r.name:gsub(" ", "")
    F.check(r.name .. ": five berries to start", quantity(POCKET_BERRIES, r.berry) == 5)
    local said, picks = ask(tag, row - 1, { "B", "A" })
    F.check(r.name .. ": Kurt names the BALL and its types",
      said:find("The " .. r.name .. " is also good at catching these types", 1, true) ~= nil
        and said:find(" " .. r.types .. " ", 1, true) ~= nil, said)
    F.check(r.name .. ": No brought the menu back, Yes made the BALLS", picks == 2
      and said:find("get started", 1, true) ~= nil and said:find("turned out great", 1, true) ~= nil,
      "menus=" .. picks .. " " .. said)
    F.check(r.name .. ": five berries became five BALLS", quantity(POCKET_BERRIES, r.berry) == 0
      and quantity(POCKET_POKE_BALLS, r.ball) == 5,
      string.format("berries=%d balls=%d", quantity(POCKET_BERRIES, r.berry), quantity(POCKET_POKE_BALLS, r.ball)))
    F.check(r.name .. ": control returns", scriptDone() and F.ow())
  end

  -- With no berries left: No at the prompt, then Yes, then cancel.
  local said, picks = ask("empty", 0, { "B", "A" })
  F.check("no berries: Kurt says so after Yes and the menu comes back", picks == 3 and said:find("I don't see", 1, true) ~= nil
    and not said:find("get started", 1, true), "menus=" .. picks .. " " .. said)
  -- The decoder drops the digit: "I don't see 5 Pecha Berries!".
  F.check("no berries: the berry is named in the plural", said:find("I don't see Pecha Berries!", 1, true) ~= nil, said)
  F.check("no berries: no BALL appears", quantity(POCKET_POKE_BALLS, ROWS[1].ball) == 5)
  F.check("no crash", not F.reportCrash("end"))
  F.finish()
end)
