<p align="center"><img src="docs/cover.png" alt="App Shifter: shift into third and your notes open" width="100%"></p>

<p align="center">
  <a href="https://github.com/GauraangMalikk/thrustmaster-app-shifter/actions/workflows/test.yml"><img src="https://github.com/GauraangMalikk/thrustmaster-app-shifter/actions/workflows/test.yml/badge.svg" alt="Tests"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B-black" alt="macOS 13 or later">
  <img src="https://img.shields.io/badge/Thrustmaster-TH8S-black" alt="Thrustmaster TH8S">
  <img src="https://img.shields.io/badge/license-MIT-black" alt="MIT license">
</p>

**Use a Thrustmaster gear shifter on your desk to switch apps.** Each gear opens an app, a folder or a website. Shift into third and your notes open; shift into reverse and the music starts.

- **Any gear, anything that opens:** an app by name, a folder, a website, or a link such as a `hammerspoon://` trigger.
- **One small settings file.** Changes apply on the next shift, with no restart.
- **Out of the way:** it starts at login, waits without using the processor, and comes back by itself if it stops.
- **Plug and unplug freely.** It picks the shifter up again when you plug it back in.

## What it costs your Mac

Measured on a MacBook Pro (Apple silicon) running macOS 27. Memory is the number Activity Monitor shows, read with `footprint`.

| | |
|---|---|
| On disk | 140 KB helper, plus a settings file of about 1 KB |
| Memory | 3 MB |
| CPU while waiting | 0 %: it sleeps until a gear goes in. On the test desk: 0.04 s of CPU over two days running. |
| A shift | under 10 ms to read the settings and hand the gear to macOS, which then opens the app |
| Log | one line per shift; it starts over at 512 KB |
| Network | none |

## Install

You need Apple's command line tools, which build the helper. If you don't have them, run `xcode-select --install` first.

```bash
git clone https://github.com/GauraangMalikk/thrustmaster-app-shifter.git
cd thrustmaster-app-shifter
./install.sh
```

The installer builds the helper into `~/Library/Application Support/AppShifter`, makes `gears.json` from the example, and starts it now and at every login. Plug in the shifter (USB) and shift.

## Choose what each gear opens

Edit `~/Library/Application Support/AppShifter/gears.json`:

```json
{
  "device": { "vendor": "0x044f", "product": "0xb660" },
  "gears": {
    "1": { "name": "Safari",   "open": "Safari" },
    "2": { "name": "Finder",   "open": "~" },
    "3": { "name": "Notes",    "open": "Notes" },
    "4": { "name": "Mail",     "open": "Mail" },
    "5": { "name": "Calendar", "open": "Calendar" },
    "6": { "name": "Messages", "open": "Messages" },
    "7": { "name": "Terminal", "open": "Terminal" },
    "R": { "name": "Music",    "open": "Music" }
  }
}
```

| `open` | Opens |
|---|---|
| `"Notes"`, `"System Settings"` | the app with that name |
| `"~"`, `"~/Downloads"`, `"/Applications/Safari.app"` | a folder or a file (`~` is your home folder) |
| `"https://example.com"` | the website, in your default browser |
| `"hammerspoon://my-trigger"` with `"background": true` | any app's link, without bringing that app to the front |

Leave a gear out and shifting into it does nothing. Check your changes:

```bash
~/Library/Application\ Support/AppShifter/app-shifter --check
```

It lists what each gear opens and points out mistakes. `--gear 3` does what gear 3 does without the shifter, and `--gear 3 --dry-run` only shows it.

## Shifters

Tested with the **Thrustmaster TH8S**. macOS sees it as *T500 RS Gear Shift* (`044f:b660`); gears 1 to 7 are buttons 1 to 7 and reverse is button 8. Those are the defaults.

Another shifter, or any game controller with buttons, may work but hasn't been tested. To try one (here `app-shifter` is `~/Library/Application\ Support/AppShifter/app-shifter`):

1. `app-shifter --list` shows the game controllers that are plugged in and their IDs. Put them in `"device"`.
2. `app-shifter --events` prints each button as you shift. If a gear's button isn't its number, add `"button": 9` to that gear.

## How it works

```mermaid
flowchart LR
  S[Shifter<br/>USB game controller] -->|button 3 in| A[app-shifter<br/>login item]
  G[gears.json] -.->|read on each shift| A
  A -->|open -a Notes| M[macOS opens Notes]
```

- A small Swift program listens to the shifter through macOS's IOKit HID, only for the device in `gears.json`, and only for its buttons; the stick's position is ignored.
- A gear acts when it goes in. Neutral and taking it out do nothing.
- It runs as a LaunchAgent (`~/Library/LaunchAgents/com.gauraangmalik.appshifter.plist`), so macOS starts it at login and restarts it if it stops.
- If macOS ever refuses it access to the shifter, the log says so. Allow `app-shifter` in **System Settings → Privacy & Security → Input Monitoring**.

Log: `~/Library/Logs/AppShifter/app-shifter.log`, with `GEAR 3 opened Notes` for each shift.

## Remove

```bash
./uninstall.sh
```

It stops the helper and removes it, its login item and its log. Your `gears.json` is kept; `./uninstall.sh --all` removes it too.

## Develop

```bash
./tests/run.sh
```

This builds the helper and checks it without a shifter and without opening anything: names, folders, links, background links, other buttons, decimal and hex IDs, every settings mistake it catches, `--list`, and the log starting over (21 checks). GitHub Actions runs it on every push.

## More from my desk

- [mac-music-and-sound](https://github.com/GauraangMalikk/mac-music-and-sound): your AirPlay speaker and your Mac, playing as one
- [streamdeck-nudges](https://github.com/GauraangMalikk/streamdeck-nudges): your Next Track key shows the song, until it’s time for water
- [streamdeck-mac-brightness](https://github.com/GauraangMalikk/streamdeck-mac-brightness): your MacBook’s real backlight on a Stream Deck+ knob, down to off
- [streamdeck-window-dials](https://github.com/GauraangMalikk/streamdeck-window-dials): Stream Deck+ knobs for windows, tabs and apps
- [Capture120](https://github.com/GauraangMalikk/Capture120): play your console on your Mac: sharper, smoother, low lag

## License

MIT.
