# vinyl

**What's playing, as a record turning on a turntable.**

Play something in Apple Music or Spotify, and vinyl puts it on a walnut turntable in your terminal. The album cover becomes the record's label and turns at 33⅓ rpm, and the sleeve leans against the wall beside it. The tonearm tracks the song, starting at the outer groove and creeping in toward the label as it plays. Pause, and the platter runs down and the arm lifts. Stop, and the arm swings back to its rest.

![Paper Lanterns, a minute in](docs/preview.png)

![near the end of the side, the needle close to the label](docs/states.png)

## Install

**macOS 13 or later**, Apple Silicon or Intel, in Terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/binaryofbaaj/vinyl/main/install.sh | sh
vinyl
```

**Windows 10 or 11**, in PowerShell or Windows Terminal:

```powershell
irm https://raw.githubusercontent.com/binaryofbaaj/vinyl/main/install.ps1 | iex
```

On Windows it shows whatever is in the volume flyout's media controls: Spotify, the Media Player app, a browser tab, and so on.

**From source:** `git clone https://github.com/binaryofbaaj/vinyl && cd vinyl && make install` (on Windows, with [Swift](https://www.swift.org/install/windows/) installed: `.\build.ps1`)

**Uninstall:** `rm ~/.local/bin/vinyl && rm -rf ~/Library/Caches/vinyl` (on Windows: `Remove-Item -Recurse $env:LOCALAPPDATA\Programs\vinyl`)

## Use

```sh
vinyl            # watch it play (q quits)
vinyl --line     # ♪ Paper Lanterns — Yuzu Fields  1:01 / 3:34
vinyl --demo     # a made-up record, to see it without playing anything
```

The first time, macOS asks whether your terminal may talk to Music or Spotify. vinyl only asks what's playing, where in the song it is, and for the cover. It never touches playback.

It looks best in a terminal with 24-bit colour (iTerm2, Ghostty, WezTerm, kitty, and Terminal.app on macOS 26). Elsewhere it falls back to 256 colours.

## How it works

- **The song**: once a second vinyl asks Music or Spotify (only one that's already running) for the track, its length and the position. Between asks, it counts on by itself.
- **The cover**: Music hands it over from your library. For Spotify, vinyl downloads the cover image from Spotify's own image server. Covers are kept in `~/Library/Caches/vinyl`. A song with no cover gets a painted one.
- **The needle**: the arm's angle comes from where the needle has to be. At the start of the song it's 95% of the way out; at the end it has moved in toward the label.
- **The drawing**: each character is split into four quarters (▘▝▖▗ and friends), each with its own colour, so the record's edge, the tonearm and the cover come out sharp. The cover is smoothed and sampled four times a pixel as it turns.
- **The turning**: 33⅓ turns a minute, with a moment to get up to speed and to run down. The sheen on the vinyl stays still, the way a lamp's reflection does on a real record, so it's the label you see turning.

It can't hear the music, so nothing pulses to the beat. Reading the sound would mean capturing your Mac's audio, and that's more than a record player should ask for.

## Build

```sh
make            # .build/vinyl
make install    # ~/.local/bin/vinyl
make dist       # universal release package: dist/vinyl-macos.tar.gz
.\build.ps1 -Package   # Windows release package: dist\vinyl-windows-x64.zip
```
