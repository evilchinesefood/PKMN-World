-- Pokedex SEARCH, played in all three regions, with and without the National Dex.
--
-- Stress pass 14 fixed the REGION DEX *list* (#1068) but never played the search that builds a
-- list of its own. DoPokedexSearch calls the same CreatePokedexList and then filters it by first
-- letter, body colour and one or two types, under any of the six sort orders, so every region and
-- dex-mode path through the builder is reachable a second way, from a different screen, with a
-- different count readout beside it.
--
-- Everything here is real input: SELECT opens the search menu, the top bar, each parameter row,
-- each scrolling option list and OK are driven by D-pad and A, and the live search task
-- (Task_HandleSearchTopBarInput / MenuInput / ParameterInput / SearchCompleteWaitForInput /
-- HandleSearchResultsInput) is read out of gTasks to prove which screen owns the input before a
-- key is pressed. Setup only warps, grants the dex and writes seen/caught flags.
--
-- The checks are invariants the game's own data has to satisfy, so no expected species list is
-- hardcoded and a renamed or re-typed species cannot make the suite lie:
--
--   * the nine first-letter groups PARTITION the searchable list (disjoint, and their union is
--     the unfiltered search), because every species name starts with a letter A-Z;
--   * the ten body colours partition it the same way;
--   * LIGHTEST is the exact reverse of HEAVIEST and SMALLEST the exact reverse of TALLEST (one
--     builder walks gPokedexOrder_Weight/Height forwards and the other backwards through the
--     same filter), and NUMERICAL and A TO Z hold the same species as each other;
--   * a two-type search is a subset of each of its one-type searches;
--   * in REGION DEX every result is a member of the region the player is standing in, and no row
--     anywhere carries dex number 0, a number past NATIONAL_DEX_COUNT, or species 0;
--   * the count readout equals the number of rows before the list's 0xFFFF terminator.
--
-- Scenarios (PW_DSS_ONLY filters by name):
--   partition  Cherrygrove City, REGION DEX, National Dex on, every Gen 1-3 species seen and
--              caught: the nine letter groups and the ten colours, each read out of sPokedexView.
--   orders     Same place: all six sort orders, plus the reverse-pair and same-membership checks.
--   types      Pallet Town, REGION DEX: one type, both types, the same type twice, an impossible
--              pair (FIRE + WATER), and none set.
--   readout    All three regions in REGION DEX: the SEEN and CAUGHT figures beside the list,
--              read off their digit sprites, against the seen and caught rows of the list the
--              game built. Found #1071.
--   national   Oldale Town, NATIONAL DEX mode: a search has to reach outside the Hoenn dex.
--   nonat      Cherrygrove City with the National Dex revoked: the MODE row is gone from the menu,
--              the search still runs off the ORDER row, and the results stay inside Johto.
--   one        Pallet Town with exactly one species seen and caught: searches that must return
--              exactly one row and searches that must return none, and that row's info, area,
--              size, cry, evolution and forms pages opened and backed out of.
--   empty      Cherrygrove City with nothing seen: the dex opens, the search runs, finds nothing
--              and control comes back.
--   scroll     The main list's row is kept across a search: scroll down, search, scroll the
--              results, open a result, back out, then back to the Pokedex.
--   mash       Seeded A/B/START/SELECT/L/R/D-pad mashes in the top bar, in the menu, in an open
--              option list, over the SEARCHING text and while the results page builds.
--
-- Knobs: PW_DSS_ONLY=<name>, PW_DSS_SEED=<n> (default 1).
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PokedexSearchStress.lua <rom.gba>
--          --env PW_MAX_FRAMES=900000 --timeout 1800

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "PokedexSearchStress")

local ONLY = os.getenv("PW_DSS_ONLY")
local SEED = tonumber(os.getenv("PW_DSS_SEED") or "1") or 1

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local FLAG_SYS_POKEDEX_GET   = 0x949
local FLAG_SYS_NATIONAL_DEX  = 0x948 + 0x36
local USM_ICO_POKEDEX = 0
local NATIONAL_DEX_COUNT = 1025

-- struct PokedexView: pokedexList[NATIONAL_DEX_COUNT + 1] of 8-byte items (u16 dexNum, a u16 of
-- bits with seen 1 / owned 2 / collapsed 4, then a 4-byte enum Species), then these u16s.
local ITEM     = 8
local COUNT_AT = (NATIONAL_DEX_COUNT + 1) * ITEM
local SEL_AT   = COUNT_AT + 2
local MODE_AT  = COUNT_AT + 6
local ORDER_AT = COUNT_AT + 10
local SEEN_AT  = COUNT_AT + 14
local OWN_AT   = COUNT_AT + 16

local DEX_BULBASAUR, DEX_MEW         = 1, 151
local DEX_CHIKORITA, DEX_CELEBI      = 152, 251
local DEX_MEGANIUM, DEX_BLISSEY      = 154, 242
local DEX_TREECKO, DEX_DEOXYS        = 252, 386

-- F.warpTo digits: (group h,t,o) (map h,t,o) (warp h,t,o) then the group/map to assert.
local MAP_OLDALE      = { 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 }   -- group 0, map 1
local MAP_PALLET      = { 0, 3, 7, 0, 0, 0, 0, 0, 0, 37, 0 }  -- group 37, map 0
local MAP_CHERRYGROVE = { 0, 7, 5, 0, 0, 1, 0, 0, 0, 75, 1 }  -- group 75, map 1

-- Search menu rows, as {Downs from the NAME row, Rights}. Up is 0xFF on NAME, so flooring with
-- seven Ups always lands there whatever the cursor was.
local ROW_NAME, ROW_COLOR   = { 0, 0 }, { 1, 0 }
local ROW_TYPE1, ROW_TYPE2  = { 2, 0 }, { 2, 1 }
local ROW_ORDER             = { 3, 0 }
local ROW_MODE              = { 4, 0 }
-- OK sits under MODE with the National Dex and under ORDER without it (sSearchMovementMap_*).
local OK_NAT, OK_REGIONAL   = 5, 4

local OPTS_NAME, OPTS_COLOR, OPTS_TYPE, OPTS_ORDER, OPTS_MODE = 10, 11, 19, 6, 2
local MODE_REGION, MODE_NATIONAL = 0, 1
local ORDER_NUM, ORDER_ABC, ORDER_HEAVY, ORDER_LIGHT, ORDER_TALL, ORDER_SMALL = 0, 1, 2, 3, 4, 5
-- sDexSearchTypeOptions indices (0 = DON'T SPECIFY / TYPE_NONE).
local TY_NORMAL, TY_FIGHTING, TY_FLYING, TY_POISON, TY_GROUND = 1, 2, 3, 4, 5
local TY_ROCK, TY_BUG, TY_GHOST, TY_STEEL, TY_FIRE            = 6, 7, 8, 9, 10
local TY_WATER, TY_GRASS, TY_ELECTRIC, TY_PSYCHIC, TY_ICE     = 11, 12, 13, 14, 15
local TY_DRAGON, TY_DARK, TY_FAIRY                            = 16, 17, 18

local T = {
  list    = S.Task_HandlePokedexInput,
  top     = S.Task_HandleSearchTopBarInput,
  menu    = S.Task_HandleSearchMenuInput,
  param   = S.Task_HandleSearchParameterInput,
  done    = S.Task_SearchCompleteWaitForInput,
  results = S.Task_HandleSearchResultsInput,
  resmenu = S.Task_HandleSearchResultsStartMenuInput,
}

local function inDex() return F.cb2() == (S.CB2_Pokedex & ~1) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end

local function runScript(bytes)
  local buf = S.gStringVar4 + 960
  for i, b in ipairs(bytes) do F.w8(buf + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, buf)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
-- The game's own grant. It also pins pokedex.mode to NATIONAL and pokedex.order to 0, so the
-- MODE and ORDER lists always open on a known row.
local function enableNationalDex()
  local fn = S.EnableNationalPokedex | 1
  runScript({ 0x23, fn & 0xFF, (fn >> 8) & 0xFF, (fn >> 16) & 0xFF, fn >> 24, 0x02 })
  F.idle(60)
end

local function flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + id // 8, 1 << (id % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function setBit(base, n, on)
  local a, m = F.sb1() + base + (n - 1) // 8, 1 << ((n - 1) % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function dexFlags(lo, hi, seen, caught)
  for n = lo, hi do
    setBit(S.SaveBlock1.dexSeen, n, seen)
    setBit(S.SaveBlock1.dexCaught, n, caught)
  end
end
local function clearDex()
  for n = 1, NATIONAL_DEX_COUNT do
    setBit(S.SaveBlock1.dexSeen, n, false)
    setBit(S.SaveBlock1.dexCaught, n, false)
  end
end
-- nationalMagic must be 0xDA for IsNationalPokedexEnabled; pokedex is SaveBlock2 + 0x18
-- (order 0x18, mode 0x19, nationalMagic 0x1A).
local function revokeNationalDex()
  F.w8(F.sb2() + 0x1A, 0)
  flag(FLAG_SYS_NATIONAL_DEX, false)
  F.w8(F.sb2() + 0x19, 0)
  F.w8(F.sb2() + 0x18, 0)
end

-- ---------------------------------------------------------------- list readout
local function view() return F.r32(S.sPokedexView) end
local function count() return F.r16(view() + COUNT_AT) end
local function rowNum(i) return F.r16(view() + i * ITEM) end
local function rowSeen(i) return (F.r16(view() + i * ITEM + 2) & 1) ~= 0 end
local function rowOwned(i) return (F.r16(view() + i * ITEM + 2) & 2) ~= 0 end
local function rowSpecies(i) return F.r32(view() + i * ITEM + 4) end

-- Every row the count readout claims, in order, plus what the rows look like.
local function readList()
  local n, list = count(), { n = 0, nums = {}, set = {}, bad = {}, owned = 0, lo = 99999, hi = -1 }
  if n > NATIONAL_DEX_COUNT then
    list.bad[#list.bad + 1] = "count " .. n .. " past NATIONAL_DEX_COUNT"
    n = NATIONAL_DEX_COUNT
  end
  list.n = n
  for i = 0, n - 1 do
    local num, sp = rowNum(i), rowSpecies(i)
    list.nums[#list.nums + 1] = num
    if list.set[num] then list.bad[#list.bad + 1] = string.format("row %d repeats dex %d", i, num) end
    list.set[num] = true
    if num == 0 or num == 0xFFFF or num > NATIONAL_DEX_COUNT then
      list.bad[#list.bad + 1] = string.format("row %d dex number %d", i, num)
    end
    if sp == 0 then list.bad[#list.bad + 1] = string.format("row %d species 0 (dex %d)", i, num) end
    if not rowSeen(i) then list.bad[#list.bad + 1] = string.format("row %d is not seen (dex %d)", i, num) end
    if rowOwned(i) then list.owned = list.owned + 1 end
    if num < list.lo then list.lo = num end
    if num > list.hi then list.hi = num end
  end
  -- The terminator: the first row past the count must be cleared, so a count that under-reports
  -- a built list (rows the player can still scroll onto) is visible here.
  list.termNum = (n < NATIONAL_DEX_COUNT) and rowNum(n) or 0xFFFF
  return list
end

-- The list page's SEEN / CAUGHT / TOTAL readout, read as the player sees it. PrintDexReadoutRow
-- draws each figure as four digit sprites at READOUT_DIGITS_1S_X 230 minus (3 - i) * 6, on the
-- label's row + 8, with the leading zeros made invisible; the digit is the sprite's anim number.
local READOUT_X = { 212, 218, 224, 230 }
local READOUT_Y_SEEN, READOUT_Y_CAUGHT, READOUT_Y_TOTAL = 38, 52, 66
local function readoutRow(y)
  local value, drawn = 0, false
  for _, x in ipairs(READOUT_X) do
    local found = false
    for i = 0, S.Sprite.count - 1 do
      local a = S.gSprites + i * S.Sprite.stride
      local bits = F.r16(a + 0x3E)
      if (bits & 1) ~= 0 and F.rs16(a + 0x20) == x and F.rs16(a + 0x22) == y then
        if (bits & 4) == 0 then
          value = value * 10 + F.r8(a + S.Sprite.animNum)
          drawn = true
        end
        found = true
        break
      end
    end
    if not found then return nil end
  end
  if not drawn then return nil end
  return value
end

-- How many rows of the built list the player can see a ball or a name on. The numerical builder
-- keeps unseen rows as gap stand-ins, so the row count is not the seen count.
local function seenRows()
  local seen, owned = 0, 0
  for i = 0, count() - 1 do
    if rowSeen(i) then seen = seen + 1 end
    if rowOwned(i) then owned = owned + 1 end
  end
  return seen, owned
end

local function head(list, k)
  local t = {}
  for i = 1, math.min(#list.nums, k or 8) do t[#t + 1] = list.nums[i] end
  return table.concat(t, " ")
end

-- ---------------------------------------------------------------- menu driving
local function taskLive(fn) return F.taskLive(fn) end
local function await(fn, frames)
  for _ = 1, (frames or 400) do
    if taskLive(fn) then return true end
    F.idle(1)
  end
  return false
end
local function tap(key, n, wait)
  for _ = 1, (n or 1) do F.press(key, 2); F.idle(wait or 10) end
end

local function openDex()
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_POKEDEX) then return false end
  F.press("A", 2)
  for _ = 1, 400 do F.idle(1); if taskLive(T.list) then F.idle(60); return true end end
  return false
end
local function awaitControl(tag)
  for _ = 1, 80 do
    if hasControl() then F.idle(10); return true end
    F.press("B", 2); F.idle(30)
  end
  return false
end
local function closeDex(tag)
  for _ = 1, 14 do
    if not inDex() then break end
    -- A mash can end on Search completed. Only A dismisses that prompt.
    F.press(taskLive(T.done) and "A" or "B", 2); F.idle(90)
  end
  F.check(tag .. ": control returns on the field", awaitControl(tag),
    string.format("cb2=%08X", F.cb2()))
end

-- SELECT from either list page opens the search menu on the top bar with SEARCH selected.
local function openSearchMenu()
  F.press("Select", 2)
  return await(T.top, 500)
end
-- Floor the top bar on SEARCH (Left stops at it) or step right to SHIFT / CANCEL.
local function topBar(item)
  tap("Left", 3, 12)
  tap("Right", item, 12)
end
local function enterMenu()
  F.press("A", 2); F.idle(40)
  return taskLive(T.menu)
end
local function toRow(row)
  tap("Up", 7, 8)
  tap("Down", row[1], 8)
  tap("Right", row[2], 8)
end

-- Get the search menu's parameter rows under the cursor from wherever the last step left off: a
-- found-nothing search hands the menu straight back, a found-something one leaves the results
-- page, and a mash can leave an option list open.
local function reenterMenu(tag)
  if taskLive(T.menu) then return true end
  if taskLive(T.param) then F.press("B", 2); F.idle(30) end
  if (taskLive(T.results) or taskLive(T.list)) and not openSearchMenu() then
    F.L(string.format("  %s: SELECT did not reach the search menu (cb2=%08X)", tag, F.cb2()))
    return false
  end
  if taskLive(T.top) then
    topBar(0)
    return enterMenu()
  end
  F.L(string.format("  %s: no search screen owns the input (cb2=%08X)", tag, F.cb2()))
  return false
end
-- Open a row's option list, floor it (Up stops at option 0) and step down to the wanted index.
local function setOpt(row, opt, numOpts, tag)
  toRow(row)
  F.press("A", 2); F.idle(30)
  if not taskLive(T.param) then
    F.check(tag .. ": the option list opens", false, "param task not live")
    return false
  end
  tap("Up", numOpts, 7)
  tap("Down", opt, 7)
  F.press("A", 2); F.idle(30)
  if not taskLive(T.menu) then
    F.check(tag .. ": the option list closes back to the menu", false)
    return false
  end
  return true
end

-- The SHIFT page switches the Pokedex list itself instead of searching. Its movement map has
-- only ORDER, MODE and OK, so Up floors on ORDER and one Down reaches MODE.
local function shiftToRegionDex()
  if not openSearchMenu() then return false end
  topBar(1)
  if not enterMenu() then return false end
  if not setOpt({ 1, 0 }, MODE_REGION, OPTS_MODE, "shift mode") then return false end
  toRow({ 2, 0 })
  F.press("A", 2)
  return await(T.list, 900)
end

-- Press OK, wait for the search to finish, read the result count, then take the A press that
-- either opens the results page or returns to the menu.
local function runSearch(okDowns, tag)
  toRow({ okDowns, 0 })
  F.press("A", 2)
  if not await(T.done, 900) then
    F.check(tag .. ": the search completes", false, string.format("cb2=%08X", F.cb2()))
    return nil
  end
  F.idle(20)
  local list = readList()
  F.press("A", 2); F.idle(20)
  if list.n > 0 then
    if not await(T.results, 900) then
      F.check(tag .. ": the results page opens", false, string.format("cb2=%08X", F.cb2()))
      return nil
    end
    F.idle(40)
    local after = readList()
    if after.n ~= list.n then
      F.check(tag .. ": the results page keeps the count the search reported", false,
        string.format("%d at SEARCH COMPLETED, %d on the page", list.n, after.n))
    end
  else
    if not await(T.menu, 500) then
      F.check(tag .. ": a found-nothing search hands the menu back", false,
        string.format("cb2=%08X", F.cb2()))
      return nil
    end
  end
  return list
end

-- Report a list and its common faults once.
local function checkList(tag, list, lo, hi)
  if not list then return end
  F.L(string.format("  %-28s rows=%3d owned=%3d lo=%d hi=%d head: %s",
    tag, list.n, list.owned, list.lo, list.hi, head(list)))
  F.check(tag .. ": every row carries a real dex number and species",
    #list.bad == 0, table.concat(list.bad, "; ", 1, math.min(#list.bad, 4)))
  if list.n > 0 then
    F.check(tag .. ": the count readout stops at the end of the list",
      list.termNum == 0xFFFF, "row " .. list.n .. " is dex " .. list.termNum)
  end
  if lo and list.n > 0 then
    F.check(tag .. ": every result belongs to the dex being searched",
      list.lo >= lo and list.hi <= hi, string.format("range %d..%d, wanted %d..%d", list.lo, list.hi, lo, hi))
  end
end

local function setDiff(a, b) -- members of a missing from b
  local out = {}
  for _, v in ipairs(a.nums) do if not b.set[v] then out[#out + 1] = v end end
  return out
end
local function setsEqual(a, b)
  return #setDiff(a, b) == 0 and #setDiff(b, a) == 0 and a.n == b.n
end

-- ---------------------------------------------------------------- scenario frame
local function arrive(tag, warp)
  F.L("== " .. tag)
  if not F.check(tag .. ": warped in", F.warpTo(warp[1], warp[2], warp[3], warp[4], warp[5],
    warp[6], warp[7], warp[8], warp[9], warp[10], warp[11], tag)) then return false end
  return F.check(tag .. ": control returns after the warp", awaitControl(tag .. " arrival"))
end

local scenarios = {}
local function scenario(name, fn) scenarios[#scenarios + 1] = { name = name, fn = fn } end

-- ---------------------------------------------------------------- partition
scenario("partition", function()
  if not arrive("partition", MAP_CHERRYGROVE) then return end
  enableNationalDex()
  dexFlags(1, DEX_DEOXYS, true, true)
  awaitControl("partition setup")
  if not F.check("partition: the Pokedex opens", openDex()) then closeDex("partition"); return end
  if not F.check("partition: SELECT opens the search menu", openSearchMenu()) then closeDex("partition"); return end
  topBar(0)
  if not F.check("partition: the search menu takes the cursor", enterMenu()) then closeDex("partition"); return end

  -- REGION DEX in Johto, no filters: the list every filtered search is carved out of.
  F.check("partition: MODE set to REGION DEX", setOpt(ROW_MODE, MODE_REGION, OPTS_MODE, "partition mode"))
  local base = runSearch(OK_NAT, "partition base")
  checkList("partition base (no filter)", base, DEX_CHIKORITA, DEX_CELEBI)
  if not base then closeDex("partition"); return end
  F.shot("partition_base_results")

  local union, overlap, total = {}, {}, 0
  for g = 1, 9 do
    if not F.check("partition: back to the search menu for group " .. g, reenterMenu("partition: back to the search menu for group ")) then break end
    F.check("partition: MODE stays REGION DEX for group " .. g, setOpt(ROW_MODE, MODE_REGION, OPTS_MODE, "partition g" .. g .. " mode"))
    F.check("partition: name group " .. g .. " selected", setOpt(ROW_NAME, g, OPTS_NAME, "partition g" .. g))
    local list = runSearch(OK_NAT, "partition name " .. g)
    checkList("partition name group " .. g, list, DEX_CHIKORITA, DEX_CELEBI)
    if list then
      total = total + list.n
      for _, v in ipairs(list.nums) do
        if union[v] then overlap[#overlap + 1] = v end
        union[v] = true
      end
      for _, v in ipairs(list.nums) do
        if not base.set[v] then
          F.check("partition: name group " .. g .. " only returns rows the unfiltered search holds",
            false, "dex " .. v .. " is not in the base list")
          break
        end
      end
    end
    if list and list.n == 0 then F.shot("partition_name_" .. g .. "_empty") end
  end
  local missing = {}
  for _, v in ipairs(base.nums) do if not union[v] then missing[#missing + 1] = v end end
  F.check("partition: the nine first-letter groups are disjoint", #overlap == 0,
    "repeated: " .. table.concat(overlap, " ", 1, math.min(#overlap, 6)))
  F.check("partition: the nine first-letter groups cover the whole list", #missing == 0,
    #missing .. " species in no group: " .. table.concat(missing, " ", 1, math.min(#missing, 8)))
  F.check("partition: the nine group counts add up to the unfiltered count", total == base.n,
    total .. " vs " .. base.n)

  local cunion, coverlap, ctotal = {}, {}, 0
  for c = 1, 10 do
    if not F.check("partition: back to the search menu for colour " .. c, reenterMenu("partition: back to the search menu for colour ")) then break end
    F.check("partition: MODE stays REGION DEX for colour " .. c, setOpt(ROW_MODE, MODE_REGION, OPTS_MODE, "partition c" .. c .. " mode"))
    F.check("partition: the name filter is cleared for colour " .. c, setOpt(ROW_NAME, 0, OPTS_NAME, "partition c" .. c .. " name"))
    F.check("partition: colour " .. c .. " selected", setOpt(ROW_COLOR, c, OPTS_COLOR, "partition c" .. c))
    local list = runSearch(OK_NAT, "partition colour " .. c)
    checkList("partition colour " .. c, list, DEX_CHIKORITA, DEX_CELEBI)
    if list then
      ctotal = ctotal + list.n
      for _, v in ipairs(list.nums) do
        if cunion[v] then coverlap[#coverlap + 1] = v end
        cunion[v] = true
      end
    end
  end
  local cmissing = {}
  for _, v in ipairs(base.nums) do if not cunion[v] then cmissing[#cmissing + 1] = v end end
  F.check("partition: the ten body colours are disjoint", #coverlap == 0,
    "repeated: " .. table.concat(coverlap, " ", 1, math.min(#coverlap, 6)))
  F.check("partition: the ten body colours cover the whole list", #cmissing == 0,
    #cmissing .. " species in no colour: " .. table.concat(cmissing, " ", 1, math.min(#cmissing, 8)))
  F.check("partition: the ten colour counts add up to the unfiltered count", ctotal == base.n,
    ctotal .. " vs " .. base.n)
  F.shot("partition_last_colour")
  closeDex("partition")
end)

-- ---------------------------------------------------------------- orders
scenario("orders", function()
  if not arrive("orders", MAP_CHERRYGROVE) then return end
  enableNationalDex()
  dexFlags(1, DEX_DEOXYS, true, true)
  -- One Johto native seen but not caught, so the four owned-only orders have to be shorter than
  -- the two seen orders and the difference is not zero by accident.
  setBit(S.SaveBlock1.dexCaught, DEX_CELEBI, false)
  awaitControl("orders setup")
  if not F.check("orders: the Pokedex opens", openDex()) then closeDex("orders"); return end

  local byOrder = {}
  local names = { [ORDER_NUM] = "NUMERICAL", [ORDER_ABC] = "A TO Z", [ORDER_HEAVY] = "HEAVIEST",
                  [ORDER_LIGHT] = "LIGHTEST", [ORDER_TALL] = "TALLEST", [ORDER_SMALL] = "SMALLEST" }
  for o = 0, 5 do
    if not F.check("orders: the search menu opens for " .. names[o], reenterMenu("orders: the search menu opens for ")) then break end
    F.check("orders: MODE set to REGION DEX for " .. names[o], setOpt(ROW_MODE, MODE_REGION, OPTS_MODE, "orders mode " .. o))
    F.check("orders: " .. names[o] .. " selected", setOpt(ROW_ORDER, o, OPTS_ORDER, "orders " .. o))
    local list = runSearch(OK_NAT, "orders " .. names[o])
    checkList("orders " .. names[o], list, DEX_CHIKORITA, DEX_CELEBI)
    byOrder[o] = list
    if list then
      F.check("orders: " .. names[o] .. " is the order the dex now reports",
        F.r16(view() + ORDER_AT) == o, "dexOrder=" .. F.r16(view() + ORDER_AT))
    end
    if o == ORDER_NUM or o == ORDER_HEAVY then F.shot("orders_" .. o .. "_results") end
  end

  local n, abc = byOrder[ORDER_NUM], byOrder[ORDER_ABC]
  if n and abc then
    F.check("orders: NUMERICAL and A TO Z list the same species", setsEqual(n, abc),
      string.format("%d vs %d rows, %d only in NUMERICAL", n.n, abc.n, #setDiff(n, abc)))
  end
  local function reversePair(a, b, an, bn)
    if not (a and b) then return end
    local same = a.n == b.n
    if same then
      for i = 1, a.n do
        if a.nums[i] ~= b.nums[a.n - i + 1] then same = false; break end
      end
    end
    F.check(string.format("orders: %s is %s reversed", bn, an), same,
      string.format("%d vs %d rows, heads %s / %s", a.n, b.n, head(a, 5), head(b, 5)))
  end
  reversePair(byOrder[ORDER_HEAVY], byOrder[ORDER_LIGHT], "HEAVIEST", "LIGHTEST")
  reversePair(byOrder[ORDER_TALL], byOrder[ORDER_SMALL], "TALLEST", "SMALLEST")
  if n and byOrder[ORDER_HEAVY] then
    F.check("orders: the weight and height orders hold only caught species",
      byOrder[ORDER_HEAVY].n == byOrder[ORDER_HEAVY].owned and byOrder[ORDER_HEAVY].n == n.owned,
      string.format("%d rows, %d owned, %d owned in NUMERICAL",
        byOrder[ORDER_HEAVY].n, byOrder[ORDER_HEAVY].owned, n.owned))
    F.check("orders: the one seen-not-caught species is only in the seen orders",
      n.set[DEX_CELEBI] and not byOrder[ORDER_HEAVY].set[DEX_CELEBI])
  end
  if byOrder[ORDER_HEAVY] and byOrder[ORDER_TALL] then
    F.check("orders: HEAVIEST and TALLEST hold the same species",
      setsEqual(byOrder[ORDER_HEAVY], byOrder[ORDER_TALL]),
      string.format("%d vs %d rows", byOrder[ORDER_HEAVY].n, byOrder[ORDER_TALL].n))
  end
  closeDex("orders")
end)

-- ---------------------------------------------------------------- types
scenario("types", function()
  if not arrive("types", MAP_PALLET) then return end
  enableNationalDex()
  dexFlags(1, DEX_DEOXYS, true, true)
  awaitControl("types setup")
  if not F.check("types: the Pokedex opens", openDex()) then closeDex("types"); return end

  -- The Kanto dex is a hand-ordered list, not national 1-151: with the expansion's cross-gen
  -- evolutions on it carries Espeon, Steelix and Blissey too. So membership is checked against
  -- the unfiltered REGION DEX search rather than a number range.
  local base
  local function search(tag, t1, t2)
    if not F.check("types: the search menu opens for " .. tag, reenterMenu("types: the search menu opens for ")) then return nil end
    if not setOpt(ROW_MODE, MODE_REGION, OPTS_MODE, "types mode " .. tag) then return nil end
    if not setOpt(ROW_TYPE1, t1, OPTS_TYPE, "types left " .. tag) then return nil end
    if not setOpt(ROW_TYPE2, t2, OPTS_TYPE, "types right " .. tag) then return nil end
    local list = runSearch(OK_NAT, "types " .. tag)
    checkList("types " .. tag, list)
    if list and base and #setDiff(list, base) > 0 then
      F.check("types: " .. tag .. " only returns Kanto dex members", false,
        "outside: " .. table.concat(setDiff(list, base), " ", 1, math.min(#setDiff(list, base), 6)))
    end
    return list
  end

  local none = search("none set", 0, 0)
  base = none
  if none then
    F.check("types: the Kanto REGION DEX search holds BULBASAUR and no TREECKO",
      none.set[DEX_BULBASAUR] and not none.set[DEX_TREECKO])
  end
  local grass = search("GRASS", TY_GRASS, 0)
  local poison = search("POISON", TY_POISON, 0)
  local gp = search("GRASS + POISON", TY_GRASS, TY_POISON)
  local pg = search("POISON + GRASS", TY_POISON, TY_GRASS)
  local rightOnly = search("right slot only, GRASS", 0, TY_GRASS)
  local normalTwice = search("NORMAL + NORMAL", TY_NORMAL, TY_NORMAL)
  local normal = search("NORMAL", TY_NORMAL, 0)
  local impossible = search("FIRE + WATER", TY_FIRE, TY_WATER)

  if none and grass then
    F.check("types: an unset type pair filters nothing", none.n > grass.n,
      string.format("%d unfiltered vs %d GRASS", none.n, grass.n))
    F.check("types: a one-type search only returns caught species", grass.n == grass.owned,
      string.format("%d rows, %d owned", grass.n, grass.owned))
  end
  if gp and grass and poison then
    F.check("types: GRASS + POISON is inside both one-type searches",
      #setDiff(gp, grass) == 0 and #setDiff(gp, poison) == 0,
      string.format("%d rows, %d outside GRASS, %d outside POISON",
        gp.n, #setDiff(gp, grass), #setDiff(gp, poison)))
    F.check("types: GRASS + POISON finds something", gp.n > 0)
  end
  if gp and pg then
    F.check("types: the two type slots are symmetric", setsEqual(gp, pg),
      string.format("%d vs %d rows", gp.n, pg.n))
  end
  if rightOnly and grass then
    F.check("types: a type in the right slot alone searches that one type",
      setsEqual(rightOnly, grass), string.format("%d vs %d rows", rightOnly.n, grass.n))
  end
  if normalTwice and normal then
    F.check("types: the same type twice returns only single-typed species",
      normalTwice.n > 0 and normalTwice.n < normal.n and #setDiff(normalTwice, normal) == 0,
      string.format("%d of %d NORMAL", normalTwice.n, normal.n))
  end
  if impossible then
    F.check("types: FIRE + WATER finds nothing", impossible.n == 0, impossible.n .. " rows")
    F.shot("types_impossible_pair")
  end

  -- Every caught species has a first type and a type search only returns caught species, so the
  -- eighteen one-type searches have to cover exactly the caught rows of the unfiltered list.
  if none then
    local cover, extra = {}, {}
    local allTypes = { TY_NORMAL, TY_FIGHTING, TY_FLYING, TY_POISON, TY_GROUND, TY_ROCK, TY_BUG,
                       TY_GHOST, TY_STEEL, TY_FIRE, TY_WATER, TY_GRASS, TY_ELECTRIC, TY_PSYCHIC,
                       TY_ICE, TY_DRAGON, TY_DARK, TY_FAIRY }
    for _, t in ipairs(allTypes) do
      local list = search("one type " .. t, t, 0)
      if list then
        for _, v in ipairs(list.nums) do
          cover[v] = true
          if not none.set[v] then extra[#extra + 1] = v end
        end
      end
    end
    local covered = 0
    for _ in pairs(cover) do covered = covered + 1 end
    F.check("types: the eighteen one-type searches cover exactly the caught rows",
      covered == none.owned, string.format("%d covered, %d caught of %d rows", covered, none.owned, none.n))
    F.check("types: no one-type search returns a species the unfiltered search does not hold",
      #extra == 0, table.concat(extra, " ", 1, math.min(#extra, 6)))
  end
  closeDex("types")
end)

-- ---------------------------------------------------------------- readout
-- The SEEN / CAUGHT figures beside the list have to count the dex the list is showing. Every
-- region is checked the same way, on the same flags, so a region whose counter walks a different
-- set of species than its list stands out against the other two.
scenario("readout", function()
  local function regionReadout(tag, warp, label)
    if not arrive(tag, warp) then return end
    enableNationalDex()
    if not F.check(tag .. ": the Pokedex opens", openDex()) then closeDex(tag); return end
    if not F.check(tag .. ": SHIFT to REGION DEX", shiftToRegionDex()) then closeDex(tag); return end
    F.idle(80)
    local rows = count()
    local seen, owned = seenRows()
    local rSeen, rCaught = readoutRow(READOUT_Y_SEEN), readoutRow(READOUT_Y_CAUGHT)
    F.L(string.format("  %s REGION DEX rows=%d seen=%d owned=%d readout SEEN=%s CAUGHT=%s",
      tag, rows, seen, owned, tostring(rSeen), tostring(rCaught)))
    F.shot(tag .. "_readout")
    F.check(tag .. ": the SEEN readout is on screen", rSeen ~= nil)
    F.check(tag .. ": the CAUGHT readout is on screen", rCaught ~= nil)
    F.check(tag .. ": the " .. label .. " SEEN readout counts the species in the " .. label .. " dex",
      rSeen == seen, string.format("readout %s, list holds %d seen", tostring(rSeen), seen))
    F.check(tag .. ": the " .. label .. " CAUGHT readout counts the species in the " .. label .. " dex",
      rCaught == owned, string.format("readout %s, list holds %d caught", tostring(rCaught), owned))
    closeDex(tag)
  end

  -- Chikorita, Bayleef and Meganium are Johto natives and not Kanto dex entries; Blissey is a
  -- Kanto dex entry (a cross-generation evolution of Chansey) whose national number is past the
  -- dex's own length. In Pallet Town the list is the one Blissey row and the readout has to
  -- agree; counting the regional number as a national one scores the three Johto natives
  -- instead and never scores Blissey.
  clearDex()
  dexFlags(DEX_CHIKORITA, DEX_MEGANIUM, true, true)
  dexFlags(DEX_BLISSEY, DEX_BLISSEY, true, true)
  regionReadout("readout_kanto_few", MAP_PALLET, "KANTO")
  regionReadout("readout_johto_few", MAP_CHERRYGROVE, "JOHTO")
  regionReadout("readout_hoenn_few", MAP_OLDALE, "HOENN")

  dexFlags(1, DEX_DEOXYS, true, true)
  regionReadout("readout_kanto_full", MAP_PALLET, "KANTO")
  regionReadout("readout_johto_full", MAP_CHERRYGROVE, "JOHTO")
  regionReadout("readout_hoenn_full", MAP_OLDALE, "HOENN")
end)

-- ---------------------------------------------------------------- national
scenario("national", function()
  if not arrive("national", MAP_OLDALE) then return end
  enableNationalDex()
  dexFlags(1, DEX_DEOXYS, true, true)
  awaitControl("national setup")
  if not F.check("national: the Pokedex opens", openDex()) then closeDex("national"); return end

  if not F.check("national: the search menu opens", reenterMenu("national: the search menu opens")) then closeDex("national"); return end
  F.check("national: MODE set to NATIONAL DEX", setOpt(ROW_MODE, MODE_NATIONAL, OPTS_MODE, "national mode"))
  local nat = runSearch(OK_NAT, "national all")
  checkList("national, no filter", nat, DEX_BULBASAUR, NATIONAL_DEX_COUNT)
  if nat then
    F.check("national: the dex reports NATIONAL mode", F.r16(view() + MODE_AT) == 1,
      "dexMode=" .. F.r16(view() + MODE_AT))
    F.check("national: a NATIONAL search in Hoenn reaches outside the Hoenn dex",
      nat.set[DEX_BULBASAUR] and nat.set[DEX_CHIKORITA] and nat.set[DEX_TREECKO],
      string.format("bulbasaur=%s chikorita=%s treecko=%s",
        tostring(nat.set[DEX_BULBASAUR]), tostring(nat.set[DEX_CHIKORITA]), tostring(nat.set[DEX_TREECKO])))
    F.shot("national_results")
  end

  -- The same place in REGION DEX has to shrink back to Hoenn.
  if F.check("national: the search menu reopens", reenterMenu("national: the search menu reopens")) then
    F.check("national: MODE set back to REGION DEX", setOpt(ROW_MODE, MODE_REGION, OPTS_MODE, "national back"))
    local reg = runSearch(OK_NAT, "national region")
    checkList("national, REGION DEX in Hoenn", reg)
    if reg and nat then
      F.check("national: REGION DEX in Hoenn is shorter than the national list", reg.n < nat.n,
        string.format("%d vs %d rows", reg.n, nat.n))
      F.check("national: REGION DEX in Hoenn holds no Kanto or Johto species",
        not reg.set[DEX_BULBASAUR] and not reg.set[DEX_CHIKORITA])
    end
  end
  closeDex("national")
end)

-- ---------------------------------------------------------------- nonat
scenario("nonat", function()
  if not arrive("nonat", MAP_CHERRYGROVE) then return end
  enableNationalDex()           -- normalises mode and order
  dexFlags(1, DEX_DEOXYS, true, true)
  revokeNationalDex()           -- then take the grant away again
  awaitControl("nonat setup")
  if not F.check("nonat: the Pokedex opens", openDex()) then closeDex("nonat"); return end
  F.shot("nonat_list")
  if not F.check("nonat: the search menu opens", openSearchMenu()) then closeDex("nonat"); return end
  topBar(0)
  F.shot("nonat_search_menu")
  if not F.check("nonat: the search menu takes the cursor", enterMenu()) then closeDex("nonat"); return end

  -- Without the National Dex the MODE row is off the movement map, so OK sits one row higher.
  local base = runSearch(OK_REGIONAL, "nonat base")
  checkList("nonat, no filter", base, DEX_CHIKORITA, DEX_CELEBI)
  if base then
    F.check("nonat: the dex stays in REGION DEX mode", F.r16(view() + MODE_AT) == 0,
      "dexMode=" .. F.r16(view() + MODE_AT))
    F.shot("nonat_results")
  end
  if F.check("nonat: the search menu reopens", reenterMenu("nonat: the search menu reopens")) then
    F.check("nonat: a colour is selectable without the National Dex",
      setOpt(ROW_COLOR, 2, OPTS_COLOR, "nonat colour"))
    local list = runSearch(OK_REGIONAL, "nonat colour")
    checkList("nonat colour BLUE", list, DEX_CHIKORITA, DEX_CELEBI)
    if list and base then
      F.check("nonat: a colour search is inside the unfiltered Johto list",
        #setDiff(list, base) == 0, #setDiff(list, base) .. " rows outside it")
    end
  end
  -- Five Downs would walk onto MODE on the national map; here it must stay on OK.
  if F.check("nonat: the search menu reopens for the extra Down", reenterMenu("nonat: the search menu reopens for the extra Down")) then
    toRow({ OK_REGIONAL + 2, 0 })
    F.press("A", 2)
    F.check("nonat: a Down past OK still runs the search, it does not fall into a hidden row",
      await(T.done, 900), string.format("cb2=%08X", F.cb2()))
    F.press("A", 2); F.idle(20)
    await(T.results, 900)
  end
  closeDex("nonat")
  enableNationalDex()
end)

-- ---------------------------------------------------------------- one
scenario("one", function()
  if not arrive("one", MAP_PALLET) then return end
  enableNationalDex()
  clearDex()
  dexFlags(DEX_BULBASAUR, DEX_BULBASAUR, true, true)
  awaitControl("one setup")
  if not F.check("one: the Pokedex opens with a single entry", openDex()) then closeDex("one"); return end
  F.check("one: the list holds exactly that one entry", count() == 1, count() .. " rows")

  local function search(tag, setup, want)
    if not F.check("one: the search menu opens for " .. tag, reenterMenu("one: the search menu opens for ")) then return nil end
    if not setOpt(ROW_MODE, MODE_REGION, OPTS_MODE, "one mode " .. tag) then return nil end
    if not setup(tag) then return nil end
    local list = runSearch(OK_NAT, "one " .. tag)
    checkList("one " .. tag, list)
    if list then
      F.check("one: " .. tag .. " returns " .. want .. " row(s)", list.n == want, list.n .. " rows")
    end
    return list
  end

  local function clear(tag)
    return setOpt(ROW_NAME, 0, OPTS_NAME, "one clearname " .. tag)
      and setOpt(ROW_COLOR, 0, OPTS_COLOR, "one clearcolour " .. tag)
      and setOpt(ROW_TYPE1, 0, OPTS_TYPE, "one cleart1 " .. tag)
      and setOpt(ROW_TYPE2, 0, OPTS_TYPE, "one cleart2 " .. tag)
  end

  search("GRASS", function(t) return clear(t) and setOpt(ROW_TYPE1, TY_GRASS, OPTS_TYPE, "one grass") end, 1)
  search("FIRE", function(t) return clear(t) and setOpt(ROW_TYPE1, TY_FIRE, OPTS_TYPE, "one fire") end, 0)
  search("name ABC", function(t) return clear(t) and setOpt(ROW_NAME, 1, OPTS_NAME, "one abc") end, 1)
  search("name YZ", function(t) return clear(t) and setOpt(ROW_NAME, 9, OPTS_NAME, "one yz") end, 0)
  local last = search("GREEN", function(t) return clear(t) and setOpt(ROW_COLOR, 4, OPTS_COLOR, "one green") end, 1)

  -- Open that single result's pages and come back to it.
  if last and last.n == 1 and taskLive(T.results) then
    F.shot("one_single_result")
    local before = readList()
    F.press("A", 2); F.idle(200)
    F.check("one: the single result opens its info page", not taskLive(T.results) and inDex(),
      string.format("cb2=%08X", F.cb2()))
    F.shot("one_info")
    tap("Right", 1, 120); F.shot("one_area")
    tap("Right", 1, 120); F.shot("one_size")
    tap("Right", 1, 120); F.shot("one_evolution")
    tap("Start", 1, 150)
    F.check("one: the forms page opens from the evolution page",
      taskLive(S.Task_HandleFormsScreenInput) or inDex())
    F.shot("one_forms")
    tap("Start", 1, 150)       -- back to the evolution page
    tap("Left", 4, 120)        -- back round to the info page
    F.press("B", 2)
    F.check("one: backing out of the pages returns to the search results",
      await(T.results, 900), string.format("cb2=%08X", F.cb2()))
    F.idle(60)
    local after = readList()
    F.check("one: the result list survives the page trip", setsEqual(before, after),
      string.format("%d rows before, %d after, head %s / %s", before.n, after.n, head(before, 4), head(after, 4)))
    F.check("one: the cursor is still on the result", F.r16(view() + SEL_AT) == 0,
      "selectedPokemon=" .. F.r16(view() + SEL_AT))
    F.shot("one_back_on_results")
  end
  closeDex("one")
  dexFlags(1, DEX_DEOXYS, true, true)
end)

-- ---------------------------------------------------------------- empty
scenario("empty", function()
  if not arrive("empty", MAP_CHERRYGROVE) then return end
  enableNationalDex()
  clearDex()
  awaitControl("empty setup")
  if not F.check("empty: the Pokedex opens with nothing seen", openDex()) then closeDex("empty"); return end
  F.check("empty: the list is empty", count() == 0, count() .. " rows")
  F.shot("empty_list")
  if not F.check("empty: the search menu opens", reenterMenu("empty: the search menu opens")) then closeDex("empty"); return end
  F.check("empty: MODE set to REGION DEX", setOpt(ROW_MODE, MODE_REGION, OPTS_MODE, "empty mode"))
  local list = runSearch(OK_NAT, "empty base")
  if list then
    F.check("empty: an empty dex finds nothing", list.n == 0, list.n .. " rows")
    F.shot("empty_no_match")
  end
  -- And once more with a filter, so the found-nothing path runs twice in a row.
  if F.check("empty: the search menu is still live", taskLive(T.menu)) then
    F.check("empty: a colour is selectable with nothing seen", setOpt(ROW_COLOR, 1, OPTS_COLOR, "empty colour"))
    local l2 = runSearch(OK_NAT, "empty colour")
    if l2 then F.check("empty: a filtered search on an empty dex finds nothing", l2.n == 0, l2.n .. " rows") end
  end
  -- B out of the menu and the top bar, back to the empty list, then off the screen.
  F.press("B", 2); F.idle(40)
  F.check("empty: B hands the menu back to the top bar", taskLive(T.top))
  closeDex("empty")
  F.check("empty: no crash screen", not F.crashScreen())
  dexFlags(1, DEX_DEOXYS, true, true)
end)

-- ---------------------------------------------------------------- scroll
scenario("scroll", function()
  if not arrive("scroll", MAP_CHERRYGROVE) then return end
  enableNationalDex()
  dexFlags(1, DEX_DEOXYS, true, true)
  awaitControl("scroll setup")
  if not F.check("scroll: the Pokedex opens", openDex()) then closeDex("scroll"); return end

  tap("Down", 20, 12); F.idle(60)
  local mainRow = F.r16(view() + SEL_AT)
  local mainCount = count()
  F.L(string.format("  main list row %d of %d", mainRow, mainCount))
  F.check("scroll: the main list scrolled off row 0", mainRow > 0, "row " .. mainRow)
  F.shot("scroll_main_scrolled")

  if not F.check("scroll: the search menu opens", reenterMenu("scroll: the search menu opens")) then closeDex("scroll"); return end
  F.check("scroll: MODE set to REGION DEX", setOpt(ROW_MODE, MODE_REGION, OPTS_MODE, "scroll mode"))
  F.check("scroll: name group MNO selected", setOpt(ROW_NAME, 5, OPTS_NAME, "scroll name"))
  local list = runSearch(OK_NAT, "scroll results")
  checkList("scroll results", list, DEX_CHIKORITA, DEX_CELEBI)
  if not (list and list.n > 2) then closeDex("scroll"); return end

  F.check("scroll: the results list opens on its first row", F.r16(view() + SEL_AT) == 0,
    "selectedPokemon=" .. F.r16(view() + SEL_AT))
  tap("Down", 2, 14); F.idle(50)
  local resRow = F.r16(view() + SEL_AT)
  F.check("scroll: the results list scrolls", resRow > 0, "row " .. resRow)
  F.shot("scroll_results_scrolled")

  F.press("A", 2); F.idle(220)
  F.check("scroll: a result opens its page", not taskLive(T.results) and inDex())
  F.press("B", 2)
  F.check("scroll: B returns to the results", await(T.results, 900), string.format("cb2=%08X", F.cb2()))
  F.idle(60)
  F.check("scroll: the results row is where it was left", F.r16(view() + SEL_AT) == resRow,
    string.format("%d, was %d", F.r16(view() + SEL_AT), resRow))
  F.check("scroll: the results list is intact after the page trip", count() == list.n,
    count() .. " rows, was " .. list.n)

  F.press("B", 2)
  F.check("scroll: B leaves the results for the Pokedex list", await(T.list, 900),
    string.format("cb2=%08X", F.cb2()))
  F.idle(80)
  F.check("scroll: the Pokedex list is the whole region dex again", count() == mainCount,
    count() .. " rows, was " .. mainCount)
  F.check("scroll: the Pokedex list is back on the row the search left it on",
    F.r16(view() + SEL_AT) == mainRow, string.format("%d, was %d", F.r16(view() + SEL_AT), mainRow))
  F.check("scroll: the row the list reopens on is inside the list",
    F.r16(view() + SEL_AT) < count(), string.format("%d of %d", F.r16(view() + SEL_AT), count()))
  F.shot("scroll_back_on_main")
  closeDex("scroll")
end)

-- ---------------------------------------------------------------- mash
scenario("mash", function()
  if not arrive("mash", MAP_CHERRYGROVE) then return end
  enableNationalDex()
  dexFlags(1, DEX_DEOXYS, true, true)
  awaitControl("mash setup")

  local keys = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
  local rng = SEED
  local function nextKey()
    rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF
    return keys[(rng >> 16) % #keys + 1]
  end

  for pass = 1, 3 do
    local tag = "mash pass " .. pass
    if not F.check(tag .. ": the Pokedex opens", openDex()) then closeDex(tag); break end
    if not F.check(tag .. ": the search menu opens", openSearchMenu()) then closeDex(tag); break end

    -- Mash the top bar, then the menu, then an open option list.
    for _ = 1, 14 do F.press(nextKey(), 2); F.idle(4) end
    -- Two B presses can leave both the search and the main list. Let the
    -- transition finish before deciding which screen can take the next key.
    F.idle(90)
    F.check(tag .. ": the search-screen mash returns to the Pokedex or field", inDex() or F.ow(),
      string.format("cb2=%08X", F.cb2()))
    F.check(tag .. ": no crash screen after the search-screen mash", not F.crashScreen())
    F.shot("mash_" .. pass .. "_screen")

    -- SHIFT and SEARCH share the same menu and parameter tasks but have
    -- different rows. Return to the top bar and explicitly choose SEARCH.
    if F.ow() then
      closeDex(tag)
      if not F.check(tag .. ": the Pokedex reopens after backing out", openDex()) then break end
    end
    for _ = 1, 8 do
      if taskLive(T.top) then break end
      if taskLive(T.list) or taskLive(T.results) then openSearchMenu(); break end
      F.press(taskLive(T.done) and "A" or "B", 2); F.idle(40)
    end
    if taskLive(T.top) then topBar(0); enterMenu() end
    if F.check(tag .. ": SEARCH opens after the mash", taskLive(T.menu)) then
      F.shot("mash_" .. pass .. "_search_ready")
      setOpt(ROW_MODE, MODE_REGION, OPTS_MODE, tag .. " mode")
      setOpt(ROW_NAME, (pass * 3) % 9 + 1, OPTS_NAME, tag .. " name")
      toRow({ OK_NAT, 0 })
      F.press("A", 2)
      for _ = 1, 20 do F.press(nextKey(), 2); F.idle(3) end
      F.idle(240)
      F.check(tag .. ": no crash screen after mashing the search", not F.crashScreen())
      F.check(tag .. ": the Pokedex is still running after mashing the search", inDex() or F.ow(),
        string.format("cb2=%08X", F.cb2()))
      F.shot("mash_" .. pass .. "_after_search")
      if taskLive(T.done) then
        F.press("A", 2); F.idle(120)
        F.shot("mash_" .. pass .. "_acknowledged")
      end
      if taskLive(T.results) or taskLive(T.list) then
        local list = readList()
        F.check(tag .. ": the list a mashed search left behind is well formed", #list.bad == 0,
          table.concat(list.bad, "; ", 1, math.min(#list.bad, 4)))
        F.check(tag .. ": the cursor is inside that list",
          list.n == 0 or F.r16(view() + SEL_AT) < list.n,
          string.format("row %d of %d", F.r16(view() + SEL_AT), list.n))
      end
      -- And a mash over the start menu the results page carries.
      if taskLive(T.results) then
        F.press("Start", 2); F.idle(60)
        for _ = 1, 12 do F.press(nextKey(), 2); F.idle(4) end
        F.idle(180)
        F.check(tag .. ": no crash screen after mashing the results start menu", not F.crashScreen())
        F.shot("mash_" .. pass .. "_resmenu")
      end
    end
    closeDex(tag)
    F.check(tag .. ": the field is walkable afterwards", F.step("Down") or F.step("Up"))
  end
end)

-- ----------------------------------------------------------------
F.run(function()
  if not F.check("boots to the hub", F.boot(100)) then F.finish(); return end
  flag(FLAG_SYS_POKEDEX_GET, true)
  enableNationalDex()
  awaitControl("setup")
  F.L("seed " .. SEED .. (ONLY and (", only " .. ONLY) or ""))

  for _, sc in ipairs(scenarios) do
    if not ONLY or sc.name:find(ONLY, 1, true) then
      sc.fn()
      if F.crashScreen() then F.check(sc.name .. ": no crash screen", false); break end
    end
  end

  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
