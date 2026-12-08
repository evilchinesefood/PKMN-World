-- The SwSh summary screen opened on an Egg from every place that reaches one: the party menu, a PC
-- box, the Day Care pickers of Route 117 and Route 34, and the boxes that R opens from the Route 34
-- picker.
--
-- An Egg's summary has the Info page only: Left, Right, L and R keep it there, A offers no title and
-- START no rename. Up and Down on the Info page step through every member, Eggs included (the party
-- list wraps, a box list does not); on any other page they skip the Eggs. Each path opens an Egg's
-- summary by real input, tries every button, walks the list from the Info page and a Skills page,
-- runs a seeded mash of every button but B, START and SELECT (an Egg shown on any page but Info
-- fails it), leaves with B and checks where it lands.
--
--   party:     Start, party, the Togepi Egg, SUMMARY; back on the party menu at the member last shown.
--   pc:        the Violet City PC, Move Pokemon, the boxed Egg, SUMMARY; back in the box.
--   daycare:   Route 117 asks with the box picker (`chooseboxmon SELECT_PC_MON_DAYCARE`). An Egg is
--              greyed and A on it opens nothing, before and after a summary, so its summary is
--              reached with Up from boxed Lapras's. B cancels with nothing taken; Select deposits
--              Lapras from the box, never an Egg.
--   daycare34: Route 34 asks with the party picker, where an Egg's only action is SUMMARY. B cancels;
--              A on Marill deposits it. Then R opens the boxes from the picker, the boxed Egg's
--              summary is viewed there, and leaving the boxes reopens the Day Care picker, which
--              still deposits Marill.
--
-- Which member the summary shows, its page and its own index fields are read from the summary's
-- heap struct, found by its copy of the Pokemon, never from the screen. Every path asserts no crash
-- screen, Eggs byte for byte and the rest by personality, species and checksum unless it deposits,
-- and control back on a walkable field.
--
-- Setup is debug-side (party, Eggs, box 1, warps onto the PC or the counter). Every press after
-- that is real input. `PW_ESE_ONLY=<party|pc|daycare|daycare34>` runs one section, `PW_ESE_SEED=<n>`
-- reseeds the mashes.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "EggSummaryEntryPoints"
local F = require("lib").new(S, CASE)

local HUB = 100
local MON = S.Pokemon.size
local BOXMON = S.BoxPokemon.size
local PARTY_SIZE = 6
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local REGION_JOHTO, REGION_HOENN = 2, 3
local TEXT_MID = 1
local FLAG_SYS_POKEMON_GET = 0x948
local DAYCARE_MON = 140
local SPECIES_TOGEPI, SPECIES_PICHU, SPECIES_LAPRAS, SPECIES_MARILL = 175, 172, 131, 183
local SPECIES_EGG = S.SPECIES_EGG or 0
local ONLY = os.getenv("PW_ESE_ONLY") or ""
local SEED = tonumber(os.getenv("PW_ESE_SEED") or "") or 0xE55E
local function want(s) return ONLY == "" or ONLY == s end

-- ---- memory -------------------------------------------------------------------------------------
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function partyCount() return F.r8(S.gPartiesCount) end
local function slot(i) return S.gParties + i * MON end
local function boxSlot(i) return F.r32(S.gPokemonStoragePtr) + 4 + i * BOXMON end
local function dcMon(i) return F.sb1() + S.SaveBlock1.daycare + i * DAYCARE_MON end
local function blob(a, n)
  local t = {}
  for o = 0, n - 4, 4 do t[#t + 1] = string.pack("<I4", F.r32(a + o)) end
  return table.concat(t)
end
local function order(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end
local function info(a)
  local key = F.r32(a) ~ F.r32(a + 4)
  local w = {}
  local sum = 0
  for i = 0, 11 do w[i] = F.r32(a + 32 + i * 4) ~ key; sum = sum + (w[i] & 0xFFFF) + (w[i] >> 16) end
  local o = order(F.r32(a))
  return { pid = F.r32(a), species = w[o[0]] & 0x7FF, egg = ((w[o[3] + 1] >> 30) & 1) == 1, ok = (sum & 0xFFFF) == F.r16(a + 28),
    moves = string.format("%d,%d,%d,%d", w[o[1]] & 0xFFFF, w[o[1]] >> 16, w[o[1] + 1] & 0xFFFF, w[o[1] + 1] >> 16) }
end
local function describe(a)
  local m = info(a)
  return string.format("%08X sp=%d egg=%s sum=%s moves=%s", m.pid, m.species, tostring(m.egg), m.ok and "ok" or "BAD", m.moves)
end
-- Every party, box (first six) and Day Care record. An Egg must stay byte for byte; anything else
-- must keep its personality, species and a valid checksum (A on a moves page may reorder moves).
local function snapshot()
  local t = {}
  local function add(name, a, n)
    local m = info(a)
    t[#t + 1] = { name = name, key = m.egg and blob(a, n) or string.format("%08X/%d/%s", m.pid, m.species, tostring(m.ok)), text = describe(a) }
  end
  for i = 0, PARTY_SIZE - 1 do add("party" .. i, slot(i), MON) end
  for i = 0, 5 do add("box" .. i, boxSlot(i), BOXMON) end
  for i = 0, 1 do add("daycare" .. i, dcMon(i), DAYCARE_MON) end
  t[#t + 1] = { name = "count", key = tostring(partyCount()), text = tostring(partyCount()) }
  return t
end
-- "" when equal, else each record that changed, before -> after
local function changes(a, b)
  local d = {}
  for i, e in ipairs(a) do
    if e.key ~= b[i].key then d[#d + 1] = e.name .. ": " .. e.text .. " -> " .. b[i].text end
  end
  return table.concat(d, "; ")
end
local function setRegion(r)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, r)
  F.w32(S.gCurrentRegion, r)
end
local function setOption(field, mask, v)
  local a = F.sb2() + field
  F.w16(a, (F.r16(a) & ~mask) | v)
end
local function setTextSpeed(v) setOption(S.SaveBlock2.optionsU16, 7, v) end
local function scriptLive() return F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN end
local function hasControl() return F.ow() and F.r8(S.sLockFieldControls) == 0 and not scriptLive() end
local function findTask(fn)
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (fn & ~1) then return a end
  end
  return nil
end
local function pickerUp() return findTask(S.Task_HandleChooseMonInput) ~= nil end
local function storageUp() return findTask(S.Task_PokeStorageMain) ~= nil end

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
local function giveEgg(species) local b = { 0x7A }; le16(b, species); b[#b + 1] = 0x02; runScript(b) end
local function createmon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function clearParty()
  for i = 0, PARTY_SIZE - 1 do for o = 0, MON - 4, 4 do F.w32(slot(i) + o, 0) end end
  F.w8(S.gPartiesCount, 0)
end
local function warp(g, n, x, y)
  for _ = 1, 30 do
    if hasControl() then break end
    F.press("B", 2); F.idle(20)
  end
  local b = { 0x39, g, n, 0xFF }
  le16(b, x); le16(b, y)
  b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and hasControl() then F.idle(30); return true end
  end
  return false
end

-- Party: Lapras, the Togepi Egg, the Pichu Egg, Marill. The Eggs come from `giveegg`.
-- LIST is the list the summary pages through: the party's or box 1's personality values by index.
local PARTY, BOX, LIST = {}, {}, {}
local IN_BOX = 30
local function buildParty()
  clearParty()
  createmon(SPECIES_LAPRAS, 40, { 57, 58 })
  giveEgg(SPECIES_TOGEPI)
  giveEgg(SPECIES_PICHU)
  createmon(SPECIES_MARILL, 20, { 33 })
  PARTY = {}
  for i = 0, partyCount() - 1 do PARTY[i] = info(slot(i)).pid end
  LIST = PARTY
  -- Box 1 gets copies of the Togepi Egg, Lapras and the Pichu Egg in its first three slots.
  F.w8(F.r32(S.gPokemonStoragePtr), 0)
  for i = 0, IN_BOX - 1 do for o = 0, BOXMON - 4, 4 do F.w32(boxSlot(i) + o, 0) end end
  for i, src in ipairs({ 1, 0, 2 }) do
    for o = 0, BOXMON - 4, 4 do F.w32(boxSlot(i - 1) + o, F.r32(slot(src) + o)) end
  end
  BOX = { [0] = info(boxSlot(0)).pid, [1] = info(boxSlot(1)).pid, [2] = info(boxSlot(2)).pid }
  return partyCount() == 4 and info(slot(1)).egg and info(slot(2)).egg and not info(slot(0)).egg and not info(slot(3)).egg
end
local function boxOk()
  return info(boxSlot(0)).egg and not info(boxSlot(1)).egg and info(boxSlot(2)).egg and info(boxSlot(0)).ok and info(boxSlot(1)).ok and info(boxSlot(2)).ok
end

-- ---- the summary --------------------------------------------------------------------------------
-- The summary keeps its own copy of the Pokemon it shows at +0x10 of its heap struct, and its
-- PokeSummary (species, then species2, then the isEgg bit) right after that copy.
local SUM_BASE
local function heapFind(pid, otid)
  local lo, hi = S.gHeap, S.gHeap + 0x1C000
  for a = lo, hi - 8, 4 do
    if F.r32(a) == pid and F.r32(a + 4) == otid then return a end
  end
  return nil
end
local function findSummary(a)
  local c = heapFind(F.r32(a), F.r32(a + 4))
  SUM_BASE = c and (c - 0x10) or nil
  return SUM_BASE ~= nil
end
local function shownPid() return SUM_BASE and F.r32(SUM_BASE + 0x10) or 0 end
local function shownSpecies() return SUM_BASE and F.r16(SUM_BASE + 0x10 + MON) or 0 end
local function shownIsEgg() return SUM_BASE and (F.r8(SUM_BASE + 0x10 + MON + 4) & 1) == 1 end
-- After the PokeSummary (0x60 bytes since the met location became two bytes, #1120) come ten 0x800-byte tilemap buffers (bg3, six pages, three
-- effects), then mode, isBoxMon, curMonIndex, maxMonIndex and currPageIndex. The party section
-- checks curMonIndex and maxMonIndex against what it shows, so a moved field fails loudly.
local SUM_TAIL = 0x10 + MON + 0x60 + 10 * 0x800
local function curIndex() return SUM_BASE and F.r8(SUM_BASE + SUM_TAIL + 2) or -1 end
local function maxIndex() return SUM_BASE and F.r8(SUM_BASE + SUM_TAIL + 3) or -1 end
local function page() return SUM_BASE and F.r8(SUM_BASE + SUM_TAIL + 4) or -1 end
local function shown()
  for i, p in pairs(LIST) do if p == shownPid() then return i end end
  return -1
end
local function tap(btn, n) F.press(btn, 2); F.idle(n or 40) end
-- the summary is up once its copy of the Pokemon is on the heap and the screen has settled
local function awaitSummary(a, n)
  for _ = 1, n or 600 do
    F.idle(1)
    if not F.ow() and not pickerUp() and not storageUp() and findSummary(a) then F.idle(60); return true end
  end
  return false
end

local function noCrash(tag)
  local v = F.r32(S.gMain + 0x20)
  F.idle(4)
  return F.check(tag .. ": no crash screen and the frame counter runs", not F.crashScreen() and F.r32(S.gMain + 0x20) ~= v, tostring(F.crashScreen()))
end

-- The Info page's text window (bg 0 at (7,3), 12x9 tiles, base block 277). Name prints at y 5,
-- Trainer at y 37 and Nature at y 53, all from x 0. Returns the 48x16 block of colour indices
-- starting at row y0 as one string, and how many of those pixels are ink.
local INFO_NAME_Y, INFO_TRAINER_Y, INFO_NATURE_Y = 5, 37, 53
local function infoRow(y0)
  for i = 0, 31 do
    local w = S.gWindows + i * S.Window.stride
    if F.r8(w) == 0 and F.r8(w + 1) == 7 and F.r8(w + 2) == 3 and F.r8(w + 3) == 12 and F.r16(w + 6) == 277 then
      local data = F.r32(w + 8)
      if data == 0 then return nil, 0 end
      local t, ink = {}, 0
      for y = y0, y0 + 15 do
        for x = 0, 47 do
          local b = F.r8(data + ((x // 8) + (y // 8) * 12) * 32 + (y % 8) * 4 + (x % 8) // 2)
          local v = (x % 2 == 0) and (b & 0xF) or (b >> 4)
          if v ~= 0 then ink = ink + 1 end
          t[#t + 1] = string.format("%X", v)
        end
      end
      return table.concat(t), ink
    end
  end
  return nil, 0
end
-- #1198: an Egg prints "?????" beside Trainer and Nature in the Name row's string and colour, so
-- both rows match the Name row's pixels exactly.
local function eggInfoRows(tag)
  local name, nameInk = infoRow(INFO_NAME_Y)
  local trainer, trainerInk = infoRow(INFO_TRAINER_Y)
  local nature, natureInk = infoRow(INFO_NATURE_Y)
  F.check(tag .. ": the Egg's Name row shows ?????", name ~= nil and nameInk > 20, "ink=" .. nameInk)
  F.check(tag .. ": Trainer shows the Name row's ????? in its colour", name ~= nil and trainer == name, "ink=" .. trainerInk)
  F.check(tag .. ": Nature shows the Name row's ????? in its colour", name ~= nil and nature == name, "ink=" .. natureInk)
end

-- On an Egg's Info page every page key and A and START change nothing.
local function pokeEggInfo(tag, idx)
  eggInfoRows(tag)
  for _, b in ipairs({ "Left", "Right", "L", "R", "A", "Start" }) do
    tap(b, 50)
    if not F.check(tag .. ": " .. b .. " on the Egg's Info page keeps the summary on it", shown() == idx and shownIsEgg() and page() == 0 and not F.ow(),
      string.format("shown=%d egg=%s page=%d cb2=%08X", shown(), tostring(shownIsEgg()), page(), F.cb2())) then return false end
  end
  return true
end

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
-- SELECT is left out: a dev build opens the sprite visualizer from the summary
-- (DEBUG_POKEMON_SPRITE_VISUALIZER, DISABLED_ON_RELEASE).
local MASH = { "A", "Up", "Down", "Left", "Right", "L", "R" }
-- A seeded mash of every button but B, START and SELECT; an Egg must never be shown off the Info page.
local function mash(tag, frames, list)
  seedFor(tag)
  local bad
  local i = 0
  while i < frames do
    local btn = MASH[rnd(#MASH) + 1]
    local hold = 1 + rnd(4)
    for _ = 1, hold do joypad.set({ [btn] = true }); emu.frameadvance(); i = i + 1 end
    for _ = 1, rnd(12) do joypad.set({}); emu.frameadvance(); i = i + 1 end
    if shownIsEgg() and page() ~= 0 then bad = string.format("Egg %d shown on page %d", shown(), page()); break end
    if i % 60 < 16 and F.reportCrash(tag) then bad = "crash"; break end
    if F.ow() then bad = "left the summary"; break end
  end
  joypad.set({}); F.idle(90)
  return bad
end

-- B until `back()` says the summary has handed back (A on a moves page enters move selection,
-- and B leaves that first).
local function leaveSummary(back)
  for _ = 1, 6 do
    F.press("B", 2)
    for _ = 1, 200 do F.idle(1); if back() then F.idle(60); return true end end
  end
  return false
end

-- ---- party ---------------------------------------------------------------------------------------
local function partySection()
  local tag = "party"
  setTextSpeed(TEXT_MID)
  setRegion(REGION_HOENN)
  if not F.check(tag .. ": reached Route 119", warp(0, 34, 13, 20), where()) then return end
  if not F.check(tag .. ": party built", buildParty(), describe(slot(1)) .. " / " .. describe(slot(2))) then return end
  local before = snapshot()
  tap("Start", 60)
  if not F.check(tag .. ": the Start menu has the party icon", F.selectStartIcon(1)) then return end
  tap("A", 150)
  tap("Down", 30)
  tap("A", 40)
  F.shot("party_egg_actions")
  tap("A", 30)
  if not F.check(tag .. ": SUMMARY opens on the Togepi Egg", awaitSummary(slot(1)) and shown() == 1 and shownIsEgg(),
    string.format("shown=%d", shown())) then F.shot("party_no_summary"); return end
  F.shot("party_egg_info")
  F.L(string.format("  %s: summary at %08X species=%d egg=%s", tag, SUM_BASE, shownSpecies(), tostring(shownIsEgg())))
  F.check(tag .. ": the summary's own index fields match the Egg shown (field offsets hold)", curIndex() == 1 and maxIndex() == 3 and page() == 0,
    string.format("cur=%d max=%d page=%d", curIndex(), maxIndex(), page()))
  if not pokeEggInfo(tag, 1) then return end
  tap("Down", 90)
  F.check(tag .. ": Down on the Info page goes to the next Egg", shown() == 2 and shownIsEgg(), "shown=" .. shown())
  F.shot("party_egg2_info")
  tap("Down", 90)
  F.check(tag .. ": Down again reaches Marill", shown() == 3 and not shownIsEgg(), "shown=" .. shown())
  tap("Down", 90)
  F.check(tag .. ": Down from the last wraps to Lapras", shown() == 0, "shown=" .. shown())
  tap("Up", 90)
  F.check(tag .. ": Up wraps back to Marill", shown() == 3, "shown=" .. shown())
  tap("Right", 90)
  F.check(tag .. ": Right on Marill's Info page turns to the Skills page", page() == 1 and curIndex() == 3, string.format("page=%d cur=%d", page(), curIndex()))
  F.shot("party_marill_skills")
  tap("Up", 90)
  F.check(tag .. ": Up on the Skills page skips both Eggs to Lapras", shown() == 0 and not shownIsEgg(), "shown=" .. shown())
  tap("Up", 90)
  F.check(tag .. ": and Up again skips them back to Marill", shown() == 3, "shown=" .. shown())
  tap("Down", 90)
  F.check(tag .. ": Down skips them to Lapras", shown() == 0, "shown=" .. shown())
  F.shot("party_lapras_skills")
  tap("Left", 90)
  tap("Down", 90)
  F.check(tag .. ": back on Info, Down reaches the Togepi Egg", shown() == 1 and shownIsEgg(), "shown=" .. shown())
  F.shot("party_egg_info_again")
  local bad = mash(tag .. " mash", 1500)
  F.check(tag .. ": the mash stays in the summary and never shows an Egg off the Info page", bad == nil, bad or "")
  F.L(string.format("  %s: after the mash shown=%d egg=%s", tag, shown(), tostring(shownIsEgg())))
  F.shot("party_after_mash")
  noCrash(tag)
  local last = shown()
  F.check(tag .. ": B returns to the party menu", leaveSummary(pickerUp), string.format("cb2=%08X", F.cb2()))
  F.check(tag .. ": the summary remembers the member last shown", F.r8(S.gLastViewedMonIndex) == last, "last=" .. F.r8(S.gLastViewedMonIndex) .. " shown=" .. last)
  F.shot("party_menu_after")
  for _ = 1, 30 do if hasControl() then break end; tap("B", 30) end
  F.check(tag .. ": B and B again reach the field", hasControl(), where())
  do local c = changes(before, snapshot()); F.check(tag .. ": the party, box and Day Care are unchanged", c == "", c) end
  noCrash(tag .. " field")
end

-- ---- PC ------------------------------------------------------------------------------------------
-- Box 1 holds the Togepi Egg, Lapras and the Pichu Egg in its first three slots (copies of the
-- party's). Summary from Move Pokemon on the first slot.
local function pcSection()
  local tag = "pc"
  setTextSpeed(TEXT_MID)
  setRegion(REGION_JOHTO)
  if not F.check(tag .. ": reached the Violet City Pokemon Center PC", warp(78, 4, 11, 2), where()) then return end
  if not F.check(tag .. ": party built", buildParty(), describe(slot(1))) then return end
  LIST = BOX
  F.check(tag .. ": the box holds Egg, Lapras, Egg", boxOk(), describe(boxSlot(0)) .. " / " .. describe(boxSlot(1)) .. " / " .. describe(boxSlot(2)))
  local before = snapshot()
  F.L("  pc: boxed Lapras before " .. describe(boxSlot(1)))
  F.face("Up")
  local opened = false
  F.w8(S.sMenu + S.Menu.maxCursorPos, 0)
  for _ = 1, 100 do
    tap("A", 15)
    if F.rs8(S.sMenu + S.Menu.maxCursorPos) == 4 and F.mcur() == 0 then
      tap("Down", 24); tap("Down", 24); tap("A", 160) -- Move Pokemon
      opened = storageUp()
      break
    end
  end
  if not F.check(tag .. ": the PC's Move Pokemon box is up", opened, string.format("cb2=%08X", F.cb2())) then F.shot("pc_no_box"); return end
  F.shot("pc_box")
  tap("A", 40)
  F.shot("pc_egg_actions")
  tap("Down", 24); tap("A", 30)
  if not F.check(tag .. ": SUMMARY opens on the boxed Togepi Egg", awaitSummary(boxSlot(0)) and shown() == 0 and shownIsEgg(),
    string.format("shown=%d", shown())) then F.shot("pc_no_summary"); return end
  F.shot("pc_egg_info")
  if not pokeEggInfo(tag, 0) then return end
  tap("Down", 90)
  F.check(tag .. ": Down on the Info page goes to Lapras", shown() == 1 and not shownIsEgg(), "shown=" .. shown())
  tap("Down", 90)
  F.check(tag .. ": Down again reaches the Pichu Egg", shown() == 2 and shownIsEgg(), "shown=" .. shown())
  F.shot("pc_egg2_info")
  tap("Up", 90); tap("Right", 90)
  F.check(tag .. ": Lapras on the Skills page", shown() == 1, "shown=" .. shown())
  tap("Down", 90)
  F.check(tag .. ": Down on the Skills page skips the Egg after it", shown() == 1, "shown=" .. shown())
  tap("Up", 90)
  F.check(tag .. ": Up on the Skills page skips the Egg before it", shown() == 1, "shown=" .. shown())
  tap("Left", 90); tap("Up", 90)
  F.check(tag .. ": back on Info, Up reaches the Togepi Egg", shown() == 0 and shownIsEgg(), "shown=" .. shown())
  local bad = mash(tag .. " mash", 1500)
  F.check(tag .. ": the mash stays in the summary", bad == nil, bad or "")
  F.L(string.format("  %s: after the mash shown=%d egg=%s", tag, shown(), tostring(shownIsEgg())))
  F.shot("pc_after_mash")
  noCrash(tag)
  F.check(tag .. ": B returns to the box", leaveSummary(storageUp), string.format("cb2=%08X", F.cb2()))
  F.shot("pc_box_after")
  for _ = 1, 40 do if hasControl() then break end; tap("B", 30) end
  F.check(tag .. ": B out of the PC reaches the field", hasControl(), where())
  F.L("  pc: boxed Lapras after  " .. describe(boxSlot(1)))
  do local c = changes(before, snapshot()); F.check(tag .. ": the party, box and Day Care are unchanged", c == "", c) end
  noCrash(tag .. " field")
end

-- ---- Day Care --------------------------------------------------------------------------------------
local PARTY_MENU_TYPE_DAYCARE = 6
local CURSOR_AREA_IN_BOX = 0
local function yesNoUp() return findTask(S.Task_HandleYesNoInput) ~= nil end
local function menuOpen() return findTask(S.Task_OnSelectedMon) ~= nil end
local function pickerType() return F.r8(S.gPartyMenu + 8) & 0xF end
local function pickerSlot() return F.rs8(S.gPartyMenu + 9) end
local function cursor() return F.r8(S.sCursorArea), F.rs8(S.sCursorPosition) end
local function cursorText() local a, p = cursor(); return string.format("area=%d pos=%d", a, p) end
-- Talk with A, answer each Yes/No from `answers` ("yes", else B), and hand the first picker that
-- `up()` reports to `onPicker` once. Returns whether control came back.
local function converse(tag, answers, up, onPicker)
  local used, calm, picked = 0, 0, false
  F.press("A", 2)
  for f = 1, 8000 do
    if F.reportCrash(tag) then return false end
    if up() and not picked then
      picked = true
      F.idle(120)
      onPicker()
      calm = 0
    elseif yesNoUp() then
      F.idle(10)
      used = used + 1
      if answers[used] == "yes" then
        for _ = 1, 4 do if F.mcur() == 0 then break end F.press("Up", 2); F.idle(8) end
        F.press("A", 2)
      else
        F.press("B", 2)
      end
      for _ = 1, 120 do F.idle(1); if not yesNoUp() then break end end
      F.idle(20)
      calm = 0
    elseif hasControl() then
      calm = calm + 1
      if calm >= 30 then return true end
      F.idle(1)
    else
      calm = 0
      if F.ow() and f % 16 == 0 then F.press("A", 2) else F.idle(1) end
    end
  end
  F.shot(tag:gsub("%W", "_") .. "_stuck")
  return false
end
local function steerParty(target)
  for _ = 1, 8 do
    if pickerSlot() == target then return true end
    tap(pickerSlot() < target and "Down" or "Up", 30)
  end
  return pickerSlot() == target
end
local function steerBox(target)
  for _ = 1, 10 do
    local area, pos = cursor()
    if area == CURSOR_AREA_IN_BOX and pos == target then return true end
    tap((area ~= CURSOR_AREA_IN_BOX or pos < target) and "Right" or "Left", 30)
  end
  local area, pos = cursor()
  return area == CURSOR_AREA_IN_BOX and pos == target
end

-- On the Info page, step toward `target` (a box list does not wrap, so go by index).
local function walkTo(target)
  for _ = 1, 4 do
    if shown() == target then return true end
    tap(shown() < target and "Down" or "Up", 90)
  end
  return shown() == target
end
-- The Egg checks every Day Care path shares once its summary is up on the Egg at `idx` of LIST,
-- with the other Egg at `idx2` and a non-Egg at `mon`.
local function eggPages(tag, idx, idx2, mon, mashFrames)
  F.shot(tag:gsub("%W", "_") .. "_egg_info")
  if not pokeEggInfo(tag, idx) then return false end
  F.check(tag .. ": Up and Down on the Info page reach the other Egg", walkTo(idx2) and shownIsEgg(), "shown=" .. shown())
  F.check(tag .. ": and the Pokemon", walkTo(mon) and not shownIsEgg(), "shown=" .. shown())
  tap("Right", 90)
  for _, b in ipairs({ "Up", "Down" }) do
    tap(b, 90)
    F.check(tag .. ": " .. b .. " on a Skills page never lands on an Egg", not shownIsEgg() and shown() ~= -1, "shown=" .. shown())
  end
  tap("Left", 90)
  F.check(tag .. ": back on Info, the first Egg again", walkTo(idx) and shownIsEgg(), "shown=" .. shown())
  local bad = mash(tag .. " mash", mashFrames)
  F.check(tag .. ": the mash stays in the summary", bad == nil, bad or "")
  noCrash(tag)
  return true
end

-- The party picker (Route 34): Down to the Togepi Egg, A, SUMMARY (its only action), B back.
local function eggSummaryFromPicker(tag)
  steerParty(1)
  tap("A", 40)
  F.shot(tag:gsub("%W", "_") .. "_egg_actions")
  tap("A", 30)
  if not F.check(tag .. ": SUMMARY opens on the Togepi Egg from the Day Care picker", awaitSummary(slot(1)) and shown() == 1 and shownIsEgg(),
    string.format("shown=%d", shown())) then F.shot(tag:gsub("%W", "_") .. "_no_summary"); return false end
  if not eggPages(tag, 1, 2, 3, 900) then return false end
  local last = shown()
  if not F.check(tag .. ": B returns to the Day Care picker", leaveSummary(pickerUp), string.format("cb2=%08X", F.cb2())) then return false end
  F.check(tag .. ": the picker's cursor is on the member last shown", pickerSlot() == last and F.r8(S.gLastViewedMonIndex) == last,
    "slot=" .. pickerSlot() .. " last=" .. last)
  F.shot(tag:gsub("%W", "_") .. "_picker_after")
  return true
end

-- The box picker (Route 117 asks with `chooseboxmon SELECT_PC_MON_DAYCARE`): an Egg is greyed and A
-- on it opens nothing, so its summary is reached from Lapras's summary with Up and Down.
local function eggSummaryFromBoxPicker(tag)
  LIST = BOX
  F.L("  " .. tag .. ": box picker opens with " .. cursorText())
  F.shot(tag:gsub("%W", "_") .. "_box_picker")
  if not F.check(tag .. ": the cursor reaches the boxed Togepi Egg", steerBox(0), cursorText()) then return false end
  tap("A", 40)
  F.check(tag .. ": A on an Egg in the Day Care's box picker opens nothing", storageUp() and not menuOpen(), cursorText())
  if menuOpen() then tap("B", 40) end
  if not F.check(tag .. ": the cursor reaches Lapras", steerBox(1), cursorText()) then return false end
  tap("A", 40)
  F.shot(tag:gsub("%W", "_") .. "_lapras_actions")
  if not F.check(tag .. ": A on Lapras opens its menu", menuOpen()) then return false end
  tap("Down", 24); tap("A", 30)
  if not F.check(tag .. ": SUMMARY opens on the boxed Lapras", awaitSummary(boxSlot(1)) and shown() == 1 and not shownIsEgg(),
    string.format("shown=%d", shown())) then F.shot(tag:gsub("%W", "_") .. "_no_summary"); return false end
  tap("Up", 90)
  if not F.check(tag .. ": Up on Lapras's Info page shows the boxed Togepi Egg", shown() == 0 and shownIsEgg(), "shown=" .. shown()) then return false end
  if not eggPages(tag, 0, 2, 1, 900) then return false end
  local last = shown()
  if not F.check(tag .. ": B returns to the box picker", leaveSummary(storageUp), string.format("cb2=%08X", F.cb2())) then return false end
  local _, pos = cursor()
  F.check(tag .. ": the box cursor is on the Pokemon last shown", pos == last and F.r8(S.gLastViewedMonIndex) == last, cursorText() .. " last=" .. last)
  steerBox(0)
  tap("A", 40)
  F.check(tag .. ": A on the Egg after the summary still opens nothing", storageUp() and not menuOpen(), cursorText())
  if menuOpen() then tap("B", 40) end
  F.shot(tag:gsub("%W", "_") .. "_box_picker_after")
  return true
end

-- Out of a box screen: B (and B again on the "continue?" prompt) until `back()`.
local function leaveBoxes(back)
  for _ = 1, 4 do
    if back() then return true end
    F.press("B", 2)
    for _ = 1, 400 do F.idle(1); if back() then F.idle(60); return true end end
  end
  return back()
end

local DAYCARES = {
  { tag = "daycare", region = REGION_HOENN, g = 22, n = 0, x = 2, y = 3, face = "Up", box = true },
  { tag = "daycare34", region = REGION_JOHTO, g = 81, n = 5, x = 3, y = 7, face = "Down" },
}
local function dayCareSection(d)
  local tag = d.tag
  local up = d.box and storageUp or pickerUp
  setTextSpeed(TEXT_MID)
  setRegion(d.region)
  if not F.check(tag .. ": reached the Day Care counter", warp(d.g, d.n, d.x, d.y), where()) then return end
  if not F.check(tag .. ": party built", buildParty() and boxOk(), describe(slot(1))) then return end
  local before = snapshot()

  -- View the Egg, come back to the picker, then B: nothing is taken.
  F.face(d.face)
  local viewed
  local back = converse(tag .. " cancel", { "yes", "no" }, up, function()
    if d.box then viewed = eggSummaryFromBoxPicker(tag .. " cancel") else viewed = eggSummaryFromPicker(tag .. " cancel") end
    leaveBoxes(function() return F.ow() end)
  end)
  F.check(tag .. " cancel: the Egg's summary was viewed from the picker", viewed == true)
  F.check(tag .. " cancel: B in the picker ends the talk with control back", back, where())
  do local c = changes(before, snapshot()); F.check(tag .. " cancel: nothing went into the Day Care", c == "", c) end
  F.shot(tag .. "_cancel_after")

  -- View the Egg, come back, then deposit: Marill from the party picker, Lapras from the box.
  local chosen = d.box and BOX[1] or PARTY[3]
  F.face(d.face)
  back = converse(tag .. " deposit", { "yes", "no" }, up, function()
    if d.box then
      viewed = eggSummaryFromBoxPicker(tag .. " deposit")
      steerBox(1)
    else
      viewed = eggSummaryFromPicker(tag .. " deposit")
      steerParty(3)
    end
    F.shot(tag .. "_deposit_on_choice")
    tap("A", 40); tap("A", 60)
  end)
  F.check(tag .. " deposit: the Egg's summary was viewed from the picker", viewed == true)
  F.check(tag .. " deposit: control back after the deposit", back, where())
  local dc0 = F.r32(dcMon(0))
  F.check(tag .. " deposit: the chosen Pokemon went into the Day Care, not an Egg", dc0 == chosen and info(dcMon(0)).ok and not info(dcMon(0)).egg,
    string.format("dc0=%s chosen=%08X", describe(dcMon(0)), chosen))
  if d.box then
    F.check(tag .. " deposit: Lapras left the box, both boxed Eggs stayed", info(boxSlot(1)).species == 0 and info(boxSlot(0)).egg and info(boxSlot(2)).egg
      and partyCount() == 4, describe(boxSlot(0)) .. " / " .. describe(boxSlot(1)) .. " / " .. describe(boxSlot(2)) .. " count=" .. partyCount())
  else
    F.check(tag .. " deposit: the party keeps Lapras and both Eggs", partyCount() == 3 and info(slot(0)).pid == PARTY[0]
      and info(slot(1)).pid == PARTY[1] and info(slot(2)).pid == PARTY[2] and info(slot(1)).egg and info(slot(2)).egg,
      describe(slot(0)) .. " / " .. describe(slot(1)) .. " / " .. describe(slot(2)) .. " count=" .. partyCount())
  end
  noCrash(tag .. " field")
  for o = 0, 2 * DAYCARE_MON - 4, 4 do F.w32(dcMon(0) + o, 0) end

  if d.box then return end
  -- R in the party picker opens the boxes (SWSH_PARTY_MENU_PC_ACCESS). View the boxed Egg there,
  -- leave the boxes back to the Day Care picker and deposit Marill.
  if not F.check(tag .. " boxes: party rebuilt", buildParty() and boxOk(), describe(slot(1))) then return end
  local marill = PARTY[3]
  F.face(d.face)
  back = converse(tag .. " boxes", { "yes", "no" }, pickerUp, function()
    tap("R", 30)
    local opened = false
    for _ = 1, 600 do F.idle(1); if storageUp() then opened = true; break end end
    if not F.check(tag .. " boxes: R in the Day Care picker opens the boxes", opened, string.format("cb2=%08X", F.cb2())) then return end
    F.idle(60)
    LIST = BOX
    F.L("  " .. tag .. " boxes: box opens with " .. cursorText())
    steerBox(0)
    tap("A", 40); tap("Down", 24); tap("A", 30)
    if F.check(tag .. " boxes: SUMMARY opens on the boxed Togepi Egg", awaitSummary(boxSlot(0)) and shown() == 0 and shownIsEgg(),
      string.format("shown=%d", shown())) then
      eggPages(tag .. " boxes", 0, 2, 1, 600)
      F.check(tag .. " boxes: B returns to the boxes", leaveSummary(storageUp), string.format("cb2=%08X", F.cb2()))
    else
      F.shot(tag .. "_boxes_no_summary")
    end
    LIST = PARTY
    F.check(tag .. " boxes: leaving the boxes reopens the Day Care picker", leaveBoxes(pickerUp) and pickerType() == PARTY_MENU_TYPE_DAYCARE,
      string.format("type=%d cb2=%08X", pickerType(), F.cb2()))
    F.idle(60)
    F.shot(tag .. "_boxes_picker_again")
    steerParty(3)
    tap("A", 40); tap("A", 60)
  end)
  F.check(tag .. " boxes: control back after the deposit", back, where())
  F.check(tag .. " boxes: Marill went into the Day Care", F.r32(dcMon(0)) == marill and info(dcMon(0)).ok,
    string.format("dc0=%s marill=%08X", describe(dcMon(0)), marill))
  F.check(tag .. " boxes: the party keeps Lapras and both Eggs, the box is unchanged", partyCount() == 3 and info(slot(1)).egg and info(slot(2)).egg
    and boxOk(), describe(slot(0)) .. " / " .. describe(slot(1)) .. " / " .. describe(slot(2)) .. " count=" .. partyCount())
  noCrash(tag .. " boxes field")
  for o = 0, 2 * DAYCARE_MON - 4, 4 do F.w32(dcMon(0) + o, 0) end
end

F.run(function()
  if not F.boot(HUB) then F.check("fresh boot", false); F.finish(); return end
  setflag(FLAG_SYS_POKEMON_GET)
  if want("party") then partySection() end
  if want("pc") then pcSection() end
  for _, d in ipairs(DAYCARES) do if want(d.tag) then dayCareSection(d) end end
  F.check("no crash screen", not F.crashScreen())
  F.L(string.format("  frames (VBlank counter): %d", F.r32(S.gMain + 0x20)))
  F.finish()
end)
