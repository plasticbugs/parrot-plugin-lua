Changes since 0.1.8:

- `cls()` and filled boxes are about 8 times quicker, so a script that redraws the whole screen each frame has more time for its game.
- `lines()` draws a whole shape from a list of points in one call, and can turn and size it.
- `volume()` turns a sound up or down while it plays, so it can fade out.
- New example: Pieces of Eight, a pirate video poker game with a voyage to win. It's `lua/examples/poker.lua`.
- Scripts live in `/Lua` on the card now (it was `/LUA`). Folder names match in any case, so a card with `/LUA` keeps using it.
- The Switch 2 Pro Controller works, plugged in with a cable.
- New USB pads work as soon as the cart's firmware knows them (firmware 1.17 and later), without a new version of this plugin.
- When the cart's light is turned off in the menu (firmware 1.18), it stays off while a script runs.
- Files stored on the card in more than 1,024 pieces open now.

Source: https://github.com/plasticbugs/parrot-plugin-lua/tree/v0.1.10
