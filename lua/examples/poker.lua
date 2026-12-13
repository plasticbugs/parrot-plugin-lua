-- poker.lua: Pieces of Eight, video poker
-- with a parrot.
--
-- Stage 2: a voyage of eight islands.
-- Each port asks a toll, paid with the
-- loot from a few deals. Captains bend
-- the rules.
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
local SH_TENTACLE = 10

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
  shape(SH_TENTACLE, TENTACLE)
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
M.P = P
local input = read_input
-- (the test script plays with a function of its own)
M.set_input = function(f) input = f or read_input end

-- ---- what's on the screen ---------------------------------------
-- Draw only what changed: each part of the screen has a name, and
-- mark() asks for it to be drawn again. A new scene is drawn whole.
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
local function center(s, y, col, scale)
  scale = scale or 1
  print(s, 128 - #s * 3 * scale, y, col, scale)
end

-- ---- the voyage -------------------------------------------------
local ISLES = {"PORT BISCUIT", "GULLWASH COVE", "BARNACLE BAY",
  "ISLE OF SOCKS", "RUMBOTTOM", "FOGSWORTH", "KRAKEN'S KITCHEN",
  "SKULL ROCK"}
local LAST_ISLE = #ISLES
local DEALS = 6

-- The captains, each with a rule of their own. "needs" keeps a
-- captain away until the rule would matter.
local CAPTAINS = {
  {id = "blindfold", name = "CAPTAIN BLINDFOLD",
    short = "YOUR FIRST CARD IS FACE DOWN",
    text = {"Your first card is dealt face", "down. Good luck with that."}},
  {id = "kraken", name = "THE KRAKEN",
    short = "ONE CARD IS IN A TENTACLE",
    text = {"A tentacle grabs a card in", "every deal. You can't hold it."}},
  {id = "halfpenny", name = "ADMIRAL HALFPENNY",
    short = "PAIRS PAY NOTHING",
    text = {"Pairs and two pair pay", "nothing at this table."}},
  {id = "ghost", name = "THE GHOST CAPTAIN",
    short = "NO KINGS, QUEENS OR JACKS",
    text = {"The kings, queens and jacks", "are ghosts. They aren't here."}},
  {id = "stud", name = "CAPTAIN STUD",
    short = "NO DRAWS, TWICE THE DEALS",
    text = {"No drawing. You keep what you", "get, but you get twice the deals."}},
  {id = "taxman", name = "THE TAXMAN",
    short = "LOSING HANDS ARE TAXED",
    text = {"Every hand that loses costs", "you a tenth of the toll."}},
  {id = "mynah", name = "MIMI THE MYNAH",
    short = "REPEATS PAY NOTHING",
    text = {"Mimi hates repeats. A hand you", "already made here pays nothing."}},
  {id = "grabby", name = "CAPTAIN GRABBY",
    short = "HOLD TWO CARDS AT MOST",
    text = {"You may only hold two", "cards at a time."}},
  {id = "mutiny", name = "MUTINEER MAGS", needs = "nest",
    short = "ONE SHINY IS ON STRIKE",
    text = {"Mags talked one of your shinies", "into a strike. It does nothing."}},
  {id = "pinch", name = "PURSER PINCH", needs = "coins",
    short = "COINS ARE HALVED",
    text = {"The purser halves your coins", "on every hand, rounded up."}},
  {id = "witch", name = "THE SEA WITCH", needs = "wild",
    short = "NOTHING IS WILD",
    text = {"Nothing is wild here. Not", "even a parrot."}},
}
local BONEBEAK = {id = "bonebeak", name = "DREAD CAPTAIN BONEBEAK"}
M.CAPTAINS = CAPTAINS

local run          -- the voyage in progress
local best = {stage = 0, hand = 0}
local SAVE = "POKER.SAV"

local function stage_no(isle, stage) return (isle - 1) * 2 + stage end
local function isle_name(i)
  return ISLES[i] or ("UNCHARTED " .. i)
end

-- Tolls grow by about half again each island, and a captain asks
-- half as much again as the tavern. Round numbers look better.
local function nice(t)
  if t < 20 then return math.floor(t + 0.5) end
  local step = t < 100 and 5 or t < 1000 and 10 or t < 10000 and 50
    or t < 100000 and 500 or 5000
  local n = math.floor(t / step + 0.5) * step
  return math.min(n, 900000000)
end
local function toll_for(isle, stage)
  local t = 5 * 1.6 ^ (isle - 1)
  if stage == 2 then t = t * 1.5 end
  return nice(t)
end
M.toll_for = toll_for

local function relevant(c)
  if c.needs == "nest" then return #run.nest > 0 end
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
    nest = {}, nest_max = 5,
    crackers = 0,
    paybonus = {},
    met = {},
    hands = 0, best_hand = 0, best_name = 0,
    wild = false, coin_items = false,
  }
  for h = 1, NHANDS do run.paybonus[h] = 0 end
end
M.new_run = new_run
M.get_run = function() return run end

-- ---- a port -----------------------------------------------------
local p           -- the port being played (run.port)
local hand, held, face, hidden = {}, {}, {}, {}
local grabbed = 0 -- the card in the kraken's tentacle
local deck = {}
local phase = "deal"
local cursor, timer = 1, 0
local result, win = 0, 0
local pay_now, coins_now = 0, 0
local flash = 0
local message, message_col = nil, WHITE
local shown_loot = 0

local function say(s, col)
  message, message_col = s, col or WHITE
  mark("msg")
end

local function start_port()
  local isle, stage = run.isle, run.stage
  p = {toll = toll_for(isle, stage), deals = DEALS, used = 0,
    loot = 0, made = {}, streak = 0, last = 0, twist = {}}
  if stage == 2 then
    if isle % LAST_ISLE == 0 then
      local a = pick_captain({})
      local avoid = {[a.id] = true}
      if a.id == "stud" then avoid.kraken, avoid.grabby = true, true end
      if a.id == "kraken" or a.id == "grabby" then avoid.stud = true end
      local b = pick_captain(avoid)
      p.captain = BONEBEAK
      p.twists = {a, b}
      p.toll = nice(p.toll * 1.25)
    else
      p.captain = pick_captain({})
      p.twists = {p.captain}
    end
    for _, c in ipairs(p.twists) do
      p.twist[c.id] = true
      run.met[c.id] = true
    end
  end
  if p.twist.stud then p.deals = p.deals * 2 end
  run.port = p
  shown_loot = 0
  go("port")
end

-- The rules for this hand.
local function set_rules()
  rules.wild2, rules.wild8, rules.oneeyed = false, false, false
  rules.wrap, rules.minpair = false, 11
  rules.nowild = p.twist.witch or false
end

-- What a line of the paytable pays here.
local function pay_line(h)
  if p and p.twist.halfpenny and (h == PAIR or h == TWO) then return 0 end
  return BASE_PAY[h] + run.paybonus[h]
end

local function port_deck()
  local d = {}
  for _, c in ipairs(run.deck) do
    local r = c >> 2
    if not (p.twist.ghost and r >= 11 and r <= 13) then d[#d + 1] = c end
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
  if p.twist.blindfold then hidden[1] = true end
  grabbed = p.twist.kraken and rnd(5) or 0
  result, win = 0, 0
  message = nil
  mark("held"); mark("status"); mark("msg"); mark("hint")
  for h = 1, NHANDS do mark("pay" .. h) end
  phase, timer = "deal", 0
end

local function draw_cards()
  for i = 1, 5 do
    if not held[i] then
      hand[i] = table.remove(deck)
      face[i] = false
      mark("card" .. i)
    end
    if hidden[i] then hidden[i] = false; mark("card" .. i) end
  end
  grabbed = 0
  mark("hint")
  phase, timer = "draw", 0
end

-- Work out what the hand pays.
local function score(h)
  local pay = h > 0 and pay_line(h) or 0
  local why
  if h > 0 and p.twist.mynah and p.made[h] then
    pay, why = 0, "MIMI HAS HEARD THAT ONE"
  elseif h > 0 and pay == 0 then
    why = "THE ADMIRAL PAYS NOTHING FOR PAIRS"
  end
  local coins = 1
  if p.twist.pinch then coins = (coins + 1) // 2 end
  local total = pay * coins
  return pay, coins, total, why
end
M.score = score

local function finish()
  result = evaluate(hand)
  local why
  pay_now, coins_now, win, why = score(result)
  if result > 0 then p.made[result] = true end
  if win > 0 then
    p.streak = p.streak + 1
  else
    p.streak = 0
  end
  p.last = result
  run.hands = run.hands + 1
  if win > run.best_hand then run.best_hand, run.best_name = win, result end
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
    mark("hint")
  else
    for i = 1, 5 do
      if hidden[i] then hidden[i] = false; face[i] = true; mark("card" .. i) end
    end
    finish()
  end
end

local function held_count()
  local n = 0
  for i = 1, 5 do if held[i] then n = n + 1 end end
  return n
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

local function collect()
  local tax = 0
  if win == 0 and p.twist.taxman then
    tax = math.max(1, p.toll // 10)
    say("THE TAXMAN TAKES " .. tax, LIGHT_RED)
  end
  p.loot = math.min(999999999, math.max(0, p.loot + win - tax))
  phase, timer = "count", 0
  mark("hint")
end

local function after_count()
  if p.loot >= p.toll then port_won()
  elseif p.used >= p.deals then port_lost()
  else deal() end
end

local function update_table()
  if phase == "deal" or phase == "draw" then
    reveal()
  elseif phase == "hold" then
    if P.left then cursor = (cursor + 3) % 5 + 1; sfx("move") end
    if P.right then cursor = cursor % 5 + 1; sfx("move") end
    if P.fire then toggle(cursor) end
    local k = tonumber(P.key or "")
    if k and k >= 1 and k <= 5 then cursor = k; toggle(k) end
    if P.fire2 or P.key == "0" or P.key == "#" then draw_cards() end
  elseif phase == "result" then
    flash = (flash + 1) % 40
    if result > 0 and (flash == 0 or flash == 20) then
      mark("pay" .. result)
    end
    if P.fire2 or P.fire or P.key == "0" or P.key == "#" then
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

port_won = function()
  for i = 1, 4 do sprite(i) end
  sprite(8)
  go("won")
  tune(1, {67, 72, 76, 79, 76, 79, 84}, 6, 12)
  tune(2, {48, 55, 60, 64, 60, 64, 67}, 6, 8)
end

port_lost = function()
  for i = 1, 4 do sprite(i) end
  sprite(8)
  save_best()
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
    menu_note("Pieces of Eight: the ship is won!")
    go("victory")
    tune(1, {72, 72, 76, 79, 0, 76, 79, 84, 0, 84, 88, 91, 96}, 6, 13)
    tune(2, {48, 0, 55, 0, 60, 0, 55, 0, 60, 0, 64, 67, 72}, 6, 9)
    return
  end
  save_best()
  start_port()
end

-- ---- drawing the table -------------------------------------------
local function card_shape(x, y, col)
  rectfill(x + 1, y, CW - 2, CH, col)
  rectfill(x, y + 1, CW, CH - 2, col)
end

local function draw_back(x, y)
  card_shape(x, y, DARK_RED)
  blit(BACK_PIC, x + 4, y + 8, false, false, LIGHT_RED)
end

local function draw_face(x, y, c)
  card_shape(x, y, WHITE)
  local r, s = c >> 2, c & 3
  if r == 16 then
    local ink = rules.nowild and GRAY or GREEN
    print("W", x + 4, y + 4, ink, 2)
    blit(PARROT_PIC, x + 12, y + 30, false, false, ink)
    return
  end
  local ink = (s == 1 or s == 2) and RED or BLACK
  if is_wild(c, rules) then ink = MAGENTA end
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
  local hi = phase == "result" and result == h and win > 0 and flash < 20
  rectfill(x - 2, y - 1, 100, 8, hi and YELLOW or BG)
  local ink = YELLOW
  local wild_line = h == FIVE or h == WROYAL
  if wild_line and not run.wild then ink = GRAY end
  if p.twist.mynah and p.made[h] then ink = GRAY end
  local name = SHORT_NAME[h]
  if h == PAIR then
    name = rules.minpair <= 2 and "ANY PAIR"
      or rules.minpair < 11 and (RANKS[rules.minpair] .. "S OR BETTER")
      or "JACKS+"
  end
  print(name, x, y, hi and DARK_BLUE or ink)
  rjust(tostring(pay_line(h)), x + 96, y, hi and DARK_BLUE or WHITE)
end

-- big numbers in a few letters: 12345, 123K, 12M
local function fmt(n)
  if n < 100000 then return tostring(n) end
  if n < 10000000 then return (n // 1000) .. "K" end
  return (n // 1000000) .. "M"
end
M.fmt = fmt

local function draw_status()
  rectfill(0, 0, 256, 16, BLACK)
  local left
  if p.captain then left = run.isle .. " " .. p.captain.name
  else left = run.isle .. " " .. isle_name(run.isle) end
  print(left, 8, 0, p.captain and LIGHT_RED or WHITE)
  rjust("CRACKERS " .. run.crackers, 248, 0, DARK_YELLOW)
  print("LOOT " .. fmt(shown_loot), 8, 8, YELLOW)
  -- the bar: how much of the toll is paid
  local w = math.min(64, math.floor(shown_loot / math.max(1, p.toll) * 64))
  rectfill(72, 9, 64, 5, DARK_GREEN)
  if w > 0 then rectfill(72, 9, w, 5, LIGHT_GREEN) end
  print("TOLL " .. fmt(p.toll), 140, 8, WHITE)
  rjust("DEALS " .. (p.deals - p.used), 248, 8, CYAN)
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

local function draw_msg()
  rectfill(0, 136, 256, 24, BG)
  if phase == "result" or phase == "count" then
    if result > 0 then
      center(HAND_NAME[result], 137, win > 0 and YELLOW or GRAY, 2)
      local s = pay_now .. " PAYS x " .. coins_now
        .. (coins_now == 1 and " COIN = " or " COINS = ") .. win
      center(s, 153, WHITE)
      if message then center(message, 153, message_col) end
      return
    end
    center("NO WIN", 137, GRAY, 2)
  end
  if message then center(message, 153, message_col) end
end

local function draw_hint()
  rectfill(0, 160, 256, 8, BG)
  local s = ""
  if phase == "hold" then s = "FIRE HOLDS   FIRE 2 DRAWS"
  elseif phase == "result" then s = "FIRE 2 TAKES IT"
  elseif phase == "deal" and p.used == 1 and p.captain then
    s = p.twists[1].short
  end
  center(s, 160, CYAN)
end

local function draw_table(all)
  if all then
    cls(BG)
    for i = 1, 5 do mark("card" .. i) end
    for h = 1, NHANDS do mark("pay" .. h) end
    mark("status"); mark("held"); mark("msg"); mark("hint")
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
end

-- ---- the other screens --------------------------------------------
local function blink_line(s, y, col)
  rectfill(0, y, 256, 8, BG)
  if (scene_t // 30) % 2 == 0 then center(s, y, col or WHITE) end
end

local function draw_port(all)
  if all then
    cls(BG)
    center("ISLAND " .. run.isle .. (run.isle <= LAST_ISLE
      and (" OF " .. LAST_ISLE) or ""), 12, GRAY)
    center(isle_name(run.isle), 24, YELLOW, 2)
    if p.captain == BONEBEAK then
      center("DREAD CAPTAIN", 52, LIGHT_RED, 2)
      center("BONEBEAK", 68, LIGHT_RED, 2)
      center("TWO RULES AT ONCE.", 90, WHITE)
      center(p.twists[1].short, 102, WHITE)
      center(p.twists[2].short, 114, WHITE)
    elseif p.captain then
      center(p.captain.name, 56, LIGHT_RED, 2)
      center(p.captain.text[1], 84, WHITE)
      center(p.captain.text[2], 96, WHITE)
    else
      center("THE TAVERN", 56, WHITE, 2)
      center("A quiet night. Nothing odd here.", 84, GRAY)
    end
    center("TOLL " .. p.toll, 132, YELLOW, 2)
    center("IN " .. p.deals .. " DEALS", 150, WHITE)
  end
  if scene_t % 30 == 0 then blink_line("PRESS FIRE", 176) end
end

local function draw_won(all)
  if all then
    cls(BG)
    center("TOLL PAID!", 40, YELLOW, 2)
    center("LOOT " .. p.loot .. " OF " .. p.toll, 70, WHITE)
    center((p.deals - p.used) .. " DEALS TO SPARE", 84, GRAY)
  end
  if scene_t % 30 == 0 then blink_line("PRESS FIRE TO SAIL ON", 176) end
end

local function draw_over(all)
  if all then
    cls(BG)
    center("YOU WALKED", 24, LIGHT_RED, 2)
    center("THE PLANK", 42, LIGHT_RED, 2)
    local where = p.captain and p.captain.name or "THE TAVERN"
    center("ISLAND " .. run.isle .. ", " .. where, 70, WHITE)
    center("LOOT " .. p.loot .. " OF " .. p.toll, 82, WHITE)
    if run.best_hand > 0 then
      center("BIGGEST HAND " .. run.best_hand .. ", "
        .. HAND_NAME[run.best_name], 100, GRAY)
    end
    -- the sea
    rectfill(0, 160, 256, 32, DARK_BLUE)
    for x = 0, 248, 16 do
      rectfill(x, 160, 8, 2, CYAN)
    end
  end
  if scene_t % 30 == 0 then blink_line("PRESS FIRE", 140) end
end

local function draw_victory(all)
  if all then
    cls(BG)
    center("THE SHIP", 40, YELLOW, 2)
    center("IS YOURS!", 58, YELLOW, 2)
    center("Polly paid every toll from here", 90, WHITE)
    center("to Skull Rock. Pieces of eight!", 102, WHITE)
    if run.best_hand > 0 then
      center("BIGGEST HAND " .. run.best_hand, 124, GRAY)
    end
    center("FIRE SAILS ON   FIRE 2 RETIRES", 176, CYAN)
  end
end

local function draw_title(all)
  if all then
    cls(BG)
    center("PIECES", 30, YELLOW, 3)
    center("OF EIGHT", 58, YELLOW, 3)
    center("VIDEO POKER WITH A PARROT", 92, WHITE)
    if best.stage > 0 then
      local isle = (best.stage + 1) // 2
      local s = "BEST VOYAGE: ISLAND " .. isle
        .. (best.stage % 2 == 0 and " CAPTAIN" or "")
      center(s, 150, GRAY)
    end
  end
  if scene_t % 30 == 0 then blink_line("PRESS FIRE", 124) end
end

-- ---- sprites ----------------------------------------------------
local curx = CX[1]
local polly_y = 0
local function polly(x, y, happy)
  local bob = (tick // 20) % 2
  local flap = happy and (tick // 6) % 2 == 0
  local open = happy and (tick // 12) % 2 == 0
  sprite(5, x, y + bob, open and SH_POLLY_Y2 or SH_POLLY_Y, YELLOW)
  sprite(6, x, y + bob, SH_POLLY_R, RED)
  sprite(7, x, y + bob, flap and SH_POLLY_G2 or SH_POLLY_G, LIGHT_GREEN)
end

local function update_sprites()
  if scene == "table" then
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
    if grabbed > 0 then
      local wave = (tick // 10) % 2
      sprite(8, CX[grabbed] + 4 + wave, CY + 24, SH_TENTACLE, MAGENTA)
    else
      sprite(8)
    end
    polly(214, 18, phase == "result" and win > 0)
  elseif scene == "over" then
    -- Polly falls into the sea
    polly_y = math.min(150, 20 + scene_t * scene_t // 40)
    polly(112, polly_y, false)
  elseif scene == "title" then
    polly(112, 104 - 2, true)
  else
    polly(214, 100, scene == "won" or scene == "victory")
  end
end

-- ---- the scenes ----------------------------------------------------
local function fire() return P.fire or P.fire2 or P.key == "0" or P.key == "#" end

local function update_scene()
  if scene == "title" then
    if fire() then new_run(); start_port() end
  elseif scene == "port" then
    if fire() and scene_t > 10 then
      go("table")
      cursor = 1
      deal()
    end
  elseif scene == "table" then
    update_table()
  elseif scene == "won" then
    if fire() and scene_t > 20 then next_port() end
  elseif scene == "over" then
    if fire() and scene_t > 60 then go("title") end
  elseif scene == "victory" then
    if scene_t > 30 then
      if P.fire then run.endless = true; next_port()
      elseif P.fire2 then go("title") end
    end
  end
end

-- what the test script looks at
local view = {}
M.peek = function()
  view.scene, view.phase, view.hand, view.held = scene, phase, hand, held
  view.port, view.run, view.cursor, view.t = p, run, cursor, scene_t
  view.grabbed, view.hidden, view.result, view.win = grabbed, hidden, result, win
  return view
end

local DRAW = {title = draw_title, port = draw_port, table = draw_table,
  won = draw_won, over = draw_over, victory = draw_victory}

-- ---- the script's functions ---------------------------------------
function init()
  srand(math.random(1, 0x7FFFFFF))
  make_shapes()
  local ok, s = pcall(file.load, SAVE)
  if ok and s then
    local f = load(s, "save", "t", {})
    local ok2, t = pcall(f or error)
    if ok2 and type(t) == "table" then
      best.stage = math.tointeger(t.stage) or 0
      best.hand = math.tointeger(t.hand) or 0
    end
  end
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
