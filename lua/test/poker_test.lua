-- poker_test.lua: checks for lua/examples/poker.lua.
--
-- It checks the hand evaluator against fixed hands of every kind and
-- against a slow reference that tries every card in place of each wild
-- one. Then bots play whole voyages through update() and draw(), and
-- each must end. A saved voyage must come back with the same cards,
-- and on a computer every 8-pixel run of the picture may only have
-- two colours.
--
-- It runs in plain Lua 5.4 built with LUA_32BITS (as on the cart):
--   lua lua/test/poker_test.lua lua/examples/poker.lua [VOYAGES]
-- or as a Lua script, with poker.lua in the same folder on the card
-- (or the examples folder beside it). On the cart it takes about half
-- a minute and shows what it found. Its saves stay in memory.

-- ---- without the cart: the functions the game calls, doing nothing
local on_cart = rawget(_G, "cls") ~= nil
local log = print
if not on_cart then
  local nothing = function() end
  for _, n in ipairs{"cls", "pset", "line", "rect", "rectfill", "circ",
      "circfill", "blit", "shape", "sprite", "zoom", "tone", "note",
      "noise", "mute", "menu_note"} do
    _G[n] = nothing
  end
  _G.print = nothing
  _G.image = function(rows) return {w = #rows[1], h = #rows, rows = rows} end
  _G.btn = function() return false end
  _G.btnp = function() return false end
  _G.keypad = function() return nil end
  _G.keypadp = function() return nil end
  _G.key = function() return false end
  _G.pad = function() return nil end
  _G.time = function() return 0 end
  _G.frame = function() return 0 end
  _G.mem = function() return 0, 0 end
  for i, n in ipairs{"BLACK", "GREEN", "LIGHT_GREEN", "DARK_BLUE",
      "BLUE", "DARK_RED", "CYAN", "RED", "LIGHT_RED", "DARK_YELLOW",
      "YELLOW", "DARK_GREEN", "MAGENTA", "GRAY", "WHITE"} do
    _G[n] = i
  end
end

-- the card, in memory: the game's saves go here, on the cart too
local card_files = {}
local real_file = rawget(_G, "file")
_G.file = {
  save = function(name, text) card_files[name] = text end,
  load = function(name) return card_files[name] end,
}

local function find_game()
  local tried = {}
  local paths = {rawget(_G, "arg") and arg[1], "poker.lua",
    "/examples/poker.lua", "../examples/poker.lua",
    "lua/examples/poker.lua"}
  for i = 1, #paths do
    local p = paths[i]
    if p then
      local f, err = loadfile(p)
      if f then return f end
      tried[#tried + 1] = err
    end
  end
  error("can't find poker.lua: " .. table.concat(tried, "; "))
end

local G = find_game()()
local failures, checks = 0, 0
local fail_list = {}     -- the first few, for the cart's screen

-- The game's own update() and draw(), which the checks call. (On the
-- cart, this script puts its own in their place at the end.)
local update, draw = update, draw

-- On the cart a call may only run for 5 seconds, so there the checks
-- run a slice at a time, from update(), and pause() hands back.
local pause = function() end
if on_cart then
  local last = time()
  pause = function()
    if time() - last > 0.25 then coroutine.yield(); last = time() end
  end
end

local function all_checks()
local H = G.HAND

local function check(ok, what)
  checks = checks + 1
  if not ok then
    failures = failures + 1
    if failures <= 20 then log("FAIL: " .. what) end
    if failures <= 4 then fail_list[failures] = what end
  end
end

-- ---- cards from text: "AS KH 10D 2C W" -------------------------
local RANK = {J = 11, Q = 12, K = 13, A = 14, W = 16}
local SUIT = {S = 0, H = 1, D = 2, C = 3}
local function cards(s)
  local h = {}
  for word in s:gmatch("%S+") do
    if word == "W" then h[#h + 1] = G.SKULL
    else
      local r, su = word:match("^(%w-)([SHDC])$")
      h[#h + 1] = (RANK[r] or tonumber(r)) * 4 + SUIT[su]
    end
  end
  return h
end
local function show(h)
  local t = {}
  local R = {[11] = "J", [12] = "Q", [13] = "K", [14] = "A", [16] = "W"}
  for i = 1, #h do
    local r, s = h[i] >> 2, h[i] & 3
    t[i] = (R[r] or tostring(r)) .. (r == 16 and "" or ("SHDC"):sub(s + 1, s + 1))
  end
  return table.concat(t, " ")
end

local function rules(t)
  local R = {wild2 = false, wild8 = false, oneeyed = false,
    nowild = false, minpair = 11, wrap = false}
  for k, v in pairs(t or {}) do R[k] = v end
  return R
end

-- ---- fixed hands ------------------------------------------------
local FIXED = {
  {"AS KS QS JS 10S", "ROYAL"},
  {"10H JH QH KH AH", "ROYAL"},
  {"9C 10C JC QC KC", "SFLUSH"},
  {"AD 2D 3D 4D 5D", "SFLUSH"},
  {"7S 7H 7D 7C 2S", "FOUR"},
  {"KS KH KD 4C 4S", "FULL"},
  {"2H 9H JH 4H KH", "FLUSH"},
  {"5S 6H 7D 8C 9S", "STRAIGHT"},
  {"AS 2H 3D 4C 5S", "STRAIGHT"},
  {"10S JH QD KC AS", "STRAIGHT"},
  {"QS KH AD 2C 3S", 0},
  {"QS QH QD 2C 3S", "THREE"},
  {"QS QH 3D 3C 9S", "TWO"},
  {"JS JH 3D 4C 9S", "PAIR"},
  {"AS AH 3D 4C 9S", "PAIR"},
  {"10S 10H 3D 4C 9S", 0},
  {"2S 2H 3D 4C 9S", 0},
  {"2S 7H 9D JC KS", 0},
  {"AS KS QS JS 9S", "FLUSH"},
  -- skulls (wild)
  {"W KS QS JS 10S", "WROYAL"},
  {"W W 7S 7H 7D", "FIVE"},
  {"W 7S 7H 7D 2C", "FOUR"},
  {"W 7S 7H 3D 3C", "FULL"},
  {"W 2S 5S 9S JS", "FLUSH"},
  {"W 5H 6D 8C 9S", "STRAIGHT"},
  {"W 5S 6S 8S 9S", "SFLUSH"},
  {"W 2H 4D 9C KS", "PAIR"},
  {"W 2H 4D 9C 10S", 0},
  {"W W W W W", "FIVE"},
  {"W W 2H 7D 9C", "THREE"},
  {"W AS 2S 3S 4S", "SFLUSH"},
  {"W KH AH 2H 3H", "FLUSH"},
}
for _, f in ipairs(FIXED) do
  local want = f[2] == 0 and 0 or H[f[2]]
  local got = G.evaluate(cards(f[1]), rules())
  check(got == want, f[1] .. ": got " .. tostring(got) .. ", want " .. tostring(f[2]))
end

-- rules that bend the evaluator
local BENT = {
  {"2S 7H 7D 9C KS", {wild2 = true}, "THREE"},
  {"2S 2H 2D 2C KS", {wild2 = true}, "FIVE"},
  {"8S 8H AD AC KS", {wild8 = true}, "FOUR"},
  {"JS 4H 4D 9C KS", {oneeyed = true}, "THREE"},
  {"JD 4H 4D 9C KS", {oneeyed = true}, 0},
  {"JS 10S QS KS AS", {oneeyed = true}, "WROYAL"},
  {"QS KH AD 2C 3S", {wrap = true}, "STRAIGHT"},
  {"JS QH KD AC 2S", {wrap = true}, "STRAIGHT"},
  {"KS AS 2S 3S 4S", {wrap = true}, "SFLUSH"},
  {"10S 10H 3D 4C 9S", {minpair = 10}, "PAIR"},
  {"2S 2H 3D 4C 9S", {minpair = 2}, "PAIR"},
  {"W KS QS JS 10S", {nowild = true}, 0},
  {"W 7S 7H 7D 2C", {nowild = true}, "THREE"},
  {"W 2S 5S 9S JS", {nowild = true}, 0},
  {"W 5H 6D 7C 8S", {nowild = true}, 0},
  {"2S 7H 7D 9C KS", {wild2 = true, nowild = true}, 0},
}
for _, f in ipairs(BENT) do
  local want = f[3] == 0 and 0 or H[f[3]]
  local got = G.evaluate(cards(f[1]), rules(f[2]))
  check(got == want, f[1] .. " with bent rules: got " .. tostring(got)
    .. ", want " .. tostring(f[3]))
end

-- ---- the reference: slow but plain -------------------------------
local function natural(h, R)
  local n, suits, ranks = {}, {}, {}
  for i = 1, 5 do
    local r, s = h[i] >> 2, h[i] & 3
    n[r] = (n[r] or 0) + 1
    suits[s] = true
    ranks[#ranks + 1] = r
  end
  local counts = {}
  for r, k in pairs(n) do counts[#counts + 1] = {k, r} end
  table.sort(counts, function(a, b)
    if a[1] ~= b[1] then return a[1] > b[1] end
    return a[2] > b[2]
  end)
  local flush = next(suits, next(suits)) == nil
  local straight = false
  if #counts == 5 then
    table.sort(ranks)
    local function run(list)
      local set = {}
      for _, r in ipairs(list) do set[r] = true end
      for _, r in ipairs(ranks) do if not set[r] then return false end end
      return true
    end
    straight = ranks[5] - ranks[1] == 4 or run{14, 2, 3, 4, 5}
    if R.wrap then
      straight = straight or run{11, 12, 13, 14, 2} or run{12, 13, 14, 2, 3}
        or run{13, 14, 2, 3, 4}
    end
  end
  local top, second = counts[1][1], counts[2] and counts[2][1] or 0
  if top == 5 then return H.FIVE end
  if straight and flush and ranks[1] == 10 then return H.ROYAL end
  if straight and flush then return H.SFLUSH end
  if top == 4 then return H.FOUR end
  if top == 3 and second == 2 then return H.FULL end
  if flush then return H.FLUSH end
  if straight then return H.STRAIGHT end
  if top == 3 then return H.THREE end
  if top == 2 and second == 2 then return H.TWO end
  if top == 2 and counts[1][2] >= R.minpair then return H.PAIR end
  return 0
end

local function better(a, b)   -- is hand a better than hand b?
  if a == 0 then return false end
  return b == 0 or a < b
end

local function reference(h, R)
  -- a skull when nothing is wild matches nothing at all
  for i = 1, 5 do
    if h[i] >> 2 == 16 and R.nowild then
      local others, k = {}, 0
      local pairs_, best = {}, 0
      for j = 1, 5 do
        if h[j] >> 2 ~= 16 then others[#others + 1] = h[j] >> 2 end
      end
      local n = {}
      for _, r in ipairs(others) do n[r] = (n[r] or 0) + 1 end
      local c = {}
      for r, x in pairs(n) do c[#c + 1] = {x, r} end
      table.sort(c, function(a, b)
        if a[1] ~= b[1] then return a[1] > b[1] end
        return a[2] > b[2]
      end)
      local top, second = c[1] and c[1][1] or 0, c[2] and c[2][1] or 0
      if top == 4 then return H.FOUR end
      if top == 3 and second == 2 then return H.FULL end
      if top == 3 then return H.THREE end
      if top == 2 and second == 2 then return H.TWO end
      if top == 2 and c[1][2] >= R.minpair then return H.PAIR end
      return 0
    end
  end
  local wild, fixed = 0, {}
  for i = 1, 5 do
    if G.is_wild(h[i], R) then wild = wild + 1 else fixed[#fixed + 1] = h[i] end
  end
  if wild == 0 then return natural(h, R) end
  local best = 0
  local try = {}
  for i = 1, #fixed do try[i] = fixed[i] end
  local function fill(k)
    if k > 5 then
      local v = natural(try, R)
      if v == H.ROYAL then v = H.WROYAL end
      if better(v, best) then best = v end
      return
    end
    for r = 2, 14 do
      for s = 0, 3 do
        try[k] = r * 4 + s
        fill(k + 1)
      end
    end
  end
  fill(#fixed + 1)
  return best
end

-- random hands from a deck with skulls, under random rules
G.srand(20261212)
local rnd = G.rnd
local deck = G.new_deck()
deck[#deck + 1] = G.SKULL
deck[#deck + 1] = G.SKULL
local kinds = {}
local N = on_cart and 1500 or 6000
for n = 1, N do
  pause()
  local R = rules{wild2 = rnd(4) == 1, wild8 = rnd(5) == 1,
    oneeyed = rnd(5) == 1, nowild = rnd(8) == 1,
    minpair = ({2, 10, 11, 11})[rnd(4)], wrap = rnd(3) == 1}
  -- at most two wild cards, so the reference stays quick
  local h, wilds, tries = {}, 0, 0
  for i = #deck, 2, -1 do
    local j = rnd(i)
    deck[i], deck[j] = deck[j], deck[i]
  end
  for i = 1, #deck do
    local c = deck[i]
    local w = G.is_wild(c, R)
    if not w or wilds < 2 then
      h[#h + 1] = c
      if w then wilds = wilds + 1 end
    end
    if #h == 5 then break end
  end
  local got, want = G.evaluate(h, R), reference(h, R)
  kinds[want] = (kinds[want] or 0) + 1
  check(got == want, show(h) .. ": got " .. got .. ", want " .. want)
end
-- every hand appears in fixed cases; the random ones should
-- reach most kinds too
local seen = 0
for k = 0, 11 do if kinds[k] then seen = seen + 1 end end
check(seen >= 9, "random hands covered only " .. seen .. " kinds")

-- ---- bots play whole voyages through update() and draw() --------
-- A fair strategy for Jacks or Better, with wild cards held.
local function bot_holds(h, R, V)
  local want = {false, false, false, false, false}
  local v = G.evaluate(h, R)
  if v ~= 0 and v <= H.STRAIGHT then
    for i = 1, 5 do want[i] = true end
    return want
  end
  local function rank(i) return h[i] >> 2 end
  local function suit(i) return h[i] & 3 end
  local nat, nw = {}, 0
  for i = 1, 5 do
    if G.is_wild(h[i], R) then want[i] = true; nw = nw + 1
    elseif rank(i) <= 14 then nat[#nat + 1] = i end
  end
  local function hold(list)
    for _, i in ipairs(list) do want[i] = true end
    return want
  end
  local function suited(minrank)
    local by, best = {}, {}
    for _, i in ipairs(nat) do
      if rank(i) >= minrank then
        local s = suit(i)
        by[s] = by[s] or {}
        table.insert(by[s], i)
      end
    end
    for _, l in pairs(by) do if #l > #best then best = l end end
    return best
  end
  local byrank, sets = {}, {}
  for _, i in ipairs(nat) do
    local r = rank(i)
    byrank[r] = byrank[r] or {}
    table.insert(byrank[r], i)
  end
  for r, l in pairs(byrank) do
    if #l >= 2 then sets[#sets + 1] = {r = r, list = l} end
  end
  table.sort(sets, function(a, b)
    if #a.list ~= #b.list then return #a.list > #b.list end
    return a.r > b.r
  end)
  local royal = suited(10)
  if #royal >= 3 and #royal + nw >= 4 then return hold(royal) end
  if #sets > 0 then
    if #sets[1].list >= 3 or #sets >= 2 then
      for _, st in ipairs(sets) do hold(st.list) end
      return want
    end
    if sets[1].r >= R.minpair or nw > 0 then return hold(sets[1].list) end
  end
  local flush = suited(2)
  if #flush + nw >= 4 then return hold(flush) end
  if #sets > 0 then return hold(sets[1].list) end
  local run
  for low = 1, 10 do
    local l = {}
    for _, i in ipairs(nat) do
      local r = rank(i)
      if low == 1 and r == 14 then r = 1 end
      if r >= low and r <= low + 4 then l[#l + 1] = i end
    end
    if #l + nw >= 4 and (not run or #l > #run) then run = l end
  end
  if run then return hold(run) end
  if #royal >= 2 and #royal + nw >= 3 then return hold(royal) end
  local high = {}
  for _, i in ipairs(nat) do
    if rank(i) >= R.minpair then high[#high + 1] = i end
  end
  table.sort(high, function(a, b) return rank(a) < rank(b) end)
  for k = 1, math.min(2, #high) do want[high[k]] = true end
  return want
end
M_bot_holds = bot_holds

-- The captains' limits: the kraken's card, Grabby's two.
local function allowed(want, V)
  if V.grabbed and V.grabbed > 0 then want[V.grabbed] = false end
  if V.port and V.port.twist.grabby then
    local n = 0
    for i = 1, 5 do
      if want[i] then
        n = n + 1
        if n > 2 then want[i] = false end
      end
    end
  end
  return want
end

-- One update's presses for the bot. It shops, doubles up now and
-- then, uses a spare sail and looks in its chest, so every part of
-- the game gets played.
local BOT_LIKES = {spot = 6, rum = 5, glass = 4, horn = 3, bell = 3,
  tooth = 4, shanty = 4, bottle = 4, herring = 3, ink = 3, crown = 3,
  tattoo = 3, eight = 5, deuce = 5, jacks = 4, limbo = 4, pump = 5,
  cat = 4, barnacle = 3, chalk = 2, hooks = 3, stool = 2, ladder = 2,
  kipper = 2, bunk = 2, poster = 2, sail = 3, map = 2, clam = 2,
  patch = 1, peg = 2, keg = 1, coin = 1, marked = 1, eye = 1,
  spyglass = 1, compass = 2}
local want, presses, by_stick, bot_double
local shop_plan, shop_tries, last_shop
local looked = 0
local function shop_input(V, P)
  local run = V.run
  if last_shop ~= run.shop then
    last_shop, shop_plan, shop_tries = run.shop, nil, 0
  end
  if not shop_plan then
    shop_tries = shop_tries + 1
    if shop_tries > 12 then shop_plan = {"sail"} return end
    -- what the bot thinks each shiny is worth
    local items, best, best_r = run.shop.items, nil, 0
    for k = 1, 3 do
      local it = items[k]
      if it.kind == "s" then
        local sh = G.SHINY[it.id]
        local v = BOT_LIKES[it.id] or 1
        if sh.cost <= run.pearls and v > best_r then best, best_r = k, v end
      end
    end
    -- a full chest: swap the least liked shiny for a better one
    local worst, worst_v = nil, 99
    for i, e in ipairs(run.chest) do
      local v = BOT_LIKES[e.id] or 1
      if v < worst_v then worst, worst_v = i, v end
    end
    if best and #run.chest < run.chest_max then
      shop_plan = {"buy", best}
    elseif best and worst and best_r > worst_v + 1 then
      shop_plan = {"sell", worst}
    else
      for k = 4, 5 do
        local it = items[k]
        if it.kind == "g" then
          local g
          for _, x in ipairs(G.GOODS) do if x.id == it.id then g = x end end
          if g.cost <= run.pearls - 2 then shop_plan = {"buy", k} break end
        end
      end
      if not shop_plan then
        if run.pearls >= 14 and run.shop.haggles < 2 then
          shop_plan = {"haggle"}
        else
          shop_plan = {"sail"}
        end
      end
    end
  end
  local what, k = shop_plan[1], shop_plan[2]
  local row, col
  if what == "buy" then row, col = 1, k
  elseif what == "sell" then row, col = 2, k
  elseif what == "haggle" then row, col = 3, 1
  else P.fire = true; return end    -- fire 1: to SET SAIL, then sail
  if V.shop_row > row then P.up = true
  elseif V.shop_row < row then P.down = true
  elseif V.shop_col > col then P.left = true
  elseif V.shop_col < col then P.right = true
  else
    P.fire2 = true                    -- fire 2: buy, sell or haggle
    if what ~= "sell" or shop_plan.fired then shop_plan = nil
    else shop_plan.fired = true end
  end
end

local function bot_input()
  local P = G.P
  for k in pairs(P) do P[k] = nil end
  local V = G.peek()
  if V.t % 2 == 1 then return end    -- (a press, then a rest)
  if V.scene == "table" then
    if V.phase == "hold" then
      if not want then
        want = allowed(bot_holds(V.hand, G.rules, V), V)
        presses = 0
        by_stick = math.random(2) == 1   -- the stick and fire 2, or keys
        looked = (#V.run.chest > 0 and math.random(6) == 1) and 1 or 0
      end
      if looked > 0 then
        looked = looked + 1
        if looked == 2 then P.down = true
        elseif looked == 3 then P.right = true
        else P.up = true; looked = 0 end
        return
      end
      for i = 1, 5 do
        if (V.held[i] or false) ~= want[i] and presses < 40 then
          presses = presses + 1
          if not by_stick then P.key = tostring(i)
          elseif V.cursor < i then P.right = true
          elseif V.cursor > i then P.left = true
          else P.fire2 = true end
          return
        end
      end
      P.fire = true                       -- fire 1 draws
      want = nil
    elseif V.phase == "result" then
      if V.port.sails > 0 and V.win == 0 and not V.port.twist.stud then
        P.up = true
      elseif V.win > 0 and V.win < 6 and math.random(4) == 1 then
        bot_double = true; P.fire = true  -- fire 1 asks, to double up
      elseif V.win > 0 and math.random(2) == 1 then
        bot_double = false; P.fire = true -- fire 1 asks, to take it
      else P.fire2 = true end             -- fire 2 takes it (or goes on)
    elseif V.phase == "ask" then
      -- DOUBLE UP? starts on TAKE THE WIN. (Fire 1 counts once the
      -- question has been up a moment.)
      if bot_double and V.ask == 1 then P.right = true
      else P.fire = true end
    elseif V.phase == "dbl" then
      P.key = tostring(math.random(2, 5))
    elseif V.phase == "dbl_show" then
      if V.win > 0 and V.win < 12 and V.round < 3
          and math.random(4) == 1 then
        bot_double = true; P.fire = true  -- double again, asked first
      else P.fire2 = true end
    end
  elseif V.scene == "shop" then
    shop_input(V, P)
  elseif V.t > 20 then
    if V.scene == "victory" then P.fire2 = true else P.fire = true end
  end
end

-- n voyages: how far each got. A voyage that runs on and on is
-- stuck.
local function voyages(n, draw_too)
  G.set_input(bot_input)
  local reached, wins, frames = {}, 0, 0
  local done = 0
  local last_scene
  local limit = 60 * 60 * 60     -- an hour of play
  local start_frame = 0
  while done < n do
    pause()
    update()
    if draw_too then draw(frames == 0) end
    frames = frames + 1
    local V = G.peek()
    if V.scene ~= last_scene then
      if V.scene == "over" or V.scene == "victory" then
        local r = V.run
        local s = (r.isle - 1) * 2 + r.stage
        reached[#reached + 1] = s
        if V.scene == "victory" then wins = wins + 1 end
        done = done + 1
      elseif last_scene == "title" then
        start_frame = frames
      end
      last_scene = V.scene
    end
    if frames - start_frame > limit then
      local V = G.peek()
      check(false, "a voyage was still going after an hour of play, in "
        .. V.scene .. " " .. tostring(V.phase) .. " (shop row "
        .. V.shop_row .. ", col " .. V.shop_col .. ")")
      break
    end
  end
  G.set_input(nil)
  return reached, wins, frames
end

-- (on a computer, a second argument plays that many voyages instead)
local N_VOYAGES = on_cart and 2 or math.tointeger(tonumber(arg and arg[2] or "")) or 60
local reached, wins, frames = voyages(N_VOYAGES, N_VOYAGES <= 60)
check(#reached == N_VOYAGES, "voyages finished: " .. #reached)
local hist = {}
for _, s in ipairs(reached) do
  local isle = (s + 1) // 2
  hist[isle] = (hist[isle] or 0) + 1
end
local line = {}
for i = 1, 9 do line[#line + 1] = i .. ":" .. (hist[i] or 0) end
if N_VOYAGES > 60 then
  -- where the voyages ended, port by port (a/b: tavern/captain)
  local ports, out = {}, {}
  for _, s in ipairs(reached) do ports[s] = (ports[s] or 0) + 1 end
  for s = 1, 17 do
    out[#out + 1] = ((s + 1) // 2) .. (s % 2 == 1 and "a" or "b") .. ":"
      .. (ports[s] or 0)
  end
  log("ports: " .. table.concat(out, " "))
end
log("voyages: " .. #reached .. ", won " .. wins .. ", ended on islands "
  .. table.concat(line, " ") .. " (" .. frames .. " updates)")

-- ---- the picture: two colours in each 8-pixel run ---------------
-- On a computer, the drawing functions paint a model of the screen,
-- and every run of 8 pixels that a draw() changed may have two
-- colours at most, as the console's bitmap mode allows. Letters are
-- solid 5x8 blocks here, which is stricter than the font.
if not on_cart then
  local px, touched = {}, {}
  for i = 0, 256 * 192 - 1 do px[i] = 0 end
  local function fill(x, y, w, h, c)
    for j = math.max(y, 0), math.min(y + h, 192) - 1 do
      for i = math.max(x, 0), math.min(x + w, 256) - 1 do
        px[j * 256 + i] = c
        touched[j * 32 + (i >> 3)] = true
      end
    end
  end
  local stubs = {}
  local paint = {
    cls = function(c) fill(0, 0, 256, 192, c or BLACK) end,
    rectfill = fill,
    rect = function(x, y, w, h, c)
      fill(x, y, w, 1, c); fill(x, y + h - 1, w, 1, c)
      fill(x, y, 1, h, c); fill(x + w - 1, y, 1, h, c)
    end,
    print = function(text, x, y, c, scale)
      text, scale = tostring(text), scale or 1
      for i = 1, #text do
        if text:sub(i, i) ~= " " then
          fill(x + (i - 1) * 6 * scale, y, 5 * scale, 8 * scale, c or WHITE)
        end
      end
    end,
    blit = function(im, x, y, fx, fy, c)
      for j = 1, im.h do
        local row = im.rows[fy and im.h + 1 - j or j]
        for i = 1, #row do
          local ch = row:sub(fx and #row + 1 - i or i, fx and #row + 1 - i or i)
          if ch ~= "." and ch ~= " " then fill(x + i - 1, y + j - 1, 1, 1, c) end
        end
      end
    end,
  }
  for name, f in pairs(paint) do stubs[name] = _G[name]; _G[name] = f end
  local bad, where = 0, nil
  G.set_input(bot_input)
  G.to_title()
  for n = 1, 20000 do
    update()
    draw(n == 1)
    for k in pairs(touched) do
      local base = (k // 32) * 256 + (k % 32) * 8
      local a, b = px[base], nil
      for i = 1, 7 do
        local c = px[base + i]
        if c ~= a and c ~= b then
          if b == nil then b = c
          else
            bad = bad + 1
            if not where then
              local V = G.peek()
              where = (k % 32) * 8 .. "," .. k // 32 .. " in " .. V.scene
                .. " " .. tostring(V.phase)
            end
            break
          end
        end
      end
      touched[k] = nil
    end
  end
  G.set_input(nil)
  for name, f in pairs(stubs) do _G[name] = f end
  check(bad == 0, bad .. " runs of 8 pixels had three colours, first at "
    .. tostring(where))
end

-- ---- a saved voyage comes back the same ------------------------
-- Play to a deal on island 2 or later, then load the save made just
-- before it: the same cards must come out. Then a save made at a
-- draw, and one at the bumboat.
local function play_until(f)
  local last
  for n = 1, 60 * 60 * 60 do
    pause()
    update()
    local V = G.peek()
    if f(V, last) then return V end
    last = V.scene .. "/" .. tostring(V.phase)
  end
  return nil
end
G.set_input(bot_input)
G.to_title()
local V = play_until(function(V, last)
  return V.scene == "table" and V.phase == "hold" and last == "table/deal"
    and V.port.used >= 2 and V.run.isle >= 2
end)
check(V ~= nil, "a voyage reached island 2 for the save check")
if V then
  local h1 = table.concat(V.hand, " ")
  local used, loot = V.port.used, V.port.loot
  local t = G.load_run()
  check(t and t.where == "table", "a voyage was saved at the table")
  if t then
    G.resume(t)
    local W = G.peek()
    check(table.concat(W.hand, " ") == h1, "the saved deal came back as "
      .. table.concat(W.hand, " ") .. ", not " .. h1)
    check(W.port.used == used and W.port.loot == loot,
      "the saved port came back")
  end
end
-- a voyage saved at the draw comes back at the next deal: that hand
-- is gone
V = play_until(function(V, last)
  return V.scene == "table" and V.phase == "draw" and last == "table/hold"
end)
check(V ~= nil, "a voyage reached a draw for the save check")
if V then
  local used, loot = V.port.used, V.port.loot
  local t = G.load_run()
  check(t and t.where == "table", "a voyage was saved at the draw")
  if t then
    G.resume(t)
    local W = G.peek()
    check(W.scene == "over" or W.scene == "won" or W.port.used == used + 1
      and W.port.loot == loot and W.phase == "deal",
      "a voyage saved at the draw came back in " .. W.scene .. " "
      .. tostring(W.phase))
  end
end
V = play_until(function(V) return V.scene == "shop" and V.t == 1 end)
check(V ~= nil, "a voyage reached the bumboat for the save check")
if V then
  local function stock(r)
    local t = {}
    for _, it in ipairs(r.shop.items) do t[#t + 1] = tostring(it.id) end
    return table.concat(t, " ") .. " " .. r.pearls
  end
  local before = stock(V.run)
  local t = G.load_run()
  check(t and t.where == "shop", "a voyage was saved at the bumboat")
  if t then
    G.resume(t)
    check(stock(G.peek().run) == before, "the saved bumboat came back")
  end
  -- a voyage saved before Roger came aboard (no version) is turned away
  local good = card_files["POKERRUN.SAV"] or ""
  local old, n = good:gsub("([{,])v=2,", "%1")
  check(n == 1 and G.load_run() ~= nil, "the save has a version")
  card_files["POKERRUN.SAV"] = old
  check(G.load_run() == nil, "a save from before version 2 was loaded")
  card_files["POKERRUN.SAV"] = good:gsub("([{,])v=2,", "%1v=1,")
  check(G.load_run() == nil, "a version 1 save was loaded")
  card_files["POKERRUN.SAV"] = good
end
G.set_input(nil)

-- the buttons at the table: fire 2 holds the card in the corners and
-- fire 1 draws. After a win, fire 2 takes it and fire 1 asks DOUBLE
-- UP? first, with TAKE THE WIN picked.
do
  -- buttons for n updates (1 if not given): a name, or a table of them
  local function step(b, n)
    local t = type(b) == "table" and b or {[b] = true}
    G.set_input(function()
      local P = G.P
      for k in pairs(P) do P[k] = nil end
      for k, v in pairs(t) do P[k] = v end
    end)
    for _ = 1, n or 1 do update(); draw(false) end
    G.set_input(bot_input)
  end
  local function phase() return G.peek().phase end
  local function a_win()
    G.set_input(bot_input)
    return play_until(function(V)
      return V.scene == "table" and V.phase == "result" and V.win > 0
    end)
  end
  G.set_input(bot_input)
  local V = play_until(function(V, last)
    return V.scene == "table" and V.phase == "hold" and last == "table/deal"
      and not V.port.twist.kraken
  end)
  check(V ~= nil, "a hand to try the buttons on")
  if V then
    local c = V.cursor
    local was = V.held[c] or false
    step("fire2")
    check((G.peek().held[c] or false) ~= was, "fire 2 didn't hold a card")
    step("fire2")
    check((G.peek().held[c] or false) == was, "fire 2 didn't let a card go")
    step("fire")
    check(G.peek().phase == "draw", "fire 1 didn't draw")
  end
  -- fire 2 takes a win
  V = a_win()
  check(V ~= nil, "a win for fire 2")
  if V then
    step("fire2")
    check(phase() == "count", "fire 2 after a win went to " .. phase())
  end
  -- fire 1 asks, starting on TAKE THE WIN, and fire 2 there takes it
  V = a_win()
  check(V ~= nil, "a win for fire 1")
  if V then
    step("fire")
    check(phase() == "ask", "fire 1 after a win went to " .. phase())
    check(G.peek().ask == 1, "the question didn't start on TAKE THE WIN")
    step("fire2")
    check(phase() == "count", "fire 2 in the question went to " .. phase())
  end
  -- mashing fire 1 after a win takes it, and never doubles up
  for _ = 1, 3 do
    V = a_win()
    if V then
      local n, doubled, took = 0, false, false
      G.set_input(function()
        local P = G.P
        for k in pairs(P) do P[k] = nil end
        n = n + 1   -- 15 presses a second, two updates down, two up
        if n % 4 == 1 then P.fire, P.fire_down = true, true
        elseif n % 4 == 2 then P.fire_down = true end
      end)
      for _ = 1, 200 do
        update(); draw(false)
        local ph = phase()
        if ph == "dbl" then doubled = true end
        if ph == "count" then took = true break end
      end
      G.set_input(bot_input)
      check(not doubled, "mashing fire 1 doubled up")
      check(took, "mashing fire 1 didn't take the win")
    end
  end
  -- a fire 1 press from before the question, held or bouncing, does
  -- nothing. Fire 1 does what's picked once it's been let go.
  V = a_win()
  check(V ~= nil, "a win for a held fire 1")
  if V then
    step("fire")
    step("right")
    check(G.peek().ask == 2, "the stick didn't move to DOUBLE UP")
    step("fire")
    check(phase() == "ask", "a quick second fire 1 (a bounce) answered")
    step({fire = true, fire_down = true}, 60)
    check(phase() == "ask", "a held fire 1 answered the question")
    step({}, 2)
    step("fire")
    check(phase() == "dbl", "fire 1 on DOUBLE UP went to " .. phase())
  end
  -- after a double up that wins, fire 1 asks again (DOUBLE AGAIN?) and
  -- fire 2 takes it
  local asked, took2 = false, false
  for _ = 1, 80 do
    if asked and took2 then break end
    V = a_win()
    if not V then break end
    step("fire"); step({}, 12); step("right"); step("fire")
    if phase() == "dbl" then
      step({key = "2"})
      local W = G.peek()
      if W.phase == "dbl_show" and W.win > 0 and W.round < 3 then
        if not asked then
          step("fire")
          check(phase() == "ask" and G.peek().ask == 1,
            "fire 1 after a double-up win went to " .. phase())
          step({}, 12); step("fire")
          check(phase() == "count", "fire 1 on TAKE THE WIN went to " .. phase())
          asked = true
        else
          step("fire2")
          check(phase() == "count", "fire 2 after a double-up win went to "
            .. phase())
          took2 = true
        end
      end
    end
  end
  check(asked and took2, "no double-up wins to try")

  -- the same through the real buttons, read with btn and btnp. Fire 1
  -- held from the win screen, bouncing while held and as it's let go,
  -- doesn't answer. Then Enter on a keyboard, held with key repeat.
  local down, hit = {}, {}
  local old_btn, old_btnp, old_key = _G.btn, _G.btnp, _G.key
  _G.btn = function(b) return down[b] or false end
  _G.btnp = function(b) local h = hit[b]; hit[b] = nil; return h or false end
  _G.key = function(k) return down[k] or false end
  local function tick(n)
    for _ = 1, n or 1 do update(); draw(false) end
  end
  V = a_win()
  check(V ~= nil, "a win for the real buttons")
  if V then
    G.set_input(nil)
    down.fire, hit.fire = true, true
    tick()
    check(phase() == "ask", "btn fire 1 after a win went to " .. phase())
    hit.right = true; tick()
    check(G.peek().ask == 2, "btnp right didn't move to DOUBLE UP")
    for i = 1, 60 do
      if i % 15 == 0 then hit.fire = true end
      tick()
    end
    check(phase() == "ask", "a held, bouncing fire 1 answered the question")
    down.fire = false; tick()
    down.fire, hit.fire = true, true; tick()
    check(phase() == "ask", "a bounce as fire 1 was let go answered")
    down.fire = false; tick(2)
    down.fire, hit.fire = true, true; tick()
    check(phase() == "dbl", "btn fire 1 on DOUBLE UP went to " .. phase())
    down.fire = false
    G.set_input(bot_input)
  end
  V = a_win()
  check(V ~= nil, "a win for Enter")
  if V then
    G.set_input(nil)
    down["return"] = true; keypressed("return"); tick()
    check(phase() == "ask", "Enter after a win went to " .. phase())
    for i = 1, 40 do
      if i % 5 == 0 then keypressed("return") end
      tick()
    end
    check(phase() == "ask", "a held Enter answered the question")
    down["return"] = false; tick(2)
    down["return"] = true; keypressed("return"); tick()
    check(phase() == "count", "Enter on TAKE THE WIN went to " .. phase())
    down["return"] = false
    G.set_input(bot_input)
  end
  _G.btn, _G.btnp, _G.key = old_btn, old_btnp, old_key
end
G.set_input(nil)

-- pressing only fire 1 keeps the game going: it plays hands, leaves
-- the bumboat, walks the plank and starts again
do
  local n, seen = 0, {}
  G.set_input(function()
    local P = G.P
    for k in pairs(P) do P[k] = nil end
    n = n + 1
    if n % 2 == 0 then P.fire = true end
  end)
  card_files["POKERRUN.SAV"] = nil
  G.to_title()
  local trail = {}
  for u = 1, 30000 do
    pause()
    update()
    local sc = G.peek().scene
    if trail[#trail] ~= sc then trail[#trail + 1] = sc; seen[sc] = true end
    if seen.over and #trail > 12 then
      log("fire 1 alone: " .. u .. " updates, " .. table.concat(trail, " "))
      break
    end
  end
  G.set_input(nil)
  for _, sc in ipairs{"shop", "port", "table", "over", "title"} do
    check(seen[sc], "fire 1 alone never got to " .. sc .. ": "
      .. table.concat(trail, " ", 1, math.min(#trail, 12)))
  end
  check(#trail > 12, "fire 1 alone got stuck: " .. table.concat(trail, " "))
end

-- the title's menu leads to how to play, and back
do
  -- (with no saved voyage the menu is NEW VOYAGE, HOW TO PLAY)
  local presses = {"down", "fire", "fire", "fire", "fire"}
  local i, seen = 0, {}
  G.set_input(function()
    local P = G.P
    for k in pairs(P) do P[k] = nil end
    i = i + 1
    local b = presses[i // 10]
    if b and i % 10 == 0 then P[b] = true end
  end)
  card_files["POKERRUN.SAV"] = nil
  G.to_title()
  for n = 1, 80 do
    update(); draw(n == 1)
    local sc = G.peek().scene
    if seen[#seen] ~= sc then seen[#seen + 1] = sc end
  end
  G.set_input(nil)
  local trail = table.concat(seen, " ")
  check(trail == "title help title", "the menu went " .. trail)
end
-- saves that make no sense are left alone
for _, bad in ipairs{"return {isle = 'x'}", "return (", "error('no')",
    "return {isle = 2, deck = {}, where = 'table'}", ""} do
  card_files["POKERRUN.SAV"] = bad
  check(G.load_run() == nil, "a bad save was loaded: " .. bad)
end
check((G.save_size or 0) < 4000, "a save was " .. tostring(G.save_size)
  .. " bytes")
log("biggest save: " .. tostring(G.save_size) .. " bytes")
_G.file = real_file

local summary = string.format("poker test: %d checks, %d failed",
  checks, failures)
log(summary)
return summary
end

if not on_cart then
  all_checks()
  if failures > 0 then error("poker test failed") end
else
  local run_checks = coroutine.create(all_checks)
  local summary
  -- (_G: update and draw are the game's, as locals, up here)
  function _G.init() end
  function _G.update()
    if summary then return end
    local ok, r = coroutine.resume(run_checks)
    if not ok then
      summary = "poker test stopped: " .. tostring(r)
      failures = failures + 1
    elseif coroutine.status(run_checks) == "dead" then
      summary = r
    end
    if summary then
      menu_note(failures == 0 and "poker test passed" or "poker test FAILED")
    end
  end
  function _G.draw()
    cls()
    print(summary or "poker test running", 8, 8,
      summary and (failures == 0 and GREEN or RED) or WHITE)
    local y = 24
    for _, f in ipairs(fail_list) do
      for i = 1, #f, 42 do print(f:sub(i, i + 41), 0, y, WHITE); y = y + 8 end
      y = y + 4
    end
  end
end
