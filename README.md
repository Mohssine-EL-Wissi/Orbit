# Orbit

Orbit turns the notch of a MacBook into a small island for music, tasks, your calendar, timers and more, with a pixel character who lives beside it.

![Home, with the music, today's tasks and events, and quick tools](docs/home.png)

## What it does

- **Music**: what is playing in Spotify or Apple Music, with controls and a way to add the song to a Spotify playlist.
- **Plan**: tasks, Google Calendar by day, week and month, notes, a flip clock with timers, and small trackers.
- **Files and text**: a tray for files, pinned folders, snippets, and a clipboard history that is off until you turn it on.
- **Your AI**: shows what Claude Code or Codex is doing on this Mac, and lets you answer its permission questions.
- **Character**: Corin and his panther Nyx, Rook or Pip walk beside the island, bring messages and camp under the stars at night. They hide during full-screen video.

| Music | A permission question |
| --- | --- |
| ![The music island](docs/music.png) | ![Claude Code asks before it runs a command](docs/request.png) |

![The calendar's day view](docs/calendar.png)

![The three characters at their campfire](docs/characters.png)

The names, songs, events and tasks in these pictures are made up.

## What you need

- A Mac with Apple silicon and macOS 15 or later. The character needs a built-in display with a notch.
- Apple's Command Line Tools, which include Swift. Install them with `xcode-select --install`.

## Build and open

```sh
./build.command
open Build.noindex/Orbit.app
```

Orbit starts hidden. Move the pointer over the notch, click it, or press ⌥⌘Space. Settings are under ⌘,.

To run the tests, use `./test.command` after building. They use their own settings and never contact Google, Spotify, Claude or Codex.

`./install.command` puts Orbit in Applications. It keeps the version before as one archive in `Orbit-backups`, beside this folder.

Without a certificate the build is signed only for this Mac, and macOS may ask for permissions again after each new build. To avoid that, make a code signing certificate in Keychain Access and pass its name: `ORBIT_SIGN_IDENTITY="My Certificate" ./build.command`. The app isn't notarized.

## Permissions

macOS asks when a feature first needs one. Everything else works without it.

| Permission | What for |
| --- | --- |
| Automation | Showing and controlling Spotify, Apple Music or a Safari tab |
| Calendars | Showing and adding events from the Google accounts on this Mac |
| Reminders | Showing and completing reminders |
| Camera | The mirror, only while it is open |
| Accessibility | Lets the character stand between menu names. Optional, and never asked for by itself |
| Keychain | Keeping your Google and Spotify sign-ins |

A double press in the trackpad's top left corner sends the character away or brings him back. macOS has no public way to notice that, so Orbit uses Apple's private MultitouchSupport framework for it. It keeps no positions, and a switch in Settings turns it off. A macOS update could stop it from working.

## Your own Google and Spotify sign-in

No account or key comes with Orbit.

- **Google Calendar** works through the accounts in System Settings → Internet Accounts. For faster updates you can connect directly with a client you create in Google Cloud.
- **Spotify playlists** need your own Spotify developer app and a Premium account. Showing and controlling the music doesn't.

The steps for both are in [the long guide](docs/guide.md), which also describes every feature in detail.

## Where your data is

Tasks, notes and settings stay in Orbit's preferences on your Mac, checklists and playlist IDs in `~/Library/Application Support/Orbit`, and sign-ins in your Keychain. Clipboard history and the tray are in memory only. None of it is in this folder.

## About

Orbit is an independent app that began from studying NotchBox, and it is not affiliated with NotchBox or its makers. All the characters were drawn for Orbit.
