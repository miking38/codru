<p align="center"><img src="docs/images/icon.png" width="128" alt="A yellow drawer holding a note and a photo"></p>
<h1 align="center">Codru</h1>
<p align="center">A Mac menu bar app that keeps what you copy with a double ⌘C, picks up your screenshots, and empties itself on schedule.</p>
<p align="center">English · <a href="README.ko.md">한국어</a></p>

![The Text and Images tabs](docs/images/hero-en.png)

> [!IMPORTANT]
> **By default, new screenshots move off your Desktop and into Codru.**
> To leave the originals where they are, choose **Leave originals** on the welcome screen or in **Settings → Screenshot originals**.
> Screenshots you took before installing are never touched.

## The name

**Co**py **dr**awer for **u**: **codru**. Type those five letters on a Korean keyboard and you get **챙겨** (*chaenggyeo*), which means "take it with you."

## Why

When a clipboard tool saves everything, the one thing you wanted gets buried. Codru saves only what you pick, for as long as you decide, then clears it out. There's nothing to tidy up.

## What it does

- **Keeps things when you press ⌘C twice.** Text, links, images, and files. A single ⌘C is still just a copy.
- **Collects screenshots by itself,** whether they're saved as files or sent to the clipboard.
- **Empties itself.** Each kind of item has its own time limit. Extend or pin anything you want longer.
- **Searches inside images.** Korean and English text is recognized on your Mac.
- **Gives things back.** Click to copy again, or drag an item into another app.
- **Runs in the background.** Codru stays in the menu bar with no window open. Leave "Open at login" checked on the welcome screen and it starts with your Mac.

## Install

You need macOS 14 or later on Apple Silicon (M1 or newer). Xcode isn't required, but Command Line Tools 16 or later (Swift 6) is. If you don't have it, run `xcode-select --install` first.

```bash
git clone https://github.com/miking38/codru.git
cd codru
./install.sh
```

The script checks your tools, builds and signs the app, and puts it in Applications.

## Using it

| To do this | Do this |
| --- | --- |
| Keep something | Press ⌘C twice within 0.4 seconds (adjustable in Settings) |
| Open the drawer | Click the drawer icon in the menu bar, or press ⌃⌥V (you can change it) |
| Copy an item again | Click it, or press ↩ |
| Preview | Space |
| Move around | Arrow keys |
| Switch tabs | ⇥, or ⌘1, ⌘2, ⌘3 |
| Search | ⌘F |
| Pin or unpin | ⌘P |
| Keep 24 more hours | ⌘E |
| Remove | ⌘⌫ |
| Settings | ⌘, |
| Close | esc |

Right-click an item to open a link or show a file in Finder.

<img src="docs/images/images-en-dark.png" width="360" alt="The Images tab in dark mode">

### Screenshots

| Type | Shortcut | How Codru gets it |
| --- | --- | --- |
| Whole screen | ⌘⇧3 | The saved file (all of them, if you have several displays) |
| Selection or window | ⌘⇧4, ⌘⇧4 + Space | The saved file |
| Screenshot toolbar, screen recording | ⌘⇧5 | The saved file |
| Touch Bar | ⌘⇧6 | The saved file |
| Straight to the clipboard | Any of the above + ⌃ | The clipboard image |
| Another capture app | Depends on the app | New images and videos in a folder you add in Settings |

- PNG, JPG, HEIC, and MOV are supported.
- If you change the save location or the capture shortcuts in macOS, Codru follows along.
- An original is removed only after its copy is confirmed identical. If anything goes wrong, the original stays.
- In folders you add yourself, **every** new image or video counts as a screenshot. Don't add a general-purpose folder like Downloads.

### How long things stay

| Kind | Default | When time's up |
| --- | --- | --- |
| Text and links from ⌘C ⌘C | 24 hours | Deleted |
| Images and files from ⌘C ⌘C | 24 hours | Codru's copy goes to the Trash |
| Screenshots | 48 hours | Moved to the Trash |
| Screen recordings | 24 hours | Moved to the Trash |

You can set each limit from 1 hour to 30 days. A new limit applies to things you keep from then on. Pinned items never expire. If something expires while Codru is closed or your Mac is asleep, it's cleared at the next launch or wake.

## Permissions

| Permission | Why | Without it |
| --- | --- | --- |
| Input Monitoring | To notice ⌘C ⌘C and capture shortcuts | Only screenshots saved as files are kept |
| Desktop folder (or wherever screenshots go) | To find and move new screenshots | Only ⌘C ⌘C and clipboard captures are kept |

Codru watches keys read-only. Anything other than ⌘C or a capture shortcut is dropped on the spot, never stored or logged.

## Privacy

- There is no networking code. Everything stays on your Mac.
- Content that password managers mark as concealed or temporary is skipped. Codru can't recognize a password copied without that mark, so don't double-press on those.
- Data lives in `~/Library/Application Support/Codru`, in a folder only your account can read. The files are not encrypted separately.
- To delete everything, use **Settings → Empty Everything**. Images and files go to the Trash, so empty that too if you want them gone for good.

## Update and uninstall

```bash
git pull && ./install.sh
```

```bash
./uninstall.sh
```

The uninstaller asks before deleting what you've kept. Press Return to leave it in place.

## Troubleshooting

**Permission is on, but ⌘C ⌘C does nothing**

1. Right-click the menu bar icon, quit Codru, and open it again.
2. If that doesn't help, go to **System Settings → Privacy & Security → Input Monitoring**, remove Codru with the − button, reopen the app, and allow it again. This is usually what's needed after an update.

**I have to grant permission again after every update**

Without a developer certificate, Codru is signed ad hoc, and macOS may treat each new build as a different app. To avoid that, open Keychain Access → Certificate Assistant → Create a Certificate, name it `Codru Local Signing`, and set the type to Code Signing. `install.sh` will use it from then on. To use a different certificate, pass its name in `CODRU_SIGN_IDENTITY`.

**Screenshots take a moment to show up**

macOS doesn't save the file until the floating thumbnail in the corner goes away. Codru picks it up right after. If nothing arrives, check the screenshot folder under Permissions in Settings.

**I can't find the menu bar icon**

It may be hidden by the notch or by other icons. Press ⌃⌥V, or open Codru again from Applications, and the drawer will appear.

## Development

```bash
swift build                          # build
./scripts/test.sh                    # run the tests
.build/debug/Codru --self-check      # exercise the watchers in a temporary folder
.build/debug/Codru --demo            # run with made-up data
./scripts/render-screens.sh          # regenerate the README images
```

The docs are in Korean: [architecture](docs/ARCHITECTURE.md), [decisions](docs/DECISIONS.md), and a [checklist of things to test by hand](docs/MANUAL_TEST.md). Issues and pull requests are welcome in either language. Please use only temporary folders and made-up data in tests.

## License

[MIT](LICENSE) © miking38
