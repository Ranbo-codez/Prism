<p align="center">
  <img src="docs/icon.png" width="132" alt="Prism app icon: a sun whose rays run through the colours of the spectrum">
</p>

<h1 align="center">Prism</h1>

<p align="center">
  <b>Every display setting on your Mac, one click away.</b><br>
  A native menu-bar panel for brightness, Dark Mode, Night Shift, True Tone, reference presets, colour profiles,<br>
  monitor identification, brightness keys for any monitor, iPad Sidecar and Universal Control, and running with the<br>
  lid closed on battery. Updates install in one click, and you can go back to any earlier version.<br>
  It can even look like any Mac since 1984.
</p>

<p align="center">
  <img alt="macOS 14 or later" src="https://img.shields.io/badge/macOS-14%2B-1f6feb">
  <img alt="Apple silicon" src="https://img.shields.io/badge/Apple%20silicon-native-8250df">
  <img alt="Swift and SwiftUI" src="https://img.shields.io/badge/Swift-SwiftUI-f05138">
  <img alt="Network: update checks only, and you can turn them off" src="https://img.shields.io/badge/network-update%20checks%20only-2da44e">
  <img alt="Licence: PolyForm Noncommercial" src="https://img.shields.io/badge/licence-PolyForm%20NC-6e7781">
</p>

<p align="center">
  <a href="../../releases/latest"><b>Download</b></a> &nbsp;·&nbsp;
  <a href="#-security-first"><b>Security</b></a> &nbsp;·&nbsp;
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

## 🔒 Security first

An app that changes your displays, reads brightness keys and can keep the Mac awake should earn your trust,
so you don't have to take any of it on faith:

- **Every line is here.** About 7,000 lines of Swift and one build script. No dependencies, no package
  manager, no binary files: even the icon is drawn in code.
- **Don't want the DMG? Build it yourself, offline.** Download the source, then one command builds the app
  on your own Mac. Apart from Apple's Command Line Tools (a one-time install from Apple), the build needs no
  internet at all. You can prove it: this builds Prism with macOS's sandbox blocking every network
  connection, and it still works.

  ```bash
  sandbox-exec -p '(version 1)(allow default)(deny network*)' ./build.sh --install
  ```

  [Step-by-step instructions.](#build-it-yourself-fully-offline)
- **One connection, and you can switch it off.** Prism's only network use is the update check, to GitHub.
  It sends nothing about you. Turn it off and Prism never connects to anything. [Privacy](#privacy)
- **Updates are signed.** Prism installs a new version only if it's signed with Prism's release key (1.0 to
  1.2 must match their published files exactly), and it deletes anything that fails.
  [How updates are checked](#-updates-and-going-back)
- **Your password allows two commands, nothing else.** Lid Closed on Battery installs one rule that lets
  Prism run exactly `pmset -a disablesleep 0` and `1`. [Exactly what runs with your password](#exactly-what-runs-with-your-password)
- **Prism never sees what you type.** For the brightness keys it asks macOS only for those keys, and
  watches only special keys (brightness, volume, media), never key presses. [How](#permissions)
- **Permissions only when you use the feature.** Accessibility, for the brightness keys on most keyboards and
  the iPad's Keyboard & Mouse button. No Screen Recording, no Full Disk Access. [Permissions](#permissions)
- **Found a problem?** Report it privately through [Security › Report a vulnerability](../../security).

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

<p align="center"><sub>Pictured: a made-up monitor. Yours shows the same rows; where your monitor doesn't report
something, the row says so.</sub></p>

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

### ⌨️ Brightness keys for your monitor

<p align="center"><img src="docs/keys.png" width="880" alt="A brightness bar under the menu bar, a glass capsule with a sun and sixteen segments, eleven of them lit, at the top centre of the screen, next to Prism's Brightness Keys settings: Always selected, the brightness keys chosen as the keys, 16 presses from dark to full, and a small screen with nine spots for where the bar appears"></p>

macOS's brightness keys only dim the Mac's own screen and Apple displays, and with the lid shut they have
nothing to dim at all. Prism gives them to your monitor:

- Put the pointer on your monitor and press your keyboard's **brightness keys**: the monitor dims, **16 steps** from dark to full like the Mac's own screen, with the lid open
  or closed. Move the pointer back to the Mac's screen and the keys dim that, as usual. Hold **⌥⇧** for
  quarter steps. **⌥** alone still opens Displays settings.
- It works with **any keyboard whose brightness keys work on your Mac**: Apple's own (the MacBook's and the
  Magic Keyboard), keyboards from other makers that have brightness keys, and PC keyboards, whose
  **F14 and F15** (Scroll Lock and Pause on many) change brightness on a Mac.
- Keyboard without brightness keys, or want different ones? **Pick your own two keys**, such as ⌃⌥↑ and
  ⌃⌥↓, in Advanced Settings.
- Each press **glides** to the next level instead of jumping, and quick presses or a held key run together
  into one smooth change.
- A **brightness bar** in the style of macOS 27's fades in on the monitor you're changing and fills along
  with it. It appears at the top centre; pick any of nine spots (corners, edges or the middle) in Advanced
  Settings, and Prism shows it there so you can see.
- Hold **⇧** as you press them to change **every screen at once**: the Mac's own, Apple displays and every
  monitor, one step each, wherever the pointer is.
- With several monitors, the keys dim the one the pointer is on, or all of them at once. Want the keys
  only while the lid is closed? Choose **Lid closed**.

**Prism never sees what you type.** Keyboards send the brightness keys in one of two ways, and Prism takes
each the narrowest way macOS allows:

- As **special keys**, the way volume and play/pause arrive. Most keyboards with brightness keys do this.
  Only an event tap can take these from macOS before it acts on them, and macOS allows one only with
  **Accessibility** permission. Prism's tap asks macOS for special keys only (brightness, volume, media),
  never key presses, so your typing never passes through it. Volume, media and every other special key go
  straight on.
- As **ordinary keys**: key codes 144 and 145 (a Magic Keyboard on macOS 27), or F14 and F15. For these
  Prism asks macOS for exactly those keys, the way apps set up global shortcuts, and macOS hands it those
  alone. This needs no permission, and neither do keys you pick yourself.

Prism only takes a plain press while it's for your monitor: the pointer is on it (or the lid is closed).
Elsewhere it holds just ⇧ + the keys, for every screen at once, and a plain press goes to macOS as usual.
While it takes the plain keys, it pauses macOS's own brightness shortcuts for them, so the Mac's screen
doesn't dim at the same time, and switches them back on as soon as the pointer leaves or Prism quits. (macOS
has no shortcut of its own for ⇧ + brightness, so that needs nothing paused.) That's the same switch as System Settings › Keyboard › Keyboard Shortcuts, used for this login only:
your saved settings don't change. If you've switched macOS's F14 / F15 brightness shortcut off to use those
keys for something else, Prism leaves them alone too.

### 🕰️ Every Mac since 1984

<p align="center"><img src="docs/looks.png" width="880" alt="Seven Prism panels side by side, each showing the same brightness sliders, buttons and switches in a different look: Macintosh (1984) in black and white, Platinum (Mac OS 8 and 9) in grey with bevels, Aqua (10.0 to 10.4) with pinstripes and blue gel buttons, Leopard (10.5 to 10.9), Yosemite (10.10 to 10.15), Big Sur (macOS 11 to 15) and Liquid Glass (macOS 26 on)"></p>

Prism can look like the Mac you grew up with. **Options › Advanced Settings › Look** has two choices:

- **Panel**: Prism's menu as the first Macintosh (1984), Mac OS 8 and 9 (Platinum), Mac OS X 10.0 to 10.4
  (Aqua), 10.5 to 10.9 (Leopard), OS X 10.10 to macOS 10.15 (Yosemite), macOS 11 to 15 (Big Sur) or macOS 26
  and later (Liquid Glass). Every control is redrawn for its years: sliders, switches, buttons, check boxes,
  choice rows, the highlight under the pointer, dividers, fonts, corners and shadows.
- **Brightness bar**: the bar the brightness keys show, as Aqua's dark square (Mac OS X up to 10.9), the
  frosted square of OS X 10.10 to macOS 15, the Display pop-up of macOS 26 to 27.1 (Tahoe) or the bar of
  macOS 27.2 and later. Picking one shows it on screen for a moment.
- **Keep them matched** (on at first) moves the other look to the same years when you pick one. Turn it off
  to mix them: a Platinum panel with the macOS 27 bar, say.
- Both start on **Automatic**, which follows your macOS, so nothing changes until you pick a look. On macOS 26
  and later that's Liquid Glass; on macOS 14 and 15, the Big Sur panel and the frosted square.

<p align="center"><img src="docs/bars.png" width="880" alt="Six brightness bars, each about two-thirds full: Aqua's dark see-through square with a white sun and a row of blocks, Yosemite's frosted square with an outlined sun, a black-and-white Macintosh bar with a double frame, a grey Platinum bar with lavender segments, Tahoe's Display pop-up with a slider, and macOS 27's capsule with a sun and segments"></p>

**What's measured and what's new.** The bars of OS X 10.10 to macOS 15, macOS 26 and macOS 27 were measured
from the real ones (size, sun, segments), Aqua's from photos of the time. The first Macintosh and Mac OS 8
and 9 had no brightness bar on screen, so Prism's bars for them are new, drawn in the style of their day.
Everything is drawn by Prism: no Apple artwork or fonts are included. The classic panels use fonts that come
with every Mac (Silom in place of Chicago, Krungthep in place of Charcoal, plus Geneva and Lucida Grande), so
they're close to the originals rather than pixel copies. The classic looks are light only, as those systems
were; Yosemite, Big Sur and Liquid Glass follow Dark Mode.

### 🔄 Updates, and going back

<p align="center"><img src="docs/updates.png" width="880" alt="An Update available box at the top of the Prism panel, above the display sliders: Prism 1.4.0, you have 1.3.0, What's new, with Ignore and Install buttons"></p>

From 1.3 on, Prism keeps itself up to date:

- When a new version comes out, a small **Update available** box appears at the top of the panel. Click
  **Install** and Prism downloads it, checks it, swaps it in and restarts in a second or two, or click
  **Ignore** to hide the box until the next version.
- Turn on **Install updates automatically** and Prism installs new versions by itself, once the panel is
  closed and you've been away from the Mac for two minutes. It's off unless you turn it on.
- You can turn the box off, or turn off update checks altogether, in **Options › Updates**.

<p align="center"><img src="docs/versions.png" width="880" alt="Prism's Updates page listing every version: 1.3.0 marked Latest and Installed, then 1.2.0 opened to show what changed, a note that 1.2.0 can't update itself, and a Go Back to 1.2.0 button, then 1.1.0 and 1.0.0"></p>

**Options › Updates** lists every version with what changed in it. Install any of them, newer or older:
if you like 1.3 better than 1.5, go back to 1.3. Versions before 1.3 don't have the updater, so going back
to 1.2 or earlier means downloading newer versions from GitHub yourself afterwards. Prism warns you
first.

**Nothing is installed unless it passes Prism's own check.** From 1.3 on, every release is signed with
Prism's release key, and Prism refuses a download whose signature doesn't match the key built into it.
1.0, 1.1 and 1.2 came out before signing began, so Prism holds their exact SHA-256 fingerprints and accepts
only those files. Then the app inside must be Prism, be the version the release says it is, and have an
intact code signature. A download that fails any of these is deleted and nothing changes. Prism waits until
it has quit before it moves the old copy aside and the new one in, and puts the old one back if that fails.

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
| Brightness keys for your monitors | off, only with the lid closed, or always: the monitor the pointer is on (default) |
| Which keys | the brightness keys (default), or any two you pick |
| Presses from dark to full | 8, 16 (default) or 32 |
| Brightness keys change | the monitor under the pointer, or every monitor at once |
| Brightness bar | on or off; any of nine spots on the screen (default top centre) |
| Panel look | Automatic (your macOS), Macintosh, Platinum, Aqua, Leopard, Yosemite, Big Sur or Liquid Glass |
| Brightness bar look | Automatic (your macOS), Macintosh, Platinum, Aqua, Yosemite, Tahoe or macOS 27 |
| Keep the two looks matched | on (default) or off |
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
| Brightness keys for third-party monitors, with a brightness bar | — | ✓ |
| Battery limit and idle time for lid-closed use | — | ✓ |
| Keyboard shortcut, menu bar icon and panel layout | — | ✓ |
| The panel and brightness bar in the style of any Mac since 1984 | — | ✓ |
| Extend or mirror to iPad | ✓ | ✓ and choose which display to mirror |
| Link keyboard and mouse to iPad | ✓ | ✓ |
| Lid closed on battery | — | ✓ |

## Download

Get **Prism.dmg** from [Releases](../../releases/latest), open it and drag Prism to Applications.

Prism is signed locally ("ad hoc"), not notarised by Apple, so the first launch needs one extra step
(updates Prism installs itself don't need it again):

1. Open Prism. macOS says it can't check it for malicious software. Click **Done**.
2. Open **System Settings › Privacy & Security**, scroll down and click **Open Anyway** next to Prism.
3. Confirm with your password or Touch ID.

If you'd rather trust only code you've read, build it yourself instead. It takes about a minute.

## Build it yourself, fully offline

All of Prism is in this repository: about 7,000 lines of Swift in [`Sources/`](Sources) and one
[`build.sh`](build.sh). There's no Xcode project, no package manager, no dependencies and no binary
assets: even the app icon is drawn in code ([`DevTools.swift`](Sources/DevTools.swift)). The build
downloads nothing. It runs only Apple's own `swiftc`, `iconutil`, `codesign` and `hdiutil`.

You need an Apple silicon Mac with macOS 14 or later and Apple's Command Line Tools (a one-time download
from Apple; after that, building needs no internet):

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

To prove the build doesn't touch the network, run it with macOS's sandbox blocking every connection.
It builds exactly the same:

```bash
sandbox-exec -p '(version 1)(allow default)(deny network*)' ./build.sh --install
```

`./build.sh` builds `build/Prism.app`. `--install` copies it to `~/Applications` and opens it.
`--dmg` makes `build/Prism.dmg`. A copy you build yourself isn't quarantined, so it opens without the
Gatekeeper step. (`--release` also signs the DMG for a GitHub release. That needs the release key, which
only the maintainer has.)

A copy you build yourself checks for updates too, and would install the official release if you clicked
Install. To keep running only code you've built, turn off **Check for updates** in Options › Updates.

Check for yourself that the update check is Prism's only network code. This search finds one
`URLSession`, in [`Updater.swift`](Sources/Updater.swift), and nothing else:

```bash
grep -rnE "URLSession|NWConnection|CFSocket|CFStream|NSURLConnection|socket\(" Sources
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
| **Accessibility** | Taking the brightness keys from keyboards that send them as special keys (most do), and pressing Control Center's own *Link keyboard and mouse* switch for you (details below). Nothing else. | The first time you press **Keyboard & Mouse**, or from **Advanced Settings › Brightness Keys** |
| **Administrator password** | Installing the one-line rule above. Once. | The first time you turn on **Lid Closed on Battery** |
| **Automation (System Events)** | A fallback for Dark Mode, used only if macOS ever removes the private call Prism normally uses | Normally never |

No Screen Recording, no Input Monitoring, no Full Disk Access, no Location, no Bluetooth. The only network
use is the update check, which you can turn off ([Privacy](#privacy)).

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
| Brightness keys | Special keys (brightness, volume, media) through a Quartz event tap that asks for nothing else; key codes 144 / 145, F14 / F15 or two keys you pick through macOS's hot-key API (`RegisterEventHotKey`). Held only while the pointer is on a monitor Prism dims, or the lid is closed; macOS's own brightness shortcuts for those keys (SkyLight's symbolic hot keys) are paused meanwhile. ⇧ + a key is held whenever the keys are on, and steps every screen: monitors as usual, the Mac's own screen and Apple displays through macOS's DisplayServices. The bar is Prism's own glass window | ✅ simulated presses of all three kinds on macOS 27, lid open: the monitor under the pointer steps a sixteenth, gliding, and the Mac's screen doesn't move; ⌥⇧ quarter steps; ⇧ steps the monitor and the Mac's screen together, one step each, with the pointer on either (macOS doesn't also act on it); a held key repeats and stops when let go; quick presses add up exactly; when the keys aren't for a monitor, plain presses go back to macOS; your own keys (⌃⌥↑ / ⌃⌥↓) work and a clash with another app is reported; Prism's tap asks for special keys only. ✅ a real keyboard that sends special keys, lid open: the monitor under the pointer dims and the Mac's screen doesn't. Key codes 144 / 145 and F14 / F15 are checked with simulated presses only |
| Looks | Each control draws itself for the chosen look; the panel's window shape, material and shadow change with it. Fonts that come with macOS; no Apple artwork | ✅ the look rules (defaults, keeping them matched, a look from a newer version) self-tested; every look drawn from the real views, compared side by side and reviewed on macOS 27. ⚠️ Automatic on macOS 14 and 15 (the Big Sur panel and the frosted square) hasn't been run on those versions |
| Follow built-in brightness | Reads the built-in level and scales the monitor to match | ⚠️ not yet tested |
| Extend / Mirror to iPad | SidecarCore, plus CoreGraphics mirroring (public API) | ✅ connect, extend, mirror, back to extend, disconnect |
| Link keyboard and mouse | Control Center's switch, through Accessibility; state from Universal Control's own system notifications | ✅ linking. The new state display is awaiting a check |
| Lid Closed on Battery | `pmset disablesleep`, with the guards above | ✅ running lid-closed on battery with an external display |
| Updates | GitHub's list of this repository's releases; an Ed25519 signature checked with CryptoKit (SHA-256 fingerprints for 1.0 to 1.2); `hdiutil` opens the disk image read-only, macOS's own code-signature check (SecStaticCode) runs on the app inside, and a short shell script swaps it in once Prism has quit | ✅ in the app on macOS 27: installed from the panel's Update available box, swapped in and restarted into the new version, with the lid closed and the hold kept. Also real installs into a temporary folder: back to 1.2.0 from GitHub, and forward to a signed 1.3.0. A changed byte, another key's signature and an app that isn't the version its release claims are all refused with nothing changed |

**Why Accessibility for Universal Control?** macOS refuses Universal Control requests from any app that
isn't signed by Apple (its agent answers *missing entitlement*). So Prism opens Control Center, presses the
same switch you would, and closes it again. You'll see Control Center flash open for a moment.

**Why Accessibility for the brightness keys?** Most keyboards send them as special keys, like volume and
play/pause, and only an event tap can take a key from macOS before it acts on it. macOS allows taps only
with Accessibility. Up to 1.3.0, Prism's tap also saw ordinary key presses (it read only each key's code).
From 1.3.1 it asks for special keys only, and it exists only while the keys are for your monitor. Keyboards
that send key codes 144 / 145 or F14 / F15, and keys you pick yourself, go through macOS's hot-key API
instead, which hands Prism those keys alone and needs no permission.

**Self-tests.** Run these from `~/Applications/Prism.app/Contents/MacOS/Prism`:

- `--selftest` prints everything Prism can see.
- `--selftest-write` flips each setting, checks it took and puts it back.
- `--selftest-warmth` applies a warm white to each monitor, measures it and restores it.
- `--selftest-picture` checks the saturation profiles and the tone curve on each monitor, then restores it.
- `--selftest-settings` checks the Advanced settings, including the looks (no real settings are read or
  changed).
- `--render-looks <folder>` draws every panel look and bar look from the real views with made-up data, for
  comparing them side by side.
- `--selftest-scroll` opens the panel, goes to a monitor's page and scrolls it (run it with `open`, so
  Prism's own Accessibility permission applies).
- `--selftest-keys` checks which monitor each press is for, the step sizes and the key settings, then (run
  with `open`, pointer on a monitor) sends simulated presses of every kind keyboards use (special keys, key
  codes 144 / 145, F14 / F15): the monitor steps and the Mac's own screen doesn't, ⇧ steps every screen
  once, a held key repeats, your own keys work, a clash is reported, Prism's tap asks for special keys only,
  and everything is put back as it was.
- `--watch-keys <seconds>` (run with `open`) logs what special keys send, for a keyboard whose brightness
  keys don't work: function, brightness, media and modifier keys by name, anything else only as "ordinary
  key". It's a diagnostic you start by hand; Prism itself never does this.
- `--selftest-updates [path/to/Prism.dmg]` checks version numbers, the release list, the signature and
  fingerprint checks and the update box, then fetches the real release list and installs into a temporary
  folder (never over your copy): 1.2.0 from GitHub, a 1.3.0 signed with a test key, and three fakes that
  must be refused. Given a DMG, it also checks that the DMG is signed with Prism's release key.
- `--selftest-sidecar` runs the full iPad sequence.

## Privacy

- **The update check is the only connection Prism makes.** A few seconds after it opens, then every six
  hours, it asks GitHub for this repository's list of releases (`api.github.com`), and it downloads a release
  from GitHub only when you install one (or automatic updates are on). It sends nothing about you or your
  Mac: no analytics, no accounts, no identifiers, no cookies. The only thing it sends is the user agent
  `Prism/<version>`. GitHub sees your IP address, as any website does.
- **Turn off Check for updates** (Options › Updates) and Prism never connects to anything.
- Settings stay in Prism's own preferences on your Mac (`defaults read com.ranbirdhall.prism`).
- Monitor details are read locally from the EDID. The serial-number field is skipped when decoding.
- Prism never sees what you type. macOS hands it only special keys (brightness, volume, media) and the
  brightness keys themselves (or the two you pick). It acts on a plain press only while it's for your
  monitor, and on ⇧ + a brightness key anywhere; everything else goes straight on.

## FAQ

**Intel Macs?** No, Prism is Apple silicon only.

**Will my monitor get real hardware brightness?** If it accepts DDC/CI over its connection, yes. Many
monitors do over USB-C and DisplayPort; some docks and HDMI adapters block it. Either way you get a working
slider.

**My monitor is an Apple Studio Display. Do the keys work?** macOS already dims Apple displays with the
brightness keys, so Prism leaves those presses to macOS.

**Is it safe to let Prism update itself?** It installs only what's signed with Prism's release key (or,
for 1.0 to 1.2, matches their published files exactly), so a file swapped on GitHub or along the way is
refused. The key's private half stays on the maintainer's Mac and isn't in this repository. If you'd rather
decide yourself, leave automatic updates off and click Install when you want to.

**Does anything happen to my screens while Prism updates?** Prism restarts, which takes a second or two.
If a monitor uses software dimming, it can flash to full brightness for that moment. The lid-closed hold
stays on throughout.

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
