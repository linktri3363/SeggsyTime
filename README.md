> [!CAUTION]
> # 🛑 DO NOT CONTACT ME IN GAME ABOUT THIRD-PARTY CONTENT OR ADD-ONS 🛑
> **This means no tells, no party chat, no linkshell chat. Do not bring it up in game at all.**

# SeggsyTime

An Odyssey helper for FFXI (Windower 4). It picks up your moglophone, Moglophone IIs and amplifiers from the moogle for you. It also queues and enters at the Veridical Conflux, uses an amplifier in Sheol Gaol, swaps your weapon to whatever your target is weakest to, and can target the next mob for you.

Part of the LinkUI family (EnemyBar2, Hub, Trusts2, WhereisDI and others): it uses the same window style and the same snap-together One-Touch Buttons.

## Install

1. Copy the `SeggsyTime` folder into `Windower4/addons/`.
2. `//lua load seggsytime` (or add it to `scripts/init.txt`).
3. Click the gold **ST** button, or type `//st`.

## What it does

### In Rabao (automatic, can be turned off)
Stand still next to the Odyssey moogle for a couple of seconds and SeggsyTime handles it for you. The menu never opens.

| | When |
|---|---|
| **Moglophone** | You don't have one and your 20 hours are up. If the moogle says it's too early, SeggsyTime remembers how long is left. |
| **Moglophone II** | You have fewer than 3 and enough segments (3,000 each). |
| **Amplifiers** | You have fewer than 3 (counting every bag), more than 13,500 segments, and a free inventory slot. Afterwards it runs `//get "Moogle Amplifier" all` (needs Itemizer; turn this off in settings with `get_amps`). |

Automation pauses whenever you talk to the moogle yourself, and starts again once you move.

### At the Veridical Conflux (on demand)
The **Sheol A / B / C / Gaol** buttons queue you. **Enter** takes you in once your queue is ready. The same actions are available as `//st sheola`, `sheolb`, `sheolc`, `gaol` and `enter`.

### Inside Sheol Gaol
When you enter a boss chamber (a Moglophone II is used up) and you don't have an amplifier's effect, SeggsyTime uses a Moogle Amplifier for you. It skips this in the lobby, waits a few seconds to be sure, and retries if the first try fails. Turn it off and you get a chat alert and a sound instead.

### Inside Sheol A / B / C
- **Weapon swap** (off by default): when you target a mob, SeggsyTime checks its slashing, piercing and blunt resistances. If another type is clearly better than your current weapon's, it asks GearSwap for the weapon mode you picked for that type. Above 1000 TP it waits for your weapon skill so your TP isn't lost. It never swaps on PLD or RUN.
  ```
  //st weapon slashing Naegling
  //st weapon piercing Gungnir
  //st weapon blunt Maxentius
  //st aws on
  ```
  It sends `gs c set weapons <mode>` (the Selindrile / Sel-Include command). Use `aws.command` in the settings file to change it.
- **Targeting**: **Press** mode (default) targets the best next mob when you press a key, e.g. `//bind f9 st target`. **Auto** mode targets the next one the moment yours dies. Either way it skips mobs using Invincible or Perfect Dodge. There are six orders to choose from (NMs, Agon mobs, everything else). Out of the box, "everything else" means Nostos mobs; change it with `//st target keywords ...`.

### Anywhere else: "Seggs with everyone!"
A fourth targeting mode that works outside Odyssey too. Pick it in the window (**Targeting**) or type `//st target mode everyone`.

- When your target dies, it targets the **nearest mob with the same name**.
- `//st target` (or your bound key) moves to the nearest other mob with the same name as your target. With nothing targeted, it goes for the last kind you killed, or the closest monster if there are none.
- It skips mobs claimed by anyone outside your party or alliance, names on your ignore list, and mobs using Invincible or Perfect Dodge.
- `target distance` (15 yalms) and `target height` (3 yalms) apply. On hilly ground, raise the height: `//st target height 8`. Target order and keywords don't apply.
- In Sheol A / B / C it works exactly like **Auto**, so you can leave it on.

## Learn mode: if Square Enix changes a menu

SeggsyTime ships with the menus as they are today. If one changes, the automatic pickups stop and SeggsyTime tells you in chat. To teach it the new menu:

```
//st learn amps 2        (then buy 2 amplifiers from the moogle yourself)
```

When you finish, it saves what your game sent to `data/learned.lua` and uses that from then on. Counts you chose are worked out automatically, so after learning with 2, buying 1 or 3 also works. You can teach `mog`, `mog2 <n>`, `amps <n>`, `queue <1-4>` and `enter`. `//st recipes` shows which menus are learned and which are built in. `//st forget <name>` goes back to the built-in menu.

## Commands

`//st` (or `//seggsytime`, `//seggsy`)

| Command | |
|---|---|
| `//st` | Open / close the window |
| `mog`, `mog2 [n]`, `amps [n]` | Do it now |
| `sheola`, `sheolb`, `sheolc`, `gaol`, `enter` | Conflux |
| `unstuck` | Free yourself if a moogle or conflux menu leaves you stuck |
| `auto mog\|mog2\|amps\|ampuse [on\|off]` | The automatic parts |
| `target` | Target the best next mob now |
| `target mode off\|press\|auto\|everyone`, `target order 1-6`, `target distance <yalms>`, `target height <yalms>`, `target keywords a,b`, `target face [on\|off]`, `target quiet [on\|off]` | Targeting |
| `ignore <name>`, `unignore <name>` | Mobs targeting skips |
| `aws [on\|off]`, `aws threshold <n>`, `aws tp <n>`, `weapon <type> <mode>`, `weapons` | Weapon swap |
| `learn ...`, `learn done`, `learn cancel`, `forget <name>`, `recipes` | Learn mode |
| `status`, `sound [on\|off]`, `button [on\|off\|reset]`, `help` | |

## Good to know

- Like PorterPacker and OdyPro, SeggsyTime makes menu choices by sending the same packets your game would. Use it at your own discretion.
- Resistance data comes from community observation, not official numbers, so weapon swap is a best guess.

## Credits

- **OdyPro** by Staticvoid: the inspiration, and the community-established facts SeggsyTime relies on (NPC, menu, key item and option numbers). No OdyPro code is used.
- **SheolHelper** by Marian Arlt: the Odyssey resistance and family data in `data/` (BSD 3-Clause, see `licenses/SheolHelper-LICENSE.txt`), plus additional entries.
- Menu engine approach from **PorterPacker**.

MIT License, Copyright (c) 2026 Linktri.
