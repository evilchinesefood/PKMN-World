-- Every Options window frame, carried across the whole UI.
--
-- The frame is chosen on the real Options screen (Start menu -> OPTIONS, D-pad on the FRAME row,
-- B to leave), then each screen is opened with real input and shot once its palette has settled.
-- The 20 frame palettes are byte-distinct, so a screen that kept an older frame, or that hardcodes
-- one, shows up as another frame type's palette sitting in a BG palette slot. Each screen also
-- records which slot holds the chosen frame, so a screen that silently stops honouring the option
-- is visible in the log.
--
-- By default every frame type is walked, then frames 1 and 13 again at Instant text.
-- PW_OFST_FRAMES=a,b,... picks the frame types, PW_OFST_ONLY=<text> the screens, and
-- PW_OFST_TEXT=<0..3> sets Text Speed on the real Options screen before the tour (3 is Instant).
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "OptionFrameScreenTour"
local F = require("lib").new(S, CASE)

local ONLY = os.getenv and os.getenv("PW_OFST_ONLY") or nil
local TEXT = tonumber(os.getenv and os.getenv("PW_OFST_TEXT") or "")
local FRAMES, CUSTOM = {}, false
do
  local env = os.getenv and os.getenv("PW_OFST_FRAMES") or nil
  if env then
    CUSTOM = true
    for v in env:gmatch("%d+") do FRAMES[#FRAMES + 1] = tonumber(v) end
  else
    for t = 0, 19 do FRAMES[#FRAMES + 1] = t end
  end
end
-- After the whole table at the default speed, two frame types are walked again at Instant, where a
-- box that is a frame too narrow has no scroll to hide behind.
local INSTANT_FRAMES = (CUSTOM or TEXT) and {} or { 1, 13 }

local CONTEXT_RUNNING = 0
local SYS = 0x948
local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKEDEX_GET, FLAG_SYS_POKENAV_GET = SYS, SYS + 1, SYS + 2
local FLAG_SYS_DEXNAV_GET = SYS + 0xBE
local FLAG_SYS_GAME_CLEAR = SYS + 0x2B
local ICON_POKEDEX, ICON_PARTY, ICON_BAG, ICON_POKENAV = 0, 1, 2, 3
local ICON_TRAINER, ICON_SAVE, ICON_OPTIONS = 5, 7, 9
local MENUITEM_TEXTSPEED, MENUITEM_FRAMETYPE = 0, 3
local SPECIES_PIKACHU, SPECIES_GYARADOS = 25, 130
local MOVE_THUNDERBOLT, MOVE_SURF, MOVE_QUICK_ATTACK, MOVE_PROTECT = 85, 57, 98, 182
local B_OUTCOME_RAN = 4
local ITEM_TOWN_MAP = 713
local ITEMS = { { 28, 99 }, { 1, 99 }, { 582, 1 }, { 515, 3 }, { ITEM_TOWN_MAP, 1 } }

-- ---- small helpers ----------------------------------------------------------------------------
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function setFlag(id, on)
  local a = F.sb1() + S.SaveBlock1.flags + (id // 8)
  if on == false then F.w8(a, F.r8(a) & ~(1 << (id % 8)) & 0xFF) else F.w8(a, F.r8(a) | (1 << (id % 8))) end
end
local function optWord() return F.r16(F.sb2() + S.SaveBlock2.optionsU16) end
local function savedFrame() return (optWord() >> 3) & 31 end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ F.r32(F.sb2() + S.SaveBlock2.encryptionKey)) end
local function key(k, wait) F.press(k, 2); F.idle(wait or 40) end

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
end
local function native(t, addr) t[#t + 1] = 0x23; le32(t, addr | 1) end
local function callScript(addr) local b = { 0x04 }; le32(b, addr); b[#b + 1] = 0x02; runScript(b) end
local function warp(g, n, x, y)
  local b = { 0x39, g, n, 0xFF }; le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 400 do
    F.idle(4)
    if F.reportCrash("warp") then return false end
    if F.grp() == g and F.mapn() == n and F.ow() then
      for _ = 1, 300 do
        if hasControl() then F.idle(30); return true end
        F.press("B", 2); F.idle(10)
      end
    end
  end
  return false
end
local function addItem(id, qty)
  local b = { 0x44 }; le16(b, id); le16(b, qty); b[#b + 1] = 0x02
  runScript(b); F.idle(10)
end

-- ---- the frame palettes -------------------------------------------------------------------------
-- sWindowFrames is struct TilesPal[20] = { const u8 *tiles; const u16 *pal; }.
local framePal = {}
local function words(addr, n)
  local t = {}
  for i = 0, n - 1, 4 do t[#t + 1] = string.format("%08X", F.r32(addr + i)) end
  return table.concat(t)
end
local function loadFramePals()
  local seen = {}
  for u = 0, 19 do
    framePal[u] = words(F.r32(S.sWindowFrames + u * 8 + 4), 32)
    if seen[framePal[u]] then
      F.L(string.format("  NOTE frame %d and frame %d share a palette", seen[framePal[u]], u))
    end
    seen[framePal[u]] = u
  end
end

-- A frame's palette found in a BG slot names the frame it came from.
local function frameSlots()
  local hits = {}
  for p = 0, 15 do
    local s = words(S.gPlttBufferUnfaded + p * 32, 32)
    for u = 0, 19 do
      if framePal[u] == s then hits[#hits + 1] = { slot = p, frame = u } end
    end
  end
  return hits
end

local seenFrame = {}   -- [screen tag] = { [frame type] = true/false }  "the chosen frame is loaded"

local function checkFrame(tag, t)
  local mine, other = {}, {}
  for _, h in ipairs(frameSlots()) do
    if h.frame == t then mine[#mine + 1] = tostring(h.slot)
    else other[#other + 1] = string.format("pal%d=frame%d", h.slot, h.frame) end
  end
  F.L(string.format("  frame%d %s: own palette in {%s}%s", t, tag, table.concat(mine, ","),
    #other > 0 and ("  OTHER " .. table.concat(other, " ")) or ""))
  F.check(string.format("frame%d %s: no other frame type's palette is loaded", t, tag), #other == 0,
    table.concat(other, " "))
  seenFrame[tag] = seenFrame[tag] or {}
  seenFrame[tag][t] = #mine > 0
end

local function look(tag, t)
  F.idle(30)
  F.shot(string.format("f%02d_%s", t, tag))
  checkFrame(tag, t)
end

-- ---- leaving whatever is open --------------------------------------------------------------------
local function toField(tag)
  for _ = 1, 90 do
    if hasControl() then F.idle(20); return true end
    if F.reportCrash(tag .. "_leave") then return false end
    F.press("B", 2); F.idle(24)
  end
  F.L(string.format("  %s: still busy cb2=%08X lock=%d ctx=%d", tag, F.cb2(), F.r8(S.sLockFieldControls),
    F.r8(S.sGlobalScriptContextStatus)))
  return hasControl()
end

local function scene(tag, t, body)
  if ONLY and not tag:find(ONLY, 1, true) then return end
  local label = string.format("frame%d %s", t, tag)
  if not hasControl() then toField(label) end
  local ok, err = pcall(body)
  if not ok then F.check(label .. ": scene ran", false, tostring(err)) end
  F.check(label .. ": no crash screen", not F.reportCrash(label))
  F.check(label .. ": control returns to the field", toField(label))
end

local function openIcon(icon)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(icon) then return false end
  F.press("A", 2); F.idle(150)
  return not F.ow()
end

-- The bag remembers the pocket it was left in, so an iteration that ends on the Key Items pocket
-- would start the next one there and shoot a different screen under the same name. Read the live
-- pocket out of gBagPosition and walk to the wanted one instead of counting presses.
local POCKET_ITEMS, POCKET_KEY_ITEMS, POCKETS_COUNT = 0, 4, 5
local function bagPocket() return F.r8(S.gBagPosition + 5) end
local function gotoPocket(p)
  for _ = 1, POCKETS_COUNT do
    if bagPocket() == p then return true end
    key("Right", 40)
  end
  return bagPocket() == p
end

-- SAVE keeps CB2_Overworld, so "a new callback" is the wrong test for it.
local function openFieldIcon(icon)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(icon) then return false end
  F.press("A", 2); F.idle(150)
  return true
end

-- ---- the Options screen, driven as a player ------------------------------------------------------
local function optionTask()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == S.Task_OptionMenuProcessInput then return a end
  end
end
local function taskWord(a, n) return F.r16(a + S.Task.data + n * 2) end

-- Opens Options from the graphical Start menu, walks to the FRAME row and holds Right (wrapping at
-- 20) until the row reads the wanted type, then leaves with B. Returns the saved frame type.
local function setFrameByMenu(t)
  if not F.check(string.format("frame%d: Options opens from the Start menu", t), openIcon(ICON_OPTIONS)) then
    return nil
  end
  local a
  for _ = 1, 200 do a = optionTask(); if a then break end F.idle(4) end
  if not F.check(string.format("frame%d: the Options task is live", t), a ~= nil) then return nil end
  for _ = 1, 20 do
    if taskWord(a, 0) == MENUITEM_FRAMETYPE then break end
    key("Down", 14)
  end
  if not F.check(string.format("frame%d: the FRAME row is selected", t), taskWord(a, 0) == MENUITEM_FRAMETYPE,
    string.format("row=%d", taskWord(a, 0))) then return nil end
  F.shot(string.format("f%02d_options_frame_row", t))
  for _ = 1, 44 do
    if taskWord(a, 6) == t then break end
    key("Right", 10)
  end
  F.check(string.format("frame%d: the FRAME row reached the type", t), taskWord(a, 6) == t,
    string.format("row shows %d", taskWord(a, 6)))
  F.idle(30)
  F.shot(string.format("f%02d_options_preview", t))
  checkFrame("options_screen", t)
  key("B", 10)
  -- Options returns to the field with the Start menu still open, so close it before judging control.
  for _ = 1, 300 do if F.ow() then break end F.idle(4) end
  for _ = 1, 60 do if hasControl() then break end F.press("B", 2); F.idle(12) end
  F.check(string.format("frame%d: the field comes back after Options", t), hasControl(),
    string.format("cb2=%08X lock=%d", F.cb2(), F.r8(S.sLockFieldControls)))
  F.check(string.format("frame%d: the save keeps the chosen frame", t), savedFrame() == t,
    string.format("saved=%d", savedFrame()))
  return savedFrame()
end

-- Text Speed is staged in the task like every other row and committed by the same B, so it is set
-- the same way: walk to the row, hold Right until it reads the wanted speed, leave.
local function setTextSpeedByMenu(v)
  if not F.check("text speed: Options opens from the Start menu", openIcon(ICON_OPTIONS)) then return end
  local a
  for _ = 1, 200 do a = optionTask(); if a then break end F.idle(4) end
  if not F.check("text speed: the Options task is live", a ~= nil) then return end
  for _ = 1, 20 do
    if taskWord(a, 0) == MENUITEM_TEXTSPEED then break end
    key("Down", 14)
  end
  for _ = 1, 12 do
    if taskWord(a, 1) == v then break end
    key("Right", 10)
  end
  F.check("text speed: the row reached the speed", taskWord(a, 1) == v,
    string.format("row shows %d want %d", taskWord(a, 1), v))
  key("B", 10)
  for _ = 1, 300 do if F.ow() then break end F.idle(4) end
  for _ = 1, 60 do if hasControl() then break end F.press("B", 2); F.idle(12) end
  F.check("text speed: the save keeps the chosen speed", (optWord() & 7) == v,
    string.format("saved=%d", optWord() & 7))
end

-- ---- screens -------------------------------------------------------------------------------------
local function tour(t)
  scene("start_menu", t, function()
    F.press("Start", 2); F.idle(60)
    look("start_menu", t)
    key("Right", 24)
    look("start_menu_right", t)
  end)

  scene("bag", t, function()
    F.check(string.format("frame%d bag: opens", t), openIcon(ICON_BAG))
    F.check(string.format("frame%d bag: starts on the Items pocket", t), gotoPocket(POCKET_ITEMS),
      string.format("pocket=%d", bagPocket()))
    look("bag_items", t)
    for p = 1, POCKETS_COUNT - 1 do
      key("Right", 50)
      F.check(string.format("frame%d bag: Right reaches pocket %d", t, p), bagPocket() == p,
        string.format("pocket=%d", bagPocket()))
      look("bag_pocket" .. p, t)
    end
    F.check(string.format("frame%d bag: back on the Items pocket", t), gotoPocket(POCKET_ITEMS),
      string.format("pocket=%d", bagPocket()))
    key("A", 60)
    look("bag_action_menu", t)
  end)

  scene("party", t, function()
    F.check(string.format("frame%d party: opens", t), openIcon(ICON_PARTY))
    look("party", t)
    key("A", 50)
    look("party_actions", t)
    key("A", 150)
    look("summary", t)
    key("Right", 60)
    look("summary_skills", t)
  end)

  scene("pokedex", t, function()
    F.check(string.format("frame%d pokedex: opens", t), openIcon(ICON_POKEDEX))
    F.idle(60)
    look("dex_list", t)
    key("A", 150)
    look("dex_entry", t)
  end)

  scene("trainer_card", t, function()
    F.check(string.format("frame%d trainer card: opens", t), openIcon(ICON_TRAINER))
    look("tcard_front", t)
    key("A", 120)
    look("tcard_back", t)
  end)

  scene("pokenav", t, function()
    F.check(string.format("frame%d pokenav: opens", t), openIcon(ICON_POKENAV))
    F.idle(90)
    look("pokenav_menu", t)
    key("A", 120)
    look("pokenav_map", t)
  end)

  scene("pc", t, function()
    callScript(S.EventScript_PC); F.idle(90)
    look("pc_choice", t)
    key("A", 90); key("A", 90); key("A", 90); key("A", 90)
    look("pc_menu", t)
    key("Down", 20); key("Down", 20); key("A", 180)
    look("pc_box", t)
  end)

  scene("mart", t, function()
    if not F.check(string.format("frame%d mart: in front of the clerk", t), warp(100, 0, 2, 7)) then return end
    F.face("Left")
    F.w32(S.sMartInfo + 12, 0)
    key("A", 90)
    look("mart_welcome", t)
    key("A", 60); key("A", 150)
    look("mart_buy", t)
    key("A", 60)
    look("mart_qty", t)
  end)

  scene("save", t, function()
    F.check(string.format("frame%d save: the save window opens", t), openFieldIcon(ICON_SAVE))
    look("save_window", t)
  end)

  -- The TOWN MAP is the only Key Item in the bag, so the Key Items pocket and A reach its menu.
  scene("town_map", t, function()
    F.check(string.format("frame%d town map: the bag opens", t), openIcon(ICON_BAG))
    F.check(string.format("frame%d town map: the Key Items pocket is up", t), gotoPocket(POCKET_KEY_ITEMS),
      string.format("pocket=%d", bagPocket()))
    key("A", 60)
    key("A", 240)
    look("town_map", t)
  end)

  scene("pc_storage", t, function()
    callScript(S.EventScript_PC); F.idle(90)
    key("A", 90); key("A", 90); key("A", 90); key("A", 90)
    key("Down", 20); key("Down", 20); key("Down", 20); key("A", 120)
    look("pc_player_menu", t)
    key("A", 150)
    look("pc_item_storage", t)
  end)

  -- A plain field message box: lock, message, waitmessage, waitbuttonpress, release, end.
  scene("field_message", t, function()
    local text = {}
    for c in ("THE FRAME IS ON SCREEN"):gmatch(".") do
      if c == " " then text[#text + 1] = 0x00 else text[#text + 1] = 0xBB + c:byte() - 65 end
    end
    text[#text + 1] = 0xFF
    for i, v in ipairs(text) do F.w8(S.gStringVar2 + i - 1, v) end
    local b = { 0x69, 0x67 }; le32(b, S.gStringVar2)
    for _, op in ipairs({ 0x66, 0x6D, 0x68, 0x6B, 0x02 }) do b[#b + 1] = op end
    runScript(b); F.idle(90)
    look("field_message", t)
    key("A", 40)
  end)

  scene("naming", t, function()
    local b = { 0x16 }; le16(b, 0x8004); le16(b, 0)
    native(b, S.ChangePokemonNickname); b[#b + 1] = 0x27; b[#b + 1] = 0x02
    runScript(b); F.idle(180)
    look("naming", t)
    key("Select", 60)
    look("naming_page2", t)
    key("Start", 30); key("A", 180)
  end)

  scene("battle", t, function()
    local b = { 0xB6 }; le16(b, SPECIES_GYARADOS); b[#b + 1] = 30; le16(b, 0); le16(b, 0); b[#b + 1] = 0; le16(b, 0)
    b[#b + 1] = 0xB7; b[#b + 1] = 0x02
    runScript(b)
    for _ = 1, 500 do if F.cb2() == S.BattleMainCB2 then break end F.idle(2) end
    if not F.check(string.format("frame%d battle: starts", t), F.cb2() == S.BattleMainCB2,
      string.format("cb2=%08X", F.cb2())) then return end
    local function battleText()
      local out = {}
      for i = 0, 60 do
        local c = F.r8(S.gDisplayedStringBattle + i)
        if c == 0xFF then break end
        if c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
        elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(65 + c - 0xD5)
        else out[#out + 1] = " " end
      end
      return table.concat(out)
    end
    for i = 1, 160 do
      if battleText():find("WHAT WILL", 1, true) then break end
      if i % 6 == 5 then F.press("A", 2); F.idle(8) else F.idle(10) end
    end
    F.idle(60)
    look("battle_actions", t)
    key("A", 50)
    look("battle_moves", t)
    key("B", 50)
    F.w8(S.gBattleOutcome, B_OUTCOME_RAN)
    for i = 1, 300 do
      if F.ow() then break end
      if i % 3 == 0 then F.press("A", 2) end
      F.idle(10)
    end
  end)
end

-- ---- run -------------------------------------------------------------------------------------------
F.run(function()
  if not F.boot(100) then F.finish(); return end
  loadFramePals()
  F.dbg(); F.idle(40); F.sel(2); F.idle(40)
  for _ = 1, 9 do F.press("Down", 2); F.idle(12) end
  F.press("A", 2); F.idle(180); F.bOut(6); F.idle(60)
  F.check("debug party", F.r8(S.gPartiesCount) >= 1, "party=" .. F.r8(S.gPartiesCount))
  F.dbg(); F.idle(40); F.sel(7); F.idle(40); F.sel(2); F.idle(120); F.bOut(6); F.idle(60)
  for _, f in ipairs({ FLAG_SYS_POKEMON_GET, FLAG_SYS_POKEDEX_GET, FLAG_SYS_DEXNAV_GET, FLAG_SYS_POKENAV_GET,
    FLAG_SYS_GAME_CLEAR }) do setFlag(f) end
  for _, it in ipairs(ITEMS) do addItem(it[1], it[2]) end
  setMoney(999999)
  F.ensureFree()
  if TEXT then setTextSpeedByMenu(TEXT) end

  for _, t in ipairs(FRAMES) do
    if setFrameByMenu(t) == t then tour(t) end
  end
  if #INSTANT_FRAMES > 0 then
    setTextSpeedByMenu(3)
    for _, t in ipairs(INSTANT_FRAMES) do
      if setFrameByMenu(t) == t then tour(t) end
    end
  end

  -- A screen that honours the option under one frame type and not another is the interesting case.
  for tag, byType in pairs(seenFrame) do
    local on, off = {}, {}
    for _, t in ipairs(FRAMES) do
      if byType[t] == true then on[#on + 1] = t elseif byType[t] == false then off[#off + 1] = t end
    end
    if #on > 0 and #off > 0 then
      F.check(string.format("%s: every frame type reaches this screen", tag), false,
        string.format("loaded for {%s} but not {%s}", table.concat(on, ","), table.concat(off, ",")))
    end
  end

  F.finish()
end)
