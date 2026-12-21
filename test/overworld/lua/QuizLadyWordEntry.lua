-- Lilycove's Quiz Lady, who is there for one trainer ID in three. Leaving her word screen half filled,
-- a right answer with a full Bag, and backing out of making a quiz.
--   quit   GYARADOS is entered, then B and Yes leave the word screen and Yes quits. Pressing only A there
--          never leaves (it enters it again), which is what looks like a hang to an A masher.
--   full   The right answer with a full Items pocket: the prize is refused and kept for the player,
--          refused again on a second talk, and given exactly once when there is room.
--   back   B in the Bag while choosing a prize for the player's own quiz takes nothing, and she
--          will ask again.
--   write  A prize is picked and the nine-word question begun, then given up: the prize stays in the Bag.
-- Setup: the trainer ID and her own init choose the lady; GYARADOS is made the right answer and a Big Pearl
-- (one of her prizes) the prize; the pocket is written. Everything else is real input.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "QuizLadyWordEntry")
local W = require("livewalk").new(S, F, 24)
local HUB, CENTER = { g = 100, m = 0 }, { g = 13, m = 6 }
local GYARADOS_WORD, PEARL, FILLER = 130, 141, 28
local READY, COMPLETED, PRIZE = 0, 1, 2
-- struct LilycoveLadyQuiz
local STATE, ANSWER, PRIZE_ITEM = 0x01, 0x14, 0x28

-- Her offset in SaveBlock1, measured when her init sets the pointer: the block itself moves on every warp.
local ladyOff
local function lady() return F.sb1() + ladyOff end
local function words() return F.cb2() == (S.CB2_EasyChatScreen & ~1) or F.cb2() == S.CB2_EasyChatScreen end
local function full(but)
  local t = {}
  for i = 1, F.pocketCap(0) - (but or 0) do t[i] = { FILLER, 999 } end
  W.setPocket(t)
end
-- struct EasyChatScreen's inputState, as src/easy_chat.c numbers it.
local EXIT_PROMPT, CONFIRM_PROMPT = 4, 6
local function input() return F.r8(F.r32(S.sEasyChatScreen) + 4) end
-- Press `key` until `cond` holds.
local function untilTrue(key, cond, tries)
  for _ = 1, tries or 60 do if cond() then return true end F.press(key, 2); F.idle(24) end
  return cond()
end
-- Up to her word screen, with GYARADOS entered: A answers her question, opens the keyboard, picks the first
-- group and its first word.
local function enterWord(tag)
  if not F.check(tag .. ": her word screen opens", untilTrue("A", words), W.where()) then return false end
  F.idle(60)
  for _ = 1, 4 do F.press("A", 2); F.idle(50) end
  F.shot(tag .. "_words")
  return true
end
local function talk() F.face("Up"); F.press("A", 2); F.idle(20) end

F.run(function()
  F.check("boot", F.boot(HUB.g), W.where())
  W.createMon(130, 40, { 57 })
  F.w16(F.sb2() + 0x0A, 0)
  local b = { 0x23 }; W.le32(b, S.InitLilycoveLady | 1); b[#b + 1] = 0x02
  W.runScript(b)
  ladyOff = F.r32(S.sQuizLadyPtr) - F.sb1()
  F.check("setup: beside the Quiz Lady", W.warpScript(CENTER, 1, 4) and F.r8(lady()) == 0 and F.r8(lady() + STATE) == READY, W.where())
  F.w16(lady() + ANSWER, GYARADOS_WORD); F.w16(lady() + PRIZE_ITEM, PEARL)
  full()

  talk()
  if enterWord("quit") then
    for _ = 1, 40 do F.press("A", 2); F.idle(30) end
    F.check("quit: A alone stays on the word screen", words())
    -- B steps back out of the keyboard, then asks to leave; the prompt starts on No.
    F.check("quit: B asks to leave", untilTrue("B", function() return input() == EXIT_PROMPT end, 8), "input=" .. input())
    F.idle(30); F.press("Up", 2); F.idle(20); F.shot("quit_prompt")
    F.press("A", 2); F.idle(120)
    local left = not words()
    F.check("quit: B then Yes leaves the word screen", left, W.where())
    F.check("quit: control returns", untilTrue("A", W.hasControl, 40), W.where())
    F.shot("quit_end")
    F.check("quit: her quiz is still open and nothing was given", F.r8(lady() + STATE) == READY and W.qty(PEARL) == 0, "state=" .. F.r8(lady() + STATE))
  end

  talk()
  if enterWord("full") then
    F.check("full: Start asks to hand it in", untilTrue("Start", function() return input() == CONFIRM_PROMPT end, 8), "input=" .. input())
    F.idle(30); F.shot("full_confirm"); F.press("A", 2); F.idle(60)
    F.check("full: the answer is handed in", untilTrue("A", function() return not words() end, 10), W.where())
    F.check("full: control returns", untilTrue("A", W.hasControl, 60), W.where())
    F.check("full: no room, so the prize waits", F.r8(lady() + STATE) == PRIZE and W.qty(PEARL) == 0, "state=" .. F.r8(lady() + STATE))
    talk()
    F.check("full: asked again, control returns", untilTrue("A", W.hasControl, 60), W.where())
    F.shot("full_again")
    F.check("full: it still waits", F.r8(lady() + STATE) == PRIZE and W.qty(PEARL) == 0, "state=" .. F.r8(lady() + STATE))
    full(1)
    talk()
    -- B from here on: it pages her lines and answers No to making a quiz.
    F.check("full: with one slot free, control returns", untilTrue("B", W.hasControl, 60), W.where())
    F.check("full: exactly one prize", W.qty(PEARL) == 1, "n=" .. W.qty(PEARL))
    F.check("full: her quiz is over, as in Emerald", F.r8(lady() + STATE) == COMPLETED, "state=" .. F.r8(lady() + STATE))
  end

  -- Her quiz done, she asks for one of the player's from now on.
  talk()
  local bag = untilTrue("A", function() return not F.ow() end, 90)
  F.check("back: the Bag opens for a prize", bag, W.where())
  F.idle(120); F.shot("back_bag")
  F.press("B", 2); F.idle(120)
  F.check("back: B leaves the Bag", F.ow(), W.where())
  -- A answers Yes to quitting; No would open the Bag again.
  F.check("back: control returns", untilTrue("A", W.hasControl, 60), W.where())
  F.check("back: nothing was taken", W.qty(PEARL) == 1 and W.qty(FILLER) == 999 * (F.pocketCap(0) - 1), "pearls=" .. W.qty(PEARL))
  F.check("back: she will ask again", F.r8(lady() + STATE) == COMPLETED, "state=" .. F.r8(lady() + STATE))

  -- Pick the first Potion as the prize this time, start writing, then give the quiz up.
  talk()
  F.check("write: the Bag opens for a prize", untilTrue("A", function() return not F.ow() end, 90), W.where())
  F.idle(120)
  if F.check("write: a prize picked, her nine-word screen opens", untilTrue("A", words, 40), W.where()) then
    F.idle(60)
    for _ = 1, 44 do F.press("A", 2); F.idle(30) end
    F.shot("write_words")
    F.check("write: A alone stays on the word screen", words())
    F.check("write: B asks to leave", untilTrue("B", function() return input() == EXIT_PROMPT end, 8), "input=" .. input())
    F.idle(30); F.press("Up", 2); F.idle(20); F.shot("write_prompt")
    F.press("A", 2); F.idle(120)
    F.check("write: Yes leaves it", not words(), W.where())
    F.check("write: control returns", untilTrue("A", W.hasControl, 60), W.where())
    F.check("write: the prize picked is still in the Bag", W.qty(PEARL) == 1 and W.qty(FILLER) == 999 * (F.pocketCap(0) - 1))
  end
  F.check("write: the field is walkable", W.walkable("walk"), W.where())
  F.finish()
end)
