# SpiderVI

Web swinging for GTA VI (1.0.2.1), as a script for [VISE](https://github.com/letilav0/VISE). Press **F7** or hold **L3 + R3** to switch between the normal controls and the spider controls.

![Swings, a wall run and a dive, drawn from the mod's own test run](docs/swing.png)

*Drawn from the mod's test run, not a screenshot of the game.*

## Install

Three steps, about two minutes. Close the game first.

**1. Get VISE** (skip this if you have 0.9.7 or newer)

VISE is the free script loader this mod runs on.

- Open the [VISE releases](https://github.com/letilav0/VISE/releases/latest) and download `VISE-Runner-Bundle-...-windows-x64.zip`.
- Unpack the whole ZIP and double-click `Install-VISE.cmd`. Pick your runner folder if it asks.
- Start the game once and close it again. If there is a file `vise.log` next to your runner's `.exe`, VISE works.

**2. Get SpiderVI**

- Download `SpiderVI-v0.1.zip` from the [releases of this repo](https://github.com/meowyami/SpiderVI/releases/latest) and unpack it.
- Double-click `INSTALL.cmd`. If it asks, drag your runner folder into the window (the one with the `plugins` and `scripts` folders) and press Enter.

Or by hand: copy the `scripts` folder from the ZIP into your runner folder.

**3. Play**

Start the game, load in and press **F7**, or hold **L3 + R3**. Hold F7 to see all controls in the game.

### It does not work?

| Problem | Try this |
| :-- | :-- |
| F7 does nothing | Open `vise.log` and look for `[spiderVI] 0.1 ready`. If it is missing, `scripts/spidervi.luau` is in the wrong folder or VISE is not installed. |
| It moves, but without animations | `vise.log` should say `poses: VISE itself, no other mod needed`. If not, update VISE. |
| The camera feels wrong | VISE menu (Insert): untick *Film camera while flying*. |
| Something else | Open an [issue](https://github.com/meowyami/SpiderVI/issues) and add your `vise.log`. |

It needs no other mod. If FortVIemote is installed, `INSTALL.cmd` also copies small pose files into its folder, because only one mod at a time can own the game's pose system and the two then share it.

To remove it, delete `scripts/spidervi.luau`, `scripts/spidervi` and `scripts/lib/spidervi_*.luau`.

## State

v0.1 is an early version. Earlier builds ran in the game together with FortVIemote. All tests pass in a small simulated city, but **running it without FortVIemote has not been tested in the game yet**; clothes and shoulders may look less good there.

## Controls

Hold F7 in the game to see them. Everything below works only while the spider controls are on.

| Move | Keyboard and mouse | PlayStation | Xbox |
| :-- | :-- | :-- | :-- |
| Switch the controls | F7 | hold L3 + R3 | hold LS + RS |
| Swing, keep holding to chain webs | Shift | R2 | RT |
| Run fast, run up and along walls | Shift + direction | R2 | RT |
| Jump, hold for a high jump | Space | X | A |
| Leave a swing with a boost | Space while swinging | X | A |
| Web zip forwards | Space in the air | X | A |
| Zip to the marked edge or roof | Q, or right mouse + Shift | L2 + R2 | LT + RT |
| Point launch | Space while you arrive | X | A |
| Dive | Ctrl | L3 | LS |
| Tight corner | C + left / right in the air | Circle | B |
| Web wings | G or F in the air | Triangle | Y |
| Air tricks | hold left mouse + direction | hold Square | hold X |
| Hold on to walls, crawl | let go of Shift at a wall | release R2 | release RT |
| Let go of a wall | C | Circle | B |
| Punch combo, hold to launch | left mouse | Square | X |
| Web strike at enemies | F | Triangle | Y |
| Dodge | C | Circle | B |
| Web shot, three tie someone up | E | R1 | RB |
| Grab and throw a car, crate or person | hold R | hold L1 + R1 | hold LB + RB |
| Finisher when the bar is full | F + C | Triangle + Circle | Y + B |

Lines above the head warn you when somebody attacks. Dodge then, and time slows down.

## Settings

Open the VISE menu (Insert): speed, volume, the film camera, webs without buildings (on by default, because much of the map is flat), the camera that turns with you, damage while swinging, language (English or German), the controller shortcut and how the character is moved. If you do not like the new camera, untick *Film camera while flying*.

## Work on it

```text
python3 tools/build.py                 bakes the clips of tools/clips.py (motion: tools/motion.py)
python3 tools/sheet.py out.png swing_a_r   a picture of a clip
python3 tools/sounds.py                sounds
python3 tests/run.py path/to/luau      tests without the game
```

`tests/fuzz.luau` presses random buttons for ten minutes of game time.

## Deutsch

Netzschwingen für GTA VI. Spiel vorher schließen.

1. **VISE holen** (falls du es noch nicht hast, mindestens 0.9.7): Bei den [VISE-Releases](https://github.com/letilav0/VISE/releases/latest) `VISE-Runner-Bundle-...-windows-x64.zip` herunterladen, ganz entpacken und `Install-VISE.cmd` doppelklicken. Danach das Spiel einmal starten und wieder schließen. Liegt neben der `.exe` eine `vise.log`, hat es geklappt.
2. **SpiderVI holen:** `SpiderVI-v0.1.zip` bei den [Releases](https://github.com/meowyami/SpiderVI/releases/latest) herunterladen, entpacken und `INSTALL.cmd` doppelklicken. Falls es fragt, den Spielordner mit `plugins` und `scripts` ins Fenster ziehen und Enter drücken.
3. **Spielen:** Spiel starten und **F7** drücken oder **L3 + R3** halten. F7 halten zeigt die Steuerung. Deutsch lässt sich im VISE-Menü (Einfg) einschalten.

Eine andere Mod ist nicht nötig. Ohne FortVIemote ist es im Spiel noch nicht getestet.

## Legal

MIT licence. A free fan project, not connected to or approved by Marvel, Sony Interactive Entertainment, Insomniac Games, Take-Two or Rockstar Games. It contains no game files; poses and sounds were made for it.
