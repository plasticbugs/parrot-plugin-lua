-- poker.lua: Pieces of Eight, video poker
-- with a parrot.
--
-- Stage 1: the machine. Five card draw,
-- Jacks or Better, credits and a bet.
--
-- The stick picks a card, fire holds it
-- and the other fire button deals and
-- draws. Keys 1 to 5 hold cards too.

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
-- A parrot card (wild) is rank 16.
local PARROT = 64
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
M.card, M.new_deck, M.PARROT = card, new_deck, PARROT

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
  nowild = false,    -- nothing is wild, not even parrots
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
        -- a parrot when nothing is wild: it matches nothing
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
local PARROT_PIC = pic{
  "......#####.....",
  "....#########...",
  "...###########..",
  "..####..#######.",
  "..###.##.######.",
  "..####..#######.",
  ".###############",
  "#####.##########",
  "####...#########",
  "###.....########",
  "##......########",
  ".#.....#########",
  ".......########.",
  "......########..",
  ".....#######....",
  "....######......"}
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
local SH_TL, SH_TR, SH_BL, SH_BR = 1, 2, 3, 4
local SH_POLLY_G, SH_POLLY_R, SH_POLLY_Y = 5, 6, 7
local SH_POLLY_G2, SH_POLLY_Y2 = 8, 9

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

-- Polly in three layers: green, red and yellow.
local POLLY = {
  "......rrr.......",
  "....rrrrrrr.....",
  "...rrrrrrrrr....",
  "..rrr..rrrrrr...",
  ".yyrrrrrrrrrrg..",
  "yyyyrrrrrrrgggg.",
  "yyy.yrrrrgggggg.",
  "yy...rrggggggggg",
  ".y....gggggggggg",
  "......ggggggggg.",
  ".......gggggggg.",
  ".......ggggggg..",
  "........gggggg..",
  "........yy.yy...",
  ".........gggg...",
  "..........gggg.."}
local POLLY_FLAP = {   -- the green layer with a wing up
  "................",
  "..............g.",
  ".............gg.",
  "............ggg.",
  "...........gggg.",
  "..........ggggg.",
  ".........gggggg.",
  ".......ggggggggg",
  "......gggggggggg",
  "......ggggggggg.",
  ".......gggggggg.",
  ".......ggggggg..",
  "........gggggg..",
  "................",
  ".........gggg...",
  "..........gggg.."}
local POLLY_OPEN = {   -- the yellow layer with the beak open
  "................",
  "................",
  "................",
  "................",
  ".yy.............",
  "yyy.............",
  "y...............",
  "................",
  "yy..............",
  ".yy.............",
  "................",
  "................",
  "................",
  "........yy.yy...",
  "................",
  "................"}

local function layer(rows, ch)
  local t = {}
  for i, r in ipairs(rows) do
    t[i] = r:gsub("[^" .. ch .. "]", "."):gsub(ch, "#")
  end
  return t
end

local function make_shapes()
  shape(SH_TL, corner(false, false))
  shape(SH_TR, corner(true, false))
  shape(SH_BL, corner(false, true))
  shape(SH_BR, corner(true, true))
  shape(SH_POLLY_G, layer(POLLY, "g"))
  shape(SH_POLLY_R, layer(POLLY, "r"))
  shape(SH_POLLY_Y, layer(POLLY, "y"))
  shape(SH_POLLY_G2, layer(POLLY_FLAP, "g"))
  shape(SH_POLLY_Y2, layer(POLLY_OPEN, "y"))
  zoom(true)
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
local KEYS = {left = "left", right = "right", up = "up", down = "down",
  space = "fire", z = "fire", ["return"] = "fire2", x = "fire2"}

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

-- ---- what's on the screen ---------------------------------------
-- Draw only what changed: each part of the screen has a name, and
-- mark() asks for it to be drawn again.
local dirty = {}
local function mark(name) dirty[name] = true end
local scene = "table"
local shown_scene

-- ---- the machine ------------------------------------------------
local credits, bet = 100, 1
local deck, hand, held = {}, {}, {}
local face = {}       -- face[i]: the card shows its face
local phase = "ready" -- ready, deal, hold, draw, result
local cursor = 1
local timer = 0
local result, win = 0, 0
local flash = 0

local function pays(h) return BASE_PAY[h] end

local function deal()
  if credits < bet then credits = 100 end
  credits = credits - bet
  deck = new_deck()
  shuffle(deck)
  for i = 1, 5 do
    hand[i] = table.remove(deck)
    held[i] = false
    face[i] = false
    mark("card" .. i)
  end
  mark("held")
  mark("status")
  result, win = 0, 0
  mark("result")
  phase, timer = "deal", 0
end

local function draw_cards()
  for i = 1, 5 do
    if not held[i] then
      hand[i] = table.remove(deck)
      face[i] = false
      mark("card" .. i)
    end
  end
  phase, timer = "draw", 0
end

local function finish()
  result = evaluate(hand)
  win = result > 0 and pays(result) * bet or 0
  credits = credits + win
  win_sound(result)
  mark("result")
  mark("status")
  for h = 1, NHANDS do mark("pay" .. h) end
  mark("hint")
  phase = "result"
end

-- the cards turn over one at a time
local function reveal()
  timer = timer + 1
  if timer % 4 ~= 0 then return end
  for i = 1, 5 do
    if not face[i] then
      face[i] = true
      mark("card" .. i)
      sfx("card")
      return
    end
  end
  if phase == "deal" then
    phase = "hold"
    mark("hint")
  else
    finish()
  end
end

local function toggle(i)
  held[i] = not held[i]
  sfx(held[i] and "hold" or "unhold")
  mark("held")
end

local function update_table()
  if phase == "deal" or phase == "draw" then
    reveal()
    return
  end
  if phase == "hold" then
    if P.left then cursor = (cursor + 3) % 5 + 1; sfx("move") end
    if P.right then cursor = cursor % 5 + 1; sfx("move") end
    if P.fire then toggle(cursor) end
    local k = tonumber(P.key or "")
    if k and k >= 1 and k <= 5 then cursor = k; toggle(k) end
    if P.fire2 or P.key == "0" or P.key == "#" then draw_cards() end
    return
  end
  -- ready or result
  if P.up and bet < 5 then bet = bet + 1; sfx("move"); mark("status") end
  if P.down and bet > 1 then bet = bet - 1; sfx("move"); mark("status") end
  if P.fire2 or P.fire or P.key == "0" or P.key == "#" then deal() end
end

-- ---- drawing the machine -----------------------------------------
local function rjust(s, x, y, col)  -- text that ends at x
  print(s, x - #s * 6, y, col)
end

local function card_shape(x, y, col)
  rectfill(x + 1, y, CW - 2, CH, col)
  rectfill(x, y + 1, CW, CH - 2, col)
end

local function draw_card(i)
  local x, y = CX[i], CY
  if not face[i] then
    card_shape(x, y, DARK_RED)
    blit(BACK_PIC, x + 4, y + 8, false, false, LIGHT_RED)
    return
  end
  local c = hand[i]
  card_shape(x, y, WHITE)
  local r, s = c >> 2, c & 3
  if r == 16 then
    print("W", x + 4, y + 4, GREEN, 2)
    blit(PARROT_PIC, x + 12, y + 30, false, false, GREEN)
    return
  end
  local ink = (s == 1 or s == 2) and RED or BLACK
  if is_wild(c, rules) then ink = MAGENTA end
  print(RANKS[r], x + 4, y + 4, ink, 2)
  blit(SMALL_SUIT[s], x + 4, y + 22, false, false, ink)
  blit(BIG_SUIT[s], x + 12, y + 32, false, false, ink)
end

local function draw_pay(h)
  local col, row = (h - 1) // 6, (h - 1) % 6
  local x, y = 8 + col * 104, 17 + row * 8
  local hi = phase == "result" and result == h and flash < 20
  rectfill(x - 2, y - 1, 100, 8, hi and YELLOW or BG)
  local ink = hi and DARK_BLUE or YELLOW
  if h == FIVE or h == WROYAL then ink = hi and DARK_BLUE or GRAY end
  print(SHORT_NAME[h], x, y, ink)
  rjust(tostring(pays(h) * bet), x + 96, y, hi and DARK_BLUE or WHITE)
end

local function draw_status()
  rectfill(0, 0, 256, 16, BLACK)
  print("CREDITS " .. credits, 8, 4, WHITE)
  rjust("BET " .. bet, 248, 4, YELLOW)
end

local function draw_held()
  rectfill(0, 128, 256, 8, BG)
  for i = 1, 5 do
    if held[i] then
      rectfill(CX[i] + 4, 128, 32, 8, YELLOW)
      print("HELD", CX[i] + 8, 128, DARK_BLUE)
    end
  end
end

local function center(s, y, col, scale)
  scale = scale or 1
  print(s, 128 - #s * 3 * scale, y, col, scale)
end

local function draw_result()
  rectfill(0, 136, 256, 24, BG)
  if phase ~= "result" then return end
  if result > 0 then
    center(HAND_NAME[result], 138, YELLOW, 2)
    center("WIN " .. win, 154, WHITE)
  else
    center("NO WIN", 142, GRAY, 2)
  end
end

local function draw_hint()
  rectfill(0, 160, 256, 8, BG)
  local s
  if phase == "hold" then s = "FIRE HOLDS   FIRE 2 DRAWS"
  else s = "FIRE DEALS   STICK UP AND DOWN BETS" end
  center(s, 160, CYAN)
end

local function draw_table(all)
  if all then
    cls(BG)
    for i = 1, 5 do mark("card" .. i) end
    for h = 1, NHANDS do mark("pay" .. h) end
    mark("status"); mark("held"); mark("result"); mark("hint")
  end
  if dirty.status then dirty.status = nil; draw_status() end
  for h = 1, NHANDS do
    local k = "pay" .. h
    if dirty[k] then dirty[k] = nil; draw_pay(h) end
  end
  for i = 1, 5 do
    local k = "card" .. i
    if dirty[k] then dirty[k] = nil; draw_card(i) end
  end
  if dirty.held then dirty.held = nil; draw_held() end
  if dirty.result then dirty.result = nil; draw_result() end
  if dirty.hint then dirty.hint = nil; draw_hint() end
end

-- ---- sprites ----------------------------------------------------
local curx = CX[1]
local function update_sprites()
  -- the cursor glides to its card
  local want = CX[cursor]
  curx = curx + (want - curx) // 2
  if math.abs(want - curx) < 2 then curx = want end
  if phase == "hold" then
    local y = CY
    sprite(1, curx - 4, y - 4, SH_TL, YELLOW)
    sprite(2, curx + CW + 4 - 16, y - 4, SH_TR, YELLOW)
    sprite(3, curx - 4, y + CH + 4 - 16, SH_BL, YELLOW)
    sprite(4, curx + CW + 4 - 16, y + CH + 4 - 16, SH_BR, YELLOW)
  else
    for n = 1, 4 do sprite(n) end
  end
  -- Polly bobs on her perch
  local bob = (tick // 20) % 2
  local flap = phase == "result" and result > 0 and (tick // 6) % 2 == 0
  local open = phase == "result" and result > 0 and (tick // 12) % 2 == 0
  local px, py = 214, 18 + bob
  sprite(5, px, py, open and SH_POLLY_Y2 or SH_POLLY_Y, YELLOW)
  sprite(6, px, py, SH_POLLY_R, RED)
  sprite(7, px, py, flap and SH_POLLY_G2 or SH_POLLY_G, LIGHT_GREEN)
end

-- ---- the script's functions ---------------------------------------
function init()
  srand(math.random(1, 0x7FFFFFF))
  make_shapes()
end

function update()
  tick = tick + 1
  play_queue()
  read_input()
  if phase == "result" then
    flash = (flash + 1) % 40
    if flash == 0 or flash == 20 then mark("pay" .. result) end
  end
  update_table()
  update_sprites()
end

function draw(cleared)
  draw_table(cleared or shown_scene ~= scene)
  shown_scene = scene
end

return M
