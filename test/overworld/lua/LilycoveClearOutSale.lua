-- Lilycove Department Store's rooftop clear-out sale, from the TV news to the till.
--
-- Stress pass 20, lane `kurtvend`. POKéMON NEWS kind POKENEWS_LILYCOVE drives it: a TV airs the
-- countdown, airing it on the day turns the sale on (pokeNews state ACTIVE), and only then does the
-- roof's sale woman appear and the man beside her change his line
-- (data/maps/LilycoveCity_DepartmentStoreRooftop/scripts.inc, src/tv.c DoPokeNews). No suite saw the
-- sale. Setup writes the news slot and the wallet and warps beside each TV, woman and man; every
-- talk, TV, list row and answer is real input.
--
--   quiet     No news: the TV in the Move Deleter's house airs nothing about a sale, the woman is
--             absent and the man asks about the sale dates.
--   upcoming  Two days out: the TV airs the countdown with the number, and the roof is unchanged.
--   day       Countdown 0: the TV says the sale has arrived and turns it on; the woman stands at
--             her post, the man is glad, and her list sells the first and last rows at their
--             exact prices into the PC (one short is refused).
--   mash      Seeded mashes of every button in her shop at 999,999: the money spent is exactly the
--             price of the decorations that reached the PC.
--   gone      The news cleared: the woman is gone again on the next visit.
--
-- `PW_CS_ONLY=<text>` runs matching phases, `PW_CS_SEEDS=<n>` sets the mash count.
-- Run: test/overworld/mgba-run.sh test/overworld/lua/LilycoveClearOutSale.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "LilycoveClearOutSale")

local ONLY = os.getenv("PW_CS_ONLY")
local SEEDS = tonumber(os.getenv("PW_CS_SEEDS") or "") or 3

-- offsetof(struct SaveBlock1, pokeNews) = 0x2F50, 16 slots of { u8 kind; u8 state; u16 dayCountdown; }
-- (include/global.h, include/global.tv.h; checked with an offsetof probe built with the repo's CFLAGS).
local POKENEWS_OFFSET, POKE_NEWS_COUNT = 0x2F50, 16
local POKENEWS_LILYCOVE = 3
local STATE_INACTIVE, STATE_UPCOMING, STATE_ACTIVE = 0, 1, 2
local FLAG_SYS_TV_START, FLAG_HIDE_SALE_WOMAN = 0x948 + 0x32, 0x3C2
local ROOF = { 13, 21 }
local WOMAN_AT, WOMAN_FRONT = { 6, 1 }, { 6, 2 }
local MAN_FRONT = { 4, 3 }   -- the man stands at (4,4); talk from above
local TV_FRONT = { 13, 11, 2, 2 }   -- Move Deleter's house, TV at (2,1)
local DECORCAT_ORNAMENT, DECORCAT_DOLL = 3, 6
-- Her list (LilycoveCity_DepartmentStoreRooftop_PokemartDecor_ClearOutSale) with
-- src/data/decoration/header.h's ids, categories and prices.
local SALE = {
  { id = 39, cat = 3, price = 200, name = "MUD BALL" }, { id = 35, cat = 3, price = 500 }, { id = 36, cat = 3, price = 500 },
  { id = 37, cat = 3, price = 800 }, { id = 40, cat = 3, price = 3000 }, { id = 33, cat = 3, price = 3000 },
  { id = 41, cat = 3, price = 3000 }, { id = 38, cat = 3, price = 7000 }, { id = 34, cat = 3, price = 8000 },
  { id = 45, cat = 3, price = 3000 }, { id = 46, cat = 3, price = 4000 }, { id = 47, cat = 3, price = 4000 },
  { id = 117, cat = 6, price = 10000 }, { id = 112, cat = 6, price = 10000, name = "RHYDON DOLL" },
}
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2

local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  if on == nil then return (F.r8(a) & m) ~= 0 end
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function key32() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ key32()) end
local function news(slot) return F.sb1() + POKENEWS_OFFSET + 4 * slot end
local function clearNews() for i = 0, POKE_NEWS_COUNT - 1 do F.w32(news(i), 0) end end
local function setNews(state, days)
  clearNews()
  F.w8(news(0), POKENEWS_LILYCOVE); F.w8(news(0) + 1, state); F.w16(news(0) + 2, days)
end
local function newsState() return F.r8(news(0) + 1) end
local function scriptDone() return F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN and F.r8(S.sLockFieldControls) == 0 end
local function settle()
  for _ = 1, 300 do if F.ow() and scriptDone() then return true end F.press("B", 2); F.idle(10) end
  return false
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function findTask(fn)
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (fn & ~1) then return a end
  end
  return nil
end

local function text()
  local t = {}
  for i = 0, 399 do
    local b = F.r8(S.gStringVar4 + i)
    if b == 0xFF then break end
    if b >= 0xBB and b <= 0xD4 then t[#t + 1] = string.char(65 + b - 0xBB)
    elseif b >= 0xD5 and b <= 0xEE then t[#t + 1] = string.char(97 + b - 0xD5)
    elseif b >= 0xA1 and b <= 0xAA then t[#t + 1] = string.char(48 + b - 0xA1)
    elseif b == 0xB4 then t[#t + 1] = "'"
    elseif b == 0xAB then t[#t + 1] = "!"
    elseif b == 0xAD then t[#t + 1] = "."
    elseif b == 0xAE then t[#t + 1] = "-"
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
-- Always a real map load, so the roof's ON_TRANSITION script and the TV screens run again.
local function warp(g, m, x, y)
  local b = { 0x39, g, m, 0xFF }
  le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 400 do F.idle(4); if F.grp() == g and F.mapn() == m and F.ow() then break end end
  settle(); instantText()
  local px, py = F.pos()
  return F.grp() == g and F.mapn() == m and px == x and py == y
end

-- Face `dir`, press A, page everything with A until the field is free; returns what was said.
local function talk(tag, dir)
  F.face(dir); F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  local started = false
  for _ = 1, 40 do if not scriptDone() then started = true; break end F.idle(1) end
  local lines, last = {}, nil
  for _ = 1, 600 do
    local t = text()
    if t ~= last then lines[#lines + 1] = t; last = t end
    if scriptDone() and F.ow() then break end
    F.press("A", 2); F.idle(10)
  end
  local said = table.concat(lines, " | ")
  F.L(string.format("  %s: scene=%s at %s: %s", tag, tostring(started), where(), said))
  return said, settle()
end

local function womanShown()
  for _, o in ipairs(F.objdump()) do if o.x == WOMAN_AT[1] and o.y == WOMAN_AT[2] then return true end end
  return false
end
local function watchTv(tag)
  if not warp(TV_FRONT[1], TV_FRONT[2], TV_FRONT[3], TV_FRONT[4]) then return nil end
  return talk(tag, "Up")
end
local function roof(tag)
  local okWarp = warp(ROOF[1], ROOF[2], MAN_FRONT[1], MAN_FRONT[2])
  local shown = womanShown()
  local said = okWarp and talk(tag .. " man", "Down") or ""
  return okWarp, shown, said
end

-- gDecorationInventories[category]: { u8 *items; u8 size; }
local function inv(cat) local a = S.gDecorationInventories + cat * 8; return F.r32(a), F.r8(a + 4) end
local function decorCount(cat, id)
  local items, size = inv(cat)
  local n = 0
  for i = 0, size - 1 do local v = F.r8(items + i); if v ~= 0 and (id == nil or v == id) then n = n + 1 end end
  return n
end
local function clearDecor(cat) local items, size = inv(cat); for i = 0, size - 1 do F.w8(items + i, 0) end end
local function decorValue()
  local v = 0
  for _, it in ipairs(SALE) do v = v + it.price * decorCount(it.cat, it.id) end
  return v
end
local function buyListUp() return F.cb2() == S.CB2_BuyMenu and findTask(S.Task_BuyMenu) ~= nil end

-- Talk to the sale woman, BUY, move `row` rows down the list, A, YES to her question, then out.
local function buy(tag, row)
  if not warp(ROOF[1], ROOF[2], WOMAN_FRONT[1], WOMAN_FRONT[2]) then return nil end
  F.face("Up"); F.w8(S.gStringVar4, 0xFF)
  local seen, last = {}, nil
  local function note() local s = text(); if s ~= last then last = s; if #s > 0 then seen[#seen + 1] = s end end end
  F.press("A", 2)
  for i = 1, 300 do
    note()
    if findTask(S.Task_ShopMenu) then break end
    if i % 10 == 0 then F.press("A", 2) else F.idle(4) end
  end
  F.idle(20); F.press("A", 2)
  for _ = 1, 600 do if buyListUp() then break end F.idle(2) end
  F.idle(30)
  if not buyListUp() then F.L("  " .. tag .. ": the list never opened"); settle(); return table.concat(seen, " | ") end
  for _ = 1, row do F.press("Down", 2); F.idle(8) end
  F.idle(10)
  if row > 0 then F.shot(tag .. "_row") end
  F.press("A", 2); F.idle(20)
  for i = 1, 600 do
    note()
    if i > 10 and buyListUp() then break end
    if findTask(S.Task_HandleYesNoInput) then F.idle(10); F.press("A", 2); F.idle(20)
    elseif i % 20 == 0 then F.press("A", 2) else F.idle(1) end
  end
  for _ = 1, 40 do
    note()
    if F.ow() and scriptDone() then F.idle(20); if F.ow() and scriptDone() then break end end
    F.press("B", 2); F.idle(30)
  end
  note()
  local said = table.concat(seen, " | ")
  F.L("  " .. tag .. ": " .. said)
  return said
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
  flag(FLAG_SYS_TV_START, true)

  phase("quiet", function()
    clearNews()
    local said = watchTv("tv quiet")
    F.check("quiet: the TV airs nothing about a sale", said ~= nil and not said:find("clear-out", 1, true), tostring(said))
    local okWarp, shown, man = roof("quiet")
    F.check("quiet: on the roof", okWarp, where())
    F.check("quiet: the sale woman is absent", not shown and flag(FLAG_HIDE_SALE_WOMAN))
    F.check("quiet: the man asks about the sale dates", man:find("set dates", 1, true) ~= nil, man)
  end)

  phase("upcoming", function()
    setNews(STATE_UPCOMING, 2)
    local said = watchTv("tv upcoming")
    F.check("upcoming: the TV airs the countdown with its number", said ~= nil and said:find("clear-out sale", 1, true) ~= nil
      and said:find("this many days 2", 1, true) ~= nil, tostring(said))
    F.check("upcoming: airing it does not start the sale", newsState() ~= STATE_ACTIVE, "state " .. newsState())
    local okWarp, shown, man = roof("upcoming")
    F.check("upcoming: the roof is unchanged", okWarp and not shown and man:find("set dates", 1, true) ~= nil, man)
  end)

  phase("day", function()
    setNews(STATE_UPCOMING, 0)
    local said = watchTv("tv day")
    F.check("day: the TV says the sale has arrived", said ~= nil and said:find("sale has finally arrived", 1, true) ~= nil, tostring(said))
    F.check("day: airing it starts the sale", newsState() == STATE_ACTIVE, "state " .. newsState())
    local okWarp, shown, man = roof("day")
    F.check("day: the sale woman stands at her post", okWarp and shown and not flag(FLAG_HIDE_SALE_WOMAN), where())
    F.shot("day_roof")
    F.check("day: the man is glad of the sale", man:find("clear-out sale", 1, true) ~= nil and man:find("load up", 1, true) ~= nil, man)

    clearDecor(DECORCAT_ORNAMENT); clearDecor(DECORCAT_DOLL)
    local first, last = SALE[1], SALE[#SALE]
    setMoney(first.price - 1)
    said = buy("short", 0)
    F.check("day: one short of the MUD BALL is refused", said ~= nil and said:find("enough money", 1, true) ~= nil
      and F.money() == first.price - 1 and decorCount(first.cat) == 0, string.format("money=%d %s", F.money(), tostring(said)))
    setMoney(first.price)
    said = buy("mud ball", 0)
    F.check("day: the exact price buys the MUD BALL into the PC", said ~= nil and said:find(first.name, 1, true) ~= nil
      and F.money() == 0 and decorCount(first.cat, first.id) == 1 and decorCount(first.cat) == 1, string.format("money=%d %s", F.money(), tostring(said)))
    setMoney(last.price)
    said = buy("rhydon doll", #SALE - 1)
    F.check("day: the last row buys the RHYDON DOLL at its price", said ~= nil and said:find(last.name, 1, true) ~= nil
      and F.money() == 0 and decorCount(last.cat, last.id) == 1 and decorCount(last.cat) == 1, string.format("money=%d %s", F.money(), tostring(said)))
    F.check("day: control afterwards", scriptDone() and (F.step("Down") or F.step("Left")), where())
  end)

  phase("mash", function()
    setNews(STATE_ACTIVE, 0)
    local buttons = { "A", "A", "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Down", "Left", "Right" }
    for n = 1, SEEDS do
      clearDecor(DECORCAT_ORNAMENT); clearDecor(DECORCAT_DOLL)
      setMoney(999999)
      local seed = 0x7EC500 + n * 6151
      local rng = seed
      local function rand(m) rng = (rng * 1103515245 + 12345) % 2147483648; return (rng >> 8) % m end
      local tag = string.format("mash seed %X", seed)
      if F.check(tag .. ": in front of her", warp(ROOF[1], ROOF[2], WOMAN_FRONT[1], WOMAN_FRONT[2]), where()) then
        F.face("Up"); F.press("A", 2)
        local frames, talks = 0, 1
        while frames < 4000 do
          if scriptDone() and F.ow() then
            if talks >= 3 then break end
            talks = talks + 1
            local x, y = F.pos()
            if x ~= WOMAN_FRONT[1] or y ~= WOMAN_FRONT[2] then F.leg(WOMAN_FRONT[1], WOMAN_FRONT[2]) end
            F.face("Up"); F.press("A", 2); frames = frames + 20
          else
            local btn = buttons[rand(#buttons) + 1]
            local hold, gap = 1 + rand(3), rand(8)
            for f = 1, hold + gap do
              if scriptDone() and F.ow() then break end
              joypad.set(f <= hold and { [btn] = true } or {})
              emu.frameadvance()
            end
            joypad.set({})
            frames = frames + hold + gap
          end
        end
        local ok = settle()
        local spent, value = 999999 - F.money(), decorValue()
        F.L(string.format("  %s: talks=%d spent=%d decor value=%d", tag, talks, spent, value))
        F.check(tag .. ": control returns", ok)
        F.check(tag .. ": the money spent is the price of what reached the PC", spent == value,
          string.format("spent=%d value=%d", spent, value))
      end
    end
  end)

  phase("gone", function()
    clearNews()
    local okWarp, shown, man = roof("gone")
    F.check("gone: the sale woman has left and the man asks again", okWarp and not shown and flag(FLAG_HIDE_SALE_WOMAN)
      and man:find("set dates", 1, true) ~= nil, man)
  end)

  F.L(string.format("  frames used: %d", emu.framecount()))
  F.finish()
end)
