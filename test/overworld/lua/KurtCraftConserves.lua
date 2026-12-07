-- Kurt's BALL making must conserve berries and BALLS however the player plays it.
--
-- Stress pass 20, lane `kurtvend`. Setup puts Azalea past the Slowpoke Well (the crafting Kurt
-- shown) through an EWRAM script and warps beside each scene; everything under test is real input.
--
--   tree   Route 29's Cheri tree picked by talking to it, then the Cheris taken to Kurt for
--          FRIEND BALLS: every berry the tree gave arrives, and Kurt takes exactly five.
--   bulk   Twelve Rawst Berries for LURE BALLS: seven stay, five BALLS appear.
--   stack  A full POKé BALLS pocket whose FRIEND BALL stack is 997: Kurt refuses before he starts
--          and keeps the berries; at 994 he fills the stack to 999.
--   mash   Seeded mashes of every button while Kurt's script runs, with ten of each of his
--          berries: for every recipe the berries spent equal the BALLS gained, in fives, and no
--          other item, the money or the party changes.
--   reset  Saved with five Aspear Berries: a soft reset while Kurt hammers, and another while the
--          "obtained" box is up, both Continue to the saved bag; a save after the craft keeps it.
--   gsball The GS Ball handed to Kurt, a soft reset after he takes it (the ball back, state 4),
--          then his check mashed through, out of his door and the Azalea scene mashed through:
--          the ball back once, state 9, and his "check ILEX FOREST" line before his menu.
--
-- `PW_KC_ONLY=<text>` runs matching phases, `PW_KC_SEEDS=<n>` sets the mash count.
-- Run: test/overworld/mgba-run.sh test/overworld/lua/KurtCraftConserves.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "KurtCraftConserves")

local ONLY = os.getenv("PW_KC_ONLY")
local SEEDS = tonumber(os.getenv("PW_KC_SEEDS") or "") or 4

local KURT_FRONT = { 81, 2, 15, 4 }
local ROUTE29_TREE_FRONT = { 75, 2, 15, 12 }
local VAR_AZALEA_TOWN_STATE = 0xA08C
local FLAG_HIDE_KURT_1, FLAG_HIDE_KURT_2, FLAG_HIDE_AZALEA_TOWN_SILVER = 0x607C, 0x607D, 0x6071
local POCKET_ITEMS, POCKET_POKE_BALLS, POCKET_BERRIES = 0, 1, 3
local USM_ICO_SAVE = 7
-- Kurt's menu rows (data/maps/AzaleaTown_KurtsHouse/scripts.inc).
local ROWS = {
  { ball = 19, berry = 516, name = "Love Ball" },
  { ball = 16, berry = 517, name = "Lure Ball" },
  { ball = 18, berry = 514, name = "Friend Ball" },
  { ball = 21, berry = 520, name = "Heavy Ball" },
  { ball = 17, berry = 515, name = "Moon Ball" },
  { ball = 20, berry = 518, name = "Fast Ball" },
  { ball = 15, berry = 521, name = "Level Ball" },
}
local CANCEL_ROW = 7
local OTHER_BALLS = { 2, 3, 6, 7, 8, 9, 10, 11, 12, 13, 14, 5, 22, 23, 24 }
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
local function pocketSig(p)
  local ptr, t = pocketPtr(p), {}
  for s = 0, F.pocketCap(p) - 1 do
    local id = F.r16(ptr + s * 4)
    if id ~= 0 then t[#t + 1] = id .. "x" .. ((F.r16(ptr + s * 4 + 2) ~ key()) & 0xFFFF) end
  end
  return table.concat(t, ",")
end
local function setSlot(p, s, id, q)
  local ptr = pocketPtr(p)
  F.w16(ptr + s * 4, id); F.w16(ptr + s * 4 + 2, (id == 0 and 0 or (q ~ key())) & 0xFFFF)
end
local function clearPocket(p) for s = 0, F.pocketCap(p) - 1 do setSlot(p, s, 0, 0) end end
local function partySig()
  local t = {}
  local base = F.sb1() + S.SaveBlock1.playerParty
  for i = 0, 5 do t[#t + 1] = string.format("%08X", F.r32(base + i * S.Pokemon.size)) end
  return table.concat(t, ",")
end

local function text()
  local t = {}
  for i = 0, 199 do
    local b = F.r8(S.gStringVar4 + i)
    if b == 0xFF then break end
    if b >= 0xBB and b <= 0xD4 then t[#t + 1] = string.char(65 + b - 0xBB)
    elseif b >= 0xD5 and b <= 0xEE then t[#t + 1] = string.char(97 + b - 0xD5)
    elseif b >= 0xA1 and b <= 0xAA then t[#t + 1] = string.char(48 + b - 0xA1)
    elseif b == 0xB4 then t[#t + 1] = "'"
    elseif b == 0xAB then t[#t + 1] = "!"
    elseif b == 0xAC then t[#t + 1] = "?"
    elseif b == 0xAD then t[#t + 1] = "."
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
local function addItems(list)
  local b = {}
  for _, it in ipairs(list) do b[#b + 1] = 0x44; le16(b, it[1]); le16(b, it[2]) end
  b[#b + 1] = 0x02
  runScript(b); settle()
end
local function warp(w)
  local b = { 0x39, w[1], w[2], 0xFF }
  le16(b, w[3]); le16(b, w[4]); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 400 do F.idle(4); if F.grp() == w[1] and F.mapn() == w[2] and F.ow() then break end end
  settle(); instantText()
  local x, y = F.pos()
  return F.grp() == w[1] and F.mapn() == w[2] and x == w[3] and y == w[4]
end

local function multichoiceLive()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (S.Task_HandleMultichoiceInput & ~1) then return true end
  end
  return false
end

-- Talk to Kurt, pick `row` on the first menu and answer its prompt Yes, cancel any later menu.
-- `onLine(text)` may return "stop" to leave the loop at once (for the soft resets).
local function craft(tag, row, onLine)
  F.face("Up"); F.press("A", 2); F.idle(20)
  local lines, last, picks = {}, nil, 0
  for _ = 1, 900 do
    local t = text()
    if t ~= last then
      lines[#lines + 1] = t; last = t
      if onLine and onLine(t) == "stop" then return table.concat(lines, " | "), "stopped" end
    end
    if multichoiceLive() then
      F.idle(10)
      picks = picks + 1
      local want = picks == 1 and row or CANCEL_ROW
      for _ = 1, 10 do
        if F.mcur() == want then break end
        F.press(F.mcur() < want and "Down" or "Up", 2); F.idle(10)
      end
      F.press("A", 2); F.idle(20)
    elseif scriptDone() then
      break
    else
      F.press("A", 2); F.idle(14)
    end
  end
  local said = table.concat(lines, " | ")
  F.L("  " .. tag .. ": " .. said)
  settle()
  return said, picks
end

local function phase(name, body)
  if ONLY and not name:find(ONLY, 1, true) then return end
  F.L("== " .. name .. " ==")
  local ok, err = pcall(body)
  if not ok then F.check(name .. ": ran without a Lua error", false, tostring(err)) end
  F.check(name .. ": no crash", not F.reportCrash(name))
end

local function driveSave()
  local SENTINEL = 0xBEEF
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
  F.idle(60)
  local booted = F.boot(nil, true)
  if booted then settle(); instantText() end
  return booted
end

F.run(function()
  if not F.boot(100) then F.finish(); return end
  instantText()
  local b = {}
  b[#b + 1] = 0x2A; le16(b, FLAG_HIDE_KURT_2)
  b[#b + 1] = 0x29; le16(b, FLAG_HIDE_KURT_1)
  b[#b + 1] = 0x29; le16(b, FLAG_HIDE_AZALEA_TOWN_SILVER)
  b[#b + 1] = 0x16; le16(b, VAR_AZALEA_TOWN_STATE); le16(b, 4)
  b[#b + 1] = 0x02
  runScript(b); settle()

  phase("tree", function()
    clearPocket(POCKET_BERRIES)
    addItems({ { 514, 3 } })
    if not F.check("tree: beside Route 29's Cheri tree", warp(ROUTE29_TREE_FRONT)) then return end
    local before = quantity(POCKET_BERRIES, 514)
    F.face("Up"); F.press("A", 2); F.idle(20)
    local lines, last = {}, nil
    for _ = 1, 400 do
      local t = text()
      if t ~= last then lines[#lines + 1] = t; last = t end
      if scriptDone() then break end
      F.press("A", 2); F.idle(14)
    end
    settle()
    local picked = quantity(POCKET_BERRIES, 514) - before
    F.L("  tree: " .. table.concat(lines, " | "))
    F.check("tree: talking to the tree picked its Cheri Berries", picked >= 2, "picked " .. picked)
    if not F.check("tree: in front of Kurt", warp(KURT_FRONT)) then return end
    local total, friends = quantity(POCKET_BERRIES, 514), quantity(POCKET_POKE_BALLS, 18)
    local said = craft("tree", 2)
    F.shot("tree_after")
    F.check("tree: Kurt took exactly five Cheri Berries", quantity(POCKET_BERRIES, 514) == total - 5,
      total .. " -> " .. quantity(POCKET_BERRIES, 514))
    F.check("tree: five FRIEND BALLS arrived", quantity(POCKET_POKE_BALLS, 18) == friends + 5)
    F.check("tree: Kurt finished and handed them over", said:find("turned out great", 1, true) ~= nil, said)
  end)

  phase("bulk", function()
    if not F.check("bulk: in front of Kurt", warp(KURT_FRONT) or (F.grp() == 81 and F.mapn() == 2)) then return end
    clearPocket(POCKET_BERRIES); clearPocket(POCKET_POKE_BALLS)
    addItems({ { 517, 12 } })
    local said = craft("bulk", 1)
    F.check("bulk: seven Rawst Berries stay", quantity(POCKET_BERRIES, 517) == 7, quantity(POCKET_BERRIES, 517))
    F.check("bulk: five LURE BALLS", quantity(POCKET_POKE_BALLS, 16) == 5, quantity(POCKET_POKE_BALLS, 16))
    F.check("bulk: the craft completed", said:find("turned out great", 1, true) ~= nil, said)
  end)

  phase("stack", function()
    clearPocket(POCKET_BERRIES); clearPocket(POCKET_POKE_BALLS)
    addItems({ { 514, 10 } })
    local cap = F.pocketCap(POCKET_POKE_BALLS)
    if not F.check("stack: the POKé BALLS pocket has 16 slots", cap == #OTHER_BALLS + 1, cap) then return end
    for s, id in ipairs(OTHER_BALLS) do setSlot(POCKET_POKE_BALLS, s - 1, id, 3) end
    setSlot(POCKET_POKE_BALLS, cap - 1, 18, 997)
    local said = craft("stack997", 2)
    F.check("stack 997: Kurt says there is no room before he starts",
      said:find("no room for those BALLS", 1, true) ~= nil and not said:find("get started", 1, true), said)
    F.check("stack 997: berries and BALLS unchanged", quantity(POCKET_BERRIES, 514) == 10
      and quantity(POCKET_POKE_BALLS, 18) == 997)
    setSlot(POCKET_POKE_BALLS, cap - 1, 18, 994)
    said = craft("stack994", 2)
    F.check("stack 994: Kurt fills the stack to 999", quantity(POCKET_POKE_BALLS, 18) == 999
      and quantity(POCKET_BERRIES, 514) == 5, quantity(POCKET_POKE_BALLS, 18) .. " " .. said)
  end)

  phase("mash", function()
    local seed0 = 0x5EED20
    local buttons = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
    for n = 1, SEEDS do
      if not warp(KURT_FRONT) then
        warp({ 80, 0, 19, 12 }); warp(KURT_FRONT)
      end
      clearPocket(POCKET_BERRIES); clearPocket(POCKET_POKE_BALLS)
      local list = {}
      for _, r in ipairs(ROWS) do list[#list + 1] = { r.berry, 10 } end
      addItems(list)
      local items, money, party = pocketSig(POCKET_ITEMS), F.money(), partySig()
      local seed = seed0 + n * 7919
      local rng = seed
      local function rand(m) rng = (rng * 1103515245 + 12345) % 2147483648; return (rng >> 8) % m end
      F.face("Up"); F.press("A", 2)
      local talks, frames = 0, 0
      while frames < 2400 do
        if scriptDone() and F.ow() then
          -- Field free: face Kurt and talk again so the mash keeps landing inside his script.
          talks = talks + 1
          if talks > 6 then break end
          F.face("Up"); F.press("A", 2); frames = frames + 4
        else
          local btn = buttons[rand(#buttons) + 1]
          local hold = 1 + rand(4)
          joypad.set({ [btn] = true })
          for _ = 1, hold do emu.frameadvance() end
          joypad.set({})
          local gap = rand(6)
          for _ = 1, gap do emu.frameadvance() end
          frames = frames + hold + gap
        end
      end
      local ok = settle()
      local tag = string.format("mash seed %X", seed)
      F.check(tag .. ": control returns", ok)
      local spent, detail = true, {}
      for _, r in ipairs(ROWS) do
        local used = 10 - quantity(POCKET_BERRIES, r.berry)
        local got = quantity(POCKET_POKE_BALLS, r.ball)
        detail[#detail + 1] = string.format("%s %d/%d", r.name, used, got)
        if used ~= got or used % 5 ~= 0 then spent = false end
      end
      F.L("  " .. tag .. ": talks=" .. talks .. " " .. table.concat(detail, ", "))
      F.check(tag .. ": berries spent equal BALLS gained, in fives", spent, table.concat(detail, ", "))
      F.check(tag .. ": no other BALL appeared", (function()
        local allowed = {}
        for _, r in ipairs(ROWS) do allowed[r.ball] = true end
        local ptr = pocketPtr(POCKET_POKE_BALLS)
        for s = 0, F.pocketCap(POCKET_POKE_BALLS) - 1 do
          local id = F.r16(ptr + s * 4)
          if id ~= 0 and not allowed[id] then return false end
        end
        return true
      end)(), pocketSig(POCKET_POKE_BALLS))
      F.check(tag .. ": items, money and party unchanged", pocketSig(POCKET_ITEMS) == items and F.money() == money
        and partySig() == party)
      if n == 1 then F.shot("mash_end") end
    end
  end)

  phase("reset", function()
    if not warp(KURT_FRONT) then warp({ 80, 0, 19, 12 }); warp(KURT_FRONT) end
    clearPocket(POCKET_BERRIES); clearPocket(POCKET_POKE_BALLS)
    addItems({ { 518, 5 } })
    local saved = driveSave()
    if not F.check("reset: saved with five Aspear Berries", saved == "done", saved) then return end
    settle(); F.face("Up")

    local hammering = false
    local _, how = craft("reset_hammer", 5, function(t)
      if t:find("get started", 1, true) then
        -- Close the box; Kurt hammers while the script waits on his movement.
        F.idle(6); F.press("A", 2); F.idle(24)
        hammering = F.r8(S.sGlobalScriptContextStatus) == CONTEXT_RUNNING and quantity(POCKET_BERRIES, 518) == 5
        F.shot("reset_hammering")
        return "stop"
      end
    end)
    F.check("reset: reached Kurt's hammering", how == "stopped" and hammering)
    if not F.check("reset: soft reset mid-craft continues", softReset()) then return end
    F.check("reset: after the mid-craft reset the berries are as saved", quantity(POCKET_BERRIES, 518) == 5
      and quantity(POCKET_POKE_BALLS, 20) == 0, pocketSig(POCKET_BERRIES) .. " / " .. pocketSig(POCKET_POKE_BALLS))
    F.check("reset: back in front of Kurt", F.grp() == 81 and F.mapn() == 2)

    F.face("Up")
    _, how = craft("reset_obtained", 5, function(t)
      if t:find("Fast Ball", 1, true) and (t:find("put", 1, true) or t:find("btain", 1, true)) then
        F.idle(10)
        F.check("reset: the BALLS were in the bag at the obtained box", quantity(POCKET_POKE_BALLS, 20) == 5)
        F.shot("reset_obtained")
        return "stop"
      end
    end)
    F.check("reset: reached the obtained box", how == "stopped")
    if not F.check("reset: soft reset at the obtained box continues", softReset()) then return end
    F.check("reset: the unsaved craft is gone", quantity(POCKET_BERRIES, 518) == 5
      and quantity(POCKET_POKE_BALLS, 20) == 0, pocketSig(POCKET_BERRIES) .. " / " .. pocketSig(POCKET_POKE_BALLS))

    F.face("Up")
    craft("reset_full", 5)
    F.check("reset: the craft completes", quantity(POCKET_BERRIES, 518) == 0 and quantity(POCKET_POKE_BALLS, 20) == 5)
    saved = driveSave()
    F.check("reset: saved after the craft", saved == "done", saved)
    if not F.check("reset: soft reset after the save continues", softReset()) then return end
    F.check("reset: the saved craft stays", quantity(POCKET_BERRIES, 518) == 0 and quantity(POCKET_POKE_BALLS, 20) == 5,
      pocketSig(POCKET_BERRIES) .. " / " .. pocketSig(POCKET_POKE_BALLS))
    F.check("reset: the field is walkable", F.step("Down"))
  end)

  phase("gsball", function()
    local ITEM_GS_BALL = 881
    local function state() return F.r16(F.sb3() + S.SaveBlock3.regionVars + 2 * (VAR_AZALEA_TOWN_STATE - 0xA000)) end
    local function mashScript(seed, budget)
      local rng = seed
      local function rand(m) rng = (rng * 1103515245 + 12345) % 2147483648; return (rng >> 8) % m end
      local buttons = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
      for _ = 1, budget do
        if scriptDone() and F.ow() then return true end
        joypad.set({ [buttons[rand(#buttons) + 1]] = true }); emu.frameadvance(); emu.frameadvance()
        joypad.set({}); for _ = 1, rand(5) do emu.frameadvance() end
      end
      return scriptDone() and F.ow()
    end
    if not warp(KURT_FRONT) then warp({ 80, 0, 19, 12 }); warp(KURT_FRONT) end
    addItems({ { ITEM_GS_BALL, 1 } })
    F.check("gsball: holding the GS Ball at state 4", F.itemCount(ITEM_GS_BALL) == 1 and state() == 4, "state " .. state())
    local saved = driveSave()
    if not F.check("gsball: saved with the GS Ball", saved == "done", saved) then return end
    settle(); F.face("Up")
    -- Talk, then soft reset as soon as Kurt has taken the ball.
    F.press("A", 2)
    local took = false
    for _ = 1, 900 do
      if F.itemCount(ITEM_GS_BALL) == 0 then took = true; break end
      F.press("A", 2); F.idle(8)
    end
    F.idle(30); F.shot("gsball_taken")
    F.check("gsball: Kurt took the ball", took)
    if not F.check("gsball: soft reset while Kurt checks the ball continues", softReset()) then return end
    F.check("gsball: the saved GS Ball is back and the state is 4", F.itemCount(ITEM_GS_BALL) == 1 and state() == 4,
      "state " .. state())

    F.face("Up"); F.press("A", 2)
    F.check("gsball: a mash through Kurt's check returns control", mashScript(0x65BA11, 6000))
    settle()
    F.check("gsball: the ball is gone and the state is 8", F.itemCount(ITEM_GS_BALL) == 0 and state() == 8, "state " .. state())
    if not F.check("gsball: walked to the door", F.route({ { 15, 7 }, { 4, 7 }, { 4, 8 } }, "gsdoor")) then return end
    joypad.set({ Down = true }); for _ = 1, 8 do emu.frameadvance() end; joypad.set({})
    for _ = 1, 400 do F.idle(4); if F.grp() == 80 and F.mapn() == 0 and F.ow() then break end end
    F.check("gsball: out in Azalea", F.grp() == 80 and F.mapn() == 0)
    F.idle(30)
    F.check("gsball: a mash through the scene outside returns control", mashScript(0x65BA12, 9000))
    settle()
    local x, y = F.pos()
    F.shot("gsball_outside")
    F.check("gsball: Kurt gave the ball back and the state is 9", F.itemCount(ITEM_GS_BALL) == 1 and state() == 9,
      string.format("state %d at (%d,%d)", state(), x, y))
    F.check("gsball: the field is walkable after the scene", F.step("Down") or F.step("Left") or F.step("Right"))
    if not warp(KURT_FRONT) then return end
    local said = craft("gsball_after", CANCEL_ROW)
    F.check("gsball: Kurt sends the player to Ilex Forest, then offers BALLS",
      said:find("ILEX FOREST", 1, true) ~= nil and said:find("make you some BALLS", 1, true) ~= nil, said)
    F.check("gsball: Kurt keeps the returned ball out of his menu", F.itemCount(ITEM_GS_BALL) == 1)
  end)

  F.L(string.format("  frames used: %d", emu.framecount()))
  F.finish()
end)
