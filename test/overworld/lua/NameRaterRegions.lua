-- The Name Raters of all three regions, played with real input: Slateport (Hoenn), Goldenrod
-- (Johto) and Lavender Town (Kanto), each through the party menu with R Boxes (#1265). At each: NO to the first question, YES then backing out of the picker, an Egg, a Pokemon
-- with another trainer's ID, YES then NO to a new name, YES and OK on the unchanged name (the "no
-- different" line), YES and an emptied name (kept), and YES with twelve letters typed on the naming
-- keyboard (the full nickname, two of its letters stored in the encrypted substruct). The new name
-- must read back from RAM with a valid checksum, be spoken back by the rater, and a second visit
-- must quote it. At Slateport a Pokemon in a PC box, withdrawn through R Boxes, is renamed too.
--
-- Goldenrod rates another trainer's Pokemon (HnS comments out the OT check); Slateport and Lavender
-- must praise its name and leave it alone.
--
-- Setup (party, the box Pokemon, the Egg bit, the trainer ID, warps) is by script or RAM; every
-- talk, answer, picker choice and keyboard press is real input.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/NameRaterRegions.lua <rom> [--env PW_NR_REGION=<slateport|goldenrod|lavender>]
-- With no PW_NR_REGION the case name (PW_CASE_NAME, e.g. NameRaterGoldenrod) picks the region; with
-- neither, every region runs.

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "NameRaterRegions"
local F = require("lib").new(S, CASE)

local HUB_GROUP = 100
local MON = S.Pokemon.size
local CONTEXT_SHUTDOWN = 2
local SPECIES_PIKACHU, SPECIES_PICHU, SPECIES_RATTATA = 25, 172, 19
local MOVE_TACKLE, MOVE_THUNDER_SHOCK = 33, 84
local MON_MALE = 0x00
local FLAG_SYS_POKEMON_GET, FLAG_SYS_B_DASH = 0x948, 0x9A8
local CHAR_W, CHAR_w, EOS = 0xD1, 0xEB, 0xFF

-- ---- RAM ------------------------------------------------------------------------------------
-- R Boxes from a party picker (#1265): R opens the boxes, the cursor is steered to box 1 slot 1 by
-- reading it, A, Down, Down and A withdraw that Pokemon, B returns to the picker, and the picker's
-- cursor is steered to party slot `target`. Reading the cursors keeps a press eaten by a fade from
-- shifting the pick.
local function withdrawThroughBoxes(target, shotTag)
  F.press("R", 2)
  for _ = 1, 600 do F.idle(1); if F.taskLive(S.Task_PokeStorageMain) then break end end
  F.idle(60)
  for _ = 1, 10 do
    local area, pos = F.r8(S.sCursorArea), F.rs8(S.sCursorPosition)
    if area == 0 and pos == 0 then break end
    F.press((area ~= 0 or pos < 0) and "Right" or "Left", 2); F.idle(30)
  end
  F.press("A", 2); F.idle(40)
  F.press("Down", 2); F.idle(24); F.press("Down", 2); F.idle(24)
  F.shot(shotTag .. "_box_withdraw")
  F.press("A", 2); F.idle(120)
  for _ = 1, 4 do
    if F.taskLive(S.Task_HandleChooseMonInput) then break end
    F.press("B", 2)
    for _ = 1, 400 do F.idle(1); if F.taskLive(S.Task_HandleChooseMonInput) then F.idle(60); break end end
  end
  for _ = 1, 8 do
    local at = F.rs8(S.gPartyMenu + 9)
    if at == target then break end
    F.press(at < target and "Down" or "Up", 2); F.idle(30)
  end
  F.shot(shotTag .. "_picker_withdrawn")
end

local function key32() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ key32()) end
local function flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  if on == nil then return (F.r8(a) & m) ~= 0 end
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function partyCount() return F.r8(S.gPartiesCount) end
local function slot(i) return S.gParties + i * MON end

local function order(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end
local function words(a)
  local key = F.r32(a) ~ F.r32(a + 4)
  local w = {}
  for i = 0, 11 do w[i] = F.r32(a + 32 + i * 4) ~ key end
  return w, order(F.r32(a))
end
local function checksumOk(a)
  local w = words(a)
  local sum = 0
  for i = 0, 11 do sum = sum + (w[i] & 0xFFFF) + (w[i] >> 16) end
  return (sum & 0xFFFF) == F.r16(a + 28)
end
-- A BoxPokemon at a: species, moves, Egg bit, friendship (Egg cycles), met location.
local function boxInfo(a)
  local pid = F.r32(a)
  if pid == 0 and F.r32(a + 4) == 0 then return { species = 0, moves = {}, empty = true } end
  local w, o = words(a)
  local mv = {}
  mv[1] = w[o[1]] & 0x7FF
  mv[2] = (w[o[1]] >> 16) & 0x7FF
  mv[3] = w[o[1] + 1] & 0x7FF
  mv[4] = (w[o[1] + 1] >> 16) & 0x7FF
  return {
    pid = pid,
    species = w[o[0]] & 0x7FF,
    exp = w[o[0] + 1] & 0x1FFFFF,
    friendship = (w[o[0] + 2] >> 8) & 0xFF,
    moves = mv,
    metLocation = (w[o[3]] >> 8) & 0xFF,
    metLevel = (w[o[3]] >> 16) & 0x7F,
    egg = (F.r8(a + 19) & 0x04) ~= 0,
    sum = checksumOk(a),
  }
end
local function knows(info, move)
  for _, m in ipairs(info.moves or {}) do if m == move then return true end end
  return false
end
local function fmt(info, a)
  if info.empty then return "empty" end
  local lv = a and string.format(" lv=%d", F.r8(a + S.Pokemon.level)) or ""
  return string.format("sp=%d%s egg=%s cyc=%d met=0x%02X mv=%d,%d,%d,%d exp=%d sum=%s", info.species, lv,
    tostring(info.egg), info.friendship, info.metLocation, info.moves[1], info.moves[2], info.moves[3],
    info.moves[4], info.exp, info.sum and "ok" or "BAD")
end
local function partyDump(tag)
  for i = 0, partyCount() - 1 do F.L(string.format("  %s party[%d] %s", tag, i, fmt(boxInfo(slot(i)), slot(i)))) end
end
local function partyValid()
  for i = 0, partyCount() - 1 do if not boxInfo(slot(i)).sum then return false end end
  return true
end
local function findInParty(pred)
  for i = 0, partyCount() - 1 do local m = boxInfo(slot(i)); if pred(m) then return i, m end end
  return nil
end


local function storageBase() return F.r32(S.gPokemonStoragePtr) end
local function boxSlot(i) return storageBase() + 4 + i * 80 end
-- Another trainer's ID: the substructs are encrypted with pid ^ otId, so re-key them.
local function setOt(a, otId)
  local old = F.r32(a) ~ F.r32(a + 4)
  local new = F.r32(a) ~ otId
  for k = 0, 11 do
    local at = a + 32 + k * 4
    F.w32(at, (F.r32(at) ~ old) ~ new)
  end
  F.w32(a + 4, otId)
end
-- The nickname: ten bytes in the header, the 11th and 12th letters in substruct 0.
local function nickname(a)
  local t = {}
  for i = 0, 9 do t[#t + 1] = F.r8(a + 8 + i) end
  local w, o = words(a)
  t[#t + 1] = (w[o[0] + 1] >> 21) & 0xFF
  t[#t + 1] = (w[o[0] + 2] >> 22) & 0xFF
  local out = {}
  for _, c in ipairs(t) do if c == EOS then break end; out[#out + 1] = c end
  return out
end
local function hex(t) local o = {}; for _, v in ipairs(t) do o[#o + 1] = string.format("%02X", v) end; return table.concat(o, " ") end
local function swapSlots(i, j)
  if i == j then return end
  for o = 0, MON - 4, 4 do local t = F.r32(slot(i) + o); F.w32(slot(i) + o, F.r32(slot(j) + o)); F.w32(slot(j) + o, t) end
end

local function findTask(fn)
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (fn & ~1) then return a end
  end
  return nil
end
local function scriptLive()
  local p = F.r32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr)
  return F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN and p >= 0x08000000 and p < 0x0A000000
end
local function fieldFree() return F.ow() and not scriptLive() and F.r8(S.sLockFieldControls) == 0 end
local function yesNoUp() return findTask(S.Task_HandleYesNoInput) ~= nil end

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes, frames)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  for _ = 1, 300 do F.idle(2); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then break end end
  F.idle(frames or 6)
end
-- createmon 0, slot, species, level with gender, ability number and four moves.
local function createMon(slotId, species, level, gender, abilityNum, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = slotId
  le16(b, species); le16(b, level)
  local flags = (1 << 4) | (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20)
  if abilityNum then flags = flags | (1 << 3) end
  le32(b, flags)
  if abilityNum then le16(b, abilityNum) end
  le16(b, gender)
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function clearParty()
  for i = 0, 5 do for o = 0, MON - 4, 4 do F.w32(slot(i) + o, 0) end end
  F.w8(S.gPartiesCount, 0)
end
local function dropPartyFrom(n)
  for i = n, 5 do for o = 0, MON - 4, 4 do F.w32(slot(i) + o, 0) end end
  F.w8(S.gPartiesCount, n)
end
-- warp G N 0xFF x y; waitstate
local function warpXY(g, m, x, y, tag)
  for _ = 1, 3 do
    runScript({ 0x39, g, m, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 }, 2)
    for _ = 1, 600 do
      F.idle(2)
      local px, py = F.pos()
      if F.ow() and F.grp() == g and F.mapn() == m and px == x and py == y and fieldFree() then F.idle(30); return true end
    end
  end
  F.shot(tag .. "_warpfail")
  return false
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end

-- gStringVar4 as text.
local CH = {}
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
CH[0x00] = " "; CH[0xAB] = "!"; CH[0xAC] = "?"; CH[0xAD] = "."; CH[0xAE] = "-"; CH[0xB0] = "..."
CH[0xB4] = "'"; CH[0xB8] = ","; CH[0x1B] = "e"; CH[0xF0] = ":"; CH[0xB7] = "$"
CH[0xFE] = " "; CH[0xFA] = " "; CH[0xFB] = " "
local function text(base)
  base = base or S.gStringVar4
  local s, i = {}, 0
  while i < 400 do
    local c = F.r8(base + i)
    if c == 0xFF then break end
    if c == 0xFC then
      local k = F.r8(base + i + 1)
      i = i + ((k == 0x04) and 4 or (k == 0x0B or k == 0x10) and 3 or (k == 0x07 or k == 0x09 or k == 0x0A or k == 0x0F or k >= 0x15) and 1 or 2)
    else
      s[#s + 1] = CH[c] or "?"
    end
    i = i + 1
  end
  return (table.concat(s):gsub("%s+", " "))
end

local function converse(o)
  local answers = o.answers or {}
  local used, calm, last = 0, 0, nil
  o.said = o.said or {}
  o.prompts = o.prompts or {}
  F.w8(S.gStringVar4, 0xFF)
  local function note()
    local s = text()
    if s ~= last then last = s; if #s > 0 then o.said[#o.said + 1] = s end end
  end
  for f = 1, o.budget or 6000 do
    note()
    if F.reportCrash(o.tag or "converse") then return false end
    if not F.ow() and o.screens and o.screens[1] then
      o.prompts[#o.prompts + 1] = "screen"
      table.remove(o.screens, 1)()
      calm = 0
    elseif yesNoUp() then
      F.idle(10)
      used = used + 1
      if o.onPrompt then o.onPrompt(used) end
      local a = answers[used]
      o.prompts[#o.prompts + 1] = "yesno:" .. tostring(a)
      if a == "yes" then
        for _ = 1, 4 do if F.mcur() == 0 then break end F.press("Up", 2); F.idle(8) end
        F.press("A", 2)
      else
        F.press("B", 2)
      end
      for _ = 1, 120 do F.idle(1); if not yesNoUp() then break end end
      F.idle(20)
      calm = 0
    elseif fieldFree() then
      calm = calm + 1
      if calm >= 30 then return true end
      F.idle(1)
    else
      calm = 0
      if f % 16 == 0 then F.press("A", 2) else F.idle(1) end
    end
  end
  F.shot((o.tag or "converse"):gsub("%W", "_") .. "_stuck")
  return false
end
local function saidAll(o) return table.concat(o.said or {}, " | ") end
local function saidHas(o, s) return saidAll(o):upper():find(s:upper(), 1, true) ~= nil end

local function waitScreen(tag)
  for _ = 1, 240 do F.idle(1); if not F.ow() then break end end
  F.idle(150)
  F.shot(tag)
end
local function backToField()
  for _ = 1, 900 do F.idle(2); if F.ow() then break end end
  F.idle(30)
end
-- Choose party slot 0: the party menu opens on it.
local function pickLead(tag)
  return function()
    waitScreen(tag .. "_picker")
    F.press("A", 2); F.idle(50)
    F.press("A", 2)
    backToField()
  end
end
-- R Boxes, Withdraw on box 1 slot 1 and B bring that Pokemon in behind the `n` in the party;
-- then it is chosen.
local function pickBox(tag, n)
  return function()
    waitScreen(tag .. "_picker_box")
    withdrawThroughBoxes(n, tag)
    F.press("A", 2); F.idle(50)
    F.press("A", 2)
    backToField()
  end
end
local function pickCancel(tag)
  return function()
    waitScreen(tag .. "_picker_cancel")
    for _ = 1, 6 do
      if F.ow() then break end
      F.press("B", 2); F.idle(40)
      if not F.ow() and yesNoUp() then F.press("A", 2); F.idle(40) end
    end
    backToField()
  end
end
-- The naming screen (it opens empty for a nickname): `keys` is a list of presses, then Start (to
-- OK) and A.
local function naming(tag, keys)
  return function()
    waitScreen(tag .. "_naming")
    -- The first letter flips the keyboard to lower case with an animation that drops input, so
    -- every press waits it out.
    for _, k in ipairs(keys) do F.press(k, 2); F.idle(40) end
    F.idle(30)
    F.shot(tag .. "_typed")
    F.press("Start", 2); F.idle(40)
    F.press("A", 2)
    backToField()
  end
end
local function clearKeys(n) local t = {}; for i = 1, n do t[i] = "B" end; return t end

local REGIONS = {
  slateport = { tag = "slateport", map = { 9, 5 }, talk = { 7, 6 }, box = true, refusesTraded = true, offer = "better name", fine = "magnificent" },
  goldenrod = { tag = "goldenrod", map = { 84, 14 }, talk = { 4, 5 }, refusesTraded = false, offer = "better name" },
  lavender = { tag = "lavender", map = { 42, 4 }, talk = { 4, 5 }, refusesTraded = true, offer = "nicer name", fine = "truly impeccable" },
}

local function visit(r, tag, answers, screens)
  if not warpXY(r.map[1], r.map[2], r.talk[1], r.talk[2], tag) then return nil end
  F.face("Up"); F.idle(10)
  local o = { tag = tag, answers = answers, screens = screens }
  F.press("A", 2)
  local back = converse(o)
  F.L("  " .. tag .. " said: " .. saidAll(o) .. " | prompts=" .. table.concat(o.prompts, ","))
  F.check(tag .. ": control returns", back and fieldFree(), where())
  return o
end

local function region(r)
  local tag = r.tag
  clearParty()
  createMon(0, SPECIES_PIKACHU, 10, MON_MALE, nil, { MOVE_THUNDER_SHOCK })   -- own
  createMon(1, SPECIES_RATTATA, 5, MON_MALE, nil, { MOVE_TACKLE })           -- traded
  setOt(slot(1), (F.r32(slot(1) + 4) ~ 0x00010001))
  runScript({ 0x7A, SPECIES_PICHU & 0xFF, SPECIES_PICHU >> 8, 0x02 })        -- giveegg
  local ownPid, tradedPid, eggPid = F.r32(slot(0)), F.r32(slot(1)), F.r32(slot(2))
  local ownName = hex(nickname(slot(0)))
  local tradedName = hex(nickname(slot(1)))
  local function lead(pid) local i = findInParty(function(m) return m.pid == pid end); if i then swapSlots(0, i) end end
  local function own() local i = findInParty(function(m) return m.pid == ownPid end); return i and slot(i) end

  local o = visit(r, tag .. " no", { "no" }, {})
  if not o then return end
  F.check(tag .. ": NO at the first question ends politely", saidHas(o, "visit again"), saidAll(o))

  o = visit(r, tag .. " cancel", { "yes" }, { pickCancel(tag .. "_cancel") })
  F.check(tag .. ": backing out of the picker ends politely", o and saidHas(o, "visit again"), o and saidAll(o))
  F.check(tag .. ": nothing was renamed by backing out", hex(nickname(own())) == ownName, hex(nickname(own())))

  lead(eggPid)
  o = visit(r, tag .. " egg", { "yes" }, { pickLead(tag .. "_egg") })
  F.check(tag .. ": an Egg is merely an Egg", o and saidHas(o, "merely an EGG"), o and saidAll(o))

  lead(tradedPid)
  o = visit(r, tag .. " traded", { "yes", "no" }, { pickLead(tag .. "_traded") })
  if r.refusesTraded then
    F.check(tag .. ": another trainer's Pokemon has a fine name and no offer", o and saidHas(o, r.fine) and not saidHas(o, r.offer), o and saidAll(o))
  else
    F.check(tag .. ": the Johto rater offers to rename another trainer's Pokemon (HnS)", o and saidHas(o, r.offer), o and saidAll(o))
  end
  local ti = findInParty(function(m) return m.pid == tradedPid end)
  F.check(tag .. ": the traded Pokemon keeps its name", ti and hex(nickname(slot(ti))) == tradedName, ti and hex(nickname(slot(ti))))

  lead(ownPid)
  o = visit(r, tag .. " decline", { "yes", "no" }, { pickLead(tag .. "_decline") })
  F.check(tag .. ": NO to a better name keeps the name", o and saidHas(o, r.offer) and saidHas(o, "visit again") and hex(nickname(own())) == ownName,
    o and (saidAll(o) .. " name=" .. hex(nickname(own()))))

  o = visit(r, tag .. " same", { "yes", "yes" }, { pickLead(tag .. "_same"), naming(tag .. "_same", {}) })
  F.check(tag .. ": OK on the unchanged name is 'no different'", o and saidHas(o, "no different") and hex(nickname(own())) == ownName,
    o and (saidAll(o) .. " name=" .. hex(nickname(own()))))

  o = visit(r, tag .. " empty", { "yes", "yes" }, { pickLead(tag .. "_empty"), naming(tag .. "_empty", clearKeys(14)) })
  F.check(tag .. ": an emptied name keeps the old one", o and saidHas(o, "no different") and hex(nickname(own())) == ownName,
    o and (saidAll(o) .. " name=" .. hex(nickname(own()))))

  -- W is row 4, column 4 of the upper-case page; after it the keyboard is lower case, so twelve A
  -- presses type W and eleven w. The full name puts the cursor on OK.
  local keys = clearKeys(14)
  for _ = 1, 3 do keys[#keys + 1] = "Down" end
  for _ = 1, 3 do keys[#keys + 1] = "Right" end
  for _ = 1, 12 do keys[#keys + 1] = "A" end
  o = visit(r, tag .. " rename", { "yes", "yes" }, { pickLead(tag .. "_rename"), naming(tag .. "_rename", keys) })
  local wantT = { CHAR_W }
  for _ = 1, 11 do wantT[#wantT + 1] = CHAR_w end
  local want = hex(wantT)
  local mine = own()
  F.check(tag .. ": the twelve letters are the new nickname, the checksum holds", mine and hex(nickname(mine)) == want and boxInfo(mine).sum,
    mine and hex(nickname(mine)))
  F.check(tag .. ": the rater announces the new name", o and saidHas(o, "known as Wwwwwwwwwwww!") and saidHas(o, "better name than before"), o and saidAll(o))
  o = visit(r, tag .. " again", { "yes", "no" }, { pickLead(tag .. "_again") })
  F.check(tag .. ": a second visit quotes the twelve-letter name", o and saidHas(o, "Wwwwwwwwwwww, is it?"), o and saidAll(o))

  if r.box then
    -- A Pokemon in box 1, slot 1, withdrawn through R Boxes and renamed.
    createMon(partyCount(), SPECIES_RATTATA, 7, MON_MALE, nil, { MOVE_TACKLE })
    local n = partyCount() - 1
    F.w8(storageBase(), 0)
    for k = 0, 76, 4 do F.w32(boxSlot(0) + k, F.r32(slot(n) + k)) end
    dropPartyFrom(n)
    local boxPid = F.r32(boxSlot(0))
    local bkeys = clearKeys(14)
    for _ = 1, 3 do bkeys[#bkeys + 1] = "Down" end
    for _ = 1, 3 do bkeys[#bkeys + 1] = "Right" end
    for _ = 1, 2 do bkeys[#bkeys + 1] = "A" end
    o = visit(r, tag .. " box", { "yes", "yes" }, { pickBox(tag .. "_box", n), naming(tag .. "_box", bkeys) })
    local bi = boxInfo(slot(n))
    F.check(tag .. ": the boxed Pokemon, withdrawn to the party, is renamed Ww, checksum holds",
      F.r32(slot(n)) == boxPid and F.r32(boxSlot(0)) == 0 and hex(nickname(slot(n))) == hex({ CHAR_W, CHAR_w }) and bi.sum,
      hex(nickname(slot(n))) .. " " .. fmt(bi))
    F.check(tag .. ": the rater names the boxed Pokemon", o and saidHas(o, "known as Ww!"), o and saidAll(o))
    F.check(tag .. ": the rest of the party is untouched by the box rename", hex(nickname(own())) == want and partyCount() == n + 1,
      hex(nickname(own())))
  end
  F.check(tag .. ": party checksums hold", partyValid(), "")
  F.check(tag .. ": no crash", not F.crashScreen())
end

local want = os.getenv("PW_NR_REGION")
if not want or want == "" then
  want = nil
  for _, r in ipairs({ "slateport", "goldenrod", "lavender" }) do
    if CASE:lower():find(r, 1, true) then want = r end
  end
end
if not F.boot(HUB_GROUP) then F.finish() return end
flag(FLAG_SYS_POKEMON_GET, true)
flag(FLAG_SYS_B_DASH, true)
instantText()
for _, name in ipairs({ "slateport", "goldenrod", "lavender" }) do
  if not want or want == name then
    F.L("== " .. name)
    region(REGIONS[name])
    if F.reportCrash(name .. " end") then break end
  end
end
F.L(string.format("  frames used: %d", emu.framecount()))
F.finish()
