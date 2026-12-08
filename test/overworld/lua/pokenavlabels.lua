-- The PokeNav's map labels: the white letter body (colour 1) of each name, 52 x 9 pixels from the
-- text origin. The region map's header plate (graphics/pokenav/left_headers/*_map.png) draws it at
-- x 4, y 7; the main menu's map option (graphics/pokenav/options/*_map.png, its four 32 x 16
-- subsprites side by side) draws the same letters at x 16, y 4.
--
--   local L = require("pokenavlabels")
--   local x, y = L.find(img, "ORANGE IS.", { x0 = 100, x1 = 150, y0 = 0, y1 = 16 })
-- find returns the screen pixel of the text origin when some origin in the box shows exactly the
-- name's letters (its body pixels one colour, every other pixel of the 52 x 9 box another).
local M = {}

M.MASKS = {
  ["KANTO MAP"] = {
    "#...#..###..#...#.#####..###.....#...#..###..####...",
    "#...#.#...#.##..#...#...#...#....##.##.#...#.#...#..",
    "#..#..#...#.##..#...#...#...#....##.##.#...#.#...#..",
    "#.#...#...#.#.#.#...#...#...#....#.#.#.#...#.#...#..",
    "##....#...#.#.#.#...#...#...#....#.#.#.#...#.#...#..",
    "#.#...#####.#..##...#...#...#....#...#.#####.####...",
    "#..#..#...#.#..##...#...#...#....#...#.#...#.#......",
    "#...#.#...#.#...#...#...#...#....#...#.#...#.#......",
    "#...#.#...#.#...#...#....###.....#...#.#...#.#......",
  },
  ["JOHTO MAP"] = {
    "....#..###..#...#.#####..###.....#...#..###..####...",
    "....#.#...#.#...#...#...#...#....##.##.#...#.#...#..",
    "....#.#...#.#...#...#...#...#....##.##.#...#.#...#..",
    "....#.#...#.#...#...#...#...#....#.#.#.#...#.#...#..",
    "....#.#...#.#####...#...#...#....#.#.#.#...#.#...#..",
    "....#.#...#.#...#...#...#...#....#...#.#####.####...",
    "#...#.#...#.#...#...#...#...#....#...#.#...#.#......",
    "#...#.#...#.#...#...#...#...#....#...#.#...#.#......",
    ".###...###..#...#...#....###.....#...#.#...#.#......",
  },
  ["HOENN MAP"] = {
    "#...#..###..#####.#...#.#...#....#...#..###..####...",
    "#...#.#...#.#.....##..#.##..#....##.##.#...#.#...#..",
    "#...#.#...#.#.....##..#.##..#....##.##.#...#.#...#..",
    "#...#.#...#.#.....#.#.#.#.#.#....#.#.#.#...#.#...#..",
    "#####.#...#.####..#.#.#.#.#.#....#.#.#.#...#.#...#..",
    "#...#.#...#.#.....#..##.#..##....#...#.#####.####...",
    "#...#.#...#.#.....#..##.#..##....#...#.#...#.#......",
    "#...#.#...#.#.....#...#.#...#....#...#.#...#.#......",
    "#...#..###..#####.#...#.#...#....#...#.#...#.#......",
  },
  ["ORANGE IS."] = {
    ".###..####...###..#...#..###..#####...#####..###....",
    "#...#.#...#.#...#.##..#.#...#.#.........#...#...#...",
    "#...#.#...#.#...#.##..#.#.....#.........#...#.......",
    "#...#.#...#.#...#.#.#.#.#.....#.........#...#.......",
    "#...#.#...#.#...#.#.#.#.#.....####......#....###....",
    "#...#.####..#####.#..##.#..##.#.........#.......#...",
    "#...#.#.#...#...#.#..##.#...#.#.........#.......#...",
    "#...#.#..#..#...#.#...#.#...#.#.........#...#...#...",
    ".###..#...#.#...#.#...#..###..#####...#####..###..#.",
  },
}

local function at(img, mask, ox, oy)
  local white = img:getPixel(ox + mask.first[1], oy + mask.first[2]) & 0xFFFFFF
  for r = 1, 9 do
    local row = mask[r]
    for c = 1, #row do
      local isWhite = (img:getPixel(ox + c - 1, oy + r - 1) & 0xFFFFFF) == white
      if isWhite ~= (row:sub(c, c) == "#") then return false end
    end
  end
  return true
end

function M.find(img, name, box)
  local mask = M.MASKS[name]
  if not mask.first then
    for r = 1, 9 do
      local c = mask[r]:find("#", 1, true)
      if c then mask.first = { c - 1, r - 1 }; break end
    end
  end
  for oy = box.y0, box.y1 do
    for ox = box.x0, box.x1 do
      if at(img, mask, ox, oy) then return ox, oy end
    end
  end
end

-- The one name whose letters are in the box, or nil and what was seen (none, or two names).
function M.read(img, box)
  local seen = {}
  for name in pairs(M.MASKS) do
    if M.find(img, name, box) then seen[#seen + 1] = name end
  end
  table.sort(seen)
  if #seen == 1 then return seen[1] end
  return nil, #seen == 0 and "no label" or table.concat(seen, " and ")
end

return M
