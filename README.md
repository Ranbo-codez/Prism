<p align="center">
  <img src="docs/icon.png" width="132" alt="Prism app icon: a sun whose rays run through the colours of the spectrum">
</p>

<h1 align="center">Prism</h1>

<p align="center">
  <b>Every display setting on your Mac, one click away.</b><br>
  A native menu-bar panel for brightness, Dark Mode, Night Shift, True Tone, reference presets, colour profiles,<br>
  monitor identification, iPad Sidecar and Universal Control, and running with the lid closed on battery.
</p>

<p align="center">
  <img alt="macOS 14 or later" src="https://img.shields.io/badge/macOS-14%2B-1f6feb">
  <img alt="Apple silicon" src="https://img.shields.io/badge/Apple%20silicon-native-8250df">
  <img alt="Swift and SwiftUI" src="https://img.shields.io/badge/Swift-SwiftUI-f05138">
  <img alt="No network code" src="https://img.shields.io/badge/network-none-2da44e">
  <img alt="Licence: PolyForm Noncommercial" src="https://img.shields.io/badge/licence-PolyForm%20NC-6e7781">
</p>

<p align="center">
  <a href="../../releases/latest"><b>Download</b></a> &nbsp;·&nbsp;
  <a href="#build-it-yourself-fully-offline"><b>Build it yourself</b></a> &nbsp;·&nbsp;
  <a href="#exactly-what-runs-with-your-password"><b>What runs with your password</b></a>
</p>

<p align="center">
  <img src="docs/hero.png" width="880" alt="The Prism panel open under its menu-bar icon: sliders for the built-in and an external display, Dark Mode, Night Shift and True Tone buttons, an iPad section with Extend, Mirror and Keyboard & Mouse, and the Lid Closed on Battery switch">
</p>

---

Control Center's Display module gives you one brightness slider and three switches. Everything else is
buried in System Settings or not offered at all: your external monitor's brightness, the reference
presets, colour profiles, choosing which screen to mirror to your iPad, running with the lid shut on battery.

**Prism puts all of it in one panel that looks and feels like it shipped with macOS.** It's Liquid Glass on
macOS 26 and later. It opens instantly, closes when you click away, and uses about **27 MB of memory and 0% CPU**
while it waits in the menu bar.

## What's inside

### ☀️ Brightness for every screen
One slider per display, including your third-party monitor. When the monitor accepts **DDC/CI** commands,
Prism sets its real backlight, just like the buttons on the monitor. When it doesn't (some docks and HDMI
adapters block DDC), Prism dims the picture in software instead, so every screen gets a working slider.

### 🎨 Reference presets and colour profiles

<p align="center"><img src="docs/presets.png" width="880" alt="Prism's built-in display page listing presets such as Apple XDR Display (P3-1600 nits), HDTV Video, Digital Cinema, Design & Print and Photography"></p>

Switch the built-in display between **Apple XDR Display (P3-1600 nits)**, **Photography (P3-D65)**,
**Design & Print (P3-D50)**, **HDTV Video (BT.709-BT.1886)**, the Digital Cinema modes and the rest, with
a single click. Pick a **colour profile** for any display, or go back to its default. The page also shows
your Mac's model, chip, resolution and refresh rate.

### 🔍 Know your screens and match them to your Mac

<p align="center"><img src="docs/identify.png" width="880" alt="Prism's monitor page: a chromaticity diagram comparing the monitor's colour triangle with the Mac's P3 triangle, with gamut coverage, white point, HDR, manufacture date and signal, then Follow built-in brightness and a Warmth slider"></p>

Every monitor describes itself in a small block of data it sends over the cable (its **EDID**). Prism
decodes it and shows you what you actually own:

- **Maker and model**, from about 60 manufacturer codes (`VSC` → ViewSonic, `GSM` → LG, `DEL` → Dell…)
- **Size, resolution and refresh rate**
- **Colour gamut:** the panel's own red, green and blue drawn on a chromaticity diagram against your Mac's,
  with coverage worked out from them (for example *100% sRGB · 79% P3*)
- **White point**, **HDR** support and peak brightness, **manufacture date**, **bit depth** and connection

Nothing is looked up online and there's no list to go out of date. It works for any monitor, including ones
released after Prism.

Then **Match to Your Mac**:

- **Follow built-in brightness:** the monitor moves with your MacBook's screen (brightness keys
  included) and keeps whatever difference you set.
- **Warmth:** shift the monitor's white warmer or cooler until it matches your Mac's screen side by side.
  Prism works out the colour shift from the panel's own primaries, so 5,000 K means 5,000 K on *that*
  panel. There's a detent at the monitor's own white, and one click resets it.

> This is white balance by eye, not a calibration. For exact colour, use a hardware colorimeter.

### 🎛️ Tune the picture

<p align="center"><img src="docs/picture.png" width="880" alt="Prism's Picture section for a monitor: Saturation at 92%, Contrast at 106%, Midtones and Tint at normal, and open Red, Green and Blue Levels with Red at 90%"></p>

Reds too hot, blacks too grey, everything a bit flat? Each monitor gets its own picture controls:

- **Saturation**, from calmer to more vivid. Prism writes a small colour profile from the monitor's own
  primaries and sets it on that display; your previous profile comes back when you return to 100%, pick
  another profile or quit Prism.
- **Contrast** and **Midtones** (brighter or darker mid-greys).
- **Tint**, between green and magenta.
- **Red, Green and Blue Levels**, to pull back one colour on its own.

Everything except Saturation goes straight into the display's picture (its gamma table), so it works on any
monitor and over any cable. **Reset** puts the picture back without touching Warmth.

### 📱 Your iPad, three ways

<p align="center"><img src="docs/ipad.png" width="880" alt="Prism's iPad page with Extend and Mirror (Sidecar), a choice of which display to mirror, and Link keyboard and mouse (Universal Control)"></p>

Your iPad shows up by its own name.

- **Extend** your desktop onto it.
- **Mirror** a display to it, and choose *which* one.
- **Link keyboard and mouse** (Universal Control), so one pointer moves across both.

### 💻 Close the lid. Keep working.

<p align="center"><img src="docs/lid.png" width="880" alt="The Lid Closed on Battery switch turned on, with a Sleep Now button and the two pmset commands it is allowed to run"></p>

macOS only keeps running with the lid closed while it's on the charger. Prism lifts that limit, but **only
while an external display is connected**:

- Unplug the display with the lid closed and the Mac sleeps straight away, so it won't cook in your bag.
- At **10% battery** or below, Prism lets the Mac sleep. (Prefer to keep more in reserve? Pick anything
  from 5% to 80% in Advanced Settings.)
- Leave it idle for your normal *sleep after* time and Prism puts it to sleep, just as macOS would. Advanced
  Settings can change that to 5, 15, 30 or 60 minutes, or never (the battery limit still applies).
- Quit Prism and normal sleep comes straight back.

Turn it on or off with one switch. [Exactly what it runs is shown below.](#exactly-what-runs-with-your-password)

### ⚙️ Make it yours

<p align="center"><img src="docs/advanced.png" width="880" alt="Prism's Advanced Settings: a battery limit slider at 30%, sleep after no activity set to 15 minutes, the menu bar icon marker switch, six menu bar icon choices, a Show brightness switch and keyboard shortcut choices"></p>

**Options › Advanced Settings** has:

| Setting | Choices |
|---|---|
| Battery limit for Lid Closed on Battery | 5% to 80% (default 10%) |
| Sleep after no activity, lid closed | macOS's own timer, never, 5, 15, 30 or 60 minutes |
| Mark the menu bar icon while the Mac is held awake | on or off |
| External brightness | Automatic (the monitor's own backlight when it allows it) or software only |
| Darkest software dimming | 2% to 40% |
| Menu bar icon | six symbols |
| Brightness next to the menu bar icon | on or off |
| Keyboard shortcut to open Prism | off, ⌃⌥P, ⌃⌥⌘P or ⌃⌥D (no permission needed) |
| What the panel shows | Dark Mode / Night Shift / True Tone, iPad, Lid Closed on Battery, monitor details, brightness percentages |
| Where the panel opens | the screen you clicked, or the main display |

Changing the battery limit while the lid is closed takes effect a few seconds after you let go of the
slider, so dragging past today's charge doesn't send the Mac to sleep mid-drag. **Restore Default
Settings** undoes the lot.

## Beyond Control Center

| | Control Center | Prism |
|---|:---:|:---:|
| Built-in brightness, Dark Mode, Night Shift, True Tone | ✓ | ✓ |
| Night Shift warmth slider | System Settings | ✓ |
| Third-party monitor brightness | — | ✓ DDC or software |
| Reference presets (XDR, Photography, HDTV…) | System Settings | ✓ |
| Colour profile for any display | System Settings | ✓ |
| Identify a monitor: model, gamut, white point, HDR | — | ✓ |
| Monitor brightness that follows the built-in screen | — | ✓ |
| Monitor white balance | — | ✓ |
| Monitor saturation, contrast, midtones, tint and RGB levels | — | ✓ |
| Battery limit and idle time for lid-closed use | — | ✓ |
| Keyboard shortcut, menu bar icon and panel layout | — | ✓ |
| Extend or mirror to iPad | ✓ | ✓ and choose which display to mirror |
| Link keyboard and mouse to iPad | ✓ | ✓ |
| Lid closed on battery | — | ✓ |

## Download

Get **Prism.dmg** from [Releases](../../releases/latest), open it and drag Prism to Applications.

Prism is signed locally ("ad hoc"), not notarised by Apple, so the first launch needs one extra step:

1. Open Prism. macOS says it can't check it for malicious software. Click **Done**.
2. Open **System Settings › Privacy & Security**, scroll down and click **Open Anyway** next to Prism.
3. Confirm with your password or Touch ID.

If you'd rather trust only code you've read, build it yourself instead. It takes about a minute.

## Build it yourself, fully offline

All of Prism is in this repository: about 5,000 lines of Swift in [`Sources/`](Sources) and one
[`build.sh`](build.sh). There's no Xcode project, no package manager, no dependencies and no binary
assets: even the app icon is drawn in code ([`DevTools.swift`](Sources/DevTools.swift)). The build
downloads nothing. It runs only Apple's own `swiftc`, `iconutil`, `codesign` and `hdiutil`.

You need an Apple silicon Mac with macOS 14 or later and Apple's Command Line Tools:

```bash
xcode-select --install
```

Get the source (green **Code** button › *Download ZIP*, or `git clone`), then in the `Prism` folder:

```bash
./build.sh
```

```bash
./build.sh --install
```

```bash
./build.sh --dmg
```

`./build.sh` builds `build/Prism.app`. `--install` copies it to `~/Applications` and opens it.
`--dmg` makes `build/Prism.dmg`. A copy you build yourself isn't quarantined, so it opens without the
Gatekeeper step.

Check for yourself that Prism has no network code. This search prints nothing:

```bash
grep -rnE "URLSession|NWConnection|CFSocket|CFStream|https?://" Sources
```

## Exactly what runs with your password

To keep running with the lid closed on battery, sleep has to be switched off with
`pmset -a disablesleep 1`, and only an administrator can run that. Prism doesn't install a background
daemon or privileged helper tool. The first time you turn the switch on, macOS shows its standard password
prompt **once**, and Prism uses it to add this **single line** to `/etc/sudoers.d/prism-clamshell`
(`you` is your account name):

```sudoers
you ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1
```

That rule lets Prism run **exactly two commands, with exactly these arguments, and nothing else**: sleep
off and sleep on. It can't change any other setting, run any other program or read any file.

The full install script, from [`Clamshell.swift`](Sources/Clamshell.swift). It writes the line to a
temporary file, checks it with `visudo` (a malformed file is never installed), gives it the permissions
sudo requires, and moves it into place:

```sh
T=$(/usr/bin/mktemp /tmp/prism-sudoers.XXXXXX) \
  && /bin/echo 'you ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1' > "$T" \
  && /usr/sbin/visudo -cf "$T" >/dev/null \
  && /usr/sbin/chown root:wheel "$T" \
  && /bin/chmod 0440 "$T" \
  && /bin/mv -f "$T" /etc/sudoers.d/prism-clamshell
```

After that, these are the only commands Prism ever runs:

| Command | When |
|---|---|
| `sudo -n /usr/bin/pmset -a disablesleep 1` | Lid Closed on Battery is on, an external display is connected and the battery is above your limit (10% unless you change it) |
| `sudo -n /usr/bin/pmset -a disablesleep 0` | Any of those stops being true, or you turn the switch off or quit Prism |
| `/usr/bin/pmset sleepnow` | The display is unplugged or the battery reaches your limit with the lid closed, you click **Sleep Now**, or you've been idle for your *sleep after* time (needs no password) |

If something else has already switched sleep off (say, you ran `pmset` yourself), Prism leaves it alone.

Check or undo it any time:

```bash
cat /etc/sudoers.d/prism-clamshell
```

```bash
pmset -g | grep -i sleepdisabled
```

```bash
sudo rm /etc/sudoers.d/prism-clamshell && sudo pmset -a disablesleep 0
```

Or remove it from Prism's gear page, under **Permissions › Lid-closed helper**.

> While the hold is on, **Apple menu › Sleep** can't work, because macOS blocks all sleep. Use **Sleep Now** in
> Prism's panel instead. If Prism is force-quit, the hold stays until Prism opens again and re-checks it, or
> until you run the last command above.

## Permissions

| Permission | Used for | Asked when |
|---|---|---|
| **Accessibility** | Pressing Control Center's own *Link keyboard and mouse* switch for you (details below). Nothing else. | The first time you press **Keyboard & Mouse** |
| **Administrator password** | Installing the one-line rule above. Once. | The first time you turn on **Lid Closed on Battery** |
| **Automation (System Events)** | A fallback for Dark Mode, used only if macOS ever removes the private call Prism normally uses | Normally never |

No Screen Recording, no Input Monitoring, no Full Disk Access, no Location, no Bluetooth, no network.

## How it works

Apple doesn't offer public APIs for most of this, so Prism uses the same private frameworks that
Control Center and System Settings use, loaded at run time. If a macOS update removes one, that control
shows as unavailable instead of crashing. This is also why Prism can't be on the Mac App Store.

| Feature | How | Tested |
|---|---|---|
| Built-in brightness | DisplayServices | ✅ |
| External brightness | DDC/CI over the cable; otherwise software dimming through the display's gamma table | ✅ software dimming. DDC is implemented but untested: the monitor it was tested on doesn’t accept DDC over its connection |
| Dark Mode | SkyLight | ✅ |
| Night Shift, True Tone | CoreBrightness | ✅ |
| Presets | MonitorPanel (what System Settings › Displays uses) | ✅ |
| Colour profiles | ColorSync (public API) | ✅ |
| Monitor identification | The EDID macOS keeps in the I/O Registry, decoded by Prism; the Mac's name from its device tree | ✅ |
| Warmth | Per-channel gamma gains computed from the monitor's EDID primaries (Planckian locus, Kang et al. 2002) | ✅ 4,500 K applied, measured and restored |
| Contrast, midtones, tint, RGB levels | A tone curve written into the display's gamma table | ✅ the table read back matches the curve exactly at all 1,024 steps, then restored |
| Saturation | An ICC v2 display profile (matrix + gamma) built from the EDID primaries, set through ColorSync | ✅ profiles pass ColorSync's own verification; set on the monitor and the previous profile restored, no files left behind |
| Advanced settings | Stored as one value in Prism's preferences; unknown or out-of-range values fall back safely | ✅ decoding, ranges and the battery-limit rules tested; all three shortcuts register and all six icons draw on macOS 27 |
| Panel size and scrolling | Every page keeps the home page's height and scrolls | ✅ checked live through Accessibility: same size on the monitor page, scrolls to the end |
| Follow built-in brightness | Reads the built-in level and scales the monitor to match | ⚠️ not yet tested |
| Extend / Mirror to iPad | SidecarCore, plus CoreGraphics mirroring (public API) | ✅ connect, extend, mirror, back to extend, disconnect |
| Link keyboard and mouse | Control Center's switch, through Accessibility; state from Universal Control's own system notifications | ✅ linking. The new state display is awaiting a check |
| Lid Closed on Battery | `pmset disablesleep`, with the guards above | ✅ running lid-closed on battery with an external display |

**Why Accessibility for Universal Control?** macOS refuses Universal Control requests from any app that
isn't signed by Apple (its agent answers *missing entitlement*). So Prism opens Control Center, presses the
same switch you would, and closes it again. You'll see Control Center flash open for a moment.

**Self-tests.** Run these from `~/Applications/Prism.app/Contents/MacOS/Prism`:

- `--selftest` prints everything Prism can see.
- `--selftest-write` flips each setting, checks it took and puts it back.
- `--selftest-warmth` applies a warm white to each monitor, measures it and restores it.
- `--selftest-picture` checks the saturation profiles and the tone curve on each monitor, then restores it.
- `--selftest-settings` checks the Advanced settings (no real settings are read or changed).
- `--selftest-scroll` opens the panel, goes to a monitor's page and scrolls it (run it with `open`, so
  Prism's own Accessibility permission applies).
- `--selftest-sidecar` runs the full iPad sequence.

## Privacy

- **No network code at all.** Prism never connects to anything: no analytics, no update checks, no accounts.
- Settings stay in Prism's own preferences on your Mac (`defaults read com.ranbirdhall.prism`).
- Monitor details are read locally from the EDID. The serial-number field is skipped when decoding.

## FAQ

**Intel Macs?** No, Prism is Apple silicon only.

**Will my monitor get real hardware brightness?** If it accepts DDC/CI over its connection, yes. Many
monitors do over USB-C and DisplayPort; some docks and HDMI adapters block it. Either way you get a working
slider.

**Will a macOS update break it?** Possibly, for the parts built on private frameworks or Control Center's
layout. Those controls then show as unavailable; everything else keeps working.

**Does software dimming, Warmth or the picture controls survive quitting?** No. macOS restores the screen's
normal colours as soon as Prism quits, Prism puts back the profile it replaced for Saturation, and it
reapplies your settings when it opens again. (If Prism is force-quit while Saturation is changed, the
monitor keeps Prism's profile until Prism opens again, or until you choose another profile.)

## Licence

[PolyForm Noncommercial 1.0.0](LICENSE): free to use, study, change and share for any non-commercial
purpose. Made by Ranbir Dhall.

<sub>Screenshots show demo data. Prism isn't affiliated with or endorsed by Apple. Mac, MacBook Pro, iPad,
Sidecar, Universal Control, True Tone, Night Shift, Liquid Retina XDR and macOS are trademarks of Apple Inc.</sub>
