# MLO

**A professional feature hub for World of Warcraft 3.3.5a.**

Developed December 2026.

**Built for daily use.** Fast to open, easy to tune. The best of several addons, rebuilt from scratch in one modern window — lighter, with the missing pieces added. Custom UI template: no AceGUI, StdUi or other third-party kits.

Open it with `/mlo`.

***

* **Created by:** Sorcher @ Icecrown
* **Discord:** [Sorcher](https://discord.com/users/1527435740315652380)
* **Version:** 1.0
* **Client:** World of Warcraft 3.3.5a (Interface 30300)
* **Window:** `/mlo`

***

## The hub

One window for the feature list, profiles and the minimap button. Turn a feature on and reload to load it.

* **Window.** Accent colour and scale.
* **Switch.** Enable or disable, then reload.
* **Profiles.** Shared on the account. Each character picks one.
* **Load.** A feature that is off is not loaded.



![MLO hub window](media/hub.png)

***

## ICD Tracker

**Internal cooldowns, with a UI that lets you set almost everything.**

Shows proc internal cooldowns on gear and action buttons, plus optional floating icons for trinkets and enchants. Place the icons, pick what they show, and keep the swipe readable in combat.

* Cooldown swipes on character-panel gear slots and on action buttons that hold an equipped proc item.
* Optional coverage for trinket macros, enchants, meta gems and set bonuses.
* Floating icons you can drag: combat-only, hide when ready, click to use, decimal text, stacks, proc icon and glow.
* Swipe opacity and countdown text, with a test swipe so you can check the look before a pull.



![ICD Tracker](media/icd-tracker.png)

***

## Chat Filter

**A full chat filter you can shape, with ready-made rules and language toggles.**

Hides gold, boost and recruiting spam, duplicate lines, chosen languages and players you soft-ignore. Friends, guild and your group stay visible. Pre-built filter buttons sit on the chat frame so you can show or hide a category without opening the window.

* Global filter list plus named chat buttons (grey hides, green shows), each with its own rules and channel scope.
* Smart matching that folds colour codes, spacing tricks and lookalike letters before it decides.
* Language filters with their own channel lists. Languages that share the English alphabet hide a line only when two or more of their words match, so one greeting stays visible.
* Soft-ignore list shared by the account, separate from Blizzard’s ignore. Shift-click a name in chat while the Ignore tab is open to fill it in.
* Duplicate throttle, tools to test a line, and session plus all-time stats.



<p>
  <a href="https://github.com/user-attachments/assets/eef48eff-0694-4fb8-b516-abe215851bb2"><img src="https://github.com/user-attachments/assets/37f3b505-94e5-481b-ada0-21873fc2eb42" width="260" alt="Chat Filter 1"></a>
  <a href="https://github.com/user-attachments/assets/16ce2b47-1cf4-4d1b-8dd7-ba760cbc552e"><img src="https://github.com/user-attachments/assets/eaee9c9b-372d-48c1-8658-f7201a126842" width="260" alt="Chat Filter 2"></a>
  <a href="https://github.com/user-attachments/assets/8b2b452c-5c03-4cb4-8ff5-3c80c7597e3d"><img src="https://github.com/user-attachments/assets/11638084-ef6f-4268-929a-80ff1058a98d" width="260" alt="Chat Filter 3"></a>
  <a href="https://github.com/user-attachments/assets/992c7d27-895f-49b6-bea3-ac26022971e2"><img src="https://github.com/user-attachments/assets/6fc0f76f-c925-425b-a503-7989fd7d2e10" width="260" alt="Chat Filter 4"></a>
  <a href="https://github.com/user-attachments/assets/3acd4be4-5a94-41b7-8d40-01356499f429"><img src="https://github.com/user-attachments/assets/cf06a023-ab51-40a9-9582-0977207ceadd" width="260" alt="Chat Filter 5"></a>
</p>

***

## Extra Settings

**Quality-of-life options, rewritten from the ground up.**

Inspired by Leatrix Plus for 3.3.5, then rebuilt inside MLO. The feature is smaller to load, lighter while you play, and laid out in the same window as the rest of the suite.

* **Automation** — quests, gossip, summon and resurrection, PvP release, junk selling and repair (guild funds, then your own gold).
* **Social** — block stray duels and invites, accept friends, invite from a whisper keyword.
* **Chat** — resize, hide the combat log tab and side buttons, class colours, history and an easy copy window.
* **Text** — hide error spam and zone popups, resize mail, quest and book text.
* **Interface** — minimap, tooltips, quest log, professions, volume, helm and cloak toggles, flight timer.
* **Frames** — move and scale player, target, focus, buffs and the quest tracker, with class colours.
* **System** — camera zoom, viewport bars, weather, faster loot and a few client toggles.



![Extra Settings](media/extra-settings.png)

***

## Nameplates

**Fixes the stock nameplate position as you zoom the camera.**

Blizzard plates drift and scale badly between a close camera and a far one. This feature lifts them so they stay above the character. Class icons and talent text are optional, and the health bar still shows health on its own.

* Separate near and far offsets, so zoomed-in and zoomed-out views can each sit where you want them.
* Optional larger click area above the plate.
* Class icons, with size and a choice to show them on enemies.
* Talent text for your friendly target and the friendly unit under the mouse: talent points (such as 0/57/0) or the specialization name.



![Nameplates](media/nameplates.png)

***

## Faster Key Press

**Your key bindings fire when you press the key, not when you release it.**

Same job as SnowfallKeyPress, rebuilt for less overhead and a clearer setup. Pick which keys to accelerate in the MLO window. The list is saved with your profile.

* Press-to-activate for the keys you choose.
* Lighter than SnowfallKeyPress: less work while you play.
* Key list edited in MLO, stored in your profile.



![Faster Key Press](media/faster-key-press.png)

***

## Interrupt Bar

**Enemy interrupt icons, rewritten for fewer bugs and a bar you can actually style.**

Inspired by InterruptBar, then rewritten to avoid its bugs and to do less work. Icons show when a hostile player lands a tracked interrupt or cooldown, and the bar only updates while those icons are on screen. The settings page styles the bar — scale, opacity, rows and grow direction — and a spell list lets you add spells and turn each one on or off. Spells the older addon missed are included.

* Scale, opacity, rows and icons per row.
* Grow direction: right, left, up or down, with wrapping.
* Lock, drag and a test mode so you can preview the layout.
* A spell list where you add spells and enable or disable each one.



![Interrupt Bar](media/interrupt-bar.png)

***

## Getting started

1. Download and extract the zip into `Interface\AddOns`.
2. Log in and type `/mlo`.
3. Open a feature in the sidebar and enable it.

Turn a feature off the same way. After the reload it is not loaded at all.

If another addon already does that job, MLO detects the conflict and asks you to reload. The reload disables the other addon for you.

## Commands

| Command | Action |
| --- | --- |
| `/mlo` | Open or close the window |
| `/mlo help` | List commands |
| `/mlo settings` | Open general settings |
| `/mlo profiles` | Open profiles |
| `/mlo enable <feature>` | Enable a feature (reload to apply) |
| `/mlo disable <feature>` | Disable a feature (reload to apply) |
| `/mlo version` | Show the version |

Feature ids: `chatfilter`, `extrasettings`, `icdtracker`, `fasterkeypress`, `interruptbar`, `nameplates`.

Created by Sorcher @ Icecrown.
