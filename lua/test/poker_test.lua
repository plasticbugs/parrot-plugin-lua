-- poker_test.lua: checks for lua/examples/poker.lua.
--
-- It checks the hand evaluator against fixed hands of every kind
-- and against a slow reference that tries every card in place of
-- each wild one.
--
-- It runs in plain Lua 5.4 built with LUA_32BITS (as on the cart):
--   lua lua/test/poker_test.lua lua/examples/poker.lua
-- or as a Lua script, with the examples folder beside it on the
-- card (/examples/poker.lua) or poker.lua in the same folder.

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
  _G.image = function(rows) return {w = #rows[1], h = #rows} end
  _G.btn = function() return false end
  _G.btnp = function() return false end
  _G.keypad = function() return nil end
  _G.keypadp = function() return nil end
  _G.key = function() return false end
  _G.pad = function() return nil end
  _G.time = function() return 0 end
  _G.frame = function() return 0 end
  _G.mem = function() return 0, 0 end
  _G.file = {
    save = function() error("no card") end,
    load = function() return nil end,
  }
  for i, n in ipairs{"BLACK", "GREEN", "LIGHT_GREEN", "DARK_BLUE",
      "BLUE", "DARK_RED", "CYAN", "RED", "LIGHT_RED", "DARK_YELLOW",
      "YELLOW", "DARK_GREEN", "MAGENTA", "GRAY", "WHITE"} do
    _G[n] = i
  end
end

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
local H = G.HAND

local failures, checks = 0, 0
local function check(ok, what)
  checks = checks + 1
  if not ok then
    failures = failures + 1
    if failures <= 20 then log("FAIL: " .. what) end
  end
end

-- ---- cards from text: "AS KH 10D 2C W" -------------------------
local RANK = {J = 11, Q = 12, K = 13, A = 14, W = 16}
local SUIT = {S = 0, H = 1, D = 2, C = 3}
local function cards(s)
  local h = {}
  for word in s:gmatch("%S+") do
    if word == "W" then h[#h + 1] = G.PARROT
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
  -- parrots (wild)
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
  -- a parrot when nothing is wild matches nothing at all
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

-- random hands from a deck with parrots, under random rules
G.srand(20261212)
local rnd = G.rnd
local deck = G.new_deck()
deck[#deck + 1] = G.PARROT
deck[#deck + 1] = G.PARROT
local kinds = {}
local N = on_cart and 400 or 6000
for n = 1, N do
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
-- then, uses a spare sail and looks at its nest, so every part of
-- the game gets played.
local BOT_LIKES = {spot = 6, rum = 5, glass = 4, horn = 3, feather = 3,
  tooth = 4, shanty = 4, bottle = 4, herring = 3, ink = 3, crown = 3,
  tattoo = 3, eight = 5, deuce = 5, jacks = 4, limbo = 4, pump = 5,
  cat = 4, barnacle = 3, chalk = 2, hooks = 3, stool = 2, ladder = 2,
  kipper = 2, bunk = 2, poster = 2, sail = 3, tin = 2, clam = 2,
  patch = 1, peg = 2, keg = 1, coin = 1, marked = 1, eye = 1,
  spyglass = 1, compass = 2}
local want, presses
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
        if sh.cost <= run.crackers and v > best_r then best, best_r = k, v end
      end
    end
    -- a full nest: swap the least liked shiny for a better one
    local worst, worst_v = nil, 99
    for i, e in ipairs(run.nest) do
      local v = BOT_LIKES[e.id] or 1
      if v < worst_v then worst, worst_v = i, v end
    end
    if best and #run.nest < run.nest_max then
      shop_plan = {"buy", best}
    elseif best and worst and best_r > worst_v + 1 then
      shop_plan = {"sell", worst}
    else
      for k = 4, 5 do
        local it = items[k]
        if it.kind == "g" then
          local g
          for _, x in ipairs(G.GOODS) do if x.id == it.id then g = x end end
          if g.cost <= run.crackers - 2 then shop_plan = {"buy", k} break end
        end
      end
      if not shop_plan then
        if run.crackers >= 14 and run.shop.haggles < 2 then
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
  else P.fire2 = true; return end
  if V.shop_row > row then P.up = true
  elseif V.shop_row < row then P.down = true
  elseif V.shop_col > col then P.left = true
  elseif V.shop_col < col then P.right = true
  else
    P.fire = true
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
        looked = (#V.run.nest > 0 and math.random(6) == 1) and 1 or 0
      end
      if looked > 0 then
        looked = looked + 1
        if looked == 2 then P.down = true
        elseif looked == 3 then P.right = true
        else P.up = true; looked = 0 end
        return
      end
      for i = 1, 5 do
        if (V.held[i] or false) ~= want[i] and presses < 10 then
          presses = presses + 1
          P.key = tostring(i)
          return
        end
      end
      P.fire2 = true
      want = nil
    elseif V.phase == "result" then
      if V.port.sails > 0 and V.win == 0 and not V.port.twist.stud then
        P.up = true
      elseif V.win > 0 and V.win < 6 and math.random(4) == 1 then P.fire = true
      else P.fire2 = true end
    elseif V.phase == "dbl" then
      P.key = tostring(math.random(2, 5))
    elseif V.phase == "dbl_show" then
      P.fire2 = true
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

local summary = string.format("poker test: %d checks, %d failed",
  checks, failures)
log(summary)
if on_cart then
  menu_note(failures == 0 and "poker test passed" or "poker test FAILED")
  function update() end
  function draw()
    cls()
    print(summary, 8, 8, failures == 0 and GREEN or RED)
  end
  function init() end
end
if not on_cart and failures > 0 then error("poker test failed") end
