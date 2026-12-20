# 🪨 Skip a Rock for Sea Creatures

A Roblox simulator: skip rocks across the water, tap at the right moment to keep them skipping, and catch rarer sea creatures the farther you go.

## How to open it (easiest)
1. Install **Roblox Studio** from [create.roblox.com](https://create.roblox.com) and log in.
2. Double-click **`SkipARock.rbxl`** (or in Studio: File → Open from File).
3. Press **Play** (F5). The whole map, UI and game are built by code when it starts.

To try it with friends in Studio: **Test → Clients and Servers → 2 Players → Start**.

## How to play
- Walk to the end of the **dock** (yellow circle).
- **Hold THROW** (or hold **F**). The charge bar sweeps up and down, so let go when it's full.
- When the rock hits the water a ring closes in. **Tap** (click, tap the screen, or Space) as the ring hits the circle:
  - **PERFECT** = +30% distance, **GOOD** = +15%, a **miss** = the rock sinks.
- Where it sinks decides your catch: Pond → Lake → Sea → Deep Ocean → The Abyss → Space Ocean.
- Your best creatures go in your **Aquarium** and earn coins every second, even offline.
- Stand on a **gym pad** and press **TRAIN** to gain Power. Better pads need more Power.
- Buy better **rocks** in the Shop (more distance, more skips). **Rebirth** for a permanent multiplier.
- **Playtime gifts:** a new gift unlocks every 5 minutes for the first hour (12 in total). Each is better than the last: coins that grow with your income, Power, luck boosts, and at 60 minutes a guaranteed **Golden Legendary** creature. Gifts reset when you rejoin, and the 🎁 button shows a countdown and how many are ready.
- Every 10 minutes: **Golden Tide** gives the whole server x3 luck for 2 minutes.
- Codes to try: `RELEASE`, `SKIPPY`, `SPLASH`.

## Before you publish
1. **File → Publish to Roblox** to create the game.
2. **Turn on saving:** Game Settings → Security → *Enable Studio Access to API Services* (so DataStores work in Studio too).
3. **Game passes:** create them in the Creator Dashboard (2x Coins, 2x Power, Auto Train, Lucky Charm, Big Aquarium), then paste their IDs into `src/shared/Config.luau` → `Config.GamePasses`.
4. Test on **mobile**: Studio → Test → Device emulator (most Roblox players are on phones).

## Thumbnail & icon
Ready to upload in **`art/`**: `thumbnail-1920x1080.png` (Creator Dashboard → your game → Places → Thumbnails) and `icon-512.png` (→ Icon).
They're real 3D scenes built in code (Three.js, in `art/3d/`) in the style of the top simulator thumbnails: a big avatar, a huge number, a rainbow rarity word and the payoff creature. No AI image generator is involved. To change and re-export: `cd art/3d && npm install`, serve the folder (`python3 -m http.server 8765`), then `node shot.js thumbnail.html out.png 1920 1080` (needs Playwright).

## Changing the game
Every number lives in **`src/shared/Config.luau`**: zones, rocks, creatures, income, prices, pads, rebirth cost, event timing, codes and game pass IDs. Change a number, rebuild, and play.

## Project layout (Rojo)
```
src/shared/   → ReplicatedStorage.Shared   (Config + Formulas, used by both sides)
src/server/   → ServerScriptService.Server (data, throws, shop, map, events)
src/client/   → StarterPlayerScripts.Client (HUD, menus, the throw + tap system)
tests/        → math tests: `lune run tests/formulas.test.luau`
```

### Editing with Rojo (optional, for VS Code + git)
```bash
rojo serve
```
Then in Studio install the Rojo plugin and click **Connect**. To rebuild the place file:
```bash
rojo build -o SkipARock.rbxl
```

## How it stays fair
The server decides every result: distance, catch, coins and purchases. It also checks that throws can't happen too fast, that you're actually at the dock or on a gym pad, and how many skips your rock allows. A hacked client can't just claim a Galaxy Whale.
