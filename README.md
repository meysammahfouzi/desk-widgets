# Desk Widgets

A small always-on-top widget for macOS, built with Swift and SwiftUI. It floats above your
windows and holds a few pages. The look is the same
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

## Pages

| Page | Widget |
| --- | --- |
| **Clock** | Analog clock with the weekday and date |
| **Timer** | Countdown ring. Click 5, 10, 15, 25, 30 or 60 min to start; pause, add a minute or cancel while it runs |

Planned: Pomodoro, weather for your city, calendar, public IP with a flag.
For a CPU and RAM monitor, see [Ring Meter](https://github.com/meysammahfouzi/ring-meter-mac),
which is a separate app.

## Features

- **Always on top.** Floats above other windows, on every Space and over full-screen apps.
  It never takes focus from the app you are working in.
- **Pages.** Small dots in the bottom-left corner switch between the modules you have turned on.
- **Timer alert.** When a timer ends you hear a chime and get a notification (macOS asks for
  permission the first time). The page dot turns amber while a timer is running, so you can
  see it from another page.
- **Modules.** Once there is more than one page, right-click and use **Modules** to turn pages on or off. At least one stays on.
- **Resizable** from 30% to 200% in the right-click menu, or by dragging an edge.
- **Glass background** (optional). A blurred, semi-transparent panel that follows your light or
  dark appearance setting.
- **No Dock icon, no menu bar item.** Everything is in the right-click menu.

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

## Project layout

```
Sources/DeskWidgets/
  App.swift            entry point (accessory app, no Dock icon)
  AppDelegate.swift    floating panel, sizing, glass blur layer, drop-down resizing
  Deck.swift           the list of modules, which are on, current page, drop-down state
  MeterView.swift      widget shell, panels, page dots, glass styling
  ClockViews.swift     Clock page (and a time zones panel, not shown yet)
  TimerState.swift     countdown logic, alert sound and notification
  TimerViews.swift     Timer page: ring, preset and control buttons
  Settings.swift       remembered settings (glass on/off)
```

Adding a module means adding a case to `Module` in `Deck.swift`, a face view for the widget and
a panel view for its drop-down.

## License

MIT, see [LICENSE](LICENSE).
