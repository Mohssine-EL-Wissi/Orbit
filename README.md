# Orbit

Orbit turns the notch of a MacBook into a small island for music, tasks, your calendar, timers and more, with a pixel character who lives beside it.

![Home, with the music, today's tasks and events, and quick tools](docs/home.png)

## What it does

- **Music**: what is playing in Spotify, Apple Music or your browser, with controls and a way to add a song from Spotify or Apple Music to a playlist.
- **Plan**: tasks, Google Calendar by day, week and month, reminders that can repeat and end on a day you choose, notes, and small trackers.
- **Focus**: focus cycles, breaks, a countdown and a stopwatch on a flip clock. A running timer stays small at the top of the screen.
- **Class notes**: records a class, writes it down and turns it into notes. You choose who listens and who writes. Or let Granola do it.
- **Files and text**: a tray that keeps what you drag onto the island, screenshots too, pinned folders, snippets, and a clipboard history that is off until you turn it on.
- **Your AI**: shows what Claude Code or Codex is doing on this Mac, and lets you answer its permission questions.
- **Characters**: Corin and his panther Nyx, Rook and Pip, one of them or all together. They walk beside the island, bring messages, and camp under the stars at night. They hide during full-screen video. **Press twice in the top left corner of the trackpad** to send them away, and twice again to bring them back.

| Music | A permission question |
| --- | --- |
| ![Japanese Denim by Daniel Caesar in the music island](docs/music.png) | ![Claude Code asks before it runs a command](docs/request.png) |

Say Spotify plays "Japanese Denim" by Daniel Caesar. The island grows out of the notch with the cover and four moving bars. Hover over it to pause, skip or seek, and press + to put the song in one of your playlists. A green checkmark means you already have it.

![The calendar's day view](docs/calendar.png)

![Notes of a class while it is being recorded](docs/class.png)

![The three characters at their campfire](docs/characters.png)

At night the whole top of the screen turns into a sky, with stars and the moon in its real shape. The characters and the panther sleep beside what is left of their fire, while the music plays on.

![The top of the screen at night, from one side to the other](docs/night.png)

![A close-up: Nyx, Corin, Pip and Rook asleep by the embers, under the moon](docs/asleep.png)

The music and night pictures are real screenshots of Orbit, and the song's cover belongs to its owners. The cover in the Home picture was drawn for this page. The names, events, tasks and class in these pictures are made up.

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
| Automation | Showing and controlling Spotify, Apple Music, or music and videos in a browser |
| Microphone | Recording a class, only after you press Record class |
| Calendars | Showing and adding events from the Google accounts on this Mac |
| Reminders | Showing your Apple reminders, and saving Orbit's there if you turn that on |
| Camera | The mirror, only while it is open |
| Accessibility | Lets the character stand between menu names. Optional, and never asked for by itself |
| Keychain | Keeping your Google and Spotify sign-ins and your Gemini key |

A double press in the trackpad's top left corner sends all the characters away or brings them back. It is on by default. macOS has no public way to notice that, so Orbit uses Apple's private MultitouchSupport framework for it. It keeps no positions, and a switch in Settings turns it off. A macOS update could stop it from working.

## Your own accounts and keys

No account or key comes with Orbit.

- **Google Calendar** works through the accounts in System Settings → Internet Accounts. For faster updates you can connect directly with a client you create in Google Cloud.
- **Spotify playlists** need your own Spotify developer app and a Premium account. Showing and controlling the music doesn't.

- **Class notes** need your own Gemini key for classes in several languages. With a free key Google may use the recording, and people there may listen to it. English alone also works on the Mac itself, with macOS 26. Gemini, Claude Code or Codex can write the notes. Orbit asks before anything leaves the Mac.

The steps are in [the long guide](docs/guide.md), which also describes every feature in detail.

## Where your data is

Tasks, notes and settings stay in Orbit's preferences on your Mac, checklists and playlist IDs in `~/Library/Application Support/Orbit`, and sign-ins in your Keychain. Class recordings, transcripts and notes are in the `Classes` folder there. Clipboard history is in memory only. The tray remembers where your files are, and keeps a copy only of things without a place of their own, such as a fresh screenshot. None of it is in this folder.

## Limits

- Browser music works in Brave, Chrome, Safari, Edge, Arc, Vivaldi and Opera, once you turn on Allow JavaScript from Apple Events in the browser. Firefox lets no other app do this. [The long guide](docs/guide.md) says where the switch is and what it opens up.
- Permission questions come only from Claude Code and Codex on this Mac, once you connect them. Requests from normal Claude chats, Cowork or cloud sessions don't reach Orbit.
- A free Gemini key has a daily limit. Orbit keeps recording and catches up later.
- Orbit can't see whether Granola is recording.
- Google Tasks aren't included, and Google Calendar guests aren't mailed about changes.
