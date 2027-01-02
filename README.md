What changed since 2.3

Skill bonuses

Gear and merit bonuses to a skill no longer stop the loop early.
"Capped" is now judged from your base skill.
The loop stops only when a "reaches level" line in chat confirms you're at the cap, or when you look capped and have gone 5 minutes without a skill-up.
The window shows "(+bonus)" when the game says capped but your base skill isn't.

Paladin-
- It can now train Enhancing using Protect.

New jobs!!
- Scholar, Geomancer and Rune Fencer now have correct spell lists and skill ranks.



"... of Trials" weapons adjustments: 
Each weapon's two resists now come from a table.
A weapon counts as broken only when predicted resists on table have dropped off character. The table of all 12 weapons is in the README.


Bugfixes/Skill corrections (Thank you Dexee):

Black Mage and Geomancer cast Stone only for Elemental.
Summoner summons Carbuncle, releases it, and repeats. 
Stone Arrow added to the arrow list.
A- skill ranks for Ninja (Ninjutsu) and Ranger (Archery and Marksmanship), which lowers their displayed caps.








# SkillUp

An [Ashita v4](https://www.ashitaxi.com/) addon for Final Fantasy XI that automatically trains
your skills. It looks at your job and level, builds a rotation of the cheapest, quickest spells
(or the right ranged gear), and runs it in a loop until you reach your skill cap. Everything is
controlled from an in-game window.

**Author:** Dream  |  **Era:** level 1-75 content

## Features

- **Control window** (`/skillup`): Start/Stop buttons for every skill your current job can train,
  live status, MP bar, last/next cast, and a spell-by-spell view of what is usable and why a spell
  is blocked (level, not learned, not set).
- **Magic skills:** Enfeebling, Dark, Elemental, Divine, Enhancing, Healing, Summoning, Ninjutsu,
  Blue Magic.
- **Songs and instruments:** Singing, String Instrument, Wind Instrument (equips an instrument from
  your bags automatically).
- **Ranged skills:** Archery, Marksmanship, Throwing. Equips the lowest-delay weapon and ammo you own
  that your job and level can use.
- **Weapon Break tab:** an auto weapon skill that fires at 1000 TP while you are engaged with a target.
  Pick from the weapon skills you know for your equipped weapon type, plus a skillchain planner: choose
  a weapon skill and a partner weapon type to see every skillchain (and its level) the two can make,
  both as opener and as closer.
- **Time to cap:** reads skill-up lines from chat to estimate how long until you cap, with the
  local clock time you will finish.
- **Skill cap display:** shows `Skill 123 / 200` (current / cap for your main job and level) and stops
  automatically when you cap.
- **Resting:** rests with `/heal` when MP runs low and resumes at 90%.
- **Optional Refresh upkeep:** checkbox in the window keeps Refresh up while you train MP skills.
- **Adjustable cast delay:** slider in the window. It raises itself by 0.05s each time the game says
  "You must wait longer to perform that action."
- **One mode at a time:** starting a mode locks the others until you stop it. Closing the window does
  not stop a running mode.
- **Safety stops:** job change, no target, skill capped, out of ammo, required blue spells no longer set.

## Install

1. Download this repository (or the release zip).
2. Copy the `skillup` folder into your Ashita `addons` folder, so you have
   `Ashita\addons\skillup\skillup.lua`.
3. In game: `/addon load skillup` (or add it to your Ashita script to load on startup).
4. Type `/skillup` to open the window.

## Commands

| Command | What it does |
| --- | --- |
| `/skillup` | Open or close the control window |
| `/<mode> start` | Start a mode without the window |
| `/<mode> stop` | Stop the running mode |

Modes: `enfeebling`, `dark`, `elemental`, `divine`, `enhancing`, `healing`, `summoning`, `bard`,
`stringed`, `wind`, `ninjutsu`, `blue`, `archery`, `marksmanship`, `throwing`.

## Notes by skill

- **Spell choice:** the spell lists are pruned to the cheapest, quickest spells. In FFXI the spell's
  tier does not change skill-up chance, so higher tiers are not needed.
- **Enhancing:** White Mage uses the area Barspells (Barfira etc.); Red Mage uses the single-target ones.
- **Blue Magic:** casts Pollen only and requires it to be *set*. The loop stops if it is unset.
- **Ninjutsu:** casts the Elemental Ni spells (needs Lv40) and uses up ninja tools.
- **Instruments / ranged gear:** edit the `instruments` and gear lists near the top of `skillup.lua`
  if one of your items is missing. Each ranged entry is `{ name, level, delay, jobs }`.
- **Skill-up rates:** skill-ups depend on the target's level, and self-targeted casts skill up slowly.
  That is a game mechanic, not an addon limit.

## Known limitations

This addon was written without live testing against every Ashita API call. If something does not
behave, the addon prints a diagnostic line to chat instead of crashing. Parts that rely on game
data I could not verify:

- Reading your *set* blue spells, your skill level/cap flag, and your buff list (for Refresh).
- Reading your bags to find instruments and ranged gear.
- The exact wording of some chat lines (skill-ups, out of ammo).
- Skill rank tables are for the main job only and cover levels 1-75.
- Weapon Break: reading your learned weapon skills and the equipped weapon type, and the skillchain
  properties of some weapon skills (entered from memory and wiki tables), may need corrections.

Please open an issue with the chat output (and your job/level) if something looks wrong.

## License

MIT. See [LICENSE](LICENSE).
