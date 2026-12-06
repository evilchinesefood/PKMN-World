-- The four Egg gifts, played through each giver's own script: the Lavaridge Wynaut Egg (Hoenn),
-- Elm's aide's Togepi Egg in the Violet City Pokemon Center and the Route 34 Day Care son's Odd
-- Egg (Johto), and the Five Island Water Labyrinth gentleman's Togepi Egg (Kanto).
--
-- Each giver is talked to with six in the party (A to every line, then a seeded mash), refused
-- (NO, a lead below full friendship, or B out of the Odd Egg question) and asked again, taken,
-- and asked a second time. Then with an empty party, the state a hub crossing leaves when it
-- boxes another campaign's team; and across a save and soft reset: an Egg taken after the save
-- and reset away must take its flag with it, and one taken and saved must come back with it.
-- The Odd Egg is also refused with every PC box full, and Elm's aide gives his Egg while the
-- Items pocket is full, so the EXP. SHARE he adds must wait for a second talk that gives no Egg.
--
-- Every scenario asserts the line the giver says, the giver's flag, that exactly the expected
-- party slot changed (and no box slot), that the Egg is an Egg of the right species with the
-- player as its trainer, no crash screen, control back and a walkable field.
--
-- Setup is debug-side only: the party from `createmon`, the flags each giver waits on, the
-- region, and a coordinate warp next to the giver. Facing the giver, every press is real input.
--
-- `PW_EGG_ONLY=<text>` runs matching givers, `PW_EGG_SEED=<n>` reseeds the mashes.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "EggGiftOfferEdges")

local HUB = 100
local BOXES, PER_BOX = 14, 30
local SLOTS = BOXES * PER_BOX
local BOX_MON = S.BoxPokemon.size
local MON = S.Pokemon.size
local PARTY_SIZE = 6
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local REGION_KANTO, REGION_JOHTO, REGION_HOENN = 1, 2, 3
local TEXT_MID, TEXT_INSTANT = 1, 3
local FLAG_SYS_POKEMON_GET = 0x948
local ITEM_POTION, ITEM_EXP_SHARE = 13, 461
local USM_ICO_SAVE = 7
local SAVE_SENTINEL = 0xBEEF
local ONLY = os.getenv("PW_EGG_ONLY") or ""
local SEED = tonumber(os.getenv("PW_EGG_SEED") or "") or 0xE66

-- ---- memory -------------------------------------------------------------------------------------
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function partyCount() return F.r8(S.gPartiesCount) end
local function storage() return F.r32(S.gPokemonStoragePtr) end
local function boxAddr(i) return storage() + 4 + i * BOX_MON end
local function partyAddr(i) return S.gParties + i * MON end
local function occupied(a) return F.r32(a) ~= 0 or F.r32(a + 4) ~= 0 end
local function blob(a, n)
  local t = {}
  for o = 0, n - 4, 4 do t[#t + 1] = string.pack("<I4", F.r32(a + o)) end
  return table.concat(t)
end
local function putBlob(a, s) for o = 0, #s - 4, 4 do F.w32(a + o, string.unpack("<I4", s, o + 1)) end end
local function boxCount() local n = 0; for i = 0, SLOTS - 1 do if occupied(boxAddr(i)) then n = n + 1 end end; return n end
local function snapshot()
  local s = { party = {}, box = {}, count = partyCount() }
  for i = 0, PARTY_SIZE - 1 do s.party[i] = blob(partyAddr(i), MON) end
  for i = 0, SLOTS - 1 do s.box[i] = blob(boxAddr(i), BOX_MON) end
  return s
end
local function changed(snap)
  local out = {}
  if partyCount() ~= snap.count then out[#out + 1] = "count " .. snap.count .. "->" .. partyCount() end
  for i = 0, PARTY_SIZE - 1 do if blob(partyAddr(i), MON) ~= snap.party[i] then out[#out + 1] = "party " .. i end end
  for i = 0, SLOTS - 1 do if blob(boxAddr(i), BOX_MON) ~= snap.box[i] then out[#out + 1] = "box " .. i end end
  return table.concat(out, ",")
end

local function order(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end
-- struct PokemonSubstruct0: word 0 species:11; word 2 ppBonuses:8 friendship:8. Substruct 3 word 1
-- bit 30 is isEgg.
local function decode(a)
  local pers, otid = F.r32(a), F.r32(a + 4)
  local key = pers ~ otid
  local w = {}
  for i = 0, 11 do w[i] = F.r32(a + 32 + i * 4) ~ key end
  local sum = 0
  for i = 0, 11 do sum = sum + (w[i] & 0xFFFF) + (w[i] >> 16) end
  local o = order(pers)
  return {
    species = w[o[0]] & 0x7FF,
    friendship = (w[o[0] + 2] >> 8) & 0xFF,
    egg = ((w[o[3] + 1] >> 30) & 1) == 1,
    otid = otid,
    ok = (sum & 0xFFFF) == F.r16(a + 28),
    words = w, o = o,
  }
end
local function setFriendship(i, value)
  local a = partyAddr(i)
  local m = decode(a)
  m.words[m.o[0] + 2] = (m.words[m.o[0] + 2] & ~0xFF00) | ((value & 0xFF) << 8)
  local key = F.r32(a) ~ F.r32(a + 4)
  local sum = 0
  for k = 0, 11 do
    local v = m.words[k] & 0xFFFFFFFF
    sum = sum + (v & 0xFFFF) + (v >> 16)
    F.w32(a + 32 + k * 4, v ~ key)
  end
  F.w16(a + 28, sum & 0xFFFF)
end
local function playerId()
  local a = F.sb2() + 0x0A
  return F.r8(a) | (F.r8(a + 1) << 8) | (F.r8(a + 2) << 16) | (F.r8(a + 3) << 24)
end

local function flag(id)
  if id >= 0x6000 then
    local off = id - 0x6000
    return (F.r8(F.sb3() + S.SaveBlock3.johtoFlags + off // 8) & (1 << (off % 8))) ~= 0
  end
  return (F.r8(F.sb1() + S.SaveBlock1.flags + id // 8) & (1 << (id % 8))) ~= 0
end
local function setRegion(r)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, r)
  F.w32(S.gCurrentRegion, r)
end
local function setTextSpeed(v)
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | v)
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function awaitControl(n)
  local steady = 0
  for i = 1, n or 900 do
    if hasControl() then steady = steady + 1 else steady = 0 end
    if steady >= 20 then return true end
    emu.frameadvance()
  end
  return false
end
local function yesNoUp()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    local fn = F.r32(a + S.Task.func) & 0xFFFFFFFE
    if F.r8(a + S.Task.isActive) ~= 0 and fn == S.Task_HandleYesNoInput then return true end
  end
  return false
end
local function easyChat() return F.cb2() == (S.CB2_EasyChatScreen & ~1) and F.r32(S.sEasyChatScreen) ~= 0 end

-- Bag: only the quantity is XORed with the low half of the encryption key.
local function qtyKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function fillPocket(p, id)
  local ptr, cap = pocketPtr(p), F.pocketCap(p)
  for s = 0, cap - 1 do
    F.w16(ptr + s * 4, id or 0)
    F.w16(ptr + s * 4 + 2, (id and 1 or 0) ~ qtyKey())
  end
end

-- ---- injected scripts (setup only) --------------------------------------------------------------
local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 300 do F.idle(1); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then break end end
end
local function setflag(id) local b = { 0x29 }; le16(b, id); b[#b + 1] = 0x02; runScript(b) end
local function clearflag(id) local b = { 0x2A }; le16(b, id); b[#b + 1] = 0x02; runScript(b) end
local function createmon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, k == 1 and 33 or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function warp(g, n, x, y)
  for _ = 1, 30 do
    if hasControl() then break end
    F.press("B", 2); F.idle(20)
  end
  local b = { 0x39, g, n, 0xFF }; le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and hasControl() then F.idle(30); return true end
  end
  return false
end

-- ---- text ---------------------------------------------------------------------------------------
local CH = { [0x00] = " ", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xAE] = "-", [0xB4] = "'", [0xB8] = ",", [0x1B] = "E" }
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(65 + i) end
local function shownText()
  local s = {}
  for i = 0, 239 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    s[#s + 1] = CH[c] or " "
  end
  return (table.concat(s):gsub("%s+", " "))
end
local function saidAny(said, pattern)
  for _, s in ipairs(said) do if s:find(pattern, 1, true) then return true end end
  return false
end

-- ---- party setups -------------------------------------------------------------------------------
local FILLERS = {}
local function setParty(n)
  for i = 0, PARTY_SIZE - 1 do
    if i < n then putBlob(partyAddr(i), FILLERS[i]) else putBlob(partyAddr(i), string.rep("\0", MON)) end
  end
  F.w8(S.gPartiesCount, n)
end

-- ---- talking ------------------------------------------------------------------------------------
local rngState = 1
local function seedFor(tag)
  local h = SEED
  for i = 1, #tag do h = (h * 31 + tag:byte(i)) & 0x7FFFFFFF end
  rngState = h ~= 0 and h or 1
end
local function rnd(n)
  rngState = (rngState * 1103515245 + 12345) & 0x7FFFFFFF
  return (rngState >> 8) % n
end
local MASH = { "A", "A", "A", "B", "Up", "Down", "Left", "Right", "L", "R", "Start", "Select" }

-- The Odd Egg answers, in Easy Chat words (group << 9 | index), as JohtoTradeOddEgg writes them.
local function ec(group, index) return (group << 9) | index end
local ELEKID_ANSWER = { ec(5, 22), ec(1, 14), ec(2, 57), ec(2, 49) } -- BABE POKEMON ELECTRIC STATIC
local EASY_CHAT_PHRASE = 0x3C

-- `answers` is consumed one entry per Yes/No box: "yes" presses A, "no" presses B. In the Odd Egg
-- question, `chat` = "answer" writes the Elekid answer into the open phrase (what the word picker
-- does) and confirms it with Start and A; "cancel" leaves with B and answers Yes to "Quit editing?".
-- `mode` "mash" replaces all of that with a seeded mash, only while the giver's script runs.
local function talk(site, opts)
  local answers, chat, mode = opts.answers or {}, opts.chat, opts.mode or "answer"
  local nextAnswer = 1
  F.face(site.face)
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  local said, last, crashed, started, chatDone, chatFrames = {}, nil, false, false, false, 0
  local yesNoSeen = 0
  for i = 1, 12000 do
    if i % 30 == 0 and F.reportCrash(site.tag) then crashed = true; break end
    local s = shownText()
    if s ~= last then last = s; if #s > 0 then said[#said + 1] = s end end
    local live = F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN
    if live then started = true end
    if (started or i > 120) and hasControl() then break end
    local btn
    if mode == "mash" then
      if easyChat() then chatFrames = chatFrames + 1 end
      if chatFrames > 2400 and easyChat() then
        btn = (i % 40 < 20) and "B" or ((i % 40 == 30) and "A" or nil)
      elseif live and rnd(4) == 0 then
        btn = MASH[rnd(#MASH) + 1]
      elseif started and not live and i % 20 == 0 then
        btn = "B" -- a stray Start after the script let go opened the menu: close it
      end
    elseif easyChat() then
      if not chatDone then
        F.idle(120)
        F.shot(site.tag .. "_question_" .. chat)
        if chat == "answer" then
          local p = F.r32(S.sEasyChatScreen) + EASY_CHAT_PHRASE
          for k = 1, 4 do F.w16(p + (k - 1) * 2, ELEKID_ANSWER[k]) end
          F.press("Start", 2); F.idle(60); F.press("A", 2); F.idle(60)
        else
          -- "Quit editing?" opens on No.
          F.press("B", 2); F.idle(60); F.press("Up", 2); F.idle(20); F.shot(site.tag .. "_quit_prompt")
          F.press("A", 2); F.idle(60)
        end
        chatDone = true
      end
    elseif yesNoUp() then
      if yesNoSeen < nextAnswer then yesNoSeen = nextAnswer; F.idle(20) end
      local a = answers[nextAnswer]
      btn = (a == "no") and "B" or "A"
      nextAnswer = nextAnswer + 1
      joypad.set({ [btn] = true }); emu.frameadvance(); emu.frameadvance()
      for _ = 1, 120 do if not yesNoUp() then break end; F.idle(1) end
      btn = nil
    elseif i % 20 == 0 then
      btn = F.ow() and "A" or ((i % 40 == 0) and "Start" or "A")
    end
    joypad.set(btn and { [btn] = true } or {})
    emu.frameadvance()
  end
  joypad.set({})
  for _ = 1, 20 do
    if hasControl() then break end
    F.press("B", 2); F.idle(20)
  end
  F.idle(20)
  return said, hasControl() and not crashed, nextAnswer - 1
end

-- ---- save and soft reset ------------------------------------------------------------------------
local function saveNow()
  for try = 1, 3 do
    awaitControl(1800)
    F.w16(S.gSaveAttemptStatus, SAVE_SENTINEL)
    F.press("Start", 2); F.idle(60)
    if F.selectStartIcon(USM_ICO_SAVE) then
      for i = 1, 3000 do
        if F.r16(S.gSaveAttemptStatus) ~= SAVE_SENTINEL then
          F.idle(30)
          for _ = 1, 6 do F.press("B", 2); F.idle(20) end
          if F.r16(S.gSaveAttemptStatus) == 1 then return awaitControl(900) end
          break
        end
        if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
        emu.frameadvance()
      end
    end
    F.L("  save attempt " .. try .. " failed")
    for _ = 1, 6 do F.press("B", 2); F.idle(20) end
  end
  return false
end
local function resetAndContinue(site)
  local before = F.cb2()
  for held = 1, 600 do
    joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance()
    if held >= 10 and F.cb2() ~= before then break end
  end
  joypad.set({})
  F.idle(60)
  return F.boot(site.g, true) and awaitControl(1200)
end

-- ---- the givers ---------------------------------------------------------------------------------
-- `refusal` is the full-party line, `decline` the refused offer, `received` the gift line and
-- `after` what the giver says once the Egg is given.
local SITES = {
  { tag = "wynaut", name = "Lavaridge Wynaut Egg", region = REGION_HOENN, g = 0, n = 12, at = { 4, 8 }, face = "Up",
    species = 360, flag = 0x10A,
    refusal = "NO ROOM FOR THIS EGG", decline = "AS YOU WISH", received = "RECEIVED THE EGG",
    after = "EVERY SO OFTEN, AN EGG WILL BE FOUND",
    prep = function() clearflag(0x10A) end,
    declineOpts = { answers = { "no" } }, acceptOpts = { answers = { "yes" } } },
  -- The aide asks Yes/No; every NO asks again ("B-but..."), so two NOs and a YES end in the gift.
  { tag = "violet", name = "Elm's aide's Togepi Egg", region = REGION_JOHTO, g = 78, n = 4, at = { 9, 5 }, face = "Up",
    species = 175, flag = 0x602F,
    refusal = "MAKE ROOM IN YOUR PARTY", decline = "B-BUT", received = "RECEIVED THE EGG",
    after = "WON'T HATCH UNTIL IT GROWS IN THE EGG",
    prep = function() clearflag(0x6016); clearflag(0x602F); fillPocket(0, nil) end,
    declineThenTake = true,
    declineOpts = { answers = { "no", "no", "yes" } }, acceptOpts = { answers = { "yes" } } },
  -- No Yes/No: a lead below 255 friendship is the refusal, a full party sets
  -- FLAG_NO_ROOM_FOR_TOGEPI_EGG and the next talk skips the friendship check.
  { tag = "sevii", name = "Water Labyrinth Togepi Egg", region = REGION_KANTO, g = 37, n = 51, at = { 14, 12 }, face = "Up",
    species = 175, flag = 0xD1A, noRoomFlag = 0xD1B,
    refusal = "SPACE FOR THIS IN YOUR PARTY", decline = "I SEE, I SEE", received = "RECEIVED AN EGG FROM THE MAN",
    after = "GLAD I MET SOMEONE LIKE YOU",
    prep = function() clearflag(0xD1A); clearflag(0xD1B) end,
    lead = function(fr) setFriendship(0, fr) end,
    declineOpts = {}, acceptOpts = {} },
  { tag = "oddegg", name = "Route 34 Odd Egg", region = REGION_JOHTO, g = 81, n = 5, at = { 9, 3 }, face = "Right",
    species = 239, flag = 0x608D,
    refusal = "CAN'T CARRY ANOTHER", decline = "THIS EGG ISN'T FOR YOU", received = "RECEIVED THE ODD EGG",
    after = "WE SEE A LOT OF THOSE EGGS",
    prep = function() clearflag(0x608D) end,
    declineOpts = { chat = "cancel" }, acceptOpts = { chat = "answer" } },
}

local function reach(site, tag, region)
  site.prep()
  setRegion(region or site.region)
  if not F.check(tag .. ": reach the giver", warp(site.g, site.n, site.at[1], site.at[2]), where()) then
    F.shot(site.tag .. "_nowarp")
    return false
  end
  return true
end
local function walkable(tag)
  local moved = false
  for _, dir in ipairs({ "Down", "Left", "Right", "Up" }) do
    if F.step(dir) then moved = true; break end
  end
  F.check(tag .. ": the field is walkable", moved, where())
end
local function logSaid(tag, said) F.L("  " .. tag .. " said: " .. table.concat(said, " | ")) end

-- Nothing given: no Pokemon moved, the flag is clear, the giver said `line`.
local function expectNothing(tag, site, snap, said, back, line)
  logSaid(tag, said)
  F.check(tag .. ": control returns", back, where())
  local diff = changed(snap)
  F.check(tag .. ": no Pokemon is added or changed", diff == "", diff)
  F.check(tag .. ": the gift flag stays clear", not flag(site.flag))
  if line then F.check(tag .. ": the giver says \"" .. line .. "\"", saidAny(said, line), table.concat(said, " | ")) end
end
-- The Egg landed in party slot `slot` and nowhere else.
local function expectEgg(tag, site, snap, said, back, slot)
  logSaid(tag, said)
  F.check(tag .. ": control returns", back, where())
  local diff = changed(snap)
  local want = string.format("count %d->%d,party %d", slot, slot + 1, slot)
  F.check(tag .. ": the Egg fills party slot " .. (slot + 1) .. " and nothing else changes", diff == want, diff)
  local m = decode(partyAddr(slot))
  F.check(tag .. ": it is an Egg of the right species with the player as trainer",
    m.ok and m.egg and m.species == site.species and m.otid == playerId(),
    string.format("ok=%s egg=%s species=%d otid=%08X player=%08X", tostring(m.ok), tostring(m.egg), m.species, m.otid, playerId()))
  F.check(tag .. ": the gift flag is set", flag(site.flag))
  F.check(tag .. ": the giver says \"" .. site.received .. "\"", saidAny(said, site.received), table.concat(said, " | "))
end

local function playSite(site)
  local T = site.tag
  F.L("== " .. site.name .. " ==")

  -- 1. Six in the party, A to everything, at Mid text.
  setParty(6)
  if site.lead then site.lead(255) end
  setTextSpeed(TEXT_MID)
  if reach(site, T .. " full party") then
    local snap = snapshot()
    local said, back = talk(site, site.acceptOpts)
    F.shot(T .. "_full_party")
    expectNothing(T .. " full party", site, snap, said, back, site.refusal)
    if site.noRoomFlag then F.check(T .. " full party: the refusal is remembered", flag(site.noRoomFlag)) end
    walkable(T .. " full party")
  end

  -- 2. Six in the party under a seeded mash, Instant text.
  setTextSpeed(TEXT_INSTANT)
  if reach(site, T .. " full party mash") then
    if site.lead then site.lead(255) end
    local snap = snapshot()
    seedFor(T .. "full")
    local said, back = talk(site, { mode = "mash" })
    expectNothing(T .. " full party mash", site, snap, said, back, nil)
    walkable(T .. " full party mash")
  end

  -- 3. Refused, then asked again. Five in the party.
  setParty(5)
  if reach(site, T .. " refuse") then
    if site.lead then site.lead(254) end
    local snap = snapshot()
    local said, back, prompts = talk(site, site.declineOpts)
    if site.declineThenTake then
      F.check(T .. " refuse: every NO asks again", prompts == 3, "Yes/No boxes answered: " .. prompts)
      F.check(T .. " refuse: the aide pleads", saidAny(said, site.decline), table.concat(said, " | "))
      expectEgg(T .. " refuse twice then YES", site, snap, said, back, 5)
    else
      expectNothing(T .. " refuse", site, snap, said, back, site.decline)
      snap = snapshot()
      if site.lead then site.lead(255); snap = snapshot() end
      said, back = talk(site, site.acceptOpts)
      expectEgg(T .. " asked again", site, snap, said, back, 5)
    end
    F.shot(T .. "_taken")
    -- 4. Asked a second time.
    snap = snapshot()
    said, back = talk(site, site.acceptOpts)
    logSaid(T .. " second talk", said)
    F.check(T .. " second talk: control returns", back, where())
    local diff = changed(snap)
    F.check(T .. " second talk: no second Egg, nothing changes", diff == "", diff)
    F.check(T .. " second talk: the giver says \"" .. site.after .. "\"", saidAny(said, site.after), table.concat(said, " | "))
    walkable(T .. " second talk")
  end

  -- 5. An empty party: another campaign's team boxed by the hub crossing.
  setParty(0)
  if reach(site, T .. " empty party") then
    if site.noRoomFlag then setflag(site.noRoomFlag) end
    local snap = snapshot()
    local said, back = talk(site, site.acceptOpts)
    expectEgg(T .. " empty party", site, snap, said, back, 0)
    F.idle(30)
    F.shot(T .. "_egg_alone")
    walkable(T .. " empty party")
    F.shot(T .. "_egg_alone_walked")
  end

  -- 5b. Five in the party on a save whose campaign is another region's.
  setParty(5)
  local other = site.region % 3 + 1
  if reach(site, T .. " campaign " .. other, other) then
    if site.lead then site.lead(255) end
    local snap = snapshot()
    local said, back = talk(site, site.acceptOpts)
    expectEgg(T .. " campaign " .. other, site, snap, said, back, 5)
    F.check(T .. " campaign " .. other .. ": the campaign region is kept", F.r8(F.sb2() + S.SaveBlock2.currentRegion) == other)
  end

  -- 6. Saved before the gift: an Egg taken and reset away takes its flag with it; taken and saved,
  -- it comes back with it.
  setParty(5)
  if reach(site, T .. " reset") then
    if site.lead then site.lead(255) end
    if F.check(T .. " reset: saved before the gift", saveNow(), where()) then
      local saved = snapshot()
      local said, back = talk(site, site.acceptOpts)
      F.check(T .. " reset: the Egg was given before the reset", back and flag(site.flag) and partyCount() == 6,
        table.concat(said, " | "))
      if F.check(T .. " reset: continued after a soft reset", resetAndContinue(site), where()) then
        local diff = changed(saved)
        F.check(T .. " reset: the party is the saved one, no Egg", diff == "", diff)
        F.check(T .. " reset: the flag went back with it", not flag(site.flag))
        local snap = snapshot()
        said, back = talk(site, site.acceptOpts)
        expectEgg(T .. " reset: taken again", site, snap, said, back, 5)
        local taken = snapshot()
        if F.check(T .. " reset: saved with the Egg", saveNow(), where())
          and F.check(T .. " reset: continued again", resetAndContinue(site), where()) then
          diff = changed(taken)
          F.check(T .. " reset: the saved Egg comes back", diff == "", diff)
          F.check(T .. " reset: the saved flag comes back", flag(site.flag))
        end
      end
    end
  end

  -- 7. Five in the party under a seeded mash: given once, or not at all.
  setParty(5)
  if reach(site, T .. " mash") then
    if site.lead then site.lead(255) end
    local snap = snapshot()
    seedFor(T .. "five")
    local said, back = talk(site, { mode = "mash" })
    logSaid(T .. " mash", said)
    F.check(T .. " mash: control returns", back, where())
    local diff = changed(snap)
    local given = flag(site.flag)
    F.check(T .. " mash: the Egg and the flag agree", (given and diff == "count 5->6,party 5") or (not given and diff == ""),
      "given=" .. tostring(given) .. " diff=" .. diff)
    if given then
      local m = decode(partyAddr(5))
      F.check(T .. " mash: the Egg is whole", m.ok and m.egg and m.species == site.species, "species=" .. m.species)
    end
    walkable(T .. " mash")
  end
end

-- Elm's aide with the Items pocket full: the Egg is given, the EXP. SHARE is not, and he stays;
-- the next talk offers only the EXP. SHARE.
local function violetBagFull(site)
  local T = "violet bag full"
  setParty(5)
  if not reach(site, T) then return end
  fillPocket(0, ITEM_POTION)
  local snap = snapshot()
  local said, back = talk(site, site.acceptOpts)
  expectEgg(T, site, snap, said, back, 5)
  F.check(T .. ": the bag is full, so no EXP. SHARE", F.itemCount(ITEM_EXP_SHARE) == 0)
  F.check(T .. ": the aide stays to try again", not flag(0x6016))
  F.check(T .. ": the full bag is reported", saidAny(said, "THE BAG IS FULL"), table.concat(said, " | "))
  fillPocket(0, nil)
  snap = snapshot()
  said, back = talk(site, site.acceptOpts)
  logSaid(T .. " again", said)
  F.check(T .. " again: control returns", back, where())
  local diff = changed(snap)
  F.check(T .. " again: no second Egg", diff == "", diff)
  F.check(T .. " again: the EXP. SHARE is given", F.itemCount(ITEM_EXP_SHARE) == 1, "count=" .. F.itemCount(ITEM_EXP_SHARE))
  F.check(T .. " again: the aide leaves", flag(0x6016))
  walkable(T)
end

-- The Odd Egg with six in the party and every box full.
local function oddEggStorageFull(site)
  local T = "oddegg storage full"
  setParty(6)
  if not reach(site, T) then return end
  local snap = snapshot()
  local said, back = talk(site, site.acceptOpts)
  expectNothing(T, site, snap, said, back, site.refusal)
  F.check(T .. ": no Easy Chat question was asked", not saidAny(said, "HOW DO YOU FEEL"), table.concat(said, " | "))
  walkable(T)
end

F.run(function()
  if not F.boot(HUB) then F.check("fresh boot", false); F.finish(); return end
  setflag(FLAG_SYS_POKEMON_GET)
  for _, sp in ipairs({ 16, 19, 21, 10, 13, 41 }) do createmon(sp, 10) end
  F.check("setup: a party of six distinct Pokemon", partyCount() == 6, "count=" .. partyCount())
  for i = 0, PARTY_SIZE - 1 do FILLERS[i] = blob(partyAddr(i), MON) end

  for _, site in ipairs(SITES) do
    if ONLY == "" or site.tag:find(ONLY, 1, true) then
      playSite(site)
      if site.tag == "violet" then violetBagFull(site) end
    end
  end

  if ONLY == "" or ("oddegg"):find(ONLY, 1, true) then
    setParty(6)
    F.check("setup: debug Fill PC Boxes Fast fills all 420 slots", (function()
      F.dbg(); F.idle(60)
      for i, row in ipairs({ 1, 1, 0 }) do
        for _ = 1, row do F.press("Down", 3); F.idle(16) end
        F.press("A", 3); F.idle(i == 3 and 240 or 60)
      end
      for _ = 1, 20 do F.press("B", 3); F.idle(20) end
      return boxCount() == SLOTS
    end)(), "boxed=" .. boxCount())
    oddEggStorageFull(SITES[4])
  end

  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
