-- Names inside field text fit the message box, with every name at its widest.
--
-- The player is named "MMMMMMM" (every naming-screen glyph is 6 px, so this is the widest name),
-- the lead Pokemon is nicknamed with twelve Ms (POKEMON_NAME_LENGTH), and the scenes below are the
-- lines ValidateTextWidth.py measures closest to the edge with those values, in all three regions.
-- Debug setup only reaches each scene (flags, vars, a warp); the lines print from the scene's own
-- script after a real talk, a real door or a real menu choice.
--
-- The field text printer is read every frame at Mid text speed, which prints one glyph per tick:
-- a line's end is the largest currentX seen before the pen returns to the left edge, and a line
-- that waits on the "more text" arrow is one whose last consumed byte is \p or \l. Oracle: no line
-- inks past 208 px (the 26-tile box), and no waiting line on the bottom row inks past 200 px
-- (SWSH_MESSAGE_BOX clears the 8 px corner under the arrow). Each named target line must also be
-- seen and its ink logged beside the width the host check predicts. Every prompt is screenshotted.
--
-- The registered row runs every case; --case-name NamesInTextFit_kanto (or _johto, _hoenn) runs one region.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "NamesInTextFit")

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local BOX_WIDTH, ARROW_WIDTH, BOTTOM_ROW_Y = 208, 8, 17
local P_WINDOW, P_FONT, P_X, P_Y, P_CURX, P_CURY = 8, 12, 13, 14, 15, 16
local FONT_NORMAL = 1
local CHAR_SPACE, CHAR_PROMPT_SCROLL, CHAR_PROMPT_CLEAR = 0x00, 0xFA, 0xFB
local SHORT_INK = { [0xDD] = 1, [0xE0] = 1, [0xA2] = 1 }
local CHAR_M = 0xC7
local MALE, FEMALE = 0, 1
local TEXT_MID = 1
local MON = S.Pokemon.size
local GROUP = (os.getenv("PW_CASE_NAME") or ""):lower()

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end

-- ---- setup only ---------------------------------------------------------------------------------
local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function runScript(bytes)
  for i = 1, 3000 do
    if hasControl() then break end
    if i % 20 == 0 then F.press("B", 2) else F.idle(1) end
  end
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 300 do F.idle(1); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then break end end
end
local function awaitControl(tag)
  for i = 1, 3000 do
    if hasControl() then return true end
    if i % 20 == 0 then F.press("B", 2) else F.idle(1) end
  end
  F.L("  " .. tag .. ": control never came back: " .. where())
  return false
end
local function setflag(id) local b = { 0x29 }; le16(b, id); b[#b + 1] = 0x02; runScript(b) end
local function clearflag(id) local b = { 0x2A }; le16(b, id); b[#b + 1] = 0x02; runScript(b) end
local function setvar(id, v) local b = { 0x16 }; le16(b, id); le16(b, v); b[#b + 1] = 0x02; runScript(b) end

local function giveParty()
  F.dbg(); F.idle(40); F.sel(2); F.idle(40)
  for _ = 1, 9 do F.press("Down", 2); F.idle(12) end
  F.press("A", 2); F.idle(180); F.bOut(6); F.idle(60)
end

-- Substruct 0 holds the 11th and 12th nickname characters (include/pokemon.h).
local function order(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end
local function writeWord(a, idx, v)
  local key = F.r32(a) ~ F.r32(a + 4)
  local old = F.r32(a + 32 + idx * 4) ~ key
  F.w32(a + 32 + idx * 4, v ~ key)
  local d = (v & 0xFFFF) + (v >> 16) - (old & 0xFFFF) - (old >> 16)
  F.w16(a + 28, (F.r16(a + 28) + d) & 0xFFFF)
end
local function readWord(a, idx) return F.r32(a + 32 + idx * 4) ~ (F.r32(a) ~ F.r32(a + 4)) end
local function nicknameLead()
  local a = S.gParties
  for i = 0, 9 do F.w8(a + 8 + i, CHAR_M) end
  local o = order(F.r32(a))
  local w1 = readWord(a, o[0] + 1)
  writeWord(a, o[0] + 1, (w1 & ~(0xFF << 21)) | (CHAR_M << 21))
  local w2 = readWord(a, o[0] + 2)
  writeWord(a, o[0] + 2, (w2 & ~(0xFF << 22)) | (CHAR_M << 22))
end
-- Two more party members (copies of the lead): the Day-Care takes one only from a party of three.
local function duplicateLead()
  for slot = 1, 2 do
    for i = 0, MON - 1 do F.w8(S.gParties + slot * MON + i, F.r8(S.gParties + i)) end
  end
  F.w8(S.gPartiesCount, 3)
end
local function leadChecksumOk()
  local a = S.gParties
  local key = F.r32(a) ~ F.r32(a + 4)
  local sum = 0
  for k = 0, 11 do local w = F.r32(a + 32 + k * 4) ~ key; sum = sum + (w & 0xFFFF) + (w >> 16) end
  return (sum & 0xFFFF) == F.r16(a + 28)
end

local function identity(gender)
  local sb2 = F.sb2()
  for i = 0, 6 do F.w8(sb2 + i, CHAR_M) end
  F.w8(sb2 + 7, 0xFF)
  F.w8(sb2 + S.SaveBlock2.playerGender, gender)
  local a = sb2 + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | TEXT_MID)
end


-- ---- walking: BFS over the live collision grid and the live objects ------------------------------
local MAPGRID_COLLISION_MASK = 0x0C00
local FOLLOWER, PLAYER, CAMERA = 0xFE, 0xFF, 0x7F
local function objects()
  local out = {}
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 then
      out[#out + 1] = { localId = F.r8(b + S.ObjectEvent.localId),
        x = F.rs16(b + S.ObjectEvent.x) - 7, y = F.rs16(b + S.ObjectEvent.y) - 7,
        invisible = (F.r8(b + S.ObjectEvent.flags1) & 0x20) ~= 0 }
    end
  end
  return out
end
local function blocked(x, y)
  local w = F.r32(S.gBackupMapLayout + S.BackupMapLayout.width)
  local h = F.r32(S.gBackupMapLayout + S.BackupMapLayout.height)
  local map = F.r32(S.gBackupMapLayout + S.BackupMapLayout.map)
  if x < 0 or y < 0 or x + 14 >= w or y + 14 >= h then return true end
  return (F.r16(map + ((x + 7) + (y + 7) * w) * 2) & MAPGRID_COLLISION_MASK) ~= 0
end
local function bfs(gx, gy)
  local sx, sy = F.pos()
  local occ = {}
  for _, o in ipairs(objects()) do
    if o.localId ~= PLAYER and o.localId ~= CAMERA and o.localId ~= FOLLOWER and not o.invisible then occ[o.x .. "," .. o.y] = true end
  end
  local q, head, prev = { { sx, sy } }, 1, { [sx .. "," .. sy] = false }
  while head <= #q do
    local x, y = q[head][1], q[head][2]; head = head + 1
    if x == gx and y == gy then
      local path = {}
      local k = x .. "," .. y
      while prev[k] do path[#path + 1] = { x, y }; x, y = prev[k][1], prev[k][2]; k = x .. "," .. y end
      local rev = {}
      for i = #path, 1, -1 do rev[#rev + 1] = path[i] end
      return rev
    end
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      local nx, ny = x + d[1], y + d[2]
      local k = nx .. "," .. ny
      if prev[k] == nil and not blocked(nx, ny) and not occ[k] then prev[k] = { x, y }; q[#q + 1] = { nx, ny } end
    end
  end
  return nil
end
local function walkTo(gx, gy)
  for _ = 1, 4 do
    local path = bfs(gx, gy)
    if not path then return false end
    local ok = true
    for _, p in ipairs(path) do
      local x, y = F.pos()
      local dir = (p[1] > x and "Right") or (p[1] < x and "Left") or (p[2] > y and "Down") or "Up"
      if not F.step(dir) then ok = false; break end
    end
    local x, y = F.pos()
    if ok and x == gx and y == gy then return true end
  end
  local x, y = F.pos()
  return x == gx and y == gy
end
-- Walk beside an object (it may wander) and face it.
local function approach(localId)
  for _ = 1, 6 do
    local target = nil
    for _, o in ipairs(objects()) do if o.localId == localId then target = o end end
    if not target then return false, "no such object" end
    -- Beside it, or two tiles off across a counter.
    for _, d in ipairs({ { 0, 1, "Up" }, { -1, 0, "Right" }, { 1, 0, "Left" }, { 0, -1, "Down" },
                         { 0, 2, "Up" }, { -2, 0, "Right" }, { 2, 0, "Left" }, { 0, -2, "Down" } }) do
      local ax, ay = target.x + d[1], target.y + d[2]
      local across = math.abs(d[1]) + math.abs(d[2]) == 2
      local mid = not across or blocked(target.x + d[1] // 2, target.y + d[2] // 2)
      if mid and not blocked(ax, ay) and walkTo(ax, ay) then
        F.face(d[3])
        for _, o in ipairs(objects()) do
          if o.localId == localId and o.x == target.x and o.y == target.y then return true, d[3] end
        end
        break
      end
    end
    F.idle(30)
  end
  return false, "the object kept moving"
end

-- ---- the line recorder --------------------------------------------------------------------------
local function printer()
  local p = F.r32(S.sFirstTextPrinter)
  if p < 0x02000000 or p >= 0x02040000 then return nil end
  return p
end

local layoutChecked = false
local function newRec(tag) return { tag = tag, lines = {}, cur = nil, prompts = 0 } end
local function closeLine(rec)
  local c = rec.cur
  if c and c.pen > 0 then rec.lines[#rec.lines + 1] = c end
  rec.cur = nil
end
local function poll(rec)
  local p = printer()
  if not p then closeLine(rec); return nil end
  if not layoutChecked then
    layoutChecked = true
    F.check("field text printer layout is the one measured (font 1, x 0, y 1)",
      F.r8(p + P_FONT) == FONT_NORMAL and F.r8(p + P_X) == 0 and F.r8(p + P_Y) == 1,
      string.format("font=%d x=%d y=%d", F.r8(p + P_FONT), F.r8(p + P_X), F.r8(p + P_Y)))
  end
  local x, y, ptr = F.r8(p + P_CURX), F.r8(p + P_CURY), F.r32(p)
  local c = rec.cur
  if c and (x < c.lastX or y ~= c.y or ptr < c.lastPtr) then closeLine(rec); c = nil end
  if not c then
    c = { y = y, pen = 0, ink = 0, lastX = x, lastPtr = ptr, wait = false, page = rec.prompts + 1 }
    rec.cur = c
  end
  if x > c.lastX or (x > 0 and c.pen == 0) then
    local b = F.r8(ptr - 1)
    if b ~= CHAR_SPACE and b < 0xF7 then c.ink = x - (SHORT_INK[b] or 0) end
    c.pen = math.max(c.pen, x)
  end
  c.lastX, c.lastPtr = x, ptr
  local last = F.r8(ptr - 1)
  c.wait = (last == CHAR_PROMPT_CLEAR or last == CHAR_PROMPT_SCROLL)
  return c
end

-- answer(rec, n) is called each time the script waits for input with no line on a prompt (a
-- Yes/No, a list, a party pick); it returns the button to press. The default takes the cursor's
-- first choice.
local function talk(tag, start, answer)
  local rec = newRec(tag)
  start()
  local started = false
  for _ = 1, 120 do F.idle(1); if not hasControl() then started = true; break end end
  if not started then F.shot(tag .. "_nostart") end
  F.check(tag .. ": the scene starts", started, where())
  local still, lastPtr, waits, frames, free = 0, 0, 0, 0, 0
  for i = 1, 30000 do
    frames = i
    if F.reportCrash(tag) then break end
    if not started then break end
    if hasControl() then free = free + 1 else free = 0 end
    if free >= 90 then break end
    F.idle(1)
    local c = poll(rec)
    local p = printer()
    local ptr = p and F.r32(p) or 0
    if ptr == lastPtr then still = still + 1 else still = 0 end
    lastPtr = ptr
    if c and c.wait and still == 20 then
      rec.prompts = rec.prompts + 1
      F.shot(string.format("%s_%02d", tag, rec.prompts))
      closeLine(rec)
      F.press("A", 2)
      still = 0
    elseif still == 90 and free == 0 then
      waits = waits + 1
      F.shot(string.format("%s_w%02d", tag, waits))
      local btn = answer and answer(rec, waits) or "A"
      if type(btn) == "table" then for _, b in ipairs(btn) do F.press(b, 2); F.idle(12) end
      else F.press(btn, 2) end
      still = 0
    end
  end
  closeLine(rec)
  return rec, frames
end

local function judge(rec, targets)
  local worst = nil
  for _, l in ipairs(rec.lines) do
    local limit = BOX_WIDTH - ((l.y == BOTTOM_ROW_Y and l.wait) and ARROW_WIDTH or 0)
    l.limit = limit
    if l.ink > limit and (not worst or l.ink - limit > worst.ink - worst.limit) then worst = l end
  end
  for _, l in ipairs(rec.lines) do
    F.L(string.format("  %s p%d y=%d ink=%d pen=%d limit=%d%s", rec.tag, l.page, l.y, l.ink, l.pen, l.limit,
      l.wait and " (waits)" or ""))
  end
  F.check(rec.tag .. ": lines were printed", #rec.lines > 0, string.format("%d lines, %d prompts", #rec.lines, rec.prompts))
  F.check(rec.tag .. ": no line runs past the box or under the arrow", worst == nil,
    worst and string.format("page %d y=%d inks %d px, limit %d", worst.page, worst.y, worst.ink, worst.limit) or "")
  for _, t in ipairs(targets or {}) do
    local hit = nil
    for _, l in ipairs(rec.lines) do
      if l.ink == t.ink and l.y == t.y and (t.wait == nil or l.wait == t.wait) then hit = l; break end
    end
    F.check(string.format("%s: target line seen at %d px (%s)", rec.tag, t.ink, t.name), hit ~= nil,
      hit and string.format("page %d", hit.page) or "no line ended there")
  end
end

local function finishTalk(tag)
  for _ = 1, 200 do if hasControl() then break end F.press("B", 2); F.idle(20) end
  F.check(tag .. ": control returns", hasControl(), where())
end

-- The Bicycle registered to SELECT and used indoors: the region's mentor refuses it.
local ITEM_BICYCLE = 706
local function advice(tag, targets)
  local ptr = F.r32(S.gBagPockets + 4 * S.BagPocket.stride)
  local key = F.r32(F.sb2() + S.SaveBlock2.encryptionKey)
  if F.keyItemSlot(ITEM_BICYCLE) < 0 then
    for i = 0, F.pocketCap(4) - 1 do
      if F.r16(ptr + i * 4) == 0 then F.w16(ptr + i * 4, ITEM_BICYCLE); F.w16(ptr + i * 4 + 2, (1 ~ key) & 0xFFFF); break end
    end
  end
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_BICYCLE)
  F.check(tag .. ": the Bicycle is in the bag", F.keyItemSlot(ITEM_BICYCLE) >= 0, "")
  local rec = talk(tag, function() F.press("Select", 2) end)
  judge(rec, targets)
  finishTalk(tag)
end

-- ---- the cases ----------------------------------------------------------------------------------
local cases = {}

-- Kanto, Pallet Town: DAISY grooms the lead (post-game, the brush dry). "{STR_VAR_1} looks
-- dreamily content…" with a 12-glyph nickname ends exactly at the arrow (200 px).
cases[#cases + 1] = { group = "kanto", name = "kanto_daisy", run = function()
  F.check("kanto_daisy: warp to Pallet Town", F.warpTo(0, 3, 7, 0, 0, 0, 0, 0, 0, 37, 0, "pallet"))
  identity(MALE)
  setflag(2380)              -- FLAG_SYS_GAME_CLEAR
  setvar(41009, 2)           -- VAR_MAP_SCENE_PALLET_TOWN_RIVALS_HOUSE: TOWN MAP handed over
  setvar(40960, 500)         -- VAR_MASSAGE_COOLDOWN_STEP_COUNTER: the brush is dry
  F.check("kanto_daisy: warp into DAISY's house", F.warpTo(0, 3, 8, 0, 0, 2, 0, 0, 0, 38, 2, "rivalhouse"))
  local ok, why = approach(1)  -- LOCALID_DAISY, who wanders
  F.check("kanto_daisy: walk up to DAISY", ok, why or where())
  local rec = talk("kanto_daisy", function() F.press("A", 2) end)
  judge(rec, { { name = "dreamily content", ink = 200, y = 1, wait = true } })
  finishTalk("kanto_daisy")
  advice("kanto_advice", {})
end }

-- Johto, New Bark Town: Mom holds the most the account allows. "MOM: I'm holding ¥999,999 for you."
cases[#cases + 1] = { group = "johto", name = "johto_mom", run = function()
  F.check("johto_mom: warp into the New Bark house", F.warpTo(0, 7, 6, 0, 0, 3, 0, 0, 0, 76, 3, "momhouse"))
  identity(FEMALE)
  setflag(24612)             -- FLAG_MOM_VISITED
  setflag(25193)             -- FLAG_MOM_SAVINGS_OFFERED
  setvar(41186, 999999 & 0xFFFF)  -- VAR_MOM_SAVINGS_LO
  setvar(41187, 999999 >> 16)     -- VAR_MOM_SAVINGS_HI
  F.check("johto_mom: walk to Mom", F.route({ { 9, 7 }, { 3, 7 }, { 3, 3 }, { 2, 3 } }, "mom"), where())
  local n = 0
  local rec = talk("johto_mom", function() F.face("Up"); F.press("A", 2) end, function(_, k)
    n = n + 1
    if n == 1 then return { "Down", "A" } end   -- What do you need? -> SAVINGS
    if n == 2 then return { "Up", "Up", "A" } end -- Deposit / Withdraw / Start / EXIT: wrap to EXIT
    return "B"
  end)
  judge(rec, {})
  finishTalk("johto_mom")
  advice("johto_advice", {})
end }

-- Johto, Route 34: the DAY-CARE LADY takes the twelve-M lead and gives it back. Yes/No answers are
-- scripted per talk; on the party screen the answer is A (the lead).
local function scripted(seq)
  local n = 0
  return function()
    if not F.ow() then return "A" end
    n = n + 1
    return seq[n] or "B"
  end
end
cases[#cases + 1] = { group = "johto", name = "johto_daycare", run = function()
  F.check("johto_daycare: warp into the Route 34 Day-Care", F.warpTo(0, 8, 1, 0, 0, 5, 0, 0, 0, 81, 5, "daycare"))
  identity(MALE)
  local ok, why = approach(1)  -- the DAY-CARE LADY
  F.check("johto_daycare: walk up to the DAY-CARE LADY", ok, why or where())
  local rec = talk("johto_daycare_leave", function() F.press("A", 2) end, scripted({ "A", "B" }))
  judge(rec, { { name = "Fine, we'll raise your {STR_VAR_1}", ink = 182, y = 1 } })
  finishTalk("johto_daycare_leave")
  ok, why = approach(1)
  rec = talk("johto_daycare_take", function() F.press("A", 2) end, scripted({ "B", "B", "A", "A" }))
  judge(rec, { { name = "{PLAYER} took back {STR_VAR_1} from", ink = 197, y = 1 } })
  finishTalk("johto_daycare_take")
end }

-- Hoenn, Littleroot: Birch hands over the Pokedex after the Route 103 battle (a female player, so
-- the rival is BRENDAN). Two lines end exactly at their limits with BRENDAN.
cases[#cases + 1] = { group = "hoenn", name = "hoenn_birch_dex", run = function()
  F.check("hoenn_birch_dex: warp to Littleroot", F.warpTo(0, 0, 0, 0, 0, 9, 0, 0, 0, 0, 9, "littleroot"))
  identity(FEMALE)
  setvar(16516, 4)           -- VAR_BIRCH_LAB_STATE: rival beaten on Route 103
  F.check("hoenn_birch_dex: warp into the lab", F.warpTo(0, 0, 1, 0, 0, 4, 0, 0, 0, 1, 4, "lab"))
  local rec = talk("hoenn_birch_dex", function() end)
  judge(rec, { { name = "{RIVAL}'s been helping with my research", ink = 208, y = 1 },
               { name = "why, {RIVAL} looks for me while I'm out", ink = 200, y = 17, wait = true } })
  finishTalk("hoenn_birch_dex")
  advice("hoenn_advice", { { name = "{PLAYER}, there's a time and place for", ink = 192, y = 17, wait = true } })
end }

-- Hoenn, Lavaridge: BRENDAN gives the GO-GOGGLES (a female player stepping out of the Pokemon
-- Center, so the rival waits at the door's column).
cases[#cases + 1] = { group = "hoenn", name = "hoenn_lavaridge", run = function()
  F.check("hoenn_lavaridge: warp into the Lavaridge Pokemon Center", F.warpTo(0, 0, 4, 0, 0, 5, 0, 0, 0, 4, 5, "lavapc"))
  identity(FEMALE)
  setvar(16467, 1)           -- VAR_LAVARIDGE_TOWN_STATE: Mt. Chimney done, the rival waits
  local rec = talk("hoenn_lavaridge", function() F.step("Down") end)
  judge(rec, { { name = "BRENDAN: {PLAYER}, hey, it's been a while.", ink = 207, y = 1 },
               { name = "Unlike you, {PLAYER}, your dad looks like", ink = 205, y = 1 } })
  finishTalk("hoenn_lavaridge")
end }

-- Hoenn, Lilycove: SCOTT in the Cove Lily Motel, first meeting.
cases[#cases + 1] = { group = "hoenn", name = "hoenn_scott", run = function()
  F.check("hoenn_scott: warp to the motel", F.warpTo(0, 1, 3, 0, 0, 0, 0, 0, 0, 13, 0, "motel1f"))
  identity(MALE)
  clearflag(787)             -- FLAG_HIDE_LILYCOVE_MOTEL_SCOTT
  clearflag(462)             -- FLAG_MET_SCOTT_IN_LILYCOVE
  F.check("hoenn_scott: warp upstairs", F.warpTo(0, 1, 3, 0, 0, 1, 0, 0, 0, 13, 1, "motel2f"))
  local ok, why = approach(7)  -- SCOTT, object 7
  F.check("hoenn_scott: walk up to SCOTT", ok, why or where())
  local rec = talk("hoenn_scott", function() F.press("A", 2) end)
  judge(rec, { { name = "{PLAYER}{KUN}, I hope you'll enjoy everything", ink = 205, y = 1 } })
  finishTalk("hoenn_scott")
end }

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  identity(MALE)
  giveParty()
  duplicateLead()
  nicknameLead()
  F.check("the lead's nickname is twelve Ms and its checksum still holds", leadChecksumOk(), "")
  local known = false
  for _, c in ipairs(cases) do known = known or GROUP:find(c.group, 1, true) ~= nil or GROUP == c.name end
  for _, c in ipairs(cases) do
    if not known or GROUP:find(c.group, 1, true) or GROUP == c.name then
      F.L("== " .. c.name)
      c.run()
    end
  end
  F.L(string.format("frames=%d", emu.framecount()))
  F.finish()
end)
