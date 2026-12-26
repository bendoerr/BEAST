<p align="center">
  <img src="docs/brand/beast-wordmark.svg" width="500" alt="BEAST: Bendo's Extension And Script Toolkit, a Planet Zoo 2 modding framework">
</p>

<h3 align="center">Unleash the ecosystem.</h3>

<p align="center">
  <a href="#install">Install</a> ·
  <a href="#if-something-looks-wrong">Something wrong?</a> ·
  <a href="#for-modders">For modders</a> ·
  <a href="#ai-disclosure">AI disclosure</a>
</p>

**Did another mod ask you to install BEAST?** Then you're in the right place. BEAST gives mods a shared way into the game's user interface, so you can run several at once. It adds nothing to the game by itself: the features come from the mods that use it.

- **Your game plays the same.** With only BEAST installed, all you'll see is a small version line on the main menu.
- **Your zoo saves aren't touched.** BEAST never writes to them. Mods can use it to keep their settings in your player profile (separate from your save file), but on its own it stores nothing.
- **It looks out for your game.** If BEAST can't start, say after a game update, your game still launches with its normal screens and a message lets you know. While you play, BEAST does its best to catch errors, its own and other mods', before they can crash your game.
- **It's easy to remove.** It's one folder, and you can delete it whenever the game is closed.
- **Nothing is hidden.** BEAST is free, it never goes online, and all of its code is here for anyone to read.

## BEAST Ecosystem

| &nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; | GitHub | Nexus | What it does |
|:---:|---|---|---|
| <img src="https://raw.githubusercontent.com/bendoerr-planetzoo2-mods/BEAST/main/docs/brand/beast-paw.svg" width="40" height="40" alt=""> | [BEAST](https://github.com/bendoerr-planetzoo2-mods/BEAST) | Soon | **Unleash the ecosystem.** UI/UX Modding Framework and Loader. Lets mods share the game's screens. |
| <img src="https://raw.githubusercontent.com/bendoerr-planetzoo2-mods/TradeCenterMaster/main/docs/brand/tcm-icon.svg" width="40" height="40" alt=""> | [Trade Center Master](https://github.com/bendoerr-planetzoo2-mods/TradeCenterMaster) | Soon | **Master the market.** Discover market insights, list, trade, release and reprice your animals in bulk. |
| <img src="https://raw.githubusercontent.com/bendoerr-planetzoo2-mods/ZooBreedingMaster/main/docs/brand/zbm-icon.svg" width="40" height="40" alt=""> | [Zoo Breeding Master](https://github.com/bendoerr-planetzoo2-mods/ZooBreedingMaster) | Soon | **Master the family tree.** Plans each species' breeding and makes the moves, when you say so or by itself. |
| <img src="https://raw.githubusercontent.com/bendoerr-planetzoo2-mods/ReleaseGroupMaster/main/docs/brand/rgm-icon.svg" width="40" height="40" alt=""> | [Release Group Master](https://github.com/bendoerr-planetzoo2-mods/ReleaseGroupMaster) | Soon | **Master the return to the wild.** Optimize, pack and automate release groups. |
| <img src="https://raw.githubusercontent.com/bendoerr-planetzoo2-mods/GeneLensMaster/main/docs/brand/glm-icon.svg" width="40" height="40" alt=""> | [Gene Lens Master](https://github.com/bendoerr-planetzoo2-mods/GeneLensMaster) | Soon | **Master the gene pool.** Discover the game's hidden genetics. |

## Install

> [!NOTE]
> **Questions or trouble?** Come and ask on [Discord](https://discord.gg/xZvnJqwAX9).

> [!CAUTION]
> **Compatibility:** Mods that add, remove or change parts of the game's interface aren't compatible with BEAST, or usually with each other, unless they're built to be. Each one takes over a whole game screen, so only one can have it. That's the problem BEAST was built to fix. If you install one anyway, the mods that use BEAST stay off on that screen.

> [!NOTE]
> There's no download yet. BEAST 0.1 works in the game, but it hasn't been released.

1. Close the game.
2. Open the game's folder. In Steam, right-click Planet Zoo 2, then **Manage** > **Browse local files**.
3. Put the `BEAST` folder in `Win64\ovldata`. Put the mods that need it in the same place.
4. Start the game. The line at the bottom left of the main menu names the mods that loaded.

**Updating?** Replace the old `BEAST` folder with the new one. Don't keep both.

**Removing it?** Close the game and delete the `BEAST` folder. The mods that need it will stop loading. Any settings they saved stay in your player profile, unused.

## If something looks wrong

> [!NOTE]
> **Questions or trouble?** Come and ask on [Discord](https://discord.gg/xZvnJqwAX9).

- **A mod isn't showing up.** The line at the bottom left of the main menu also names mods that were skipped or failed, and says why one was skipped.
- **A message says BEAST's mods are off.** The game was probably updated, or another mod has replaced the same screen. You can keep playing with the game's own screens.
- **Found a bug in BEAST?** You can also [open an issue](https://github.com/bendoerr-planetzoo2-mods/BEAST/issues) or talk to me on [Discord](https://discord.gg/xZvnJqwAX9), I'll see the Discord messages long before I see an open GitHub issue.

That's all you need to play. Everything below is for people who make mods.

---

# For modders

BEAST lets your mod share the game's screens and code with everyone else's. You sign up with a few lines of Lua, then write ordinary JavaScript and CSS.

[How it works](#how-it-works) · [Your first mod](#your-first-mod) · [What you can do](#what-you-can-do) · [Developer tools](#developer-tools) · [Build from source](#build-from-source) · [Read more](#read-more)

> [!WARNING]
> BEAST is at 0.1. Expect parts of it to change before 1.0.

## How it works

A Planet Zoo 2 mod normally gets onto a game screen by replacing the whole page with its own copy. Two mods that want the same screen can't both have it: only the last one to load shows up. BEAST replaces the page once, then gives every mod its place on it.

<p align="center">
  <img src="docs/brand/how-beast-works.svg" width="840" alt="Without BEAST, mods A, B and C each replace the game screen and only mod C shows. With BEAST, all three load through it and all three show.">
</p>

It does the same for the game's Lua, where mods would otherwise wrap the same functions.

- **Load order doesn't matter.** BEAST collects every mod first, then loads them.
- **Errors stay contained.** BEAST catches each mod's errors. If part of a mod keeps failing, BEAST switches that part off and the others carry on.
- **Versions are checked.** Say which BEAST you need. A mod for 0.1 runs on any later 0.x, but not on 1.0.
- **Page-replacing mods aren't supported.** If a mod takes a screen itself, BEAST's mods are off on that screen, and BEAST tells the player.

## Your first mod

A mod is a folder with a little Lua to sign up, and JavaScript and CSS for what the player sees. This one puts a label on every animal in Animal Trading & Storage:

```
HelloZoo/
├─ Main/
│  └─ database.hellozooluadatabase.lua
└─ UI/UIGameface/js/mods/hellozoo/
   └─ hub.js
```

**`database.hellozooluadatabase.lua`** tells BEAST about the mod:

```lua
local global = _G
local table  = global.table      -- take what you need before module(...)

local Database = module(...)

local BEASTEntry = {
    AddBEASTMod = function(add)
        add({
            name       = "HelloZoo",
            version    = "0.1.0",
            needsBEAST = "0.1",
            overlay    = "HelloZoo/UI/HelloZooUI",
            hub        = { scripts = { "js/mods/hellozoo/hub.js" } },
        })
    end,
}

Database.AddContentToCall = function(content)
    table.insert(content, BEASTEntry)
end
```

**`hub.js`** draws the label. BEAST keeps it on the right animal while the player sorts and scrolls:

```js
import { addRowBadge } from '/js/beast/rows.js';

addRowBadge({
    mod: 'HelloZoo',
    id: 'appeal',
    screens: ['market', 'storage'],
    fields: ['appeal'],
    render(row) {
        const label = document.createElement('div');
        label.className = 'BEAST_chip';
        label.textContent = `Appeal ${row.get('appeal')}`;
        return label;
    },
});
```

[Build it](#build-from-source) with `--src HelloZoo`, and copy the result to `Win64\ovldata` beside BEAST.

## What you can do

| You want to | Use |
|---|---|
| Add scripts and styles to the trade centre and main menu, or to a zoo | `hub` and `park` when you sign up |
| Put labels on the rows for animals | `addRowBadge` from `/js/beast/rows.js` |
| Read the Market, Storage or a zoo's animals | `subscribe` from `/js/beast/data.js` |
| Add something to one of the game's own panels | `addComponentHook` from `/js/beast/hooks.js` |
| Add a button to the zoo's toolbar | `addToolbarButton` from `/js/beast/hooks.js` |
| Open a page of your own | `pages` when you sign up, then `mod.pages.get(name)` |
| Offer settings, on a page BEAST draws for you | `settings` when you sign up |
| Remember things between sessions | `store` when you sign up |
| Run code every frame, within a time limit | `tick` when you sign up |
| Know when a zoo or the trade centre opens and closes | `onWorld` when you sign up |
| Run code before, after or around a game function | `AddBEASTHooks`, beside `AddBEASTMod` |
| Hear the game server's errors | `AddServerErrorListener`, on what `add` returns |

The comment at the top of each file in [`packs/BEAST`](packs/BEAST) explains its part in full, with examples.

## Developer tools

- **[BEAST Debug](packs/BEASTDebug)** adds a panel to the game with BEAST's log, every mod's status and a profiler that times each mod's code. One button copies it all.
- **[BEAST Console](packs/BEASTConsole)** is a JavaScript console inside the game.

Both are ordinary mods, built and installed the same way. When you report a problem with BEAST, press **Copy** in BEAST Debug and paste the result into [the issue](https://github.com/bendoerr-planetzoo2-mods/BEAST/issues).

## Build from source

You need Windows, Python and [cobra-tools](https://github.com/OpenNaja/cobra-tools) with its Python packages installed.

```powershell
python tools\build_pack.py --cobra-tools C:\path\to\cobra-tools --src packs\BEAST --out build
```

Then copy `build\BEAST` to the game's `Win64\ovldata` folder, with the game closed.

The builder checks your Lua before packing it, because the game drops a mod with a Lua mistake without saying a word.

<details>
<summary>Run the tests</summary>

You don't need the game for these. Run them from the repo's root, with Node 22 or newer, Lua 5.3 and Python:

```powershell
node --test "tests/**/*.test.mjs"
lua5.3 tests/test_core.lua
python tests/test_check_game_update.py
```

Each `tests/test_*.lua` file is its own test.

</details>

## Read more

- [The full spec](docs/2026-12-01%20Initial%20Spec.md): BEAST's design, and the facts about the game behind it
- [Test reports from inside the game](docs/experiments)
- [How mod screens should look](DESIGN.md)
- [Brand files and colours](docs/brand)

---

## AI Disclosure

### What AI costs the planet

Planet Zoo 2 is a game that encourages conservation, and I use AI to make mods for it. AI runs in data centers that use a lot of electricity and water. Much of that electricity still comes from [burning fossil fuels](https://www.iea.org/reports/energy-and-ai/energy-supply-for-ai). That's bad for the climate and it's bad for animals. If that's why you don't like seeing AI in a Planet Zoo mod, I get it, and I think it's a fair reason to skip this one.

I still use AI, and I don't know what my share of the damage is. In December 2026 I started donating $100 a month to the [Renewable Energy Wildlife Institute](https://rewi.org). They fund and do research on building wind and solar without hurting wildlife, like stopping turbines when eagles or bats are near. I don't think a donation cancels anything out. It just seemed like the right place to start.

If you want to help too:

- **Go to a local hearing.** It's free. Clean energy projects often need local approval, and the folks who support them often don't show up.
- **Support a group that gets folks there.** [Greenlight America](https://www.greenlightamerica.org) does this across the US. A local group is great too.
- **Help protect wildlife near wind and solar.** [Donate to REWI](https://rewi.org/get-involved/donate/).

### How AI is used here

**AI wrote most of the code and documentation in BEAST. I directed all of it.**

I've been a software engineer for 20 years, and software craftsmanship is what I've built my name on. I won't put that name on anything that doesn't meet the standards I've held my whole career. That includes BEAST.

So no, it isn't vibe coded. Vibe coding tends to chase one thing, "it works", at the cost of everything else. I hold BEAST to four: it has to work, perform well, be good to use and be maintainable.

I work with AI the way a principal engineer works with junior engineers. I'm involved in every part of the project: I set the direction, make the calls and decide when something is good enough. I leave the typing to the AI, and it's very fast at it.

If the past year of AI has taught me anything, it's that the value of my work is in the outcome, and for me the outcome is more than "it works".

## License

[MIT license](LICENSE) · [Acknowledgments](ACKNOWLEDGMENTS.md)

BEAST is unofficial and isn't affiliated with Frontier Developments.
