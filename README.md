<p align="center"><img src="docs/images/icon.png" width="128" alt="A yellow drawer holding a note and a photo"></p>
<h1 align="center">Codru</h1>
<p align="center">A Mac menu bar app that keeps what you copy, picks up your screenshots, and empties itself on schedule.</p>
<p align="center">English · <a href="README.ko.md">한국어</a></p>

![The Text, Links, and Images tabs](docs/images/hero-en.png)

> [!IMPORTANT]
> **By default, new screenshots move off your Desktop and into Codru.**
> To leave the originals where they are, choose **Leave originals** on the welcome screen or in **Settings → Screenshot originals**.
> Screenshots you took before installing are never touched.

## The name

**Co**py **dr**awer for **u**: **codru**. Type those five letters on a Korean keyboard and you get **챙겨** (*chaenggyeo*), which means "take it with you."

## Why

Most things you copy or capture matter for a day or two. Codru holds on to them for that long, then clears them out. Pin the few you want to keep, and there's nothing else to tidy up.

## What it does

- **Keeps what you copy.** Text, links, images, and files. If you'd rather pick, switch to "Only when I press ⌘C twice" in Settings.
- **Gives links their own tab.** Copied addresses are split into site and path, and you can filter by site. The links you copy most rise to the top. Codru only reads the address; it never visits the page.
- **Sorts Slack links into a Slack tab.** It shows the workspace, whether the link is a message, thread reply, channel, or file, and when the message was sent. The tab appears once you've kept a Slack link.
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
| Keep something | Copy as usual, with ⌘C or a Copy menu |
| Keep only what you pick | Choose "Only when I press ⌘C twice" in Settings, then press ⌘C twice within 0.4 seconds (adjustable) |
| Open the drawer | Click the drawer icon in the menu bar, or press ⌥⌘Space (you can change it; see the note below) |
| Copy an item again | Click it, or press ↩ |
| Copy by position | With the drawer open, press 1 to 9 (each item shows its number) |
| Preview | Space |
| Move around | Arrow keys |
| Switch tabs | ⇥, or ⌘1 to ⌘5 |
| Open a link | Click its arrow button, ⌘-click it, or press ⌘O |
| Search | ⌘F |
| Pin or unpin | ⌘P |
| Keep 24 more hours | ⌘E |
| Remove | ⌘⌫ |
| Settings | ⌘, |
| Close | esc |

> [!NOTE]
> macOS uses ⌥⌘Space for "Show Finder search window." To let Codru have it, turn that item off in **System Settings → Keyboard → Keyboard Shortcuts → Spotlight**. Until you do, ⌃⌥V opens the drawer, or you can pick another shortcut in Codru's settings.

Addresses copied without `https://`, such as `www.example.com` or `example.com/news`, count as links too. When you copy a sentence, it stays whole in the Text tab, and any address in it that starts with `https://` or `www.` is also added to Links (up to 20 at a time).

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
| Copied text and links | 24 hours | Deleted |
| Copied images and files | 24 hours | Codru's copy goes to the Trash |
| Screenshots | 48 hours | Moved to the Trash |
| Screen recordings | 24 hours | Moved to the Trash |

You can set each limit from 1 hour to 30 days. A new limit applies to things you keep from then on. Pinned items never expire. If something expires while Codru is closed or your Mac is asleep, it's cleared at the next launch or wake.

## Permissions

| Permission | Why | Without it |
| --- | --- | --- |
| Input Monitoring (optional) | To recognize clipboard screenshots, and for the ⌘C-twice option | Clipboard screenshots are filed as copied images, and the ⌘C-twice option doesn't work |
| Desktop folder (or wherever screenshots go) | To find and move new screenshots | Only copies and clipboard captures are kept |

Codru notices copies by watching for clipboard changes, which needs no permission. If you turn on Input Monitoring, it watches keys read-only. Anything other than ⌘C or a capture shortcut is dropped on the spot, never stored or logged.

## Privacy

- There is no networking code. Everything stays on your Mac.
- Content that password managers mark as concealed or temporary is skipped. **A password copied without that mark looks like any other text and will be saved.** Remove it with ⌘⌫, or switch to "Only when I press ⌘C twice."
- Copied files are duplicated up to 1 GB each. Folders are not kept.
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

**Input Monitoring is on, but Codru says it's off**

With the default setting, copies and screenshot files are kept without this permission. If you do need it:

1. Right-click the menu bar icon, quit Codru, and open it again.
2. If that doesn't help, go to **System Settings → Privacy & Security → Input Monitoring**, remove Codru with the − button, reopen the app, and allow it again. After an update the switch can look on while still belonging to the previous version.

**I have to grant permission again after every update**

Without a developer certificate, Codru is signed ad hoc, and macOS may treat each new build as a different app. To avoid that, open Keychain Access → Certificate Assistant → Create a Certificate, name it `Codru Local Signing`, and set the type to Code Signing. `install.sh` will use it from then on. To use a different certificate, pass its name in `CODRU_SIGN_IDENTITY`.

**Screenshots take a moment to show up**

macOS doesn't save the file until the floating thumbnail in the corner goes away. Codru picks it up right after. If nothing arrives, check the screenshot folder under Permissions in Settings.

**I can't find the menu bar icon**

It may be hidden by the notch or by other icons. Press the shortcut, or open Codru again from Applications, and the drawer will appear.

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
