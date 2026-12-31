# Orbit, the long guide

After quitting, open Finder → Applications → Orbit, or press ⌘Space, type Orbit and press Return. Orbit starts hidden. Click or hover over the notch or use ⌥⌘Space to open Now Playing. The house opens Home: now playing, today's tasks and events, and quick tools, with every tool grouped in the sidebar. Use the up and down arrow keys to move through the sidebar and ⌘, for Settings. Home opens out of the island and folds back into it. Press Escape, click anywhere else, move the pointer away or use ⌥⌘Space to close it. Drag the progress bar to seek in Spotify or Apple Music.

## Tasks and Google Calendar

1. Open Today. Enter a task, choose its date and time and press Return. For a list, copy one task per line and choose the overlapping squares beside Completed. Import takes up to 500 lines at a time and uses the selected date for each.
2. Use the circle to complete a task, the pencil to change it or the calendar menu to schedule it.
3. For a browser draft, choose **Review in Google Calendar**. This sends the task title and time to Google in a URL. Select the destination account and save in the browser.
4. For a synced calendar, open Calendar → Connect Google Calendar and allow access. Orbit reads and writes the Google account in macOS Internet Accounts. If there is none, it shows the steps and a button to add it. Only calendars from Google accounts are shown, never iCloud or others. macOS doesn't say who runs an account, so Orbit goes by the name Google or a Gmail address. An account under another name can be picked by hand in Calendar or Settings → Calendars & reminders.
5. Calendar has a day, a week and a month view, and says which Google account it shows. Every calendar has its own colour; click its name to hide or show it. **Open in Google Calendar** opens the website. Click an empty time or **New** to add an event, or an event to change it. In a repeating event only that one changes.
6. In Today, selecting **Schedule** with a calendar name immediately writes a new event. Choosing Schedule twice creates two events. Editing or completing the local task leaves its event unchanged. The Reminders connection is separate and completing a reminder changes it in Apple Reminders.

### Connecting Google directly

Orbit normally reads Google Calendar through macOS, and macOS decides when it fetches, often only every 15 minutes. Connected directly, Orbit asks Google about every 25 seconds while your calendar is on screen and every 3 minutes otherwise, and only for what changed. macOS is then left out, so nothing appears twice.

1. Sign in at <https://console.cloud.google.com/projectcreate> with the account whose calendar you want, and create a project. The name doesn't matter.
2. In that project, turn on the Calendar API: <https://console.cloud.google.com/apis/library/calendar-json.googleapis.com>
3. Set up sign-in as **Personal**: <https://console.cloud.google.com/auth/overview/personal>. Only your own account can use it, and it needs no review. The choice is permanent for that project.
4. Create a client of the type **Desktop app**, if step 3 didn't already: <https://console.cloud.google.com/auth/clients>. A Desktop app needs no redirect address. Orbit listens on `http://127.0.0.1:43822` for the moment of the sign-in.
5. In Orbit, open Settings → Google Calendar, direct. Paste the client ID and secret, choose Connect, and sign in in your browser. Leave both boxes ticked.

The client and the sign-in stay in your Keychain. Events are kept in memory only. Disconnect also withdraws the access at Google. Guests aren't mailed about changes made this way.

## Your AI

The first time, Orbit asks which AI you use. Settings → Your AI changes it, and so does the switch at the top of its page. The page carries the name of the chosen one. Both can be connected at once, and permission questions come from both.

- **Claude Code**: progress, steps left, finished work and permission questions.
- **Codex**: progress, finished work and permission questions, and steps when Codex keeps a plan. Tried out with Codex 0.180 from the ChatGPT app, in a separate setup with a stand-in for its model.
- GitHub Copilot, Cursor and Google Antigravity aren't offered, because they couldn't be tried out here.

For Codex, choose **Connect Codex**. It works like the Claude connection below, with `~/.codex/hooks.json`. Codex ignores new hooks until you trust them: type `/hooks` in its command line, or open Settings, then Hooks, in its app. Codex waits for Orbit before it asks by itself, so a question stays in Orbit for just under two minutes and then moves to Codex. **Answer in Codex** or Escape hands it over at once.

### A checklist from elsewhere

A checklist Claude shows in a project chat appears here by itself, with the same title, steps and order, a moment later. It arrives through the connection Orbit already has. That only works for Claude Code on this Mac: work that runs in the cloud never reaches Orbit. After Orbit restarts, the list returns with Claude's next change to it.

`orbit-checklist` in this folder writes a small list that the AI page shows on top, only on the page of the AI it belongs to: `orbit-checklist set --ai Codex "Title" "First step" "Second step"`, then `step 1`, `done 1`, `wait 1`, `add "Text"`, `show` and `clear`. Inside Claude Code it is Claude's without `--ai`. Orbit notices the change by itself. The list is plain text in `~/Library/Application Support/Orbit/checklist/list.json`, readable only by you. It can't allow, run or open anything, and Orbit ignores a file that is broken, too big or open to others. After half an hour without a change it shows how old it is instead of a spinner. Once everything is done, he says so and it moves to Finished.

### Claude Code

Open Settings → Your AI and choose **Connect Claude**. Orbit shows what it adds to `~/.claude/settings.json`, backs the file up beside it and keeps your own hooks. Versions before this one also added a status line for usage. It does nothing now and goes when you choose Disconnect. Start a new Claude Code session afterwards. **Disconnect**, in the same place, removes only Orbit's entries.

- Requests: when Claude Code asks for permission, the character shows a bubble with the project, the tool and everything Claude sent, also over full-screen apps. When the character is off, carried or out of sight, the island opens instead. **Allow once** and **Deny** only take a real mouse or trackpad click, 0.8 seconds after the card appears. There is no "always allow". **Answer in Claude** or Escape gives no decision. The same happens if Orbit is closed, something fails or ten minutes pass. Claude's own prompt stays open the whole time, and whichever is answered first counts. Questions and plans can only be answered in Claude. In Claude's auto mode most steps never ask, so little arrives here.
- Progress: the page shows checklists and finished work, not a list of sessions. The number of tasks appears only when Claude makes a task list, and the total only if Orbit followed the session from its start.
- Works with sessions on this Mac that read `~/.claude/settings.json`: a terminal, the Claude app's Code tab and VS Code, also while you follow them through Remote Control. Cloud, SSH and Cowork sessions don't use that file. Cards that the Claude app shows by itself, such as the one to control your computer, aren't covered either. Answer those in Claude.
- Private: a small program, `Orbit.app/Contents/Helpers/orbit-hook`, passes each event over a socket file only your user can open. There is no network port, and nothing Claude sends is saved to disk except the short Finished list below.

- Checklist: when Claude keeps a list of steps, the page shows, with the project's name, the current step, the ones left and the finished ones, with a count such as "3 of 7 done, 4 left". Orbit never guesses a time or a percentage. Many sessions have no list, because Claude Code doesn't offer its task tools with every model. If Orbit joined midway, it says that there may be more steps.
- Finished: project names and short step titles of the last 7 days, at most 50, in `~/Library/Application Support/Orbit/claude-finished.json`, readable only by you. Clear empties it, and Settings → Your AI turns it off.

## Character

Press and drag to pick him or his panther up, and let go anywhere: he climbs back to a free place in the strip. A click gets a wave. Held for too long he frowns, stomps and has a tantrum, then he sulks for a moment. Only presses on their own pixels are taken, by a small window that is there only while the pointer is on them, so it needs no permission. Settings → Character → Pick up with the pointer turns it off.

A small pixel character who lives in the strip beside the island, on the built-in display with the notch: Corin, a blue-haired wanderer with his black panther Nyx, Rook, a bell-warden with a hood, a carved mask and a staff with a brass bell, or Pip, a lamplighter. All were drawn for Orbit.

- Menu bar hidden, as in full screen: he walks and runs on both sides. The closed island, the open island and Home are solid. He brakes, stops beside them and looks. If one opens where he stands, he jumps to the nearest free side.
- Sometimes he knocks at the closed island, goes in through a small stone gate with a portcullis and a torch, and comes out on the other side.
- Sometimes he hangs his head out below the strip and looks around. It is only an animation: Orbit reads nothing on the screen for it. He doesn't do it within four seconds of typing.
- Menu bar showing: he stays between the two items he was between, and is free again once they are gone. If an item appears where he stands, he hops to the nearest gap, or fades out until one fits.
- The status icons' places come from the public window list, which needs no permission. Menu names need Accessibility access. Without it he only uses the icon side while the menu bar shows. Settings → Character has a button for it; Orbit never asks by itself.
- Clicks go through him. He hides while the screen is locked. While a video plays in a page he stays, but doesn't hang his head into it.
- When a video, slideshow or game fills the whole screen, he, Nyx, the sky, the camp, Grub and the small timer fade out, and come back about a second after it ends. Paused, it still counts. Ordinary messages wait until then; ended timers and permission requests show at the island as always. See below.
- With Reduce Motion he stands still, with a rare small emote.
- Nyx follows Corin in her own time and rests beside him. She keeps to the same rules. Where a gap only fits him, she fades out and comes back when there is room. Grub takes and brings both.
- Before a message Corin taps his blade on the ground, or Nyx roars without a sound.
- Settings → Character: separate switches for the character and the night sky, the trackpad corner, which one, the times of the camp, their names, with or without Nyx, size, energy, peeking, and hiding details in messages.

Press twice with one finger in the top left corner of the built-in trackpad to send him away or bring him back, from any app. Two light taps count, and so do two real clicks while the finger rests there, up to 0.65 seconds apart. Settings → Character shows live what Orbit notices: the trackpad, a touch, a touch in the corner and the double press, and why the last one didn't count. The switch there does the same, and so does ⌥⌘0 once you turn it on. macOS has no public way to see where a finger rests on the trackpad, so Orbit asks its private MultitouchSupport framework, only for this. It needs no permission. Orbit keeps counters and the time of the last press in memory, never positions. If a macOS update changes that framework, the gesture turns itself off and Settings says so. The presses still reach the app under the pointer.

Then the gate opens in the nearest side of the island, or of Home when that is open, and Grub comes out: a shaggy, mossy monster, drawn for Orbit. He chases the character, trips once, catches him and carries him home. Turned on again, he sets him down in front of the gate and waves. While the menu bar shows its items, there is no room for that, and two furry arms lift him out from above. Pressing again midway runs it backwards. With Reduce Motion he only fades. While he is away nothing is drawn or looked up for him, and messages appear under the island.

At night he leaves his guitar, pot and fire behind in a hurry, and the sky stays where it is.

He and Nyx play together, by day and at the fire: he throws a stick, pulls a string, wrestles with her or holds out an arm to jump over, and scratches her head at the end. All three characters do it, where there is room for both.

In the evening, from 20:00, he gathers sticks, lights a campfire and sits beside it, awake. From 23:00 to 07:00 he sleeps in a sleeping bag while the fire burns down, and in the morning he packs up. He also plays a small guitar, cooks soup in a pot or roasts something on a stick, and shares a bite with Nyx. It makes no sound. Stars cover the whole strip on both sides of the island, with a moon in tonight's real shape and now and then a shooting star. They make room for the menu bar's items. "Preview night" in Settings → Character shows all of it for about a minute at any hour. Settings → Character changes the times, and explains a time that can't work instead of saving it. The sky has its own switch and also works without him. Where there is no room for the fire he only takes the bag. For a message he gets up, tells it, and goes back.

Several at once: Settings → Character has a switch for each of them, and All. The number out is how many are on, and at least one stays while Character is on. Together they greet, talk, clap hands, dance and throw a small ball, and each of them plays with the panther. They never walk through each other. In the evening they sit around one campfire, listen to whoever has the guitar and get some of the soup, and at bedtime they sleep beside each other. Only one brings messages and requests, and you choose which. When Grub takes him, the others run after him. Whoever finds no room beside the island rests until there is some. All of it is one film, played by the system: with three out Orbit's own share of the processor stays far below one percent.

How it runs: Orbit works out the next seconds of the story ahead of time and hands them to Core Animation as small pictures and a few keyframes. The system plays them. Orbit wakes up only when something changes or the next piece is due. Away from the top of the screen it stops listening to the pointer for a moment after each movement. While the display sleeps or the screen is locked it only does what is due. Settings → Battery → Save battery lets him rest more, stops the twinkling and looks less often for copied text: by itself on battery and in Low Power Mode, or always, or never.

### Full-screen video

Settings → Character → Hide during full-screen video, on by default. An app or browser window that is only in macOS's full-screen mode keeps him, also with a video playing in the page. Orbit goes by the shapes in the public window list, without titles, pictures or any permission, and doesn't know which site is open.

- Brave and Chrome: in full screen their tab strip and toolbar are two windows of their own. For a video these wait above the screen, and the window behind them gets lower. That also tells a video from a window whose toolbar is hidden by choice. Measured on macOS 26.5.2 with a page and a clip of our own.
- Safari: the rule comes from WebKit in a test window, not from Safari itself.
- QuickTime, TV, VLC and IINA in full screen count once a film plays, and until they leave full screen. An active app that covers the camera's strip as well, such as a game or slideshow, always counts. Both are worked out, not measured.
- Every other browser and any shape Orbit doesn't know leave him visible. "Always hide in these apps when full screen" is for those.
- While hidden, Orbit looks again about every 0.6 seconds. His empty window stays open meanwhile, and one that macOS shows only on some Spaces is put back on all of them.
- Only the built-in display counts. It looks after a change of Space or app or a click, and has to see the same for half a second. A key can start a video without macOS saying so, so with a browser or player in front it also looks every second while something plays, and every four otherwise.

## Messages

He runs to a free spot, rings, and says it in a bubble below him: one of fifteen short phrases when an AI finished a task, each used once before any comes again; that an AI stopped with an error, or needs an answer in its own window; a task is due; a Google Calendar event starts; a timer or focus session ended; and Orbit's own short notes. Without him, or without room for him, the same bubble appears under the island.

- Clicking the bubble opens the page it is about, or the app Claude is waiting in. It never answers a request.
- When an AI needs your OK, he comes out and asks: which AI, what it wants to do, and the exact command or file. A long one says so and opens with Show all. Deny and Allow once take only a real click, 0.8 seconds after the card appeared, and no key. It works in full-screen apps and never takes the keyboard. Several wait in line. Answered in the AI's own window, the card closes. If he is off, carried, hidden for a video or finds no room, the island opens with the same question.
- What needs you comes first and stays 20 seconds, other messages 8. More than three waiting become one. Bubbles wait while the screen is locked or asleep.
- What nobody clicked is listed on Home for the day, in memory only.
- Tasks and events that came up while the Mac slept or Orbit was closed are told once, up to a day back.

## Controls

The menu bar icon is hidden by default. Use Settings → General & display → Menu bar to show it. The closed island stays still at camera height when you switch windows or Spaces. Hover for 300 ms over the camera to reveal the music island. The island stays open as long as the pointer remains over it. Moving away closes it. Scroll the sidebar for more tools. The default ⌥⌘ shortcuts use 1 for Today, 2 for Tray, 3 for Clipboard, 4 for Apps, 8 for full-screen Apps and 9 for Calendar. If another app has claimed a shortcut, change the modifier group in Settings. To start Orbit automatically, enable Launch at login in General & display.

- Tray keeps file references for the session. Drag files back out, one by one or with Drag all, or use AirDrop. Other apps get a copy, and the originals stay where they are. Orbit keeps no copy of a file that has its own place: a file you move or rename is followed, and one you delete says so and can't be dragged until it is back. Drag something over the island and it opens on Tray. The picture that floats in the corner after a screenshot, a picture from a browser and plain picture data have no lasting place, so Orbit keeps a copy in `~/Library/Application Support/Orbit/Tray`, up to 1 GB in all. Those are still in Tray after a restart, and go to the Trash when you remove them there. Files pins folders and sorts their contents.
- Clipboard recording is opt-in, text only, memory only. Pause it before copying sensitive content. Notes, snippets, task titles and settings use local app preferences. They are not a secrets vault.
- Apps and Shortcuts use the item menu for favorites and groups. Clicking a shortcut runs it.
- Music defaults to the Spotify desktop app with Connect, Live music, Wave and Hide idle enabled. Allow Orbit to control Spotify when macOS asks. If access was denied, open System Settings → Privacy & Security → Automation → Orbit and enable Spotify. During playback the cover appears on the left and four color-matched bars animate on the right. The four bars are a decorative animation. They never listen to the music. Only class notes use the microphone. Turn the bars off with Wave. When music starts, the island grows out of the notch. When it pauses, the island waits about a second and shrinks back into the notch, unless a timer is running. A quick pause or a track change leaves it still. With Reduce Motion it fades instead. Music also supports Apple Music and a browser through Automation. Mirror starts only on request. Closing its view stops the camera.
- Music in a browser: choose Browser as the player. It works in Brave, Chrome, Safari, Edge, Arc, Vivaldi and Opera; tried here with the script words of Brave, Chrome and Safari. macOS asks once for each browser you use it with. The browser also needs a switch of its own: View → Developer → Allow JavaScript from Apple Events, in Safari it is in Settings → Developer. Until it is on, Orbit says so and shows nothing from the page. While it is on, any app you allowed to control that browser can run scripts in its pages, so turn it off again if you don't use this.
  - Orbit looks at the tab in front in each window and at the tab that had the music before, and takes the one that plays. It reads the title, artist, state and time there and nothing else, and keeps none of it. Private windows are left alone, except in Safari, which doesn't say which ones are private. There is no cover. Previous and next work on YouTube and pages built like it.
  - Firefox lets no other app read or control its pages, so it can't work there. Sites that hide their player from the page may show nothing.
- Add to playlist: with Spotify as the player, choose + in the music island, then a playlist you can edit. The + turns into a checkmark when the song is in your Liked Songs or already in one of those playlists, and the list marks which ones. Clicking the checkmark still lets you add the song to another playlist. Orbit asks before adding a song twice. A lock means macOS needs your OK to read the sign-in after an update, and an orange ! means Spotify needs you to connect again; click either to fix it. It shows + whenever it isn't sure, such as offline or while playlists are still being read. To keep this quick, it saves playlist, snapshot and track ids in ~/Library/Application Support/Orbit and deletes them on Disconnect. Set it up once in Settings → Spotify playlists. Spotify requires your own developer app, owned by a Premium account, with the redirect URI `http://127.0.0.1:43821/callback`. Orbit uses the PKCE sign-in without a client secret, asks only for playlist access and to read your Liked Songs, never to change them, and keeps the sign-in in your Keychain. After an Orbit update, macOS may ask you to allow Keychain access again. Spotify ends the sign-in after about six months.
- The left bar gets wider or narrower when you drag the line beside it. Pulled narrow, it shows only icons. Double-click the line to reset it, or use Settings → General & display.
- Calendar: swipe sideways with two fingers to go a week back or on. The week follows your fingers and springs back after a short swipe. In the day and month view it moves a day or a month. The arrows do the same, and Today returns.
- Reminders: Add reminder in Calendar or Today, with a day, a time and a repeat. They show on their day, and the character tells you at the time, or when Orbit opens again if it was closed. A repeating one goes on for ever, or ends on a day you choose, which still counts. Ticking off a repeating one moves it to its next time, and after its last day it is finished. Orbit keeps them itself. Settings → Calendars & reminders → Also save my reminders in Apple Reminders is off by default; macOS asks when you turn it on, and changes made in Apple's app don't come back.
- Class notes: in Notes → Classes, press Record class. A small red dot stays at the left of the island until you press Done, whatever else is open. While paused it is a ring. The time is on the Classes page. Settings → Class notes has the choices.
- Record with Granola: in Notes → Classes, choose Orbit or Granola. With Granola, Record class opens a new note there by Granola's own link, `granola://new-document`. Granola records it, you stop it there, and the notes stay there. Orbit can't see whether Granola records, so it shows no red dot, and it records nothing itself meanwhile. Without the Granola app its website opens.
  - Who listens: Gemini, for classes that mix English, Darija and French, with your own key, or this Mac, in English only, where the sound never leaves it (macOS 26, English speech installed).
  - Who writes the notes: Gemini, Claude Code or Codex, or nobody. Claude Code and Codex have to be signed in for use outside their apps. They get the text only, with every tool, file, hook and command switched off.
  - The first time, Orbit says what goes where, and nothing leaves the Mac before you agree. With a free Gemini key Google may use the recording, and people there may listen to it.
  - During class, a part goes out about every three minutes and the notes are renewed about every six. Only at the end sends 20 minutes at a time after Done, with the fewest requests.
  - Without internet, or when a limit is used up, it keeps recording and catches up later by itself. After a crash or an empty battery the class is there up to the last seconds. Closing the lid stops the recording until you open it again.
  - Every part goes out with its exact length and a second of silence at the end. Orbit then compares how much Google took in, and where the text ends, with the recording. What is missing is asked for again, and what stays missing is named with its time in the transcript.
  - Google's two models are `gemini-3.8-flash` and `gemini-helium`. When one is busy, or slow to answer, the other one is asked too. When both are busy, the page says so and Orbit tries again, soon at first and then less often.
  - A free key has a limit for each day, which starts again at midnight in California. Answers that Google is busy seem to count too, so Orbit waits longer between tries, and a model whose limit is used up is left alone until then. "Only at the end" needs the fewest requests, and with Claude Code or Codex as the writer Gemini is needed only for listening.
  - The key is in your Keychain and goes only to Google, in a header. Sound (about 15 MB an hour), transcript and notes are in `~/Library/Application Support/Orbit/Classes`, readable only by you. Deleting a class or its recording moves it to the Trash.
- Apple Music: with Music as the player, + adds the song that is playing to your library or one of your playlists. The checkmark comes from Music itself. macOS asks once whether Orbit may control Music. A Spotify song can't be added there without a paid developer account, but the magnifying glass in the playlist list opens Music with a search for it.
- A running timer is at the top left of the screen. While the island is open it is in the middle, right under the camera.
- Timers include focus cycles, breaks, a countdown and stopwatch, on a flip clock. Each takes any length up to 99 hours: type hours and minutes, use − and +, or pick a usual one. Orbit remembers it. Clock shows the time and date on it. While one runs, a small clock stands at the top left of the screen. It fades out as soon as the menu bar's names and icons appear, or the island or Home opens, and comes back afterwards. Paused, it is dimmed. If the menu bar is always visible, it stays hidden. Trackers holds water, counters and days left. System shows power, traffic and Mac information.

## Scope and verification

Orbit is an independent implementation. Safari uses Automation instead of a bundled extension. No Google account is bundled. Google Tasks sync is not included.

The tests never contact Spotify, Claude, Codex or your real settings for them. A local stand-in covers its sign-in, requests, errors and duplicate checks. The local tests also include hover timing and the bar animation. They cover task persistence, completion and removal, UTC calendar draft encoding, clock formatting SwiftUI layout construction, compact artwork rendering, playback state changes and idle visibility. They do not exercise external accounts, permission grants, actual event writes, camera capture, AirDrop, live music, login items or every display configuration.

## Development

Run `ORBIT_SIGN_IDENTITY="Orbit Local Signing" ./build.command` to build Build.noindex/Orbit.app with the local certificate, so macOS keeps its privacy permissions between builds. Without the variable the build is ad-hoc signed. Run ./test.command after building, then `ORBIT_SIGN_IDENTITY="Orbit Local Signing" ./install.command`. It packs the installed Orbit into one archive in `Orbit-backups`, beside this folder, quits it, installs the new build, opens it and removes the build. If a step fails it puts the old one back. Only the newest archive stays; the one before goes to the Trash.

To restore: quit Orbit, double-click `Orbit-backups/Orbit-<date>.zip` in Finder, and move the unpacked Orbit into Applications, replacing the one there. The signature and permissions are kept.

The app targets arm64 macOS 15 or later. This local build is not notarized. An ad-hoc rebuild may prompt again for privacy permissions.

## Clocks

Settings → Clock has one switch each for the running timer at the top left, the time in Orbit's window, and the Clock page in Timers. The eye at the top right of the Timers page hides or shows the first one as well. A hidden timer keeps running, and the closed island shows it.
