-- Every vending machine in the three regions, at the wallet's and the Items pocket's edges.
--
-- Stress pass 20, lane `kurtvend`. Goldenrod's department store has machines on 2F, 4F, 6F and 7F
-- that run Lilycove's script (data/maps/LilycoveCity_DepartmentStoreRooftop/scripts.inc), which
-- `MoneySinkEdges` only drives on Lilycove's roof; Celadon's roof runs it too since #1243. Setup warps
-- beside a machine and writes the wallet and bag slots; every talk, menu row and answer is real input.
--
--   look   Every Goldenrod machine cell, talked to from below: it opens the vending menu.
--   edges  At each machine (Goldenrod 6F, Lilycove, Celadon) and each drink: 0, one short and
--          exact; then 999,999 buys one of each drink for exactly its price.
--   full   A full Items pocket of other items, and a full pocket whose drink stack is at 999: no
--          sale, the wallet untouched.
--   bonus  Lilycove's 1-in-64 extra can, rolled for real until it lands, with the pocket full after
--          the paid can: "The BAG is full", one price charged, the stack at 999, control back.
--   mash   Seeded mashes of every button in a machine's menu at 999,999: the money spent equals the
--          paid cans, and no other item changes.
--   voice  Stress pass 21, lane `bagmart3`, #1234 (the owner chose "Hoenn's lines everywhere"): every Celadon
--          machine cell, Goldenrod 6F and Lilycove say Hoenn's lines. The opening line is drawn before
--          the money box reuses gStringVar4, so it is compared by the message window's ink with
--          Lilycove's; the line when the menu comes back, the can, Exit, no money and a full Bag are
--          read as text, and none of Kanto's own vending lines may appear.
--   rolls  Issues 22, lane `counters`, #1243 (the owner chose "add both"): Lilycove, Goldenrod 6F and every
--          Celadon machine cell drop the bonus can and say where each can went. One FRESH WATER is bought
--          at each with gRngValue held, on every frame from the menu pick until the menu comes back, at
--          a state whose rolls land (both bonus cans: three cans for 200) or miss (one can); then with
--          the pocket full after the paid can, or after the first bonus can: "The BAG is full", one
--          price charged, the stack at 999, control back.
--
-- `PW_VM_ONLY=<text>` runs matching phases, `PW_VM_SEEDS=<n>` sets the mash count.
-- Run: test/overworld/mgba-run.sh test/overworld/lua/VendingMachineEdges.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "VendingMachineEdges")

local ONLY = os.getenv("PW_VM_ONLY")
local SEEDS = tonumber(os.getenv("PW_VM_SEEDS") or "") or 3

local POCKET_ITEMS = 0
local DRINKS = {
  { item = 35, price = 200, name = "FRESH WATER", bag = "Fresh Water" },
  { item = 36, price = 300, name = "SODA POP", bag = "Soda Pop" },
  { item = 37, price = 350, name = "LEMONADE", bag = "Lemonade" },
}
local EXIT_ROW = 3
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
-- Each machine: map, the tile below it, and the region the setup claims (sets text and money box).
local GOLDENROD = {
  { tag = "goldenrod 2F", g = 84, m = 5, cells = { { 12, 6 }, { 14, 6 } } },
  { tag = "goldenrod 4F", g = 84, m = 7, cells = { { 12, 6 }, { 14, 6 }, { 15, 6 } } },
  { tag = "goldenrod 6F", g = 84, m = 9, cells = { { 12, 6 }, { 13, 6 }, { 15, 6 } } },
  { tag = "goldenrod 7F", g = 84, m = 10, cells = { { 10, 6 }, { 12, 6 } } },
}
-- Every machine runs Lilycove's script (#1243: Celadon's too, so it can drop free cans).
local MACHINES = {
  { tag = "goldenrod", g = 84, m = 9, at = { 13, 6 } },
  { tag = "lilycove", g = 13, m = 21, at = { 9, 2 } },
  { tag = "celadon", g = 44, m = 5, at = { 11, 4 } },
}
-- Every machine says Hoenn's lines (pass 21: Celadon's used to say "Oops, not enough money!" and
-- "There's no more room for stuff!").
local BROKE, NOROOM = "Not enough money", "BAG is full"
local CELADON_CELLS = { { 10, 4 }, { 11, 4 }, { 12, 4 } }
local OPENING = "It's a VENDING MACHINE. Which drink would you like"   -- text() reads "?" as a space
local KANTO_LINES = { "A vending machine", "What does it have", "popped out", "Oops", "no more room", "Not thirsty" }
local CLANG = "Clang! A can of Fresh Water dropped down."
local EXTRA = "Clang! Score! An extra can of Fresh Water dropped down!"
local PUT_AWAY = "put away the Fresh Water in the ITEMS POCKET."
-- gRngValue's four words (include/random.h struct Sfc32State). The machine's `random 64` reads the
-- second Random() after a frame starts (VBlank's AdvanceRandom is the first). HIT's first four
-- Random() % 64 are 0 (outputs 0, 1, 2, 12); MISS's first 64 are not 0.
local RNG_HIT = { 0, 0, 0, 0 }
local RNG_MISS = { 0xBAAFF794, 0x851EF58C, 0x5DDB2769, 0xF50AE547 }

local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function key32() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function key() return key32() & 0xFFFF end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ key32()) end
local function scriptDone() return F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN and F.r8(S.sLockFieldControls) == 0 end
local function settle()
  for _ = 1, 300 do if F.ow() and scriptDone() then return true end F.press("B", 2); F.idle(10) end
  return false
end
local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride + S.BagPocket.itemsPtr) end
local function quantity(id)
  local ptr, n = pocketPtr(POCKET_ITEMS), 0
  for s = 0, F.pocketCap(POCKET_ITEMS) - 1 do
    if F.r16(ptr + s * 4) == id then n = n + ((F.r16(ptr + s * 4 + 2) ~ key()) & 0xFFFF) end
  end
  return n
end
local function setSlot(s, id, q)
  local ptr = pocketPtr(POCKET_ITEMS)
  F.w16(ptr + s * 4, id); F.w16(ptr + s * 4 + 2, (id == 0 and 0 or (q ~ key())) & 0xFFFF)
end
local function clearItems() for s = 0, F.pocketCap(POCKET_ITEMS) - 1 do setSlot(s, 0, 0) end end
local function otherSig()
  local ptr, t = pocketPtr(POCKET_ITEMS), {}
  for s = 0, F.pocketCap(POCKET_ITEMS) - 1 do
    local id = F.r16(ptr + s * 4)
    if id ~= 0 and id ~= 35 and id ~= 36 and id ~= 37 then t[#t + 1] = id .. "x" .. ((F.r16(ptr + s * 4 + 2) ~ key()) & 0xFFFF) end
  end
  return table.concat(t, ",")
end
-- Fill the Items pocket with other items (ids 38 up), leaving `free` slots at the end.
local function fillItems(free)
  clearItems()
  local cap = F.pocketCap(POCKET_ITEMS)
  for s = 0, cap - 1 - free do setSlot(s, 38 + s, 1) end
  return cap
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
local function warp(g, m, x, y)
  if F.grp() == g and F.mapn() == m then
    local px, py = F.pos()
    if px == x and py == y then return true end
  end
  local b = { 0x39, g, m, 0xFF }
  le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 400 do F.idle(4); if F.grp() == g and F.mapn() == m and F.ow() then break end end
  settle(); instantText()
  local px, py = F.pos()
  return F.grp() == g and F.mapn() == m and px == x and py == y
end

local function multichoiceLive()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (S.Task_HandleMultichoiceInput & ~1) then return true end
  end
  return false
end

-- Talk to the machine above and pick `rows` in order, one per menu; Exit once they run out.
local function vend(tag, rows, shotMenu)
  F.face("Up"); F.press("A", 2); F.idle(20)
  local lines, last, menus = {}, nil, 0
  for _ = 1, 1500 do
    local t = text()
    if t ~= last then lines[#lines + 1] = t; last = t end
    if multichoiceLive() then
      F.idle(10)
      menus = menus + 1
      if shotMenu and menus == 1 then F.shot(shotMenu) end
      local want = rows[menus] or EXIT_ROW
      for _ = 1, 8 do
        if F.mcur() == want then break end
        F.press(F.mcur() < want and "Down" or "Up", 2); F.idle(10)
      end
      F.press("A", 2); F.idle(20)
    elseif scriptDone() then
      break
    else
      F.press("A", 2); F.idle(12)
    end
  end
  local said = table.concat(lines, " | ")
  F.L("  " .. tag .. ": " .. said)
  local ok = settle()
  return said, menus, ok
end

-- The message window's ink (pixels that are not its white fill), as a string.
local function messageInk()
  local b = S.gWindows
  local w, h, data = F.r8(b + S.Window.width), F.r8(b + S.Window.height), F.r32(b + S.Window.tileData)
  if data == 0 then return "" end
  local out = {}
  for t = 0, w * h - 1 do
    for off = 0, 31 do
      local byte = F.r8(data + t * 32 + off)
      out[#out + 1] = string.format("%d%d", (byte & 15) ~= 1 and 1 or 0, (byte >> 4) ~= 1 and 1 or 0)
    end
  end
  return table.concat(out)
end

-- vend() that also keeps, for each menu, the message window's ink and the text then.
local function vendVoice(tag, rows)
  F.face("Up"); F.press("A", 2); F.idle(20)
  local lines, last, menus = {}, nil, {}
  for _ = 1, 1500 do
    local t = text()
    if t ~= last then lines[#lines + 1] = t; last = t end
    if multichoiceLive() then
      F.idle(10)
      menus[#menus + 1] = { ink = messageInk(), text = text() }
      if #menus == 1 then F.shot((tag:gsub("[ ,()]", "_")) .. "_menu") end
      local want = rows[#menus] or EXIT_ROW
      for _ = 1, 8 do
        if F.mcur() == want then break end
        F.press(F.mcur() < want and "Down" or "Up", 2); F.idle(10)
      end
      F.press("A", 2); F.idle(20)
    elseif scriptDone() then
      break
    else
      F.press("A", 2); F.idle(12)
    end
  end
  local said = table.concat(lines, " | ")
  F.L("  " .. tag .. ": " .. said)
  return said, menus, settle()
end
local function noKantoLines(tag, said)
  local found = {}
  for _, l in ipairs(KANTO_LINES) do if said:find(l, 1, true) then found[#found + 1] = l end end
  F.check(tag .. ": none of Kanto's own vending lines", #found == 0, table.concat(found, ", "))
end

-- Talk to the machine above, pick FRESH WATER (the menu opens on it) and page with A, frame by frame,
-- writing `st` into gRngValue on every frame until the menu comes back or the script ends; then Exit.
-- Returns the lines, whether the menu came back, and whether control returned. With `shots`, each new
-- line is shot on the frame before the next A press.
local function holdRng(st) for k = 1, 4 do F.w32(S.gRngValue + (k - 1) * 4, st[k]) end end
local function vendHeld(tag, st, shots)
  F.face("Up"); F.press("A", 2)
  for _ = 1, 300 do if multichoiceLive() then break end F.idle(1) end
  F.idle(10)
  local lines, last, pending = {}, nil, false
  local function note() local t = text(); if t ~= last then lines[#lines + 1] = t; last = t; pending = true end end
  local picked, back = false, false
  for f = 0, 3000 do
    holdRng(st)
    note()
    if shots and pending and f % 12 == 11 then pending = false; F.shot(shots .. "_" .. #lines) end
    local live = multichoiceLive()
    if not live then picked = true elseif picked then back = true; break end
    if picked and scriptDone() then break end
    joypad.set((f % 12 < 2) and { A = true } or {})
    emu.frameadvance()
  end
  joypad.set({})
  if back then
    F.idle(10)
    for _ = 1, 8 do if F.mcur() == EXIT_ROW then break end F.press("Down", 2); F.idle(10) end
    F.press("A", 2); F.idle(20)
    for _ = 1, 60 do note(); if scriptDone() then break end F.press("A", 2); F.idle(12) end
  end
  local said = table.concat(lines, " | ")
  F.L("  " .. tag .. ": " .. said)
  return lines, back, settle()
end
-- The lines from the first can up to the menu's line, joined; a put-away line (it starts with the
-- player's name) reads as PUT_AWAY.
local function afterCan(lines)
  local out, on = {}, false
  for _, l in ipairs(lines) do
    if l:find("Clang!", 1, true) then on = true end
    if on and l:find(OPENING, 1, true) then break end
    if on then out[#out + 1] = l:find(PUT_AWAY, 1, true) and PUT_AWAY or l end
  end
  return table.concat(out, " | ")
end
local function count_(lines, needle)
  local n = 0
  for _, l in ipairs(lines) do if l:find(needle, 1, true) then n = n + 1 end end
  return n
end

local function phase(name, body)
  if ONLY and not name:find(ONLY, 1, true) then return end
  F.L("== " .. name .. " ==")
  local ok, err = pcall(body)
  if not ok then F.check(name .. ": ran without a Lua error", false, tostring(err)) end
  F.check(name .. ": no crash", not F.reportCrash(name))
end

F.run(function()
  if not F.boot(100) then F.finish(); return end
  instantText()

  phase("look", function()
    for _, floor in ipairs(GOLDENROD) do
      for i, c in ipairs(floor.cells) do
        local tag = string.format("%s (%d,%d)", floor.tag, c[1], c[2] - 1)
        if F.check(tag .. ": below the machine", warp(floor.g, floor.m, c[1], c[2])) then
          setMoney(0)
          F.face("Up"); F.idle(10); F.shot((floor.tag:gsub(" ", "_")) .. "_" .. i .. "_field")
          local said, menus, ok = vend(tag, {}, (floor.tag:gsub(" ", "_")) .. "_" .. i)
          -- The opening line is overwritten in gStringVar4 by the money box within the frame; the
          -- screenshot shows it, and only this script says "Decided against buying a drink."
          F.check(tag .. ": the vending menu opens and closes", menus == 1
            and said:find("Decided against buying a drink", 1, true) ~= nil and ok, said)
        end
      end
    end
  end)

  phase("edges", function()
    for _, mc in ipairs(MACHINES) do
      if F.check(mc.tag .. ": beside the machine", warp(mc.g, mc.m, mc.at[1], mc.at[2])) then
        clearItems()
        for row, d in ipairs(DRINKS) do
          for _, wallet in ipairs({ 0, d.price - 1, d.price }) do
            local tag = string.format("%s %s at %d", mc.tag, d.name, wallet)
            setMoney(wallet)
            local before = quantity(d.item)
            local said, _, ok = vend(tag, { row - 1 })
            local bought = quantity(d.item) - before
            if wallet < d.price then
              F.check(tag .. ": refused, wallet and bag unchanged", bought == 0 and F.money() == wallet
                and said:find(BROKE, 1, true) ~= nil and ok, string.format("bought=%d money=%d %s", bought, F.money(), said))
            else
              F.check(tag .. ": one paid can, wallet 0", bought >= 1 and F.money() == 0
                and said:find(d.bag, 1, true) ~= nil and ok, string.format("bought=%d money=%d %s", bought, F.money(), said))
            end
          end
        end
        setMoney(999999)
        local before = {}
        for _, d in ipairs(DRINKS) do before[d.item] = quantity(d.item) end
        local said, menus, ok = vend(mc.tag .. " rich", { 0, 1, 2 })
        local spent, got = 999999 - F.money(), true
        for _, d in ipairs(DRINKS) do if quantity(d.item) <= before[d.item] then got = false end end
        F.check(mc.tag .. " at 999,999: one of each drink for exactly 850", spent == 850 and got and menus == 4 and ok,
          string.format("spent=%d menus=%d %s", spent, menus, said))
      end
    end
  end)

  phase("full", function()
    for _, mc in ipairs(MACHINES) do
      if warp(mc.g, mc.m, mc.at[1], mc.at[2]) then
        local cap = fillItems(0)
        setMoney(999999)
        local sig = otherSig()
        local said, _, ok = vend(mc.tag .. " full", { 0 })
        F.check(mc.tag .. " full pocket: refused, wallet and bag unchanged", F.money() == 999999 and quantity(35) == 0
          and otherSig() == sig and said:find(NOROOM, 1, true) ~= nil and ok, said)
        fillItems(1); setSlot(cap - 1, 35, 999)
        said, _, ok = vend(mc.tag .. " stack999", { 0 })
        F.check(mc.tag .. " full pocket, FRESH WATER at 999: refused", F.money() == 999999 and quantity(35) == 999
          and said:find(NOROOM, 1, true) ~= nil and ok, said)
      end
    end
  end)

  phase("bonus", function()
    if not F.check("bonus: beside Lilycove's machine", warp(13, 21, 9, 2)) then return end
    local cap = F.pocketCap(POCKET_ITEMS)
    -- With room: buy FRESH WATER in one visit until the free can drops; every can after the paid
    -- one is free, so the money is 200 per menu pick.
    clearItems(); setMoney(999999)
    local rows = {}
    for i = 1, 600 do rows[i] = 0 end
    F.face("Up"); F.press("A", 2); F.idle(20)
    local picks, extra, last = 0, false, nil
    for _ = 1, 200000 do
      local t = text()
      if t ~= last then last = t; if t:find("extra can of Fresh Water", 1, true) then extra = true end end
      if multichoiceLive() then
        F.idle(10); picks = picks + 1
        if extra or picks > #rows then
          for _ = 1, 8 do if F.mcur() == EXIT_ROW then break end F.press("Down", 2); F.idle(10) end
        end
        F.press("A", 2); F.idle(20)
      elseif scriptDone() then break
      else F.press("A", 2); F.idle(12) end
    end
    settle()
    local paid = picks - 1
    F.L(string.format("  bonus room: picks=%d water=%d spent=%d", picks, quantity(35), 999999 - F.money()))
    F.check("bonus room: the extra can dropped within 600 cans", extra)
    F.check("bonus room: each paid can cost 200 and the extras were free", 999999 - F.money() == 200 * paid
      and quantity(35) > paid, string.format("paid=%d water=%d spent=%d", paid, quantity(35), 999999 - F.money()))

    -- Full after the paid can: the stack goes 998 -> 999. A miss reopens the menu, whose next
    -- FRESH WATER is refused; a hit skips the menu and says the bag is full (pokeemerald's script).
    local tries, hit = 0, false
    while tries < 600 and not hit do
      tries = tries + 1
      fillItems(1); setSlot(cap - 1, 35, 998)
      setMoney(999999)
      local said, menus, ok = vend("bonus try " .. tries, { 0, 0 })
      local spent = 999999 - F.money()
      if not F.check("bonus try " .. tries .. ": one can charged, the stack at 999, the bag-full line, control",
        spent == 200 and quantity(35) == 999 and said:find("BAG is full", 1, true) ~= nil and ok, said) then break end
      if menus == 1 then
        hit = true
        F.shot("bonus_full")
        F.check("bonus full: the free can is refused without a second menu", not said:find("extra can", 1, true), said)
      end
    end
    F.L(string.format("  bonus full: %d tries, hit=%s", tries, tostring(hit)))
    F.check("bonus full: the free can rolled within the tries", hit)
    F.check("bonus: control returns", scriptDone() and F.step("Down"))
  end)

  phase("mash", function()
    local buttons = { "A", "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
    for n = 1, SEEDS do
      local mc = MACHINES[(n - 1) % #MACHINES + 1]
      if warp(mc.g, mc.m, mc.at[1], mc.at[2]) then
        clearItems(); setMoney(999999)
        local seed = 0x7E4D00 + n * 104729
        local rng = seed
        local function rand(m) rng = (rng * 1103515245 + 12345) % 2147483648; return (rng >> 8) % m end
        local paid, lastText = 0, text()
        local sig = otherSig()
        F.face("Up"); F.press("A", 2)
        local talks, frames = 0, 0
        while frames < 3000 do
          local t = text()
          if t ~= lastText then
            lastText = t
            if t:find("dropped down", 1, true) or t:find("popped out", 1, true) then
              if not t:find("extra can", 1, true) then paid = paid + 1 end
            end
          end
          if scriptDone() and F.ow() then
            talks = talks + 1
            if talks > 5 then break end
            F.face("Up"); F.press("A", 2); frames = frames + 4
          else
            local btn = buttons[rand(#buttons) + 1]
            local hold = 1 + rand(3)
            joypad.set({ [btn] = true })
            for _ = 1, hold do emu.frameadvance() end
            joypad.set({})
            local gap = rand(6)
            for _ = 1, gap do emu.frameadvance() end
            frames = frames + hold + gap
          end
        end
        local ok = settle()
        local tag = string.format("mash %s seed %X", mc.tag, seed)
        local spent = 999999 - F.money()
        local w, s, l = quantity(35), quantity(36), quantity(37)
        -- A paid can may bring up to two free ones, so some split of each drink's cans into paid
        -- and free must account for the money exactly.
        local explained = false
        for a = (w + 2) // 3, w do
          for b = (s + 2) // 3, s do
            for c = (l + 2) // 3, l do
              if 200 * a + 300 * b + 350 * c == spent then explained = true end
            end
          end
        end
        F.L(string.format("  %s: talks=%d spent=%d water=%d soda=%d lemonade=%d paid lines=%d", tag, talks, spent, w, s, l, paid))
        F.check(tag .. ": control returns", ok)
        F.check(tag .. ": the money spent is the price of the paid cans", explained,
          string.format("spent=%d water=%d soda=%d lemonade=%d", spent, w, s, l))
        F.check(tag .. ": no other item changed", otherSig() == sig)
      end
    end
  end)

  phase("voice", function()
    local spots = { { tag = "lilycove", g = 13, m = 21, at = { 9, 2 } }, { tag = "goldenrod 6F", g = 84, m = 9, at = { 13, 6 } } }
    for _, c in ipairs(CELADON_CELLS) do
      spots[#spots + 1] = { tag = string.format("celadon (%d,%d)", c[1], c[2] - 1), g = 44, m = 5, at = c }
    end
    local refInk
    for _, sp in ipairs(spots) do
      if F.check(sp.tag .. ": below the machine", warp(sp.g, sp.m, sp.at[1], sp.at[2])) then
        clearItems(); setMoney(999999)
        local said, menus, ok = vendVoice(sp.tag .. " buy", { 0 })
        local first, second = menus[1] or {}, menus[2] or {}
        if sp.tag == "lilycove" then
          refInk = first.ink
          F.check(sp.tag .. ": the reference opening line has ink", refInk ~= nil and refInk:find("1", 1, true) ~= nil)
        else
          F.check(sp.tag .. ": opens with Hoenn's line (message ink equals Lilycove's)", first.ink ~= nil and first.ink == refInk)
        end
        F.check(sp.tag .. ": the menu comes back with \"" .. OPENING .. "\"", second.text ~= nil and second.text:find(OPENING, 1, true) ~= nil, tostring(second.text))
        F.check(sp.tag .. ": the can says \"Clang!\"", said:find("Clang! A can of Fresh Water dropped down.", 1, true) ~= nil, said)
        F.check(sp.tag .. ": Exit says \"Decided against buying a drink.\"", said:find("Decided against buying a drink.", 1, true) ~= nil and ok, said)
        noKantoLines(sp.tag .. " buy", said)

        setMoney(0)
        said, menus, ok = vendVoice(sp.tag .. " broke", { 0 })
        F.check(sp.tag .. ": no money says \"Not enough money\"", said:find("Not enough money", 1, true) ~= nil and F.money() == 0 and ok, said)
        noKantoLines(sp.tag .. " broke", said)

        fillItems(0); setMoney(999999)
        said, menus, ok = vendVoice(sp.tag .. " full", { 0 })
        F.check(sp.tag .. ": a full Bag says \"The BAG is full\"", said:find("The BAG is full", 1, true) ~= nil and F.money() == 999999 and ok, said)
        noKantoLines(sp.tag .. " full", said)
        clearItems()
      end
    end
  end)

  phase("rolls", function()
    local spots = { { tag = "lilycove", g = 13, m = 21, at = { 9, 2 } }, { tag = "goldenrod 6F", g = 84, m = 9, at = { 13, 6 } } }
    for _, c in ipairs(CELADON_CELLS) do
      spots[#spots + 1] = { tag = string.format("celadon (%d,%d)", c[1], c[2] - 1), g = 44, m = 5, at = c }
    end
    local cap = F.pocketCap(POCKET_ITEMS)
    for _, sp in ipairs(spots) do
      if F.check(sp.tag .. " rolls: below the machine", warp(sp.g, sp.m, sp.at[1], sp.at[2])) then
        -- Both rolls land: the paid can and two free ones, each put away.
        clearItems(); setMoney(999999)
        local shots = (sp.tag == "lilycove" or sp.tag == "celadon (11,3)") and (sp.tag:gsub("[ ,()]", "_")) .. "_hit" or nil
        local lines, back, ok = vendHeld(sp.tag .. " hit", RNG_HIT, shots)
        local seq = afterCan(lines)
        local want = table.concat({ CLANG, PUT_AWAY, EXTRA, PUT_AWAY, EXTRA, PUT_AWAY }, " | ")
        F.check(sp.tag .. " hit: three cans for one price", quantity(35) == 3 and 999999 - F.money() == 200,
          string.format("water=%d spent=%d", quantity(35), 999999 - F.money()))
        F.check(sp.tag .. " hit: the can, two extra cans, each put away, in order", seq == want, seq)
        F.check(sp.tag .. " hit: the menu comes back, then control", back and ok)

        -- The roll misses: one paid can, put away, and the menu again.
        clearItems(); setMoney(999999)
        lines, back, ok = vendHeld(sp.tag .. " miss", RNG_MISS)
        seq = afterCan(lines)
        F.check(sp.tag .. " miss: one can for one price", quantity(35) == 1 and 999999 - F.money() == 200,
          string.format("water=%d spent=%d", quantity(35), 999999 - F.money()))
        F.check(sp.tag .. " miss: the can, put away, no extra can", seq == CLANG .. " | " .. PUT_AWAY, seq)
        F.check(sp.tag .. " miss: the menu comes back, then control", back and ok)

        -- Full after the paid can (998 -> 999): the first bonus can finds no room.
        fillItems(1); setSlot(cap - 1, 35, 998); setMoney(999999)
        local sig = otherSig()
        lines, back, ok = vendHeld(sp.tag .. " full after paid", RNG_HIT)
        F.check(sp.tag .. " full after paid: one price, the stack at 999, the bag-full line, no extra can, control",
          999999 - F.money() == 200 and quantity(35) == 999 and otherSig() == sig and count_(lines, NOROOM) == 1
          and count_(lines, "extra can") == 0 and count_(lines, PUT_AWAY) == 1 and not back and ok,
          string.format("spent=%d water=%d %s", 999999 - F.money(), quantity(35), table.concat(lines, " | ")))

        -- Full after the first bonus can (997 -> 999): the second finds no room.
        fillItems(1); setSlot(cap - 1, 35, 997); setMoney(999999)
        lines, back, ok = vendHeld(sp.tag .. " full after extra", RNG_HIT)
        F.check(sp.tag .. " full after extra: one price, the stack at 999, one extra can, the bag-full line, control",
          999999 - F.money() == 200 and quantity(35) == 999 and otherSig() == sig and count_(lines, NOROOM) == 1
          and count_(lines, "extra can") == 1 and count_(lines, PUT_AWAY) == 2 and not back and ok,
          string.format("spent=%d water=%d %s", 999999 - F.money(), quantity(35), table.concat(lines, " | ")))
        clearItems()
      end
    end
  end)

  F.L(string.format("  frames used: %d", emu.framecount()))
  F.finish()
end)
