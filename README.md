# Prism

A menu-bar panel for your Mac's displays, built to look like the Display module in Control Center —
with the things Control Center is missing.

- **Brightness** for the built-in display and for external monitors
- **Dark Mode, Night Shift, True Tone** as round toggles (plus a warmth slider while Night Shift is on)
- **Display presets** such as *Apple XDR Display (P3-1600 nits)* and the reference modes, and **colour profiles** for every display
- **iPad**: *Extend* or *Mirror* your screen to it (Sidecar), and *Link keyboard and mouse* (Universal Control)
- **Lid Closed on Battery**: keep working on an external display with the lid shut and no charger connected — switch it on and off from the panel

Apple silicon Mac, macOS 14 or later.

## Install

```bash
./build.sh --install
```

That builds `Prism.app` with Apple's Command Line Tools (`xcode-select --install`), copies it to
`~/Applications` and starts it. Turn on **Open at Login** from the gear button in the panel. Right-click
the menu-bar icon for Options and Quit.

## How each part works

Apple doesn't offer public APIs for most of this, so Prism uses the same private frameworks that
Control Center and System Settings use. They can change in a macOS update; when one is missing, that
control shows as unavailable instead of crashing.

| Control | How | Tested |
|---|---|---|
| Built-in brightness | DisplayServices | ✅ |
| External brightness | DDC/CI over the cable when the monitor accepts it; otherwise software dimming (gamma) | ✅ software dimming. DDC is implemented but hasn't been exercised: the test monitor rejected DDC commands |
| Dark Mode | SkyLight | ✅ |
| Night Shift, True Tone | CoreBrightness | ✅ |
| Presets | MonitorPanel (System Settings › Displays) | ✅ |
| Colour profiles | ColorSync (public API) | ✅ |
| Extend / Mirror to iPad | SidecarCore + CoreGraphics mirroring (public API) | ✅ connect, extend, mirror, back to extend, disconnect |
| Link keyboard and mouse | See below | ⚠️ not yet tested |
| Lid Closed on Battery | See below | ⚠️ set-up and lid-closing not yet tested by hand |

`Prism --selftest` prints what Prism can see; `Prism --selftest-write` flips each setting, checks it
took and puts it back. Both are run from `~/Applications/Prism.app/Contents/MacOS/Prism`.

### Link keyboard and mouse (Universal Control)

macOS refuses Universal Control requests from any app that isn't signed by Apple (its agent answers
"missing entitlement"). So Prism presses the same switch for you in Control Center's Display panel
through Accessibility. That needs Prism allowed in **System Settings › Privacy & Security ›
Accessibility**; Prism asks the first time you press **Keyboard & Mouse**. Control Center's panel opens
and closes for a moment while it does this. Prism uses Accessibility for nothing else.

### Lid Closed on Battery

On battery, macOS always sleeps when you close the lid — there is no setting for it. The only way
round it is to disable system sleep (`pmset -a disablesleep 1`), which needs administrator rights. So
the first time you switch this on, Prism asks for your password once and installs a one-line rule in
`/etc/sudoers.d/prism-clamshell` that lets it run exactly `pmset -a disablesleep 0` and
`pmset -a disablesleep 1` — nothing else. You can remove it from the gear page.

Because disabling sleep is a blunt tool, Prism only holds it while it's needed:

- only while a physical external display is connected — unplug it with the lid closed and Prism lets
  the Mac go to sleep straight away, so it won't stay awake in a bag;
- never at 10% battery or below;
- after your normal "sleep after" idle time with no input and no app keeping the Mac awake, Prism puts
  the Mac to sleep itself, the way macOS would;
- when Prism quits, sleep is switched back on.

While the hold is on, **Apple menu › Sleep can't work** (macOS blocks all sleep), so use **Sleep Now**
in Prism's panel instead.

## Privacy

Prism has no network code and stores only its own preferences (`defaults read com.ranbirdhall.prism`).

## Licence

[PolyForm Noncommercial 1.0.0](LICENSE) — free to use, study and change for non-commercial purposes.
Not affiliated with or endorsed by Apple.
