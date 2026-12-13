-- poker.lua: Pieces of Eight, video poker
-- on the high seas.
--
-- A voyage of eight islands with two
-- ports each. A port asks a toll, paid
-- with the loot from a few deals of
-- video poker. The second port on each
-- island has a captain with an odd rule.
-- Between ports, the bumboat sells
-- shinies for Roger's sea chest, and they
-- bend the rules too. Losing a port ends
-- the voyage.
--
-- The stick picks a card, fire holds it
-- and fire 2 draws. Keys 1 to 5 hold
-- cards too. A USB pad or keyboard works
-- as well.
--
-- The best voyage is kept in POKER.SAV
-- and the voyage in progress in
-- POKERRUN.SAV, next to the script.

local M = {}  -- the game's parts, for the test script

-- ---- the 32-bit random numbers -------------------------------
-- The game keeps its own random numbers so a saved voyage can
-- carry on exactly where it was.
local seed = 0x2545F491
local function srand(s)
  seed = (s ~= 0) and s or 0x2545F491
end
local function rnd(n)  -- 1 to n
  local x = seed
  x = x ~ (x << 13)
  x = x ~ (x >> 17)
  x = x ~ (x << 5)
  seed = x
  return (x & 0x7FFFFFFF) % n + 1
end
M.srand, M.rnd = srand, rnd
M.get_seed = function() return seed end

-- ---- cards ----------------------------------------------------
-- A card is a number: rank * 4 + suit. Ranks run from 2 to 14
-- (the ace), suits are 0 spades, 1 hearts, 2 diamonds, 3 clubs.
-- A skull card (wild) is rank 16.
local SKULL = 64
local RANKS = {[11] = "J", [12] = "Q", [13] = "K", [14] = "A",
  [16] = "W"}
for r = 2, 10 do RANKS[r] = tostring(r) end
local function card(r, s) return r * 4 + s end
local function new_deck()
  local d = {}
  for r = 2, 14 do
    for s = 0, 3 do d[#d + 1] = r * 4 + s end
  end
  return d
end
local function shuffle(d)
  for i = #d, 2, -1 do
    local j = rnd(i)
    d[i], d[j] = d[j], d[i]
  end
end
M.card, M.new_deck, M.SKULL = card, new_deck, SKULL

-- ---- hands ----------------------------------------------------
local ROYAL, FIVE, WROYAL, SFLUSH, FOUR, FULL, FLUSH, STRAIGHT,
  THREE, TWO, PAIR = 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11
local NHANDS = 11
local HAND_NAME = {"ROYAL FLUSH", "FIVE OF A KIND", "WILD ROYAL",
  "STRAIGHT FLUSH", "FOUR OF A KIND", "FULL HOUSE", "FLUSH",
  "STRAIGHT", "THREE OF A KIND", "TWO PAIR", "JACKS OR BETTER"}
local SHORT_NAME = {"ROYAL FLUSH", "5 OF A KIND", "WILD ROYAL",
  "STR FLUSH", "4 OF A KIND", "FULL HOUSE", "FLUSH", "STRAIGHT",
  "3 OF A KIND", "TWO PAIR", "JACKS+"}
local BASE_PAY = {250, 120, 100, 50, 25, 9, 6, 4, 3, 2, 1}
M.HAND = {ROYAL = ROYAL, FIVE = FIVE, WROYAL = WROYAL,
  SFLUSH = SFLUSH, FOUR = FOUR, FULL = FULL, FLUSH = FLUSH,
  STRAIGHT = STRAIGHT, THREE = THREE, TWO = TWO, PAIR = PAIR}
M.HAND_NAME, M.BASE_PAY = HAND_NAME, BASE_PAY

-- The rules that bend the evaluator. Items change these later.
local rules = {
  wild2 = false,     -- 2s are wild
  wild8 = false,     -- 8s are wild
  oneeyed = false,   -- the jacks of spades and hearts are wild
  nowild = false,    -- nothing is wild, not even skulls
  minpair = 11,      -- the lowest pair that pays (11 is jacks)
  wrap = false,      -- straights may go round the corner
}
M.rules = rules

local function is_wild(c, R)
  if R.nowild then return false end
  local r = c >> 2
  if r == 16 then return true end
  if r == 2 then return R.wild2 end
  if r == 8 then return R.wild8 end
  if r == 11 and R.oneeyed then return (c & 3) <= 1 end
  return false
end
M.is_wild = is_wild

-- Each straight as a mask of rank bits: 2-6 up to 10-A, the
-- wheel (A-2-3-4-5), and the ones that go round the corner.
local ROYAL_MASK = 0x1F << 10
local STRAIGHTS, CORNERS = {}, {}
for low = 2, 10 do STRAIGHTS[#STRAIGHTS + 1] = 0x1F << low end
STRAIGHTS[#STRAIGHTS + 1] = (1 << 14) | (0xF << 2)
CORNERS[1] = (0xF << 11) | (1 << 2)          -- J Q K A 2
CORNERS[2] = (0x7 << 12) | (0x3 << 2)        -- Q K A 2 3
CORNERS[3] = (0x3 << 13) | (0x7 << 2)        -- K A 2 3 4

local function fits(mask, list)
  for i = 1, #list do
    if mask & ~list[i] == 0 then return true end
  end
  return false
end

local cnt = {}
-- The best hand in five cards: one of the numbers above, or 0.
local function evaluate(h, R)
  R = R or rules
  for r = 2, 14 do cnt[r] = 0 end
  local nw, suit, flush, dup, mask = 0, -1, true, false, 0
  for i = 1, 5 do
    local c = h[i]
    if is_wild(c, R) then
      nw = nw + 1
    else
      local r, s = c >> 2, c & 3
      if r > 14 then
        -- a skull when nothing is wild: it matches nothing
        flush, dup = false, true
      else
        local k = cnt[r] + 1
        cnt[r] = k
        if k > 1 then dup = true end
        mask = mask | (1 << r)
        if suit < 0 then suit = s
        elseif s ~= suit then flush = false end
      end
    end
  end
  local c1, c2, r1 = 0, 0, 0
  for r = 14, 2, -1 do
    local k = cnt[r]
    if k > c1 then c2, c1, r1 = c1, k, r
    elseif k > c2 then c2 = k end
  end
  local straight = not dup and (fits(mask, STRAIGHTS)
    or (R.wrap and fits(mask, CORNERS)))
  local royal = straight and flush and mask & ~ROYAL_MASK == 0
  local k = c1 + nw
  if royal and nw == 0 then return ROYAL end
  if k >= 5 then return FIVE end
  if royal then return WROYAL end
  if straight and flush then return SFLUSH end
  if k >= 4 then return FOUR end
  if (c1 == 3 and c2 == 2) or (c1 == 2 and c2 == 2 and nw == 1) then
    return FULL
  end
  if flush then return FLUSH end
  if straight then return STRAIGHT end
  if k >= 3 then return THREE end
  if c1 == 2 and c2 == 2 then return TWO end
  if k >= 2 and r1 >= R.minpair then return PAIR end
  return 0
end
M.evaluate = evaluate

-- ---- colours and places -----------------------------------------
local BG = DARK_BLUE
local CW, CH = 40, 56                 -- a card
local CX = {12, 60, 108, 156, 204}    -- where each one goes
local CY = 72

-- ---- pictures ---------------------------------------------------
-- '#' is a pixel. Each picture is drawn in one colour (blit's
-- last argument), so it's made in white here.
local function pic(rows)
  local t = {}
  for i, r in ipairs(rows) do t[i] = r:gsub("#", "f") end
  return image(t)
end

local BIG_SUIT = {
  [0] = pic{   -- spades
    ".......##.......",
    "......####......",
    ".....######.....",
    "....########....",
    "...##########...",
    "..############..",
    ".##############.",
    "################",
    "################",
    "################",
    ".######..######.",
    "..####.##.####..",
    ".......##.......",
    "......####......",
    ".....######.....",
    "................"},
  pic{         -- hearts
    "................",
    "..####....####..",
    ".######..######.",
    "################",
    "################",
    "################",
    "################",
    ".##############.",
    "..############..",
    "...##########...",
    "....########....",
    ".....######.....",
    "......####......",
    ".......##.......",
    "................",
    "................"},
  pic{         -- diamonds
    ".......##.......",
    "......####......",
    "......####......",
    ".....######.....",
    "....########....",
    "...##########...",
    "..############..",
    ".##############.",
    ".##############.",
    "..############..",
    "...##########...",
    "....########....",
    ".....######.....",
    "......####......",
    "......####......",
    ".......##......."},
  pic{         -- clubs
    "......####......",
    ".....######.....",
    ".....######.....",
    ".....######.....",
    "......####......",
    "..###..##..###..",
    ".#####.##.#####.",
    "################",
    "################",
    ".#####.##.#####.",
    "..###..##..###..",
    ".......##.......",
    "......####......",
    ".....######.....",
    "................",
    "................"},
}
local SMALL_SUIT = {
  [0] = pic{"...##...", "..####..", ".######.", "########",
    "########", "...##...", "..####..", "........"},
  pic{".##..##.", "########", "########", "########",
    ".######.", "..####..", "...##...", "........"},
  pic{"...##...", "..####..", ".######.", "########",
    ".######.", "..####..", "...##...", "........"},
  pic{"..####..", "..####..", "##.##.##", "########",
    "##.##.##", "...##...", "..####..", "........"},
}
local SKULL_PIC = pic{   -- a skull and crossbones
  ".....######.....",
  "...##########...",
  "..############..",
  "..##...##...##..",
  "..##...##...##..",
  "..###.####.###..",
  "...####..####...",
  "....##.##.##....",
  ".....######.....",
  "................",
  "##............##",
  ".####......####.",
  ".....######.....",
  "......####......",
  ".....######.....",
  ".####......####."}
local BACK_PIC = pic{
  "################################",
  "#..............................#",
  "#.#...#...#...#...#...#...#...##",
  "#..#.#.#.#.#.#.#.#.#.#.#.#.#.#.#",
  "#...#...#...#...#...#...#...#..#",
  "#..#.#.#.#.#.#.#.#.#.#.#.#.#.#.#",
  "#.#...#...#...#...#...#...#...##",
  "#..#.#.#.#.#.#.#.#.#.#.#.#.#.#.#",
  "#...#...#...#...#...#...#...#..#",
  "#..#.#.#.#.#.#.#.#.#.#.#.#.#.#.#",
  "#.#...#...#...#...#...#...#...##",
  "#..#.#.#.#.#.#.#.#.#.#.#.#.#.#.#",
  "#...#...#...#...#...#...#...#..#",
  "#..#.#.#.#.#.#.#.#.#.#.#.#.#.#.#",
  "#.#...#...#...#...#...#...#...##",
  "#..#.#.#.#.#.#.#.#.#.#.#.#.#.#.#",
  "#...#...#...#...#...#...#...#..#",
  "#..#.#.#.#.#.#.#.#.#.#.#.#.#.#.#",
  "#.#...#...#...#...#...#...#...##",
  "#..#.#.#.#.#.#.#.#.#.#.#.#.#.#.#",
  "#...#...#...#...#...#...#...#..#",
  "#..#.#.#.#.#.#.#.#.#.#.#.#.#.#.#",
  "#.#...#...#...#...#...#...#...##",
  "#..#.#.#.#.#.#.#.#.#.#.#.#.#.#.#",
  "#...#...#...#...#...#...#...#..#",
  "#..#.#.#.#.#.#.#.#.#.#.#.#.#.#.#",
  "#.#...#...#...#...#...#...#...##",
  "#..#.#.#.#.#.#.#.#.#.#.#.#.#.#.#",
  "#...#...#...#...#...#...#...#..#",
  "#..#.#.#.#.#.#.#.#.#.#.#.#.#.#.#",
  "#.#...#...#...#...#...#...#...##",
  "#..#.#.#.#.#.#.#.#.#.#.#.#.#.#.#",
  "#...#...#...#...#...#...#...#..#",
  "#..#.#.#.#.#.#.#.#.#.#.#.#.#.#.#",
  "#.#...#...#...#...#...#...#...##",
  "#..#.#.#.#.#.#.#.#.#.#.#.#.#.#.#",
  "#...#...#...#...#...#...#...#..#",
  "#..#.#.#.#.#.#.#.#.#.#.#.#.#.#.#",
  "#.#...#...#...#...#...#...#...##",
  "#..............................#",
  "################################"}

-- ---- sprites ----------------------------------------------------
-- Every shape is 16x16 and shown at twice the size, so one pixel
-- here is two on the TV.
local SH = {TL = 1, TR = 2, BL = 3, BR = 4, ROGER_K = 5, ROGER_R = 6,
  ROGER_W = 7, ROGER_K2 = 8, ROGER_W2 = 9, TENTACLE = 10}
local make_shapes
do

local function corner(flip_x, flip_y)
  local rows = {}
  for y = 0, 15 do
    local r = {}
    for x = 0, 15 do
      local ax = flip_x and 7 - x or x
      local ay = flip_y and 7 - y or y
      local on = x < 8 and y < 8 and (ax == 0 or ay == 0)
      r[#r + 1] = on and "#" or "."
    end
    rows[#rows + 1] = table.concat(r)
  end
  return rows
end

-- Roger, the ship's skull, in three layers: black in front, then
-- his red bandana, then the white bone behind.
local ROGER = {
  "....rrrrrrr.....",
  "..rrrrrrrrrrr...",
  ".rrrrrrrrrrrrr.r",
  ".rrrrrrrrrrrrrrr",
  ".wwwwwwwwwwwww.r",
  "wwwwwwwwwwwwwww.",
  "wwkkkwwwwwkkkww.",
  "wkkkkkwwwkkkkkw.",
  "wwkkkwwwwwkkkww.",
  ".wwwwwwkwwwwww..",
  ".wwwwwkkkwwwww..",
  "..wwwwwwwwwww...",
  "..wkwkwkwkwkw...",
  "...wkwkwkwkw....",
  "....wwwwwww.....",
  "................"}
local ROGER_LAUGH = {   -- the jaw dropped
  "....rrrrrrr.....",
  "..rrrrrrrrrrr...",
  ".rrrrrrrrrrrrr.r",
  ".rrrrrrrrrrrrrrr",
  ".wwwwwwwwwwwww.r",
  "wwwwwwwwwwwwwww.",
  "wwkkkwwwwwkkkww.",
  "wkkkkkwwwkkkkkw.",
  "wwkkkwwwwwkkkww.",
  ".wwwwwwkwwwwww..",
  ".wwwwwkkkwwwww..",
  "..wwwwwwwwwww...",
  "..wkwkwkwkwkw...",
  "...kkkkkkkkk....",
  "...wkwkwkwkw....",
  "....wwwwwww....."}

local TENTACLE = {
  "....##..........",
  "...####.........",
  "..##..##........",
  "..#....##.......",
  "........#.......",
  "........##......",
  ".........#......",
  ".........##.....",
  "........##......",
  ".......##.......",
  "......##........",
  ".....##.........",
  ".....###........",
  "......####......",
  "........#####...",
  "..........######"}

-- the pixels drawn with any of the letters in chars, as a shape
local function layer(rows, chars)
  local t = {}
  for i, r in ipairs(rows) do
    t[i] = r:gsub("[^" .. chars .. "]", "."):gsub("[" .. chars .. "]", "#")
  end
  return t
end

make_shapes = function()
  shape(SH.TL, corner(false, false))
  shape(SH.TR, corner(true, false))
  shape(SH.BL, corner(false, true))
  shape(SH.BR, corner(true, true))
  shape(SH.ROGER_K, layer(ROGER, "k"))
  shape(SH.ROGER_R, layer(ROGER, "r"))
  shape(SH.ROGER_W, layer(ROGER, "wk"))   -- solid bone under the black
  shape(SH.ROGER_K2, layer(ROGER_LAUGH, "k"))
  shape(SH.ROGER_W2, layer(ROGER_LAUGH, "wk"))
  shape(SH.TENTACLE, TENTACLE)
  zoom(true)
end
end

-- ---- sound ------------------------------------------------------
-- A little sequencer: notes wait in a list for their update.
local tick = 0
local queue = {}
local function at(delay, voice, pitch, vol, len)
  queue[#queue + 1] = {tick + delay, voice, pitch, vol, len}
end
local function play_queue()
  local i = 1
  while i <= #queue do
    local q = queue[i]
    if q[1] <= tick then
      if q[2] == 4 then noise(q[3], q[4], q[5])
      elseif q[3] > 127 then tone(q[2], q[3], q[4], q[5])
      else note(q[2], q[3], q[4], q[5]) end
      table.remove(queue, i)
    else
      i = i + 1
    end
  end
end
local function tune(voice, notes, step, vol)
  for i, n in ipairs(notes) do
    if n > 0 then at((i - 1) * step, voice, n, vol, step) end
  end
end

local function sfx(name)
  if name == "move" then note(3, 88, 6, 2)
  elseif name == "hold" then note(1, 84, 11, 3); at(3, 1, 91, 9, 3)
  elseif name == "unhold" then note(1, 79, 9, 3); at(3, 1, 72, 7, 3)
  elseif name == "card" then noise(1, 9, 2); note(3, 96, 5, 1)
  elseif name == "lose" then tune(1, {55, 50}, 8, 10)
  elseif name == "small" then tune(1, {72, 76, 79}, 4, 11)
  elseif name == "medium" then
    tune(1, {72, 76, 79, 84, 0, 84}, 4, 12)
    tune(2, {60, 64, 67, 72}, 4, 8)
  elseif name == "big" then
    tune(1, {72, 76, 79, 84, 79, 84, 88, 91}, 5, 13)
    tune(2, {48, 0, 55, 0, 60, 0, 67, 72}, 5, 9)
  elseif name == "huge" then
    tune(1, {79, 84, 88, 91, 96, 91, 96, 100, 0, 103}, 5, 14)
    tune(2, {55, 60, 64, 67, 72, 67, 72, 76, 0, 79}, 5, 10)
    at(0, 4, 1, 6, 50)
  elseif name == "buzz" then noise(5, 10, 8)
  elseif name == "buy" then
    note(1, 83, 12, 4); at(4, 1, 88, 12, 8); at(4, 2, 76, 8, 8)
  elseif name == "haggle" then tune(1, {64, 67, 64, 71}, 3, 9)
  elseif name == "sail" then
    tune(1, {67, 72, 74, 76, 0, 74, 72}, 5, 11)
    tune(2, {48, 0, 55, 0, 48}, 7, 8)
  elseif name == "cackle" then
    -- a skull laughs, ha ha ha, and its jaw rattles after each one
    for i = 0, 2 do
      local hz = 900 - i * 120
      for k = 0, 3 do at(i * 8 + k, 1, hz - k * 60, 12 - i - k, 1) end
      at(i * 8 + 5, 4, 1, 8, 2)
    end
  end
end
local function win_sound(h)
  if h == 0 then sfx("lose")
  elseif h >= TWO then sfx("small")
  elseif h >= FLUSH then sfx("medium")
  elseif h >= FOUR then sfx("big")
  else sfx("huge") end
end

-- ---- input ------------------------------------------------------
-- One table of what was pressed this update, from the controller,
-- a USB pad (through btn) and a USB keyboard.
local P = {}
local typed = {}          -- keyboard presses since the last update
local hold_dir, hold_t = nil, 0
-- Fire 1 (a pad's B, Enter or X) moves the game on: it draws, asks
-- DOUBLE UP? after a win and sets sail. Fire 2 (a pad's A, space or Z)
-- picks the thing in the yellow corners: it holds a card, buys and
-- sells. After a win it takes the loot.
local KEYS = {left = "left", right = "right", up = "up", down = "down",
  ["return"] = "fire", x = "fire", space = "fire2", z = "fire2"}

function keypressed(key)
  if KEYS[key] then typed[#typed + 1] = KEYS[key]
  elseif #key == 1 and key:match("%d") then
    typed[#typed + 1] = key
  end
end

local function read_input()
  for k in pairs(P) do P[k] = nil end
  for _, b in ipairs{"left", "right", "up", "down", "fire", "fire2"} do
    if btnp(b) then P[b] = true end
  end
  -- fire 1 held down, from any of its buttons
  P.fire_down = btn("fire") or key("return") or key("x")
  -- the stick held down repeats
  local d = btn("left") and "left" or btn("right") and "right"
    or btn("up") and "up" or btn("down") and "down" or nil
  if d and d == hold_dir then
    hold_t = hold_t + 1
    if hold_t > 18 and hold_t % 6 == 0 then P[d] = true end
  else
    hold_dir, hold_t = d, 0
  end
  local k = keypadp()
  if k then P.key = k end
  for i = 1, #typed do
    local t = typed[i]
    if #t == 1 then P.key = t else P[t] = true end
    typed[i] = nil
  end
  return P
end
M.read_input = read_input
M.P = P
local input = read_input
-- (the test script plays with a function of its own)
M.set_input = function(f) input = f or read_input end

-- ---- what's on the screen ---------------------------------------
-- Draw only what changed: each part of the screen has a name, and
-- mark() asks for it to be drawn again. A new scene is drawn whole.
local DRAW = {}     -- each scene's drawing
local dirty = {}
local function mark(name) dirty[name] = true end
local function take(name)
  if dirty[name] then dirty[name] = nil; return true end
  return false
end
local scene = "title"
local shown_scene
local scene_t = 0       -- updates since the scene began
local function go(s)
  scene, scene_t = s, 0
  for k in pairs(dirty) do dirty[k] = nil end
end

local function rjust(s, x, y, col)  -- text that ends at x
  print(s, x - #s * 6, y, col)
end
-- big numbers in a few letters: 12345, 123K, 12M
local function fmt(n)
  if n < 100000 then return tostring(n) end
  if n < 10000000 then return (n // 1000) .. "K" end
  return (n // 1000000) .. "M"
end
M.fmt = fmt
local function center(s, y, col, scale)
  scale = scale or 1
  print(s, 128 - #s * 3 * scale, y, col, scale)
end

-- ---- shinies and goods ------------------------------------------
-- Icons are 16x16, packed four hex digits to a row: each digit is
-- four pixels, the top bit on the left.
local ICON = {
  bell = "0000018003c007e00ff00ff00ff01ff81ff83ffc7ffeffff018003c000000000",
  chest = "000000001ff83ffc7ffefffffffffc3ffdbfffffffffffffffff000000000000",
  map = "0000000000007ffe8001b013880984158201818180017ffe0000000000000000",
  spot = "000000007ff04018400c43c447e447e447e443c4400440047ffc000000000000",
  tooth = "00001ff83ffc7ffe7ffe7ffe7ffe7ffe3ffc3e7c3c3c381c381c100800000000",
  chalk = "0000000e001f003e007c00f801f003e007c00f801f003e003c00380000000000",
  hooks = "000000000000180c180c180c180c180c180c988cd8cc787c3038000000000000",
  stool = "0000000000003ffc3ffc1ff8099019981188318c218461864182000000000000",
  ladder = "00000000300c3ffc300c300c3ffc300c300c3ffc300c300c3ffc300c00000000",
  fish = "000000000000000007e01ffb3ffd6ffc7ffe3ffd1ffb07e00000000000000000",
  bunk = "000000008001bc01ffffffff80018001bc01ffffffff80018001000000000000",
  poster = "000000000000ffff8001800180018001bc01ffffffff80018001000000000000",
  patch = "000000000000c000600030001ff01ff81ff81ff80ff607e30001000000000000",
  peg = "000000000ff00ff007e003c0018001800180018001800180018003c000000000",
  keg = "00000004000800100ff03ffc60067ffe6a5664266a567ffe60063ffc0ff00000",
  shanty = "0000000007fe07fe060606060606060606061e1e3e3e3e3e1c1c000000000000",
  bottle = "000003c003c00180018003c007e00c300bd008100b9008100c3007e000000000",
  glass = "0000ffff7ffe2004300c18180e7003c003c00e70181833cc2ff47ffeffff0000",
  skull = "000000000ff03ffc7ffe7ffe718e718e7ffe3f7e1ff80db00ff007e000000000",
  squid = "0000018003c007e00ff01ff81bd81ff81ff80ff015a825a42994499200000000",
  barnacle = "0000000003c004200bd017e817e82ff42ff45ffa5ffaffffffff000000000000",
  horn = "000000000000000c003c00fcfefcfefcfefcfefc00fc003c000c000000000000",
  crown = "0000000000000000418263c677ee7ffe7ffe6db67ffe7ffe0000000000000000",
  ace = "00000000000003c006600c300c3018181ff83ffc300c60066006000000000000",
  limbo = "00000180018001800180018019980db007e003c001800000ffffffff00000000",
  compass = "07e018182184418243c283c1818181818241824143c241822184181807e00000",
  eight = "0000000007e01ff83c3c7bde7bde7c3e7bde7bde3c3c1ff807e0000000000000",
  deuce = "000000000ff01ff81c380038007000e001c0038007000e001ff81ff800000000",
  jack = "0000000007fc07fc0038003800380038383838381c700fe007c0000000000000",
  spyglass = "00000000c000e00070003c001e000fc007f003fc01fe00fe007e003c00000000",
  eye = "00000000000007e0181823c447e28e718e7147e223c4181807e0000000000000",
  sail = "00000100018001c001e001f001f801fc01fe0100ffff7ffe3ffc1ff800000000",
  pump = "000000007fe00010040804041f001f001f001f701f101f101f003f8000000000",
  cat = "00000000408061807f805b807f803f003f807fc67fe27fe67ff47df800000000",
  clam = "00000000000007e01ff82a544a527ffe00007ffe3ffc1ff80000000000000000",
  coin = "0000000007e018182004408241c287f183e1836146322004181807e000000000",
  marked = "0000000000001ff8100814281248118811881248142810081ff8000000000000",
  barrel = "000000000ff03ffc60067ffe7ffe60067ffe7ffe60063ffc0ff0000000000000",
  shark = "00000000004000c001c003c007c00fc01fc03fc0ffff49249249000000000000",
  card_a = "0000000000001ff8100811881248142817e81428142810081ff8000000000000",
  brush = "00000000001c003c007800f001e003c007000c003c007c007800600000000000",
}

local icon_cache = {}
local function icon(name)
  local im = icon_cache[name]
  if im then return im end
  local hex, rows = ICON[name], {}
  for r = 0, 15 do
    local v = tonumber(hex:sub(r * 4 + 1, r * 4 + 4), 16)
    local t = {}
    for b = 15, 0, -1 do t[#t + 1] = (v >> b) & 1 == 1 and "f" or "." end
    rows[r + 1] = table.concat(t)
  end
  im = image(rows)
  icon_cache[name] = im
  return im
end

-- A shiny stays in Roger's sea chest and bends the rules. r is how rare
-- it is (1 to 3). Each may have:
--   line(h, v)  what line h of the paytable pays, from v
--   coins(c, e) coins it adds to a winning hand
--   times(c, e) what it multiplies the coins by
--   after(c, e) after each hand (e.n is its own counter)
-- and a flag the rest of the game asks about with has().
local function line_add(hand, n)
  return function(h, v) return h == hand and v + n or v end
end
local SHINIES = {
  {id = "tooth", name = "GOLD TOOTH", r = 1, cost = 4, col = YELLOW,
    icon = "tooth", text = {"+1 coin on every hand.",
      "Roger bit it. It's real."},
    coins = function() return 1 end},
  {id = "chalk", name = "CHALK NUB", r = 1, cost = 3, col = WHITE,
    icon = "chalk", text = {"The pair line pays 1 more.",
      "Somebody fixed the chalkboard."},
    line = line_add(PAIR, 1)},
  {id = "hooks", name = "TWIN HOOKS", r = 1, cost = 4, col = GRAY,
    icon = "hooks", text = {"Two pair pays 2 more.",
      "Two hooks are better than one."},
    line = line_add(TWO, 2)},
  {id = "stool", name = "MILKING STOOL", r = 1, cost = 4,
    col = DARK_YELLOW, icon = "stool",
    text = {"Three of a kind pays 3 more.", "It has three legs. Get it?"},
    line = line_add(THREE, 3)},
  {id = "ladder", name = "ROPE LADDER", r = 1, cost = 4, col = LIGHT_RED,
    icon = "ladder", text = {"Straights pay 4 more.", "Climb aboard!"},
    line = line_add(STRAIGHT, 4)},
  {id = "kipper", name = "LUCKY KIPPER", r = 1, cost = 4, col = CYAN,
    icon = "fish", text = {"Flushes pay 5 more.",
      "It smells a bit fishy."},
    line = line_add(FLUSH, 5)},
  {id = "bunk", name = "BUNK BEDS", r = 1, cost = 5, col = LIGHT_RED,
    icon = "bunk", text = {"Full houses pay 8 more.",
      "There's room for everybody."},
    line = line_add(FULL, 8)},
  {id = "poster", name = "FOUR POSTER", r = 2, cost = 6, col = MAGENTA,
    icon = "poster", text = {"Four of a kind pays double.",
      "Sleep like a king."},
    line = function(h, v) return h == FOUR and v * 2 or v end},
  {id = "patch", name = "EYE PATCH", r = 2, cost = 5, col = WHITE,
    icon = "patch", text = {"+3 coins when you hold",
      "just one card and win."},
    coins = function(c) return c.held == 1 and 3 or 0 end},
  {id = "peg", name = "PEG LEG", r = 2, cost = 5, col = DARK_YELLOW,
    icon = "peg", text = {"+2 coins when you hold exactly",
      "two cards and win. One is spare."},
    coins = function(c) return c.held == 2 and 2 or 0 end},
  {id = "keg", name = "POWDER KEG", r = 2, cost = 5, col = LIGHT_RED,
    icon = "keg", text = {"+4 coins when you draw five new",
      "cards and still win. Kaboom."},
    coins = function(c) return c.drew5 and 4 or 0 end},
  {id = "shanty", name = "SEA SHANTY", r = 2, cost = 6, col = WHITE,
    icon = "shanty", text = {"+1 coin for each win in a row",
      "before this one. Sing along!"},
    coins = function(c) return c.streak end},
  {id = "bottle", name = "MESSAGE BOTTLE", r = 1, cost = 4,
    col = LIGHT_GREEN, icon = "bottle",
    text = {"+1 coin for each deal you have",
      "already played at this port."},
    coins = function(c) return c.deal - 1 end},
  {id = "glass", name = "HOURGLASS", r = 2, cost = 6, col = DARK_YELLOW,
    icon = "glass", text = {"Triple coins on the last deal",
      "at every port."},
    times = function(c) return c.last and 3 or 1 end},
  {id = "spot", name = "BLACK SPOT", r = 3, cost = 7, col = GRAY,
    icon = "spot", text = {"Triple coins on every hand, but",
      "every toll is a third higher.", "It's cursed, obviously."},
    times = function() return 3 end},
  {id = "herring", name = "RED HERRING", r = 1, cost = 4, col = RED,
    icon = "fish", flip = true, text = {"+1 coin for each red card",
      "in a winning hand."},
    coins = function(c) return c.red end},
  {id = "ink", name = "SQUID INK", r = 1, cost = 4, col = GRAY,
    icon = "squid", text = {"+1 coin for each black card",
      "in a winning hand."},
    coins = function(c) return c.black end},
  {id = "barnacle", name = "BARNACLE", r = 3, cost = 7, col = GRAY,
    icon = "barnacle", text = {"+1 coin for each flush or better",
      "you make while you have it.", "It never lets go."},
    coins = function(c, e) return e.n end,
    after = function(c, e)
      if c.hand > 0 and c.hand <= FLUSH then e.n = e.n + 1 end
    end},
  {id = "bell", name = "SHIP'S BELL", r = 2, cost = 6,
    col = YELLOW, icon = "bell",
    text = {"Double coins when you make the",
      "same hand twice in a row.", "It always rings twice."},
    times = function(c) return c.again and 2 or 1 end},
  {id = "horn", name = "SPEAKING TRUMPET", r = 2, cost = 6, col = CYAN,
    icon = "horn", text = {"Triple coins on the hand",
      "Roger wants."},
    times = function(c) return c.wish and 3 or 1 end},
  {id = "crown", name = "PAPER CROWN", r = 2, cost = 5, col = YELLOW,
    icon = "crown", text = {"+2 coins for each king",
      "in a winning hand."},
    coins = function(c) return 2 * c.kings end},
  {id = "tattoo", name = "ACE TATTOO", r = 2, cost = 5, col = LIGHT_RED,
    icon = "ace", text = {"+2 coins for each ace",
      "in a winning hand."},
    coins = function(c) return 2 * c.aces end},
  {id = "limbo", name = "LOW STANDARDS", r = 2, cost = 6, col = MAGENTA,
    icon = "limbo", text = {"Any pair pays now.",
      "Roger isn't fussy."}},
  {id = "compass", name = "BROKEN COMPASS", r = 2, cost = 5,
    col = WHITE, icon = "compass",
    text = {"Straights can go round the",
      "corner, like Q K A 2 3."}},
  {id = "eight", name = "PIECE OF EIGHT", r = 3, cost = 8, col = YELLOW,
    icon = "eight", text = {"All 8s are wild.",
      "Yo ho! Pieces of eight!"}},
  {id = "deuce", name = "BONE DEUCE", r = 3, cost = 8, col = MAGENTA,
    icon = "deuce", text = {"All 2s are wild.",
      "It's carved from bone.", "Don't ask whose."}},
  {id = "jacks", name = "ONE EYED JACKS", r = 2, cost = 6, col = RED,
    icon = "jack", text = {"The jacks of spades and hearts",
      "are wild. They have one eye."}},
  {id = "spyglass", name = "SPYGLASS", r = 1, cost = 4,
    col = DARK_YELLOW, icon = "spyglass",
    text = {"Shows the next card in the",
      "deck before you draw."}},
  {id = "eye", name = "GLASS EYE", r = 1, cost = 3, col = WHITE,
    icon = "eye", text = {"You can see the cards that",
      "are dealt face down."}},
  {id = "sail", name = "SPARE SAIL", r = 2, cost = 6, col = WHITE,
    icon = "sail", text = {"Once at every port, you may",
      "hold and draw a second time."}},
  {id = "pump", name = "BILGE PUMP", r = 2, cost = 7, col = CYAN,
    icon = "pump", text = {"One more deal at every port."}},
  {id = "cat", name = "SHIP'S CAT", r = 3, cost = 6, col = DARK_YELLOW,
    icon = "cat", text = {"If you miss a toll, the cat",
      "pays it and wanders off.",
      "Cats are like that."}},
  {id = "map", name = "TREASURE MAP", r = 1, cost = 4, col = WHITE,
    icon = "map", text = {"+2 pearls after every port.",
      "X marks the spot."}},
  {id = "clam", name = "SNAPPING CLAM", r = 1, cost = 3, col = LIGHT_RED,
    icon = "clam", text = {"Sells for 2 more pearls",
      "after every port. Let it fatten."}},
  {id = "coin", name = "LUCKY COIN", r = 2, cost = 5, col = YELLOW,
    icon = "coin", text = {"When you double up and win,",
      "you get three times, not two."}},
  {id = "marked", name = "MARKED DECK", r = 2, cost = 4, col = WHITE,
    icon = "marked", text = {"When you double up, a tie",
      "counts as a win."}},
  {id = "rum", name = "RUM BARREL", r = 2, cost = 6, col = DARK_YELLOW,
    icon = "barrel", text = {"Double coins on every hand.",
      "One card in each deal comes", "face down. Hic."},
    times = function() return 2 end},
}
local SHINY = {}
for _, s in ipairs(SHINIES) do SHINY[s.id] = s end
M.SHINIES, M.SHINY = SHINIES, SHINY

-- Goods are used up when you buy them.
local CHALK_LINES = {PAIR, TWO, THREE, STRAIGHT, FLUSH, FULL, FOUR}
local CHALK_ADD = {[PAIR] = 1, [TWO] = 1, [THREE] = 2, [STRAIGHT] = 3,
  [FLUSH] = 3, [FULL] = 4, [FOUR] = 10}
local GOODS = {
  {id = "skull", name = "SKULL CARD", cost = 5, col = WHITE,
    icon = "skull", text = {"Adds a skull to your deck.",
      "Skulls are wild."}},
  {id = "shark", name = "SHARK FEED", cost = 3, col = GRAY,
    icon = "shark", text = {"Throws four cards from 3 to 6",
      "out of your deck. The sharks",
      "say thank you."}},
  {id = "ace", name = "SPARE ACE", cost = 4, col = WHITE,
    icon = "card_a", text = {"Adds another ace to your deck."}},
  {id = "paint", name = "FACE PAINT", cost = 4, col = CYAN,
    icon = "brush", text = {"Paints faces on two cards from",
      "2 to 9. They're kings now."}},
  {id = "chalk", name = "FRESH CHALK", cost = 3, col = YELLOW,
    icon = "chalk"},
  {id = "chest", name = "BIGGER CHEST", cost = 8, col = DARK_YELLOW,
    icon = "chest", text = {"Room for one more shiny."}},
}
local GOOD = {}
for _, g in ipairs(GOODS) do GOOD[g.id] = g end
M.GOODS = GOODS

-- ---- the voyage -------------------------------------------------
local ISLES = {"PORT BISCUIT", "GULLWASH COVE", "BARNACLE BAY",
  "ISLE OF SOCKS", "RUMBOTTOM", "FOGSWORTH", "KRAKEN'S KITCHEN",
  "SKULL ROCK"}
local LAST_ISLE = #ISLES
local DEALS = 6

-- The captains, each with a rule of their own. "needs" keeps a
-- captain away until the rule would matter, and the tough ones wait
-- for the second island.
local CAPTAINS = {
  {id = "blindfold", name = "CAPTAIN BLINDFOLD",
    short = "YOUR FIRST CARD IS FACE DOWN",
    text = {"Your first card is dealt face", "down. Good luck with that."}},
  {id = "kraken", name = "THE KRAKEN",
    short = "ONE CARD IS IN A TENTACLE",
    text = {"A tentacle grabs a card in", "every deal. You can't hold it."}},
  {id = "halfpenny", tough = true, name = "ADMIRAL HALFPENNY",
    short = "PAIRS PAY NOTHING",
    text = {"Pairs and two pair pay", "nothing at this table."}},
  {id = "ghost", tough = true, name = "THE GHOST CAPTAIN",
    short = "NO KINGS, QUEENS OR JACKS",
    text = {"The kings, queens and jacks", "are ghosts. They aren't here."}},
  {id = "stud", tough = true, name = "CAPTAIN STUD",
    short = "NO DRAWS, TWICE THE DEALS",
    text = {"No drawing. You keep what you", "get, but you get twice the deals."}},
  {id = "taxman", tough = true, name = "THE TAXMAN",
    short = "LOSING HANDS ARE TAXED",
    text = {"Every hand that loses costs", "you a tenth of the toll."}},
  {id = "jaded", tough = true, name = "JADED JANE",
    short = "REPEATS PAY NOTHING",
    text = {"Jane has seen it all. A hand you",
      "already made here pays nothing."}},
  {id = "grabby", name = "CAPTAIN GRABBY",
    short = "HOLD TWO CARDS AT MOST",
    text = {"You may only hold two", "cards at a time."}},
  {id = "mutiny", name = "MUTINEER MAGS", needs = "chest",
    short = "ONE SHINY IS ON STRIKE",
    text = {"Mags talked one of your shinies", "into a strike. It does nothing."}},
  {id = "pinch", name = "PURSER PINCH", needs = "coins",
    short = "COINS ARE HALVED",
    text = {"The purser halves your coins", "on every hand, rounded up."}},
  {id = "witch", name = "THE SEA WITCH", needs = "wild",
    short = "NOTHING IS WILD",
    text = {"Nothing is wild here, not even", "a skull."}},
}
local BONEBEARD = {id = "bonebeard", name = "DREAD CAPTAIN BONEBEARD"}
local CAPTAIN = {}
for _, c in ipairs(CAPTAINS) do CAPTAIN[c.id] = c end
M.CAPTAINS = CAPTAINS

-- Roger wants one hand at each port, and pays pearls for it.
local WISHES = {TWO, THREE, THREE, STRAIGHT, FLUSH, FULL, TWO}
local WISH_PAY = {[TWO] = 2, [THREE] = 3, [STRAIGHT] = 5, [FLUSH] = 5,
  [FULL] = 6}

local run          -- the voyage in progress
local p            -- the port being played (run.port)
local best = {stage = 0, hand = 0}
local SAVE = "POKER.SAV"

local function stage_no(isle, stage) return (isle - 1) * 2 + stage end
local function isle_name(i)
  return ISLES[i] or ("UNCHARTED " .. i)
end

-- A captain asks half as much again as the tavern, and Bonebeard
-- asks more still. Round numbers look better.
local function nice(t)
  if t < 20 then return math.floor(t + 0.5) end
  local step = t < 100 and 5 or t < 1000 and 10 or t < 10000 and 50
    or t < 100000 and 500 or 5000
  local n = math.floor(t / step + 0.5) * step
  return math.min(n, 900000000)
end
-- Tolls double every island. The first island is a gentle start,
-- with small tolls and more deals.
local TOLL_START, TOLL_GROW = 3, 2.0
local FIRST_TOLLS, FIRST_DEALS = {2, 3}, 8
local BONEBEARD_TOLL = 1.4
local function toll_for(isle, stage)
  if isle == 1 then return FIRST_TOLLS[stage] end
  local t = TOLL_START * TOLL_GROW ^ (isle - 1)
  if stage == 2 then t = t * 1.5 end
  return nice(t)
end
M.toll_for = toll_for

-- The shiny with that id in the chest, unless it's on strike.
local function has(id)
  local strike = p and p.strike or 0
  for i, e in ipairs(run.chest) do
    if e.id == id and i ~= strike then return e end
  end
  return nil
end
M.has = function(id) return has(id) end

-- What the voyage has: wild cards, coin shinies.
local function wild_deck()
  for _, c in ipairs(run.deck) do
    if c >> 2 == 16 then return true end
  end
  return false
end
local function refresh_flags()
  run.wild = wild_deck() or has("eight") ~= nil or has("deuce") ~= nil
    or has("jacks") ~= nil
  run.coin_items = false
  for _, e in ipairs(run.chest) do
    local s = SHINY[e.id]
    if s.coins or s.times then run.coin_items = true end
  end
end

local function relevant(c)
  if c.tough and run.isle == 1 then return false end
  if c.needs == "chest" then return #run.chest > 0 end
  if c.needs == "coins" then return run.coin_items end
  if c.needs == "wild" then return run.wild end
  return true
end

local function pick_captain(avoid)
  local pool = {}
  for i, c in ipairs(CAPTAINS) do
    if not run.met[c.id] and relevant(c) and not avoid[c.id] then
      pool[#pool + 1] = i
    end
  end
  if #pool == 0 then
    for i, c in ipairs(CAPTAINS) do
      if relevant(c) and not avoid[c.id] then pool[#pool + 1] = i end
    end
  end
  return CAPTAINS[pool[rnd(#pool)]]
end

local function new_run()
  run = {
    isle = 1, stage = 1,
    deck = new_deck(),
    chest = {}, chest_max = 5,
    pearls = 5,
    fresh = true,   -- the bumboat comes before the first port
    paybonus = {},
    met = {},
    hands = 0, best_hand = 0, best_name = 0,
    wild = false, coin_items = false,
  }
  for h = 1, NHANDS do run.paybonus[h] = 0 end
end
M.new_run = new_run
M.get_run = function() return run end

-- ---- the voyage in progress, kept on the card ---------------------
-- It's saved as Lua: a port, the table or the bumboat to come back
-- to, the whole voyage, and the random numbers' seed. With the seed
-- the next deal comes out the same, so quitting doesn't change the
-- cards.
local RUN_SAVE = "POKERRUN.SAV"
-- 2: Roger the skull came aboard, and items, captains and fields
-- were renamed. Older voyages are turned away.
local RUN_VERSION = 2
local saved        -- a voyage found on the card, for the title screen

local function ser(v, out)
  local t = type(v)
  if t == "table" then
    out[#out + 1] = "{"
    local n = #v
    for i = 1, n do ser(v[i], out); out[#out + 1] = "," end
    for k, x in pairs(v) do
      if math.type(k) ~= "integer" or k < 1 or k > n then
        out[#out + 1] = type(k) == "string" and k .. "=" or "[" .. k .. "]="
        ser(x, out)
        out[#out + 1] = ","
      end
    end
    out[#out + 1] = "}"
  elseif t == "string" then out[#out + 1] = string.format("%q", v)
  elseif t == "number" or t == "boolean" then out[#out + 1] = tostring(v)
  else out[#out + 1] = "nil" end
end

-- where: "port", "table" or "shop". Without it, the voyage is over.
local function save_run(where)
  local out = {"return "}
  if where then
    run.where = where
    run.seed_hi, run.seed_lo = (seed >> 16) & 0xFFFF, seed & 0xFFFF
    run.v = RUN_VERSION
    ser(run, out)
  else
    out[2] = "nil"
  end
  local text = table.concat(out)
  M.save_size = math.max(M.save_size or 0, #text)
  if #text < 6000 then pcall(file.save, RUN_SAVE, text, 6000) end
end

-- A saved voyage, if there's one that makes sense.
local function load_run()
  local ok, s = pcall(file.load, RUN_SAVE)
  if not ok or type(s) ~= "string" or s == "" then return nil end
  local f = load(s, "voyage", "t", {})
  if not f then return nil end
  local ok2, t = pcall(f)
  if not ok2 or type(t) ~= "table" then return nil end
  local good = t.v == RUN_VERSION
    and math.type(t.isle) == "integer" and type(t.deck) == "table"
    and #t.deck >= 20 and type(t.chest) == "table"
    and type(t.paybonus) == "table" and #t.paybonus == NHANDS
    and type(t.met) == "table" and math.type(t.pearls) == "integer"
    and (t.where == "shop" and type(t.shop) == "table"
      or (t.where == "port" or t.where == "table")
        and type(t.port) == "table" and type(t.port.twist) == "table"
        and type(t.port.made) == "table")
  if not good then return nil end
  for _, e in ipairs(t.chest) do
    if type(e) ~= "table" or not SHINY[e.id] then return nil end
  end
  return t
end
M.load_run = load_run

-- ---- a port -----------------------------------------------------
local hand, held, face, hidden = {}, {}, {}, {}
local grabbed = 0 -- the card in the kraken's tentacle
local deck = {}
local phase = "deal"
local cursor, timer = 1, 0
local look = 0    -- the shiny in the chest being looked at (0: none)
local result, win = 0, 0
local pay_now, coins_now, held_now = 0, 0, 0
local flash = 0
local message, message_col = nil, WHITE
local shown_loot = 0
-- double up. sel is the button picked in the DOUBLE UP? question (1
-- TAKE THE WIN, 2 DOUBLE UP), wait counts its updates, up counts the
-- updates fire 1 has been up in a row, and ready says fire 1 was let
-- go after the question came up.
local dbl = {round = 0, card = 0, pick = 0, sel = 1, wait = 0, up = 0,
  ready = false}
local earned = {}  -- the lines of the port's pay, for the screen

local function say(s, col)
  message, message_col = s, col or WHITE
  mark("msg")
end

local start_port

-- The rules for this hand.
local function set_rules()
  rules.wild2 = has("deuce") ~= nil
  rules.wild8 = has("eight") ~= nil
  rules.oneeyed = has("jacks") ~= nil
  rules.wrap = has("compass") ~= nil
  rules.minpair = has("limbo") and 2 or 11
  rules.nowild = p.twist.witch or false
end

-- What a line of the paytable pays here.
local function pay_line(h)
  if p.twist.halfpenny and (h == PAIR or h == TWO) then return 0 end
  local v = BASE_PAY[h] + run.paybonus[h]
  local strike = p.strike or 0
  for i, e in ipairs(run.chest) do
    local s = SHINY[e.id]
    if s.line and i ~= strike then v = s.line(h, v) end
  end
  return v
end

local function port_deck()
  local d = {}
  for _, c in ipairs(run.deck) do
    local r = c >> 2
    if not (p.twist.ghost and r >= 11 and r <= 13) then d[#d + 1] = c end
  end
  -- a deck far too thin gets some ghosts back
  local i = 1
  while #d < 20 and i <= #run.deck do
    local r = run.deck[i] >> 2
    if r >= 11 and r <= 13 then d[#d + 1] = run.deck[i] end
    i = i + 1
  end
  shuffle(d)
  return d
end

local function deal()
  set_rules()
  deck = port_deck()
  p.used = p.used + 1
  for i = 1, 5 do
    hand[i] = table.remove(deck)
    held[i], face[i], hidden[i] = false, false, false
    mark("card" .. i)
  end
  if not has("eye") then
    if p.twist.blindfold then hidden[1] = true end
    if has("rum") then hidden[rnd(5)] = true end
  end
  grabbed = p.twist.kraken and rnd(5) or 0
  result, win, look = 0, 0, 0
  dbl.round = 0
  message = nil
  mark("held"); mark("status"); mark("msg"); mark("hint")
  for h = 1, NHANDS do mark("pay" .. h) end
  phase, timer = "deal", 0
end

local function held_count()
  local n = 0
  for i = 1, 5 do if held[i] then n = n + 1 end end
  return n
end

local function draw_cards()
  -- The hand counts from here: a voyage saved now comes back at the
  -- next deal, so quitting can't undo a bad draw.
  save_run("table")
  held_now = held_count()
  for i = 1, 5 do
    if not held[i] then
      hand[i] = table.remove(deck)
      face[i] = false
      mark("card" .. i)
    end
    if hidden[i] then hidden[i] = false; mark("card" .. i) end
  end
  grabbed, look = 0, 0
  mark("hint"); mark("msg")
  phase, timer = "draw", 0
end

-- Work out what a hand pays: its line of the paytable, times the
-- coins. Shinies add coins and multiply them.
local ctx = {}
local function score(h)
  local pay = h > 0 and pay_line(h) or 0
  local why
  if h > 0 and p.twist.jaded and p.made[h] then
    pay, why = 0, "JANE HAS SEEN THAT ONE BEFORE"
  elseif h > 0 and pay == 0 then
    why = "THE ADMIRAL PAYS NOTHING FOR THAT"
  end
  local c = ctx
  c.hand, c.held, c.deal = h, held_now, p.used
  c.drew5 = held_now == 0 and not p.twist.stud
  c.last = p.used >= p.deals
  c.wish = h == p.wish
  c.again = h > 0 and h == p.last
  c.streak = p.streak
  c.red, c.black, c.kings, c.aces = 0, 0, 0, 0
  for i = 1, 5 do
    local r, s = hand[i] >> 2, hand[i] & 3
    if r <= 14 then
      if s == 1 or s == 2 then c.red = c.red + 1 else c.black = c.black + 1 end
      if r == 13 then c.kings = c.kings + 1 end
      if r == 14 then c.aces = c.aces + 1 end
    end
  end
  local coins, times = 1, 1
  if pay > 0 then
    local strike = p.strike or 0
    for i, e in ipairs(run.chest) do
      local s = SHINY[e.id]
      if i ~= strike then
        if s.coins then coins = coins + s.coins(c, e) end
        if s.times then times = times * s.times(c, e) end
      end
    end
  end
  coins = coins * times
  if p.twist.pinch then coins = (coins + 1) // 2 end
  local total = pay * coins
  if pay * 1.0 * coins > 900000000 then total = 900000000 end
  return pay, coins, total, why
end
M.score = score
M.ctx = ctx

local function finish()
  result = evaluate(hand)
  local why
  pay_now, coins_now, win, why = score(result)
  win_sound(win > 0 and result or 0)
  if why then say(why, LIGHT_RED) end
  for h = 1, NHANDS do mark("pay" .. h) end
  mark("msg"); mark("hint")
  flash = 0
  phase = "result"
end

-- the cards turn over one at a time
local function reveal()
  timer = timer + 1
  if timer % 4 ~= 0 then return end
  for i = 1, 5 do
    if not face[i] and not hidden[i] then
      face[i] = true
      mark("card" .. i)
      sfx("card")
      return
    end
  end
  if phase == "deal" and not p.twist.stud then
    phase = "hold"
    mark("hint"); mark("msg")
  else
    for i = 1, 5 do
      if hidden[i] then hidden[i] = false; face[i] = true; mark("card" .. i) end
    end
    held_now = held_count()
    finish()
  end
end

local function toggle(i)
  if i == grabbed then
    sfx("buzz")
    say("THE KRAKEN WON'T LET GO OF THAT ONE", MAGENTA)
    return
  end
  if not held[i] and p.twist.grabby and held_count() >= 2 then
    sfx("buzz")
    say("CAPTAIN GRABBY SAYS TWO CARDS ONLY", LIGHT_RED)
    return
  end
  held[i] = not held[i]
  sfx(held[i] and "hold" or "unhold")
  mark("held")
end

local port_won, port_lost

-- The hand is over: its loot goes in the coffer, and the shinies and
-- Roger hear about it.
local function collect()
  local tax = 0
  if win == 0 and p.twist.taxman then
    tax = math.max(1, p.toll // 10)
    say("THE TAXMAN TAKES " .. fmt(tax), LIGHT_RED)
  end
  p.loot = math.min(999999999, math.max(0, p.loot + win - tax))
  if result > 0 then p.made[result] = true end
  ctx.hand = result
  local strike = p.strike or 0
  for i, e in ipairs(run.chest) do
    local s = SHINY[e.id]
    if s.after and i ~= strike then s.after(ctx, e) end
  end
  p.streak = win > 0 and p.streak + 1 or 0
  p.last = result
  run.hands = run.hands + 1
  if win > run.best_hand then run.best_hand, run.best_name = win, result end
  if result == p.wish and not p.wish_done and win > 0 then
    p.wish_done = true
    local n = WISH_PAY[p.wish]
    run.pearls = run.pearls + n
    p.wish_paid = n
    say("HA HA! ROGER GOT HIS WISH! +" .. n .. " PEARLS", LIGHT_GREEN)
    sfx("cackle")
  end
  phase, timer = "count", 0
  mark("hint"); mark("status")
end

local function after_count()
  if p.loot >= p.toll then port_won()
  elseif p.used >= p.deals then port_lost()
  else
    save_run("table")
    deal()
  end
end

-- ---- double up ----------------------------------------------------
-- The dealer turns up a card, four more lie face down. Pick one: if
-- it's higher the win doubles, if it's lower it's gone.
local function double_up()
  dbl.round = dbl.round + 1
  deck = new_deck()
  shuffle(deck)
  for i = 1, 5 do
    hand[i] = table.remove(deck)
    face[i] = i == 1
    held[i], hidden[i] = false, false
    mark("card" .. i)
  end
  set_rules()
  rules.wild2, rules.wild8, rules.oneeyed = false, false, false
  cursor = 2
  phase = "dbl"
  message = nil
  mark("held"); mark("msg"); mark("hint")
  for h = 1, NHANDS do mark("pay" .. h) end
  sfx("card")
end

local function double_pick(i)
  dbl.pick = i
  for k = 2, 5 do face[k] = true; mark("card" .. k) end
  local mine, theirs = hand[i] >> 2, hand[1] >> 2
  if mine > theirs or (mine == theirs and has("marked")) then
    win = math.min(900000000, win * (has("coin") and 3 or 2))
    dbl.card = 1
    sfx("medium")
  elseif mine == theirs then
    dbl.card = 0
    sfx("move")
  else
    win = 0
    dbl.card = -1
    sfx("lose")
  end
  phase = "dbl_show"
  mark("msg"); mark("hint"); mark("held")
end

-- Fire 1 after a win asks first: DOUBLE UP? with TAKE THE WIN picked.
dbl.ask = function()
  dbl.sel, dbl.wait, dbl.up, dbl.ready = 1, 0, 0, false
  phase = "ask"
  sfx("move")
  mark("msg"); mark("hint")
  if result > 0 then mark("pay" .. result) end
end

local function update_table()
  if phase == "deal" or phase == "draw" then
    reveal()
  elseif phase == "hold" then
    if look > 0 then
      -- looking in the chest: left and right pick a shiny
      local n = #run.chest
      if P.left then look = (look + n - 2) % n + 1; mark("msg") end
      if P.right then look = look % n + 1; mark("msg") end
      if P.up or P.fire2 then look = 0; mark("msg"); mark("hint") end
    else
      if P.left then cursor = (cursor + 3) % 5 + 1; sfx("move") end
      if P.right then cursor = cursor % 5 + 1; sfx("move") end
      if P.fire2 then toggle(cursor) end
      if P.down and #run.chest > 0 then
        look = 1; sfx("move"); mark("msg"); mark("hint")
      end
    end
    local k = tonumber(P.key or "")
    if k and k >= 1 and k <= 5 then cursor = k; look = 0; toggle(k) end
    if P.fire or P.key == "0" or P.key == "#" then draw_cards() end
  elseif phase == "result" then
    flash = (flash + 1) % 40
    if result > 0 and (flash == 0 or flash == 20) then
      mark("pay" .. result)
    end
    if (P.up or P.key == "9") and p.sails > 0 and not p.twist.stud then
      -- a spare sail: hold and draw again
      p.sails = p.sails - 1
      result, win = 0, 0
      message = nil
      phase = "hold"
      for h = 1, NHANDS do mark("pay" .. h) end
      mark("msg"); mark("hint")
      sfx("hold")
    elseif P.fire and win > 0 then
      dbl.ask()
    elseif P.fire or P.fire2 or P.key == "0" or P.key == "#" then
      collect()
    end
  elseif phase == "ask" then
    -- a press of fire 1 that began before the question doesn't count.
    -- Fire 1 has to be up for two updates in a row first, so a bounce
    -- as it's let go doesn't count either.
    dbl.wait = dbl.wait + 1
    dbl.up = P.fire_down and 0 or dbl.up + 1
    if P.left or P.right or P.up or P.down then
      dbl.sel = 3 - dbl.sel
      sfx("move"); mark("msg")
    end
    if P.fire2 or P.key == "0" or P.key == "#" then
      collect()
    elseif P.fire and dbl.ready then
      if dbl.sel == 2 then double_up() else collect() end
    end
    if dbl.wait >= 12 and dbl.up >= 2 then dbl.ready = true end
  elseif phase == "dbl" then
    if P.left then cursor = (cursor + 1) % 4 + 2; sfx("move") end
    if P.right then cursor = cursor % 4 + 2; sfx("move") end
    local k = tonumber(P.key or "")
    if k and k >= 2 and k <= 5 then double_pick(k)
    elseif P.fire or P.fire2 then double_pick(cursor) end
  elseif phase == "dbl_show" then
    if P.fire and win > 0 and dbl.round < 3 then
      dbl.ask()
    elseif P.fire or P.fire2 or P.key == "0" or P.key == "#" then
      collect()
    end
  elseif phase == "count" then
    -- the loot counts up (or down) like a machine paying out
    local d = p.loot - shown_loot
    if d ~= 0 then
      local step = math.max(1, math.abs(d) // 8)
      shown_loot = shown_loot + (d > 0 and step or -step)
      if tick % 2 == 0 then note(3, d > 0 and 96 or 60, 6, 1) end
      mark("status")
    else
      timer = timer + 1
      if timer > 10 then after_count() end
    end
  end
end

-- ---- the end of a port ------------------------------------------
local function save_best()
  local s = stage_no(run.isle, run.stage)
  local changed = false
  if s > best.stage then best.stage = s; changed = true end
  if run.best_hand > best.hand then best.hand = run.best_hand; changed = true end
  if changed then
    pcall(file.save, SAVE, "return {stage = " .. best.stage
      .. ", hand = " .. best.hand .. "}")
  end
end


local function hide_sprites()
  for i = 1, 4 do sprite(i) end
  sprite(8)
end

local make_shop

port_won = function(by_cat)
  hide_sprites()
  p.strike = nil
  -- the port pays in pearls
  for i = #earned, 1, -1 do earned[i] = nil end
  local function earn(what, n)
    if n > 0 then
      earned[#earned + 1] = {what, n}
      run.pearls = run.pearls + n
    end
  end
  local base = p.captain == BONEBEARD and 8 or p.captain and 5 or 3
  earn(p.captain and "THE CAPTAIN PAYS" or "THE TAVERN PAYS", base)
  if not by_cat then earn("DEALS TO SPARE", p.deals - p.used) end
  if p.wish_paid then
    earned[#earned + 1] = {"ROGER'S WISH", p.wish_paid}
  end
  if has("map") then earn("TREASURE MAP", 2) end
  for _, e in ipairs(run.chest) do
    if e.id == "clam" then e.n = e.n + 1 end
  end
  p.by_cat = by_cat
  go("won")
  tune(1, {67, 72, 76, 79, 76, 79, 84}, 6, 12)
  tune(2, {48, 55, 60, 64, 60, 64, 67}, 6, 8)
end

port_lost = function()
  local cat = has("cat")
  if cat then
    for i, e in ipairs(run.chest) do
      if e == cat then table.remove(run.chest, i) break end
    end
    refresh_flags()
    sfx("cackle")
    return port_won(true)
  end
  hide_sprites()
  save_best()
  save_run(nil)
  saved = nil
  menu_note("Pieces of Eight: island " .. run.isle)
  go("over")
  tune(1, {67, 66, 65, 64, 63, 62, 61, 60, 0, 48}, 8, 11)
  at(80, 4, 2, 12, 40)
end

local function next_port()
  if run.stage == 1 then
    run.stage = 2
  else
    run.isle, run.stage = run.isle + 1, 1
  end
  if run.isle > LAST_ISLE and not run.endless then
    save_best()
    save_run(nil)
    saved = nil
    menu_note("Pieces of Eight: the ship is won!")
    go("victory")
    tune(1, {72, 72, 76, 79, 0, 76, 79, 84, 0, 84, 88, 91, 96}, 6, 13)
    tune(2, {48, 0, 55, 0, 60, 0, 55, 0, 60, 0, 64, 67, 72}, 6, 9)
    return
  end
  save_best()
  start_port()
end

start_port = function()
  local isle, stage = run.isle, run.stage
  p = {toll = toll_for(isle, stage), deals = isle == 1 and FIRST_DEALS
    or DEALS, used = 0,
    loot = 0, made = {}, streak = 0, last = 0, twist = {}, sails = 0}
  run.port = p
  if stage == 2 then
    if isle % LAST_ISLE == 0 then
      local a = pick_captain({})
      local avoid = {[a.id] = true}
      if a.id == "stud" then avoid.kraken, avoid.grabby = true, true end
      if a.id == "kraken" or a.id == "grabby" then avoid.stud = true end
      local b = pick_captain(avoid)
      p.captain = BONEBEARD
      p.twists = {a.id, b.id}
      p.toll = nice(p.toll * BONEBEARD_TOLL)
    else
      p.captain = pick_captain({})
      p.twists = {p.captain.id}
      p.captain = p.captain.id
    end
    for _, id in ipairs(p.twists) do
      p.twist[id] = true
      run.met[id] = true
    end
    if p.captain == BONEBEARD then p.captain = "bonebeard" end
  end
  if p.twist.mutiny and #run.chest > 0 then p.strike = rnd(#run.chest) end
  if has("spot") then p.toll = nice(p.toll * 4 / 3) end
  if has("pump") then p.deals = p.deals + 1 end
  if p.twist.stud then p.deals = p.deals * 2 end
  if has("sail") then p.sails = 1 end
  p.wish = WISHES[rnd(#WISHES)]
  shown_loot = 0
  save_run("port")
  go("port")
end

-- The captain of this port, as a table (or nil at a tavern).
local function captain()
  if not p.captain then return nil end
  if p.captain == "bonebeard" then return BONEBEARD end
  return CAPTAIN[p.captain]
end

-- ---- the bumboat (the shop) --------------------------------------
local shop_row, shop_col = 1, 1
local selling = 0      -- the chest slot asked about, waiting for fire 2
local shop_msg, shop_msg_col = nil, WHITE

local function price(item)
  if item.kind == "s" then return SHINY[item.id].cost end
  return GOOD[item.id].cost
end
local function sell_price(e)
  local n = SHINY[e.id].cost // 2
  if e.id == "clam" then n = n + 2 * e.n end
  return math.max(1, n)
end

local function in_chest(id)
  for _, e in ipairs(run.chest) do if e.id == id then return true end end
  return false
end

make_shop = function()
  local items = {}
  local taken = {}
  for k = 1, 3 do
    -- commons come up most, rares least
    local want = rnd(10)
    want = want <= 6 and 1 or want <= 9 and 2 or 3
    local pool = {}
    for _, s in ipairs(SHINIES) do
      if not in_chest(s.id) and not taken[s.id] and s.r == want then
        pool[#pool + 1] = s
      end
    end
    if #pool == 0 then
      for _, s in ipairs(SHINIES) do
        if not in_chest(s.id) and not taken[s.id] then pool[#pool + 1] = s end
      end
    end
    if #pool > 0 then
      local s = pool[rnd(#pool)]
      taken[s.id] = true
      items[k] = {kind = "s", id = s.id}
    else
      items[k] = {kind = "x"}
    end
  end
  for k = 4, 5 do
    local g
    repeat
      g = GOODS[rnd(#GOODS)]
    until not (g.id == "chest" and run.chest_max >= 7)
      and not (k == 5 and items[4].id == g.id)
    local item = {kind = "g", id = g.id}
    if g.id == "chalk" then
      item.line = CHALK_LINES[rnd(#CHALK_LINES)]
    end
    items[k] = item
  end
  run.shop = {items = items, haggles = 0}
end

local function haggle_price() return 1 + run.shop.haggles end

local function item_text(item)
  if item.kind == "g" and item.id == "chalk" then
    local name = HAND_NAME[item.line]:lower()
    if item.line == PAIR then name = "the pair line" end
    name = name:sub(1, 1):upper() .. name:sub(2)
    return {name .. " pays " .. CHALK_ADD[item.line] .. " more",
      "for the rest of the voyage."}
  end
  if item.kind == "s" then return SHINY[item.id].text end
  return GOOD[item.id].text
end

-- Goods do their thing at once.
local function use_good(item)
  local d = run.deck
  if item.id == "skull" then
    d[#d + 1] = SKULL
  elseif item.id == "ace" then
    d[#d + 1] = card(14, rnd(4) - 1)
  elseif item.id == "shark" then
    for n = 1, 4 do
      local low = {}
      for i, c in ipairs(d) do
        local r = c >> 2
        if r >= 3 and r <= 6 then low[#low + 1] = i end
      end
      if #low == 0 then break end
      table.remove(d, low[rnd(#low)])
    end
  elseif item.id == "paint" then
    for n = 1, 2 do
      local small = {}
      for i, c in ipairs(d) do
        local r = c >> 2
        if r >= 2 and r <= 9 then small[#small + 1] = i end
      end
      if #small == 0 then break end
      local i = small[rnd(#small)]
      d[i] = card(13, d[i] & 3)
    end
  elseif item.id == "chalk" then
    run.paybonus[item.line] = run.paybonus[item.line] + CHALK_ADD[item.line]
  elseif item.id == "chest" then
    run.chest_max = math.min(7, run.chest_max + 1)
  end
end

local function shop_say(s, col)
  shop_msg, shop_msg_col = s, col or WHITE
  mark("shop_hint")
end

local function shop_mark_all()
  for i = 1, 5 do mark("slot" .. i) end
  mark("shop_head"); mark("desc"); mark("chest"); mark("buttons")
  mark("shop_hint")
end

local function buy(k)
  local item = run.shop.items[k]
  if item.kind == "x" then return end
  local cost = price(item)
  if run.pearls < cost then
    sfx("buzz")
    return shop_say("NOT ENOUGH PEARLS", LIGHT_RED)
  end
  if item.kind == "s" and #run.chest >= run.chest_max then
    sfx("buzz")
    return shop_say("THE CHEST IS FULL. SELL SOMETHING FIRST", LIGHT_RED)
  end
  run.pearls = run.pearls - cost
  if item.kind == "s" then
    run.chest[#run.chest + 1] = {id = item.id, n = 0}
  else
    use_good(item)
  end
  run.shop.items[k] = {kind = "x"}
  refresh_flags()
  save_run("shop")
  sfx("buy")
  shop_say("SOLD! ROGER GRINS EVEN WIDER", LIGHT_GREEN)
  shop_mark_all()
end

local function sell(i)
  local e = run.chest[i]
  local n = sell_price(e)
  table.remove(run.chest, i)
  run.pearls = run.pearls + n
  refresh_flags()
  save_run("shop")
  sfx("buy")
  shop_say("SOLD FOR " .. n .. " PEARLS", LIGHT_GREEN)
  if shop_col > #run.chest then shop_col = math.max(1, #run.chest) end
  if #run.chest == 0 then shop_row = 3; shop_col = 1 end
  shop_mark_all()
end

local function shop_cols(row)
  if row == 1 then return 5 end
  if row == 2 then return #run.chest end
  return 2
end

local function update_shop()
  local row, col = shop_row, shop_col
  if P.up then
    row = row - 1
    if row == 2 and #run.chest == 0 then row = 1 end
  end
  if P.down then
    row = row + 1
    if row == 2 and #run.chest == 0 then row = 3 end
  end
  row = math.max(1, math.min(3, row))
  local n = shop_cols(row)
  if P.left then col = col - 1 end
  if P.right then col = col + 1 end
  if col < 1 then col = n elseif col > n then col = 1 end
  col = math.max(1, math.min(n, col))
  if P.fire or P.key == "#" then
    -- fire 1 goes to SET SAIL, and from there sails
    if row == 3 and col == 2 then
      return "sail"
    end
    row, col = 3, 2
  end
  if row ~= shop_row or col ~= shop_col then
    shop_row, shop_col = row, col
    selling = 0
    shop_msg = nil
    sfx("move")
    mark("desc"); mark("shop_hint")
  end
  local k = tonumber(P.key or "")
  if k and k >= 1 and k <= 5 then
    shop_row, shop_col = 1, k
    mark("desc")
    buy(k)
  elseif P.fire2 then
    -- fire 2 buys, sells, haggles or sails, whatever is in the corners
    if row == 1 then
      buy(col)
    elseif row == 2 then
      if selling == col then
        selling = 0
        sell(col)
      else
        selling = col
        shop_say("FIRE 2 AGAIN TO SELL IT FOR "
          .. sell_price(run.chest[col]), YELLOW)
      end
    elseif col == 1 then
      local cost = haggle_price()
      if run.pearls < cost then
        sfx("buzz")
        shop_say("NOT ENOUGH PEARLS", LIGHT_RED)
      else
        run.pearls = run.pearls - cost
        local h = run.shop.haggles + 1
        make_shop()
        run.shop.haggles = h
        save_run("shop")
        sfx("haggle")
        shop_say("THE BOATMAN DIGS OUT SOME MORE", WHITE)
        shop_mark_all()
      end
    else
      return "sail"
    end
  end
end

-- ---- drawing the table -------------------------------------------
local draw_icon
do
local function card_shape(x, y, col)
  rectfill(x + 1, y, CW - 2, CH, col)
  rectfill(x, y + 1, CW, CH - 2, col)
end

local function draw_back(x, y)
  card_shape(x, y, DARK_RED)
  blit(BACK_PIC, x + 4, y + 8, false, false, LIGHT_RED)
end

local function suit_ink(c)
  if c >> 2 > 14 then return rules.nowild and GRAY or GREEN end
  if is_wild(c, rules) then return MAGENTA end
  local s = c & 3
  return (s == 1 or s == 2) and RED or BLACK
end

local function draw_face(x, y, c)
  card_shape(x, y, WHITE)
  local r, s = c >> 2, c & 3
  local ink = suit_ink(c)
  if r == 16 then
    print("W", x + 4, y + 4, ink, 2)
    blit(SKULL_PIC, x + 12, y + 30, false, false, ink)
    return
  end
  print(RANKS[r], x + 4, y + 4, ink, 2)
  blit(SMALL_SUIT[s], x + 4, y + 22, false, false, ink)
  blit(BIG_SUIT[s], x + 12, y + 32, false, false, ink)
end

local function draw_card(i)
  if face[i] then draw_face(CX[i], CY, hand[i])
  else draw_back(CX[i], CY) end
end

local function draw_pay(h)
  local col, row = (h - 1) // 6, (h - 1) % 6
  local x, y = 8 + col * 104, 17 + row * 8
  local hi = (phase == "result" and flash < 20
    or phase == "ask" and dbl.round == 0) and result == h and win > 0
  rectfill(x - 2, y - 1, 100, 8, hi and YELLOW or BG)
  local ink = YELLOW
  if h == p.wish and not p.wish_done then ink = LIGHT_GREEN end
  local wild_line = h == FIVE or h == WROYAL
  if wild_line and (not run.wild or p.twist.witch) then ink = GRAY end
  if p.twist.jaded and p.made[h] then ink = GRAY end
  local name = SHORT_NAME[h]
  if h == PAIR then
    name = rules.minpair <= 2 and "ANY PAIR" or "JACKS+"
  end
  print(name, x, y, hi and DARK_BLUE or ink)
  rjust(fmt(pay_line(h)), x + 96, y, hi and DARK_BLUE or WHITE)
end

local function draw_status()
  rectfill(0, 0, 256, 16, BLACK)
  local cap = captain()
  local left = run.isle .. " " .. (cap and cap.name or isle_name(run.isle))
  print(left, 8, 0, cap and LIGHT_RED or WHITE)
  rjust("PEARLS " .. run.pearls, 248, 0, DARK_YELLOW)
  print("LOOT " .. fmt(shown_loot), 8, 8, YELLOW)
  -- the bar: how much of the toll is paid
  local w = math.min(64, math.floor(shown_loot / math.max(1, p.toll) * 64))
  rectfill(72, 9, 64, 5, DARK_BLUE)
  if w > 0 then rectfill(72, 9, w, 5, LIGHT_GREEN) end
  print("TOLL " .. fmt(p.toll), 140, 8, WHITE)
  rjust("DEALS " .. (p.deals - p.used), 248, 8, CYAN)
end

local function draw_held()
  rectfill(0, 128, 256, 8, BG)
  if phase == "dbl" or phase == "dbl_show" then
    rectfill(CX[1] + 4, 128, 32, 8, LIGHT_RED)
    print("HOUSE", CX[1] + 5, 128, BLACK)
    if phase == "dbl_show" then
      rectfill(CX[dbl.pick] + 4, 128, 32, 8, YELLOW)
      print("YOURS", CX[dbl.pick] + 5, 128, DARK_BLUE)
    end
    return
  end
  for i = 1, 5 do
    if held[i] then
      rectfill(CX[i] + 4, 128, 32, 8, YELLOW)
      print("HELD", CX[i] + 8, 128, DARK_BLUE)
    end
  end
end

local card_words
do
local SUIT_NAME = {[0] = "SPADES", "HEARTS", "DIAMONDS", "CLUBS"}
local RANK_NAME = {[11] = "JACK", [12] = "QUEEN", [13] = "KING",
  [14] = "ACE", [16] = "SKULL"}

card_words = function(c)
  local r = c >> 2
  if r == 16 then return "A SKULL" end
  return "THE " .. (RANK_NAME[r] or tostring(r)) .. " OF " .. SUIT_NAME[c & 3]
end
end

local function draw_msg()
  rectfill(0, 136, 256, 24, BG)
  if phase == "hold" and look > 0 then
    local e = run.chest[look]
    local s = SHINY[e.id]
    local name = s.name
    if look == p.strike then name = name .. " (ON STRIKE)" end
    -- (lowercase hangs a row lower: the last line ends above the hint)
    center(name, 136, s.col == GRAY and WHITE or s.col)
    for i = 1, math.min(2, #s.text) do center(s.text[i], 136 + i * 8, WHITE) end
    return
  end
  if phase == "hold" and message then
    center(message, 145, message_col)
    return
  end
  if phase == "hold" and has("spyglass") and #deck > 0 then
    center("THE SPYGLASS SEES " .. card_words(deck[#deck]), 145, DARK_YELLOW)
    return
  end
  if phase == "ask" then
    center("YOU HAVE " .. fmt(win) .. ". "
      .. (dbl.round > 0 and "DOUBLE AGAIN?" or "DOUBLE UP?"), 136, YELLOW)
    -- the picked button is yellow, like a HELD tag
    for i = 1, 2 do
      local x, b = i == 1 and 32 or 136, i == 1 and "TAKE THE WIN" or "DOUBLE UP"
      local on = dbl.sel == i
      rectfill(x, 145, 88, 14, on and YELLOW or BLACK)
      print(b, x + 44 - #b * 3, 148, on and DARK_BLUE or WHITE)
    end
    return
  end
  if phase == "dbl" then
    center("DOUBLE UP " .. fmt(win), 137, YELLOW, 2)
    center("PICK A CARD HIGHER THAN THE HOUSE", 153, WHITE)
    return
  end
  if phase == "dbl_show" then
    if dbl.card > 0 then center("YOU WIN " .. fmt(win), 137, YELLOW, 2)
    elseif dbl.card == 0 then center("A TIE", 137, WHITE, 2)
    else center("ALL GONE", 137, LIGHT_RED, 2) end
    if dbl.card == 0 then center("YOU KEEP " .. fmt(win), 153, WHITE) end
    return
  end
  if phase == "result" or phase == "count" then
    if result > 0 then
      center(HAND_NAME[result], 137, win > 0 and YELLOW or GRAY, 2)
      if message then
        center(message, 153, message_col)
      else
        local s = fmt(pay_now) .. " PAYS x " .. fmt(coins_now)
          .. (coins_now == 1 and " COIN = " or " COINS = ") .. fmt(win)
        center(s, 153, WHITE)
      end
      return
    end
    center("NO WIN", 137, GRAY, 2)
  end
  if message then center(message, 153, message_col) end
end

local function draw_hint()
  rectfill(0, 160, 256, 8, BG)
  local s = ""
  if phase == "hold" then
    s = look > 0 and "STICK UP GOES BACK TO THE CARDS"
      or "FIRE 1 DRAWS   FIRE 2 HOLDS"
  elseif phase == "result" then
    if p.sails > 0 and not p.twist.stud then
      s = win > 0 and "UP REDRAWS  FIRE 2 TAKES  FIRE 1 DOUBLE?"
        or "UP REDRAWS   FIRE 1 GOES ON"
    else
      s = win > 0 and "FIRE 2 TAKES IT   FIRE 1 DOUBLE UP?"
        or "FIRE 1 GOES ON"
    end
  elseif phase == "ask" then
    s = "STICK MOVES  FIRE 1 PICKS  FIRE 2 TAKES"
  elseif phase == "dbl" then
    s = "PICK WITH THE STICK AND FIRE"
  elseif phase == "dbl_show" then
    s = (win > 0 and dbl.round < 3) and "FIRE 2 TAKES IT   FIRE 1 DOUBLE AGAIN?"
      or "FIRE 1 GOES ON"
  elseif phase == "deal" and p.used == 1 and p.captain then
    s = CAPTAIN[p.twists[1]].short
  end
  center(s, 160, CYAN)
end

draw_icon = function(e, x, y, dim)
  local s = SHINY[e.id]
  blit(icon(s.icon), x, y, s.flip, false, dim and GRAY or s.col)
end

local function draw_chest()
  rectfill(0, 168, 256, 24, BG)
  for i, e in ipairs(run.chest) do
    draw_icon(e, 8 + (i - 1) * 24, 170, i == p.strike)
  end
  if #run.chest > 0 then
    rjust("DOWN: LOOK", 248, 178, GRAY)
  end
end

DRAW.table = function(all)
  if all then
    cls(BG)
    for i = 1, 5 do mark("card" .. i) end
    for h = 1, NHANDS do mark("pay" .. h) end
    mark("status"); mark("held"); mark("msg"); mark("hint"); mark("chest")
  end
  if take("status") then draw_status() end
  for h = 1, NHANDS do
    if take("pay" .. h) then draw_pay(h) end
  end
  for i = 1, 5 do
    if take("card" .. i) then draw_card(i) end
  end
  if take("held") then draw_held() end
  if take("msg") then draw_msg() end
  if take("hint") then draw_hint() end
  if take("chest") then draw_chest() end
end
end

-- ---- the other screens --------------------------------------------
local function blink_line(s, y, col)
  rectfill(0, y, 256, 8, BG)
  if (scene_t // 30) % 2 == 0 then center(s, y, col or WHITE) end
end

DRAW.port = function(all)
  if all then
    cls(BG)
    center("ISLAND " .. run.isle .. (run.isle <= LAST_ISLE
      and (" OF " .. LAST_ISLE) or ""), 8, GRAY)
    center(isle_name(run.isle), 20, YELLOW, 2)
    local cap = captain()
    if cap == BONEBEARD then
      center("DREAD CAPTAIN", 44, LIGHT_RED, 2)
      center("BONEBEARD", 60, LIGHT_RED, 2)
      center("TWO RULES AT ONCE", 82, WHITE)
      center(CAPTAIN[p.twists[1]].short, 94, WHITE)
      center(CAPTAIN[p.twists[2]].short, 104, WHITE)
    elseif cap then
      center(cap.name, 48, LIGHT_RED, 2)
      center(cap.text[1], 76, WHITE)
      center(cap.text[2], 86, WHITE)
    else
      center("THE TAVERN", 48, WHITE, 2)
      center("A quiet night. Nothing odd here.", 76, GRAY)
    end
    center("TOLL " .. fmt(p.toll), 118, YELLOW, 2)
    center("IN " .. p.deals .. " DEALS", 136, WHITE)
    center("ROGER WANTS " .. (p.wish == TWO and "" or "A ")
      .. HAND_NAME[p.wish], 152, LIGHT_GREEN)
    center("AND PAYS " .. WISH_PAY[p.wish] .. " PEARLS FOR IT", 162, GRAY)
  end
  if scene_t % 30 == 0 then blink_line("PRESS FIRE", 180) end
end

DRAW.won = function(all)
  if all then
    cls(BG)
    center(p.by_cat and "THE CAT PAID!" or "TOLL PAID!", 16, YELLOW, 2)
    center("LOOT " .. fmt(p.loot) .. " OF " .. fmt(p.toll), 40, WHITE)
    local y = 64
    local total = 0
    for _, l in ipairs(earned) do
      print(l[1], 48, y, WHITE)
      rjust(tostring(l[2]), 208, y, DARK_YELLOW)
      total = total + l[2]
      y = y + 10
    end
    rectfill(48, y, 160, 1, GRAY)
    print("PEARLS", 48, y + 4, WHITE)
    rjust("+" .. total, 208, y + 4, YELLOW)
    if p.by_cat then
      center("The ship's cat has wandered off.", y + 22, GRAY)
    end
    local nxt = run.stage == 1 and "the captain of " .. isle_name(run.isle)
      or isle_name(run.isle + 1)
    if run.stage == 1 or run.isle < LAST_ISLE or run.endless then
      center("Next stop, " .. nxt .. ".", 150, WHITE)
    end
  end
  if scene_t % 30 == 0 then blink_line("PRESS FIRE FOR THE BUMBOAT", 176) end
end

do
local function draw_slot(k)
  local x, y = CX[k], 30
  local item = run.shop.items[k]
  rectfill(x, y, 40, 44, BG)
  if item.kind == "x" then
    rect(x, y, 40, 44, DARK_BLUE)
    print("GONE", x + 8, y + 18, GRAY)
    return
  end
  rectfill(x, y, 40, 44, BLACK)
  local cost = price(item)
  local thing = item.kind == "s" and SHINY[item.id] or GOOD[item.id]
  blit(icon(thing.icon), x + 12, y + 8, thing.flip, false, thing.col)
  local s = tostring(cost)
  print(s, x + 20 - #s * 3, y + 30, run.pearls >= cost and YELLOW or GRAY)
end

local function draw_desc()
  rectfill(0, 77, 256, 54, BG)
  local name, text, col, extra
  if shop_row == 1 then
    local item = run.shop.items[shop_col]
    if item.kind == "x" then
      name, text, col = "SOLD OUT", {"Roger already bought that."}, GRAY
    else
      local thing = item.kind == "s" and SHINY[item.id] or GOOD[item.id]
      name, text, col = thing.name, item_text(item), thing.col
      extra = item.kind == "s" and "A SHINY FOR THE CHEST" or "GOODS, USED AT ONCE"
    end
  elseif shop_row == 2 then
    local e = run.chest[shop_col]
    local s = SHINY[e.id]
    name, text, col = s.name, s.text, s.col
    extra = "IN THE CHEST. SELLS FOR " .. sell_price(e)
  elseif shop_col == 1 then
    name, col = "HAGGLE", WHITE
    text = {"The boatman digs out new things",
      "for " .. haggle_price() .. (haggle_price() == 1 and " pearl." or " pearls.")}
  else
    name, col = "SET SAIL", WHITE
    if run.fresh or run.stage == 2 then
      text = {"On to " .. isle_name(run.fresh and 1 or run.isle + 1) .. "."}
    else
      text = {"On to meet the captain", "of " .. isle_name(run.isle) .. "."}
    end
  end
  if col == GRAY or col == DARK_BLUE then col = WHITE end
  center(name, 78, col, 2)
  if extra then center(extra, 95, GRAY) end
  for i, l in ipairs(text) do center(l, 95 + i * 9, WHITE) end
end

local function draw_shop_chest()
  rectfill(0, 131, 256, 30, BG)
  print("ROGER'S CHEST  " .. #run.chest .. " OF " .. run.chest_max, 16, 131, GRAY)
  for i = 1, run.chest_max do
    local x = 16 + (i - 1) * 24
    local e = run.chest[i]
    if e then draw_icon(e, x, 141)
    else rect(x, 141, 16, 16, GRAY) end
  end
end

local function draw_buttons()
  rectfill(0, 161, 256, 17, BG)
  rectfill(16, 162, 80, 14, BLACK)
  print("HAGGLE " .. haggle_price(), 56 - (#("HAGGLE " .. haggle_price())) * 3,
    165, WHITE)
  rectfill(160, 162, 80, 14, BLACK)
  print("SET SAIL", 176, 165, YELLOW)
end

DRAW.shop = function(all)
  if all then
    cls(BG)
    shop_mark_all()
  end
  if take("shop_head") then
    rectfill(0, 0, 256, 28, BG)
    print("THE BUMBOAT", 8, 1, YELLOW)
    rjust("PEARLS " .. run.pearls, 248, 1, DARK_YELLOW)
    center(run.fresh and "Before you sail, a boat rows up."
      or "A leaky rowboat full of treasure.", 10, GRAY)
    print("SHINIES", 12, 19, CYAN)
    print("GOODS", 156, 19, CYAN)
  end
  for k = 1, 5 do
    if take("slot" .. k) then draw_slot(k) end
  end
  if take("desc") then draw_desc() end
  if take("chest") then draw_shop_chest() end
  if take("buttons") then draw_buttons() end
  if take("shop_hint") then
    rectfill(0, 180, 256, 10, BG)
    if shop_msg then center(shop_msg, 181, shop_msg_col)
    else center("FIRE 1 SETS SAIL   FIRE 2 BUYS OR SELLS", 181, CYAN) end
  end
end
end

DRAW.over = function(all)
  if all then
    cls(BG)
    center("YOU WALKED", 20, LIGHT_RED, 2)
    center("THE PLANK", 38, LIGHT_RED, 2)
    local cap = captain()
    local where = cap and cap.name or "THE TAVERN"
    center("ISLAND " .. run.isle .. ", " .. where, 64, WHITE)
    center("LOOT " .. fmt(p.loot) .. " OF " .. fmt(p.toll), 76, WHITE)
    if run.best_hand > 0 then
      center("BIGGEST HAND " .. fmt(run.best_hand) .. ", "
        .. HAND_NAME[run.best_name], 92, GRAY)
    end
    -- the sea
    rectfill(0, 160, 256, 32, BLUE)
    for x = 0, 248, 16 do
      rectfill(x, 160, 8, 2, CYAN)
      rectfill(x + 8, 172, 6, 1, CYAN)
    end
  end
  if scene_t % 30 == 0 then blink_line("PRESS FIRE", 140) end
end

DRAW.victory = function(all)
  if all then
    cls(BG)
    center("THE SHIP", 30, YELLOW, 2)
    center("IS YOURS!", 48, YELLOW, 2)
    center("You paid every toll from here to", 80, WHITE)
    center("Skull Rock, and Roger is home.", 92, WHITE)
    if run.best_hand > 0 then
      center("BIGGEST HAND " .. fmt(run.best_hand), 116, GRAY)
    end
    center("FIRE 1 SAILS ON INTO UNCHARTED", 160, CYAN)
    center("WATERS.  FIRE 2 RETIRES.", 170, CYAN)
  end
end

-- the title's menu
local menu = {sel = 1}
local function menu_items()
  local t = {}
  if saved then t[#t + 1] = "go on" end
  t[#t + 1] = "new"
  t[#t + 1] = "help"
  return t
end
local MENU_TEXT = {new = "NEW VOYAGE", help = "HOW TO PLAY"}

-- a little card for the title
local function mini_card(x, y, c)
  rectfill(x + 1, y, 22, 32, WHITE)
  rectfill(x, y + 1, 24, 30, WHITE)
  local r, su = c >> 2, c & 3
  if r == 16 then
    blit(SKULL_PIC, x + 4, y + 9, false, false, GREEN)
    return
  end
  local ink = (su == 1 or su == 2) and RED or BLACK
  print(RANKS[r], x + 3, y + 3, ink)
  blit(BIG_SUIT[su], x + 4, y + 13, false, false, ink)
end

DRAW.title = function(all)
  if all then
    cls(BG)
    center("PIECES", 10, YELLOW, 3)
    center("OF EIGHT", 36, YELLOW, 3)
    center("VIDEO POKER ON THE HIGH SEAS", 66, WHITE)
    for i = 0, 4 do
      -- (on 8-pixel columns, so the ink never shares a byte with the sea)
      mini_card(48 + i * 32, 80, i < 4 and card(8, i) or SKULL)
    end
    if best.stage > 0 then
      local isle = (best.stage + 1) // 2
      center(best.stage > LAST_ISLE * 2 and "BEST VOYAGE WON THE SHIP"
        or "BEST VOYAGE REACHED ISLAND " .. isle, 166, GRAY)
      if best.hand > 0 then
        center("BIGGEST HAND " .. fmt(best.hand), 176, GRAY)
      end
    end
    mark("menu")
  end
  if take("menu") then
    rectfill(0, 120, 256, 40, BG)
    for i, item in ipairs(menu_items()) do
      local text = MENU_TEXT[item]
        or "CONTINUE ON ISLAND " .. saved.isle
      local y = 118 + i * 11
      if i == menu.sel then center("> " .. text .. " <", y, YELLOW)
      else center(text, y, WHITE) end
    end
  end
end

-- how to play, a page at a time
local HELP = {
  {"HOW TO PLAY",
    "This is video poker. You get five",
    "cards. Hold the ones you want and",
    "draw new ones for the rest.",
    "",
    "A pair of jacks or better pays.",
    "Better hands pay more. The table",
    "at the top shows what each pays.",
    "",
    "Each port has a toll. Win that much",
    "loot before your deals run out, or",
    "you walk the plank."},
  {"THE VOYAGE",
    "There are eight islands with two",
    "ports each. At the second port, a",
    "captain plays by a strange rule.",
    "",
    "Each port pays you pearls. Spend",
    "them at the bumboat on shinies.",
    "Roger the skull keeps them in his",
    "sea chest. They bend the rules.",
    "",
    "Roger wants one hand at each port.",
    "Make it and he pays you pearls."},
  {"CONTROLS",
    "Fire 1 draws. Fire 2 holds the card",
    "in the yellow corners. Keys 1 to 5",
    "hold cards too. Stick down looks in",
    "the chest.",
    "",
    "After a win, fire 2 takes it. Fire 1",
    "asks if you want to double up. Pick",
    "DOUBLE UP with the stick, then fire 1.",
    "",
    "Pad B, Enter and X are fire 1.",
    "Pad A, Space and Z are fire 2."},
}
local help_page = 1

DRAW.help = function(all)
  if all then
    cls(BG)
    local page = HELP[help_page]
    center(page[1], 8, YELLOW, 2)
    for i = 2, #page do center(page[i], 20 + i * 11, WHITE) end
    center(help_page .. " OF " .. #HELP, 170, GRAY)
    center("FIRE 1 TURNS THE PAGE", 180, CYAN)
  end
end

-- ---- sprites ----------------------------------------------------
local update_sprites, no_frame
do
local curx, cury, curw, curh = CX[1], CY, CW, CH
local roger_y = 0
local function roger(x, y, happy)
  local bob = (tick // 20) % 2
  local laugh = happy and (tick // 6) % 2 == 0   -- the jaw chatters
  sprite(5, x, y + bob, laugh and SH.ROGER_K2 or SH.ROGER_K, BLACK)
  sprite(6, x, y + bob, SH.ROGER_R, RED)
  sprite(7, x, y + bob, laugh and SH.ROGER_W2 or SH.ROGER_W, WHITE)
end

-- the yellow corners glide to a box, or jump there when it's on
-- another row and jump is set (gliding past Roger or the tentacle
-- would put five sprites on a line, and the TMS9918 shows only four)
local function frame(x, y, w, h, jump)
  local function glide(a, b)
    local d = b - a
    if math.abs(d) < 2 then return b end
    return a + d // 2
  end
  if jump and cury ~= y then curx, cury, curw, curh = x, y, w, h end
  curx, cury = glide(curx, x), glide(cury, y)
  curw, curh = glide(curw, w), glide(curh, h)
  sprite(1, curx - 3, cury - 3, SH.TL, YELLOW)
  sprite(2, curx + curw + 3 - 16, cury - 3, SH.TR, YELLOW)
  sprite(3, curx - 3, cury + curh + 3 - 16, SH.BL, YELLOW)
  sprite(4, curx + curw + 3 - 16, cury + curh + 3 - 16, SH.BR, YELLOW)
end
no_frame = function()
  for n = 1, 4 do sprite(n) end
end

update_sprites = function()
  if scene == "table" then
    if phase == "hold" and look > 0 then
      frame(8 + (look - 1) * 24 - 2, 168, 20, 20, true)
    elseif phase == "hold" or phase == "dbl" then
      frame(CX[cursor], CY, CW, CH, true)
    else
      no_frame()
    end
    if grabbed > 0 and phase == "hold" then
      local wave = (tick // 10) % 2
      sprite(8, CX[grabbed] + 4 + wave, CY + 24, SH.TENTACLE, MAGENTA)
    else
      sprite(8)
    end
    -- Roger leans in to the question, and grins at DOUBLE UP
    roger(214, phase == "ask" and 22 or 18,
      (phase == "result" or phase == "dbl_show") and win > 0
        or phase == "ask" and dbl.sel == 2)
  elseif scene == "shop" then
    if shop_row == 1 then frame(CX[shop_col], 30, 40, 44, true)
    elseif shop_row == 2 then
      frame(16 + (shop_col - 1) * 24 - 2, 139, 20, 20, true)
    else frame(shop_col == 1 and 16 or 160, 162, 80, 14, true) end
    roger(224, 96, false)
  elseif scene == "over" then
    -- Roger goes over the side
    roger_y = math.min(150, 20 + scene_t * scene_t // 40)
    roger(112, roger_y, false)
  elseif scene == "title" then
    roger(208, 82, true)
  elseif scene == "help" then
    roger(222, 160, false)
  elseif scene == "won" then
    roger(214, 4, true)
  else
    roger(214, 100, scene == "victory")
  end
end
end

-- ---- the scenes ----------------------------------------------------
local function fire() return P.fire or P.fire2 or P.key == "0" or P.key == "#" end

local function enter_shop()
  make_shop()
  shop_row, shop_col, selling, shop_msg = 1, 1, 0, nil
  save_run("shop")
  go("shop")
end

-- back to a saved voyage
local function resume(t)
  run, saved = t, nil
  p = run.port
  srand((t.seed_hi << 16) | t.seed_lo)
  refresh_flags()
  shown_loot = p and p.loot or 0
  if t.where == "shop" then
    shop_row, shop_col, selling, shop_msg = 1, 1, 0, nil
    go("shop")
  elseif t.where == "table" then
    go("table")
    cursor = 1
    after_count()     -- the next deal, or the end of the port
  else
    go("port")
  end
end
M.resume = resume

-- (a sea shanty everybody knows)
local function title_tune()
  local A, B = {}, {}
  local tunes = {
    {69, 0, 69, 69, 69, 0, 69, 69, 69, 0, 62, 0, 65, 0, 69, 0},
    {67, 0, 67, 67, 67, 0, 67, 67, 67, 0, 60, 0, 64, 0, 67, 0},
    {69, 0, 69, 69, 69, 0, 69, 69, 69, 0, 71, 0, 73, 0, 74, 0},
    {72, 0, 69, 0, 67, 0, 64, 0, 62, 0, 0, 0, 62, 0, 0, 0}}
  local bass = {50, 57, 48, 55, 50, 57, 45, 50}
  for _, line in ipairs(tunes) do
    for _, n in ipairs(line) do A[#A + 1] = n end
  end
  for _, n in ipairs(bass) do
    B[#B + 1] = n
    for i = 1, 7 do B[#B + 1] = 0 end
  end
  tune(1, A, 7, 10)
  tune(2, B, 7, 7)
end

local function to_title()
  saved = load_run()
  menu.sel = 1
  go("title")
  title_tune()
end
M.to_title = to_title

local function hush()
  for i = #queue, 1, -1 do queue[i] = nil end
  mute()
end

local function update_scene()
  if scene == "title" then
    local items = menu_items()
    local sel = menu.sel
    if P.up then sel = (sel + #items - 2) % #items + 1 end
    if P.down then sel = sel % #items + 1 end
    if sel ~= menu.sel then menu.sel = sel; mark("menu"); sfx("move") end
    if fire() then
      local item = items[menu.sel]
      hush()
      sfx("cackle")
      if item == "go on" then resume(saved)
      elseif item == "new" then new_run(); enter_shop()
      else help_page = 1; go("help") end
    end
  elseif scene == "help" then
    if fire() then
      sfx("move")
      if help_page < #HELP and not P.fire2 then
        help_page = help_page + 1
        shown_scene = nil   -- (draws the new page)
      else
        go("title")
        menu.sel = 1
      end
    end
  elseif scene == "port" then
    if fire() and scene_t > 10 then
      go("table")
      cursor = 1
      deal()
    end
  elseif scene == "table" then
    update_table()
  elseif scene == "won" then
    if fire() and scene_t > 20 then no_frame(); enter_shop() end
  elseif scene == "shop" then
    if update_shop() == "sail" then
      no_frame()
      run.shop = nil
      sfx("sail")
      if run.fresh then run.fresh = nil; start_port() else next_port() end
    end
  elseif scene == "over" then
    if fire() and scene_t > 60 then to_title() end
  elseif scene == "victory" then
    if scene_t > 30 then
      if P.fire then run.endless = true; start_port()
      elseif P.fire2 then to_title() end
    end
  end
end

-- what the test script looks at
local view = {}
M.peek = function()
  view.scene, view.phase, view.hand, view.held = scene, phase, hand, held
  view.port, view.run, view.cursor, view.t = p, run, cursor, scene_t
  view.grabbed, view.hidden, view.result, view.win = grabbed, hidden, result, win
  view.shop_row, view.shop_col, view.look = shop_row, shop_col, look
  view.ask, view.ready = phase == "ask" and dbl.sel or 0, dbl.ready
  view.round = dbl.round
  return view
end


-- ---- the script's functions ---------------------------------------
function init()
  srand(math.random(1, 0x7FFFFFF))
  make_shapes()
  for name in pairs(ICON) do icon(name) end   -- (unpacked now, not mid-game)
  local ok, s = pcall(file.load, SAVE)
  if ok and s then
    local f = load(s, "save", "t", {})
    local ok2, t = pcall(f or error)
    if ok2 and type(t) == "table" then
      best.stage = math.tointeger(t.stage) or 0
      best.hand = math.tointeger(t.hand) or 0
    end
  end
  to_title()
end

function update()
  tick = tick + 1
  scene_t = scene_t + 1
  play_queue()
  input()
  update_scene()
  update_sprites()
end

function draw(cleared)
  local all = cleared or shown_scene ~= scene
  shown_scene = scene
  DRAW[scene](all)
end

return M
