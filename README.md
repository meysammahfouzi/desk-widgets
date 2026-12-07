# Desk Widgets

A small always-on-top widget for macOS, built with Swift and SwiftUI. It floats above your
windows and holds a few pages, each with its own drop-down panel. The look is the same
glossy-segment style as [Ring Meter](https://github.com/meysammahfouzi/ring-meter-mac), which
this project grew out of.

## Pages

| Page | Widget | Drop-down (arrow on the bottom edge) |
| --- | --- | --- |
| **System** | CPU and RAM rings | Top three apps by CPU, and by memory |
| **Clock** | Analog clock, digital time and date, a second city (Tehran) | Time zones with the offset from here |

Planned: timer and Pomodoro, weather for your city, calendar, public IP with a flag.

## Features

- **Always on top.** Floats above other windows, on every Space and over full-screen apps.
  It never takes focus from the app you are working in.
- **Pages.** Small dots in the bottom-left corner switch between the modules you have turned on.
- **Drop-down.** The arrow on the bottom edge opens panels under the widget. The widget stays
  put and the window grows downward.
- **Modules.** Right-click and use **Modules** to turn pages on or off. At least one stays on.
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
  MeterView.swift      widget shell, System page, panels, page dots, glass styling
  ClockViews.swift     Clock page and time zones panel
  SystemSampler.swift  CPU, memory and swap sampling
  ProcessMonitor.swift top CPU and memory apps
  Settings.swift       remembered settings (glass on/off)
```

Adding a module means adding a case to `Module` in `Deck.swift`, a face view for the widget and
a panel view for its drop-down.

## License

MIT, see [LICENSE](LICENSE).
