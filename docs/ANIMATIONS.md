# Animations

Everything in Desk Widgets that moves, fades or blinks. Change this file when you change one of them.

## Pop-in on hover

The one animation most things share. It lives in `Sources/DeskWidgets/Reveal.swift` and is applied with
`.reveal(shown, order:, from:)`.

| | Appearing | Leaving |
| --- | --- | --- |
| Curve | spring, `response: 0.35`, `dampingFraction: 0.62` | ease-in, 0.15 s |
| Size | 40% → 100% | back to 40% |
| Opacity | 0 → 1 | 1 → 0 |
| Position | slides in from `from` points away | back to `from` |
| Stagger | 45 ms × `order` | none |

`response` is how quick the spring is. `dampingFraction` is the bounce: 1.0 has none, lower values
overshoot more. The starting size is in `Reveal.body`, the stagger in `RevealTiming`.

| What | `order` | Comes from |
| --- | --- | --- |
| Corner buttons of a full widget | cross first, then leftwards | 8 pt below |
| Magnifier pill (its own window above the widget, under it at the top of the screen; none for a docked bar) | 0 | 10 pt towards the widget |
| Expand and close on a small widget | expand 0, close 1 | 8 pt below |
| Refresh on the small flag circle | 2 | 8 pt above |
| Text buttons of the minimized Timer | the one nearest the Timer first | 14 pt towards the Timer |
| Time left beside the Timer bar | 0 | 12 pt towards the bar |
| Date panel of the minimized Clock | 0 | 14 pt towards the Clock |

**Reduce Motion** (macOS setting): no growing or sliding, only the fade.

**Leaving a grown window.** The Timer's buttons and time and the Clock's date panel sit in space the
window adds on hover. That space is removed as soon as the pointer leaves, so they disappear at once,
without the leaving animation.

**Timing detail.** `Reveal` starts its animation on the next turn of the run loop. A window that has
just grown would otherwise animate the move to the new place as well.

## Window fades and resizes

In `Sources/DeskWidgets/AppDelegate.swift`.

| When | Animation |
| --- | --- |
| A widget is opened or closed | fade, 0.18 s (`fadeDuration`) |
| A widget changes between full and minimized | the new form fades in, 0.25 s (`setCompact`) |
| A drop-down opens or closes | the system's window resize (`setTray`) |
| A size is picked from the **Size** menu | the system's window resize (`setScale`) |

## Inside the widgets

| What | Animation | Where |
| --- | --- | --- |
| A pill of the Timer's ring turns on or off | ease-out, 0.25 s | `SegmentRing` |
| The flag while the address is looked up | dims to 45%, ease-in-out 0.2 s | `IPFlagWell` |

## Blinking and ticking

These are redraws on a schedule (`TimelineView`), not eased animations, and Reduce Motion leaves them alone.

| What | Rhythm |
| --- | --- |
| Colon of the digital clock | on 0.5 s, off 0.5 s |
| Newest pill of a running minimized Timer (bar and circle) | on 0.5 s, off 0.5 s |
| A finished Timer: all pills, full and minimized | on 0.5 s, off 0.5 s |
| Analog clock hands | move once a second |
