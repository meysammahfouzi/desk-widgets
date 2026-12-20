# Changelog

Hand-written, grouped under **Feature** / **Bug fix** / **Improvement**. Newest first.

## [Unreleased]

### Feature

- A **Days until** widget: counts the days to a date you pick, with a label. Right-click to add, edit or delete dates; they are remembered between launches. Several dates are allowed and the nearest one still to come is shown. On the day it says "Today", and once every date has passed it shows the days ago. It has the solid and glass looks, the hover close cross and a round compact badge that slides the event name out of its ring, as a wing to the left, while the pointer is on it. With several dates, the full widget slides out the next date in a wing to the left on hover (#12).

### Improvement

- The minimized Clock shows today's date in a wing that slides out to its left while the pointer is on it, in place of the panel under it (the Timer bar docked below no longer has to be stepped around).

## 1.7.0 - 2026-12-16

### Feature

- A second Clock face, **Orbit**: the hour in the middle and one blue line that stretches from 12 to the current minute. A new button on the Clock shows both faces to pick from; the choice applies to the full widget and the minimized dial and is remembered (#27).

### Improvement

- Every widget keeps one size for its full form and another for its minimized one, so resizing one never changes the other (before, only the IP widget did, and only once its circle had been resized).

## 1.6.0 - 2026-12-15

### Feature

- A magnifier pill pops in above every widget (full and small; under it at the top of the screen) while the pointer is over it, and steps its size up or down through the Size menu's sizes, and pinching on a trackpad resizes any widget (including the small forms) freely between 25% and 300%. A Timer bar docked to the Clock keeps taking the Clock's size (#25).

## 1.5.0 - 2026-12-14

### Bug fix

- The Timer's button text stays readable when the widget is small.

### Improvement

- Buttons and timer controls now pop in one after another when you point at a widget, and a widget fades in when it changes between full and minimized. With Reduce Motion on, they only fade.
- CI no longer runs again when a pull request is merged into `main`; it can still be started by hand.
- A finished Timer now chimes every 2 seconds for up to a minute, until you dismiss it, run it again or close it. Pointing at the minimized bar shows the time left beside it and text buttons under it for the state it is in: Start 5, 10 or 15 Min, Stop, Pause, +1 Min, Resume, Dismiss or Restart.
- The IP widget's flag now fills its whole circle, inside a narrow raised white frame, instead of sitting small in the middle.

### Feature

- Pointing at the minimized Clock opens a panel with today's date.
- A refresh button on the IP widget, full or minimized, looks the address up again; the flag dims while it does.
- Each widget can be minimized with the **−** button that appears when you point at it, and expanded again the same way (#23). The Clock becomes either a small digital clock with old-style seven-segment digits and a blinking colon, or just its analog dial in the same raised white frame as the flag (a button for each), the Timer either a narrow row of the ring's pills that lights up as time passes, the newest one blinking, or a circle with the full Timer's ring and the time left in seven-segment digits (a button for each), and IP the flag filling a circle as big as the dial (a WebRTC leak keeps its red ring and badge). The bar docks under the Clock, takes its width and moves with it; drag it away to place it on its own. The choice is remembered between launches. The IP circle has its own size, so resizing it leaves the full widget as it was.

## 1.4.0 - 2026-12-10

### Feature

- Point at a widget to get two buttons in its top-right corner: a red cross that closes it, and **+** to bring back a closed one (#21). The cross on the last widget quits the app, and **+** only shows when something is closed. The Timer's preset buttons are a little shorter to make room. Windows fade in and out.

### Improvement

- Closing a widget now stops it, from the cross or from **Modules**: a closed Timer is cancelled instead of counting down out of sight and ringing later, and the IP widget makes no network calls while closed (#21).
- CI runs on `macos-15`; GitHub no longer supports the `macos-14` runner (#20).

## 1.3.0 - 2026-12-08

### Feature

- Every switched-on widget is now its own window, all visible at once with no switching (#17). They start stacked on top of each other in the top-right corner, and each one can be dragged anywhere on its own. Position and size are remembered per widget, and each widget has its own **Size** menu.

### Improvement

- `DESKWIDGETS_DEMO_IP="ip,code,country"` shows a made-up address and country on the IP widget (no network calls), for screenshots. The README screenshots now show the stacked widgets (#17).
- The page dots are gone, and so is the saved "current page" setting. A running timer and the WebRTC leak badge are visible on their own widgets.

## 1.2.1 - 2026-12-08

### Bug fix

- The built app bundle (`DeskWidgets.app`, with the compiled binary) was committed by mistake in 1.2.0. It is no longer tracked and is now in `.gitignore`, so `bash build.sh` leaves the working tree clean (#3).

## 1.2.0 - 2026-12-08

### Feature

- New **IP** page: the flag, address and country of your public IP, refreshed every 5 minutes and when the network changes. A drop-down shows the public IP next to the WebRTC IP (#3).
- WebRTC leak check: a native STUN probe over UDP is compared with the address websites see. A mismatch shows a red warning badge on the flag and turns the page dot red (#3).
- Unit tests for the STUN parser, the leak decision and the flag emoji.

## 1.1.1 - 2026-12-07

### Improvement

- Removed the Remote page (CPU and RAM of a machine over SSH) added in 1.1.0. It was built here by mistake and now lives in [Ring Meter](https://github.com/meysammahfouzi/ring-meter-mac) (ring-meter-mac#1).

## 1.1.0 - 2026-12-07

### Feature

- New **Remote** page with CPU and RAM rings for a Linux machine reached over SSH (#13). Pick the machine in the right-click menu under **Remote host** (the `Host` aliases of `~/.ssh/config`). It uses the system `ssh` with your own keys and agent over one shared connection, and shows a status (no host, connecting, offline, auth failed, timed out) instead of stale numbers.

## 1.0.1 - 2026-12-07

### Improvement

- Added a GitHub Actions workflow that builds the app (`swift build -c release`) on every pull request and push to `main`. A PR labelled `ci-blocked` skips it.
- Added `CLAUDE.md`, `CHANGELOG.md` and `ROADMAP.md` for the shared release workflow.
