-- Enter from both summary moves pages. Check all 16 live heart sprites and the
-- actual input task so a missing prompt cannot pass merely by hiding the hearts.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "SummaryRelearnPrompts")

local function tap(key)
  F.press(key, 2)
  F.idle(360)
end

local function activeTask(fn, state)
  for i = 0, S.Task.count - 1 do
    local t = S.gTasks + i * S.Task.stride
    if F.r8(t + S.Task.isActive) ~= 0 and (F.r32(t + S.Task.func) & ~1) == fn
      and (state == nil or F.r16(t + S.Task.data) == state) then return true end
  end
  return false
end

-- The replacement and refusal message printers pause for input between pages.
local function advanceToQuestion(state)
  for _ = 1, 12 do
    if activeTask(S.Task_MoveRelearner_LearnMove, state) then return true end
    tap("A")
  end
  return false
end

local function hearts(tag, expected)
  local p = F.r32(S.sMoveRelearnerStruct)
  if not F.check(tag .. " in Relearn", p ~= 0 and F.cb2() == S.CB2_MoveRelearnerMain) then return end
  local count = 0
  for i = 0, 15 do
    local sp = S.gSprites + F.r8(p + i) * S.Sprite.stride
    if (F.r8(sp + S.Sprite.inUse) & 5) == 1 then count = count + 1 end
  end
  F.check(tag .. " visible hearts", count == expected, "count=" .. count)
  F.shot(tag)
end

local function monBytes()
  local data = {}
  for i = 0, S.Pokemon.size - 1 do data[i + 1] = F.r8(S.gParties + i) end
  return table.concat(data, ",")
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  -- Give the lead four known moves and additional level-up moves to relearn.
  F.dbg(); F.sel(3); F.sel(1); F.idle(20)
  F.spin(0, 0, 1); F.idle(20); F.spin(0, 4, 9); F.idle(60); F.bOut(4)
  tap("Start"); F.selectStartIcon(1); tap("A"); tap("A"); tap("A")
  tap("Right"); tap("Right"); tap("Start")
  if not F.check("battle moves page opened Relearn", activeTask(S.Task_MoveRelearner_HandleInput) and F.r8(S.gRelearnMode) == 2) then F.finish(); return end
  local original = monBytes()
  tap("A"); tap("B"); hearts("battle_decline", 0)
  tap("Right"); hearts("contest_list", 16)
  tap("A"); hearts("teach_prompt", 0)
  tap("B"); hearts("decline_restored", 16)
  tap("A"); tap("A")
  if not F.check("replacement question opened", advanceToQuestion(7)) then F.finish(); return end
  hearts("replacement_prompt", 0)
  tap("B")
  if not F.check("stop learning question opened", advanceToQuestion(10)) then F.finish(); return end
  hearts("stop_learning_prompt", 0)
  tap("A")
  for _ = 1, 8 do
    if activeTask(S.Task_MoveRelearner_HandleInput) then break end
    tap("A")
  end
  F.check("declined replacement returned to list", activeTask(S.Task_MoveRelearner_HandleInput))
  hearts("replacement_declined", 16)
  tap("B"); hearts("quit_prompt", 0)
  F.check("quit question takes input", activeTask(S.Task_MoveRelearner_Giveup_Answer))
  tap("Down"); tap("A"); hearts("quit_no", 16)
  F.check("explicit No returns to list", activeTask(S.Task_MoveRelearner_HandleInput))
  tap("B"); tap("B")
  F.check("second B left Relearn", F.r32(S.sMoveRelearnerStruct) == 0)
  tap("Start")
  F.check("returned to originating battle page", activeTask(S.Task_MoveRelearner_HandleInput) and F.r8(S.gRelearnMode) == 2)
  tap("B"); tap("A"); tap("Right"); tap("Start")
  F.check("explicit Yes exited and contest page opened Relearn", activeTask(S.Task_MoveRelearner_HandleInput) and F.r8(S.gRelearnMode) == 3)
  hearts("contest_reentry", 16)
  tap("B"); tap("B"); tap("Start")
  F.check("returned to originating contest page", activeTask(S.Task_MoveRelearner_HandleInput) and F.r8(S.gRelearnMode) == 3)
  local choices = F.r8(F.r32(S.sMoveRelearnerStruct) + S.MoveRelearner.numMenuChoices)
  for _ = 2, choices do F.press("Down", 2); F.idle(8) end
  hearts("cancel_entry", 0)
  tap("A")
  F.check("Cancel entry opened the quit question", activeTask(S.Task_MoveRelearner_Giveup_Answer))
  tap("B")
  F.check("B at Cancel quit to the summary", F.r32(S.sMoveRelearnerStruct) == 0)
  F.check("declines preserved all Pokemon data", original == monBytes())
  F.finish()
end)
