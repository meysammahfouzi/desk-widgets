# Desk Widgets

A small always-on-top widget for macOS, built with Swift and SwiftUI. It floats above your
windows and shows a few widgets at once. The look is the same
glossy-segment style as [Ring Meter](https://github.com/meysammahfouzi/ring-meter-mac), which
this project grew out of.

<table>
  <tr>
    <th align="center">Solid</th>
    <th align="center">Glass</th>
  </tr>
  <tr>
    <td align="center"><img src="docs/desk-widgets-solid.png" width="260" alt="Solid dark panel"></td>
    <td align="center"><img src="docs/desk-widgets-glass.png" width="260" alt="Glass panel"></td>
  </tr>
</table>

<p align="center">
  <img src="docs/clock-faces.png" width="520" alt="The analog and Orbit clock faces, the face picker, and both minimized dials">
  <br><em>The two Clock faces, the picker, and the minimized dials</em>
</p>

## Widgets

| Widget | What it shows |
| --- | --- |
| **Clock** | Clock with the weekday and date, with a choice of two faces: analog, or Orbit (the hour and a minute trace) |
| **Timer** | Countdown ring. Click 5, 10, 15, 25, 30 or 60 min to start; pause, add a minute or cancel while it runs |
| **IP** | Flag, address and country of your public IP, so you can see at a glance whether a VPN is on. Warns on a WebRTC leak. Open the drop-down for the public and WebRTC addresses |
| **Days until** | Days left until a date you pick, with a label (a trip, a deadline). Right-click for **Add date…**, and **Edit…** or **Delete** for each one; dates are remembered. With several dates it shows the nearest one still to come, and pointing at the full widget slides the next one out to its left; on the day it says "Today", and after the last one has passed it counts the days ago. Minimizes to a round badge; point at it and the event name slides out of the ring to its left. Switched off at first on an existing install: turn it on from the **+** button or the Modules menu |

Planned: Pomodoro, weather for your city, calendar.
For a CPU and RAM monitor, see [Ring Meter](https://github.com/meysammahfouzi/ring-meter-mac),
which is a separate app.

## Features

- **Always on top.** Floats above other windows, on every Space and over full-screen apps.
  It never takes focus from the app you are working in.
- **All at once.** Every widget you have turned on is its own window. They start stacked in the
  top-right corner (Clock, Timer, IP) and you can drag each one anywhere. Position and size are
  remembered per widget.
- **Timer alert.** When a timer ends it chimes for up to a minute, until you stop it, and you get a notification (macOS asks for
  permission the first time). The full timer widget shows the countdown; the compact bar shows progress, and pointing at it shows the time left and the matching buttons.
- **WebRTC leak check.** Browsers use STUN over UDP for WebRTC, and that traffic can bypass a
  VPN and show your real address. The IP widget sends the same kind of STUN request and compares
  the address it gets with the one websites see. If they differ, the flag gets a red warning
  badge. If the STUN server does not answer, the widget says
  "WebRTC unchecked" and does not warn. This tests how your network routes UDP, not a
  particular browser, and it does not look at local (private) addresses.
- **Clock faces.** Point at the Clock and press **Choose a clock face** to see both, then click one. **Orbit** shows the hour in the middle and a blue line from 12 to the current minute. The
  minimized dial wears the same face.
- **Compact forms.** Point at a widget and press **−** to shrink it (the Clock and the Timer have two buttons each): the Clock to its round dial alone or a small digital
  clock with old-style digits, the Timer to a narrow bar that fills as time passes (red and blinking when done) or a round dial with its ring and the time left, IP to
  the flag filling a circle (a leak keeps its red ring and badge). Point at it again to expand or close
  it. The Timer's bar docks under the Clock, as wide as it, and moves with it; drag it away to place it anywhere.
  Pointing at the minimized clock opens a panel with today's date.
  Every widget remembers one size for its full form and another for its small one.
  Both forms have a refresh button to look the address up again.
- **Close and open from the widget.** Point at a widget and small buttons appear in its
  top-right corner: the red cross closes it, and **+** lists the closed widgets so you can bring
  one back where it was. The cross on the only remaining widget quits the app; that widget is
  back the next time you start it. You can also right-click and use **Modules**.
- **Closed means stopped.** Closing the Timer cancels its countdown, without asking, so it never
  rings later. Closing the IP widget stops its network lookups.
- **Resizable** per widget from 30% to 200% in the right-click menu, by dragging an edge, with the magnifier pill that pops in above a widget on hover, or by pinching on a trackpad (any widget, free from 25% to 300%).
- **Glass background** (optional). A blurred, semi-transparent panel that follows your light or
  dark appearance setting.
- **No Dock icon, no menu bar item.** Everything is on the widgets and in their right-click menu.

## Network use and privacy

While it is open, the IP widget contacts these services every 5 minutes and whenever the network
changes. When you close it, nothing is contacted. Nothing
is stored and there is no account or key:

- `api.ipify.org` and `api6.ipify.org` (your public IPv4 and IPv6 address)
- `ipwho.is` (the country of that address)
- `stun.l.google.com:19302` over UDP (the WebRTC leak check)

## Requirements

- macOS 13 (Ventura) or later
- Xcode or the Xcode Command Line Tools (`xcode-select --install`) to build it

## Build and install

```sh
git clone https://github.com/meysammahfouzi/desk-widgets.git
cd desk-widgets
bash build.sh
```

`build.sh` compiles a release build, wraps it into `DeskWidgets.app` with its icon, signs it
ad hoc, installs it into `/Applications` (or `~/Applications`) and launches it. After that you
can start it from Spotlight by typing "DeskWidgets".

For a quick test without installing, run `swift run -c release`.

For screenshots, `DESKWIDGETS_DEMO_IP="203.0.113.42,DE,Germany"` shows a made-up address and
country on the IP widget and skips the network calls:
`open -n --env DESKWIDGETS_DEMO_IP="203.0.113.42,DE,Germany" /Applications/DeskWidgets.app`.
`DESKWIDGETS_DEMO_TIME=05:40` stops the clock faces at that time, the same way.

## Project layout

```
Sources/DeskWidgets/
  App.swift            entry point (accessory app, no Dock icon)
  AppDelegate.swift    one floating panel per widget, sizing, glass blur layer, drop-down resizing
  Deck.swift           the list of modules, which are on, drop-down state
  MeterView.swift      widget view, panels, glass styling
  HoverControls.swift  the buttons shown when you point at a widget
  Compact.swift        sizes, bar fill and docking for the small forms
  CompactViews.swift   digital clock, timer bar, and the dial, timer and flag circles
  TimerBarActions.swift  the buttons under the minimized timer bar
  SevenSegment.swift   the digital clock's digits
  Reveal.swift         the pop-in animation of the hover controls
  ClockDatePanel.swift   today's date by the minimized clock
  DaysUntilState.swift   the dates, the day count and the add/edit dialog
  DaysUntilViews.swift   the Days until widget and its round badge
  ClockViews.swift     Clock widget (and a time zones panel, not shown yet)
  TimerState.swift     countdown logic, alert sound and notification
  TimerViews.swift     Timer widget: ring, preset and control buttons
  IPState.swift        public IP and country lookup, refresh on network change, leak status
  IPViews.swift        IP widget (flag, address, warning badge) and its drop-down
  Stun.swift           small STUN client and the leak decision
  Settings.swift       remembered settings (glass on/off)
Tests/DeskWidgetsTests/  unit tests (STUN parsing, leak decision, flag emoji, open and closed widgets)
```

Adding a module means adding a case to `Module` in `Deck.swift`, a face view for the widget and
a panel view for its drop-down.

## License

MIT, see [LICENSE](LICENSE).
