-- Forgetting a move reads the same on every screen: the battle engine's two lines.
--
-- Battle level-up and evolution print STRINGID_123POOF ("One...two...and...ta-da!") and
-- STRINGID_PKMNFORGOTMOVE ("X forgot MOVE..."). The owner chose that wording for every screen
-- (#1196), so the Bag's Rare Candy and TM teach, the summary's Move Relearner and a field move
-- tutor must print the same two lines, with the same pauses and sound.
--
-- Each case reaches the forget-move screen by real input, picks the first move, and reads every
-- message the game writes into gStringVar4 (field screens) and gDisplayedStringBattle (battle and
-- evolution) on every frame. Oracles: the first paragraph decodes to "One...two...and...ta-da!",
-- its raw bytes (pauses and PLAY_SE included) equal the battle's own first paragraph, the next
-- line decodes to "<name> forgot <move>...", the first move really was replaced, the party still
-- decodes with valid checksums, and control comes back. Screenshots: both lines on every path.
--
-- Cases (PW_FMW_ONLY=<name> runs one; default runs all, battle first so the field cases can
-- compare their raw bytes against it): battle, evo, bagcandy, bagtm, relearner, tutor.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "ForgetMoveWording")

local HUB_GROUP, MON = 100, S.Pokemon.size
local USM_ICO_PARTY, USM_ICO_BAG = 1, 2
local POCKET_ITEMS, POCKET_TMS = 0, 2
local ITEM_RARE_CANDY, ITEM_TM06 = 102, 587
local SPECIES_BULBASAUR, SPECIES_IVYSAUR, SPECIES_RATTATA, SPECIES_MEW = 1, 2, 19, 151
local MOVE_POUND, MOVE_VINE_WHIP, MOVE_TACKLE, MOVE_GROWL, MOVE_LEECH_SEED = 1, 22, 33, 45, 73
local MOVE_PSYCHIC, MOVE_FURY_CUTTER, MOVE_STOMPING_TANTRUM = 94, 210, 661
local REGION_HOENN = 3
local FLAG_SYS_POKEMON_GET = 0x948
local TUTOR_GROUP, TUTOR_MAP, TUTOR_X, TUTOR_Y = 6, 4, 9, 6   -- Verdanturf Pokemon Center, Fury Cutter
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 1, 2
local ONLY = os.getenv("PW_FMW_ONLY")
local LONG = "mmmmmmmmmmmm"                     -- the widest nickname the naming screen allows
local TADA = "One...two...and...ta-da!"

local function slot(i) return S.gParties + i * MON end

-- ---------------------------------------------------------------- party data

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
local function writeAll(a, w)
  local key = F.r32(a) ~ F.r32(a + 4)
  local sum = 0
  for i = 0, 11 do
    F.w32(a + 32 + i * 4, w[i] ~ key)
    sum = sum + (w[i] & 0xFFFF) + (w[i] >> 16)
  end
  F.w16(a + 28, sum & 0xFFFF)
end
local function checksumOk(i)
  local a = slot(i)
  local w = words(a)
  local sum = 0
  for k = 0, 11 do sum = sum + (w[k] & 0xFFFF) + (w[k] >> 16) end
  return (sum & 0xFFFF) == F.r16(a + 28)
end
local function moves(i)
  local w, o = words(slot(i))
  local s1 = o[1]
  return { w[s1] & 0x7FF, (w[s1] >> 16) & 0x7FF, w[s1 + 1] & 0x7FF, (w[s1 + 1] >> 16) & 0x7FF }
end
local function partyOk()
  local n = F.r8(S.gPartiesCount)
  for i = 0, n - 1 do if not checksumOk(i) then return false end end
  return n > 0
end

local function encode(str)
  local t = {}
  for k = 1, #str do
    local b = str:byte(k)
    if b >= 65 and b <= 90 then t[#t + 1] = 0xBB + b - 65
    elseif b >= 97 and b <= 122 then t[#t + 1] = 0xD5 + b - 97
    else t[#t + 1] = 0x00 end
  end
  return t
end

-- Run a few script bytes through the global script context (the debug menu has no createmon).
local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes, frames)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  F.idle(frames or 20)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end

-- createmon into the first free party slot: nature, EVs, IVs and four moves set.
local function createMon(species, level, mv)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  local flags = (1 << 0) | (1 << 2) | (1 << 21)
  for n = 5, 20 do flags = flags | (1 << n) end
  le32(b, flags)
  le16(b, 0)                                   -- no held item
  le16(b, 3)                                   -- Adamant
  for _ = 5, 10 do le16(b, 0) end
  for _ = 11, 16 do le16(b, 31) end
  for k = 1, 4 do le16(b, mv[k] or 0) end
  le16(b, 2)                                   -- never shiny
  b[#b + 1] = 0x02
  runScript(b)
end
local function clearParty()
  for i = 0, 5 do for o = 0, MON - 4, 4 do F.w32(slot(i) + o, 0) end end
  F.w8(S.gPartiesCount, 0)
end
local function setNickname(i, name)
  local a = slot(i)
  local t = encode(name)
  for k = 0, 9 do F.w8(a + 8 + k, t[k + 1] or 0xFF) end
  local w, o = words(a)
  local c11, c12 = t[11] or 0xFF, t[12] or 0xFF
  w[o[0] + 1] = (w[o[0] + 1] & ~(0xFF << 21)) | (c11 << 21)
  w[o[0] + 2] = (w[o[0] + 2] & ~(0xFF << 22)) | (c12 << 22)
  writeAll(a, w)
end
local function setExp(i, exp)
  local a = slot(i)
  local w, o = words(a)
  w[o[0] + 1] = (w[o[0] + 1] & ~0x1FFFFF) | exp
  writeAll(a, w)
end

-- ---------------------------------------------------------------- screens

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function freeOnField()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function onForgetScreen() return F.taskLive(S.Task_HandleReplaceMoveInput) end
local function onItemList() return F.taskLive(S.Task_BagMenu_HandleInput) end
local function inParty() return F.cb2() == (S.CB2_UpdatePartyMenu & ~1) end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function qtyKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function setPocket(p, id, qty)
  local ptr = F.r32(S.gBagPockets + p * S.BagPocket.stride)
  for s = 0, F.pocketCap(p) - 1 do F.w16(ptr + s * 4, 0); F.w16(ptr + s * 4 + 2, qtyKey()) end
  F.w16(ptr, id); F.w16(ptr + 2, qty ~ qtyKey())
end
local function openBag(pocket)
  F.w8(S.gBagPosition + 5, pocket)
  for p = 0, 4 do F.w16(S.gBagPosition + 8 + p * 2, 0); F.w16(S.gBagPosition + 18 + p * 2, 0) end
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_BAG) then return false end
  F.press("A", 2)
  for _ = 1, 150 do if onItemList() then F.idle(40); return true end F.idle(2) end
  return false
end
local function openParty()
  for _ = 1, 3 do
    F.press("Start", 2); F.idle(60)
    if F.selectStartIcon(USM_ICO_PARTY) then
      F.press("A", 2)
      for _ = 1, 200 do F.idle(3); if inParty() then break end end
      F.idle(60)
      if inParty() then return true end
    end
    for _ = 1, 20 do if freeOnField() then break end F.press("B", 2); F.idle(30) end
  end
  return false
end
-- Press B (with an A now and then for a Yes/No that only YES leaves) until the player is free.
local function backToField(tag)
  for i = 1, 4000 do
    if i % 30 == 0 and freeOnField() then return true end
    if F.reportCrash(tag) then return false end
    joypad.set((i % 24 < 2) and { B = true } or {})
    emu.frameadvance()
  end
  return freeOnField()
end

-- ---------------------------------------------------------------- message sampler

local CHARS = { [0x00] = " ", [0x1B] = "e", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xAE] = "-",
                [0xB0] = "...", [0xB1] = '"', [0xB2] = '"', [0xB3] = "'", [0xB4] = "'", [0xB8] = ",",
                [0xBA] = "/", [0xF0] = ":", [0xFE] = " ", [0xFA] = " ", [0x39] = " " }   -- 0x39 is NBSP
-- Argument bytes after each EXT_CTRL_CODE (0xFC); everything else takes none.
local EXT_ARGS = { [0x01] = 1, [0x02] = 1, [0x03] = 1, [0x04] = 3, [0x05] = 1, [0x06] = 1, [0x08] = 1,
                   [0x0B] = 2, [0x0C] = 1, [0x0D] = 1, [0x0E] = 1, [0x10] = 2, [0x11] = 1, [0x12] = 1,
                   [0x13] = 1, [0x14] = 1, [0x19] = 1 }

-- Split a message into paragraphs at \p. Each paragraph keeps its raw bytes (hex) and its text.
local function paragraphs(addr)
  local out, raw, txt = {}, {}, {}
  local i = 0
  local function close()
    out[#out + 1] = { raw = table.concat(raw, " "), text = (table.concat(txt):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")) }
    raw, txt = {}, {}
  end
  while i < 400 do
    local b = F.r8(addr + i)
    if b == 0xFF then break end
    if b == 0xFB then close(); i = i + 1
    else
      raw[#raw + 1] = string.format("%02X", b)
      if b == 0xFC then
        local c = F.r8(addr + i + 1)
        raw[#raw + 1] = string.format("%02X", c)
        for k = 1, EXT_ARGS[c] or 0 do raw[#raw + 1] = string.format("%02X", F.r8(addr + i + 1 + k)) end
        i = i + 2 + (EXT_ARGS[c] or 0)
      elseif b == 0xFD or b == 0xF7 or b == 0xF8 or b == 0xF9 then
        raw[#raw + 1] = string.format("%02X", F.r8(addr + i + 1)); i = i + 2
      else
        if b >= 0xA1 and b <= 0xAA then txt[#txt + 1] = string.char(48 + b - 0xA1)
        elseif b >= 0xBB and b <= 0xD4 then txt[#txt + 1] = string.char(65 + b - 0xBB)
        elseif b >= 0xD5 and b <= 0xEE then txt[#txt + 1] = string.char(97 + b - 0xD5)
        elseif CHARS[b] then txt[#txt + 1] = CHARS[b] end
        i = i + 1
      end
    end
  end
  if #raw > 0 then close() end
  return out
end

local function isPoof(t) return t:find("ta-da", 1, true) ~= nil or t:find("Poof", 1, true) ~= nil end
local function isForgot(t) return t:find(" forgot ", 1, true) ~= nil and t:find("forgotten", 1, true) == nil end

local events, queue = {}, {}
local learned = 0                      -- field messages that say "<name> learned <move>"
local battleRaw = nil                  -- the battle's own first paragraph, the reference for the rest
local last = {}
local function signature(a)
  return string.format("%08X%08X%08X%08X%08X%08X", F.r32(a), F.r32(a + 4), F.r32(a + 8), F.r32(a + 12),
    F.r32(a + 16), F.r32(a + 20))
end
local function sample()
  for _, a in ipairs({ S.gStringVar4, S.gDisplayedStringBattle }) do
    local sig = signature(a)
    if sig ~= last[a] then
      last[a] = sig
      local ps = paragraphs(a)
      local p1 = ps[1] and ps[1].text or ""
      if a == S.gStringVar4 and p1:find(" learned ", 1, true) then learned = learned + 1 end
      if isPoof(p1) then
        local e = { src = (a == S.gStringVar4) and "field" or "battle", raw1 = ps[1].raw, line1 = p1 }
        if ps[2] and isForgot(ps[2].text) then e.line2, e.inline = ps[2].text, true end
        events[#events + 1] = e
        queue[#queue + 1] = { e = e, stage = "line1" }
        F.L(string.format("    [%s] line 1: %s", e.src, p1))
        if e.line2 then F.L(string.format("    [%s] line 2: %s", e.src, e.line2)) end
      elseif isForgot(p1) and #events > 0 and events[#events].line2 == nil then
        events[#events].line2 = p1
        queue[#queue + 1] = { e = events[#events], stage = "line2" }
        F.L(string.format("    [%s] line 2: %s", (a == S.gStringVar4) and "field" or "battle", p1))
      end
    end
  end
end
local advance, frames = emu.frameadvance, 0
emu.frameadvance = function() advance(); frames = frames + 1; sample() end

-- Drive a flow with A presses, picking the first move on every forget-move screen and shooting
-- both lines of every forget message, until done() holds.
local function drive(tag, done, maxFrames, step)
  local first = #events + 1
  local i = 0
  while i < (maxFrames or 20000) do
    if F.reportCrash(tag) then return first end
    if done(first) and #queue == 0 then return first end
    local q = table.remove(queue, 1)
    if q then
      local n = #events - first + 1
      if q.stage == "line1" then
        F.idle(110); F.shot(string.format("%s_%d_line1", tag, n))
        if q.e.inline then F.press("A", 2); F.idle(40); F.shot(string.format("%s_%d_line2", tag, n)) end
        if q.e.inline or q.e.line2 == nil then F.press("A", 2) end
      else
        F.idle(40); F.shot(string.format("%s_%d_line2", tag, n)); F.press("A", 2)
      end
      i = i + 200
    elseif onForgetScreen() then
      F.idle(40); F.press("A", 2); F.idle(20); i = i + 62
    elseif step and step(i) then
      i = i + 1
    else
      joypad.set((i % 24 < 2) and { A = true } or {}); emu.frameadvance(); i = i + 1
    end
  end
  F.shot(tag .. "_timeout")
  return first
end

local function checkEvents(tag, first, name, gone)
  local e = events[first]
  F.check(tag .. ": a forget message was printed", e ~= nil, "events=" .. (#events - first + 1))
  if not e then return end
  F.check(tag .. ": line 1 reads \"" .. TADA .. "\"", e.line1 == TADA, "line1=" .. e.line1)
  local want = name .. " forgot " .. gone .. "..."
  F.check(tag .. ": line 2 reads \"" .. want .. "\"", e.line2 == want, "line2=" .. tostring(e.line2))
  for k = first + 1, #events do
    F.check(string.format("%s: forget message %d uses the same wording", tag, k - first + 1),
      events[k].line1 == TADA and events[k].line2 ~= nil and events[k].line2:find(name .. " forgot ", 1, true) == 1
        and events[k].line2:sub(-3) == "...", events[k].line1 .. " / " .. tostring(events[k].line2))
  end
  if e.src == "battle" and battleRaw == nil then battleRaw = e.raw1 end
  if battleRaw then
    F.check(tag .. ": line 1 has the battle's pauses and sound byte for byte", e.raw1 == battleRaw,
      "raw=" .. e.raw1 .. " battle=" .. battleRaw)
  else
    F.L("  " .. tag .. ": no battle reference captured in this run; raw comparison skipped")
  end
end

local function setup(species, level, mv, nick)
  clearParty()
  createMon(species, level, mv)
  if nick then setNickname(0, nick) end
  F.idle(30)
  F.L(string.format("  setup: species %d lv %d moves %s sum=%s", species, level, table.concat(moves(0), ","),
    tostring(checksumOk(0))))
end
local function forgotFirst(tag, gone)
  local m = moves(0)
  F.check(tag .. ": the first move was forgotten", m[1] ~= gone, table.concat(m, ","))
  F.check(tag .. ": the party still decodes", partyOk())
end

-- ---------------------------------------------------------------- cases

local CASES = {}

-- A wild battle a level-up away from two new moves (Bulbasaur 14 -> 15).
CASES.battle = function()
  setup(SPECIES_BULBASAUR, 14, { MOVE_VINE_WHIP, MOVE_GROWL, MOVE_LEECH_SEED, MOVE_TACKLE }, LONG)
  setExp(0, 2030)
  F.ensureFree()
  local b = { 0xB6 }; le16(b, SPECIES_RATTATA); b[#b + 1] = 2; le16(b, 0); le16(b, 0); b[#b + 1] = 0; le16(b, 0)
  b[#b + 1] = 0xB7; b[#b + 1] = 0x02
  runScript(b, 60)
  local first = drive("battle", function(f) return #events >= f and F.ow() and hasControl() end, 30000)
  F.check("battle: the battle was won", F.r8(S.gBattleOutcome) == 1, "outcome=" .. F.r8(S.gBattleOutcome))
  checkEvents("battle", first, LONG, "Vine Whip")
  forgotFirst("battle", MOVE_VINE_WHIP)
  F.check("battle: control returns", backToField("battle"))
end

-- A Rare Candy from the Bag takes Ivysaur to 32; the evolution scene's own move prompt follows.
CASES.evo = function()
  setup(SPECIES_IVYSAUR, 31, { MOVE_VINE_WHIP, MOVE_GROWL, MOVE_LEECH_SEED, MOVE_TACKLE })
  setPocket(POCKET_ITEMS, ITEM_RARE_CANDY, 1)
  F.ensureFree()
  F.check("evo: the bag opened", openBag(POCKET_ITEMS))
  local first = drive("evo", function(f) return #events >= f and onItemList() end, 30000)
  local e = events[first]
  F.check("evo: the message came from the evolution scene", e ~= nil and e.src == "battle",
    "src=" .. tostring(e and e.src))
  checkEvents("evo", first, "Venusaur", "Vine Whip")
  forgotFirst("evo", MOVE_VINE_WHIP)
  F.check("evo: control returns", backToField("evo"))
end

-- A Rare Candy from the Bag, the longest nickname and one of the widest move names.
CASES.bagcandy = function()
  setup(SPECIES_BULBASAUR, 14, { MOVE_STOMPING_TANTRUM, MOVE_GROWL, MOVE_LEECH_SEED, MOVE_TACKLE }, LONG)
  setPocket(POCKET_ITEMS, ITEM_RARE_CANDY, 1)
  F.ensureFree()
  F.check("bagcandy: the bag opened", openBag(POCKET_ITEMS))
  local first = drive("bagcandy", function(f) return #events >= f and onItemList() end, 20000)
  checkEvents("bagcandy", first, LONG, "Stomping Tantrum")
  forgotFirst("bagcandy", MOVE_STOMPING_TANTRUM)
  F.check("bagcandy: control returns", backToField("bagcandy"))
end

-- A TM from the Bag's TM pocket, with the species name (no nickname).
CASES.bagtm = function()
  setup(SPECIES_BULBASAUR, 20, { MOVE_VINE_WHIP, MOVE_GROWL, MOVE_LEECH_SEED, MOVE_TACKLE })
  setPocket(POCKET_TMS, ITEM_TM06, 1)
  F.ensureFree()
  F.check("bagtm: the bag opened on the TM pocket", openBag(POCKET_TMS))
  -- After a teach the bag stays on its party panel, where another A would teach again.
  local before = learned
  local first = drive("bagtm", function(f) return #events >= f and learned > before end, 20000)
  F.idle(60); F.shot("bagtm_learned")
  checkEvents("bagtm", first, "Bulbasaur", "Vine Whip")
  forgotFirst("bagtm", MOVE_VINE_WHIP)
  F.check("bagtm: control returns", backToField("bagtm"))
end

-- The summary's Move Relearner (Start on the moves page).
CASES.relearner = function()
  setup(SPECIES_BULBASAUR, 20, { MOVE_STOMPING_TANTRUM, MOVE_GROWL, MOVE_LEECH_SEED, MOVE_TACKLE }, LONG)
  F.ensureFree()
  F.check("relearner: the party opened", openParty())
  F.press("A", 2); F.idle(40); F.press("A", 2)
  for _ = 1, 300 do F.idle(1); if not inParty() and not F.ow() then break end end
  F.idle(120)
  F.press("Right", 2); F.idle(70); F.press("Right", 2); F.idle(70)
  F.press("Start", 2)
  for _ = 1, 400 do F.idle(1); if F.cb2() == (S.CB2_MoveRelearnerMain & ~1) then break end end
  F.idle(150)
  F.shot("relearner_list")
  F.check("relearner: the relearner opened", F.cb2() == (S.CB2_MoveRelearnerMain & ~1), string.format("cb2=%08X", F.cb2()))
  local before = learned
  local first = drive("relearner", function(f) return #events >= f and learned > before end, 20000)
  checkEvents("relearner", first, LONG, "Stomping Tantrum")
  forgotFirst("relearner", MOVE_STOMPING_TANTRUM)
  F.idle(120)
  F.press("B", 2); F.idle(60); F.press("A", 2); F.idle(200)
  F.check("relearner: control returns", backToField("relearner"))
end

-- A field move tutor (Verdanturf, Fury Cutter): the party chooser (#1265), which prints the lesson.
local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function warpToCoords(grp, map, x, y)
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(grp)); F.spin(d(map))
    F.press("A", 2)
    for _ = 1, 400 do
      F.w8(S.sWarpDestination + 2, 0xFF)
      F.w16(S.sWarpDestination + 4, x)
      F.w16(S.sWarpDestination + 6, y)
      F.idle(1)
      local px, py = F.pos()
      if F.ow() and F.grp() == grp and F.mapn() == map and px == x and py == y then F.idle(120); return true end
    end
    F.bOut(5)
  end
  return false
end
CASES.tutor = function()
  setup(SPECIES_MEW, 50, { MOVE_STOMPING_TANTRUM, MOVE_POUND, MOVE_PSYCHIC, MOVE_TACKLE }, LONG)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_HOENN)
  F.w32(S.gCurrentRegion, REGION_HOENN)
  if not F.check("tutor: stand before the Verdanturf tutor", warpToCoords(TUTOR_GROUP, TUTOR_MAP, TUTOR_X, TUTOR_Y)) then return end
  instantText()
  F.face("Right")
  F.press("A", 2)
  local chose = false
  local first = drive("tutor", function(f) return #events >= f and hasControl() end, 20000, function()
    if not chose and not F.ow() and not onForgetScreen() then
      chose = true
      F.idle(120); F.shot("tutor_chooser")
      F.press("A", 2); F.idle(45)                   -- the chooser opens on the lead
      return true
    end
    return false
  end)
  checkEvents("tutor", first, LONG, "Stomping Tantrum")
  local m = moves(0)
  F.check("tutor: Fury Cutter replaced the first move", m[1] == MOVE_FURY_CUTTER, table.concat(m, ","))
  F.check("tutor: the party still decodes", partyOk())
  F.check("tutor: control returns", backToField("tutor"))
end

local ORDER = { "battle", "evo", "bagcandy", "bagtm", "relearner", "tutor" }

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  do local b = { 0x29 }; le16(b, FLAG_SYS_POKEMON_GET); b[#b + 1] = 0x02; runScript(b) end   -- setflag: the party icon
  for _, name in ipairs(ORDER) do
    if not ONLY or ONLY == name then
      F.L("  case " .. name)
      instantText()
      CASES[name]()
    end
  end
  F.check("no crash screen", not F.crashScreen())
  F.L("  frames: " .. frames)
  F.finish()
end)
