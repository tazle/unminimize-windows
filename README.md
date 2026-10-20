# Unminimize Windows

Restores every minimized window of an app — same effect as opening its Dock
window list and clicking each diamond-marked entry, but in one keyboard
shortcut.

## How it works

Uses the Accessibility API directly: `AXUIElementCopyAttributeValue` to read
an app's `kAXWindowsAttribute`, checks each window's `kAXMinimizedAttribute`,
and clears it with `AXUIElementSetAttributeValue`. No Dock scripting, no
AppleScript GUI-clicking.

With no argument it targets the **frontmost app** — that's what makes it
work "regardless of the application": one global shortcut, whatever app has
focus when you press it. Pass a bundle identifier instead to target a
specific app regardless of what's frontmost.

## Why a standalone app, not Automator/Script Editor

macOS grants Accessibility trust to the specific signed binary that calls
the AX APIs — whatever process is actually executing at the moment of the
call. If that call happens inside Automator.app, Script Editor.app, or the
system's `Shortcuts Events` helper, *that* process is what shows up (and
needs approval) in System Settings → Privacy & Security → Accessibility —
not some app you merely tell them to run. Wrapping the AX calls in their own
tiny app bundle (`UnminimizeWindows.app`) means that's the only entry you
ever have to approve, and it stays stable across rebuilds (same identifier)
as long as you sign it consistently (see below).

Two trigger paths are built in, both landing the AX call inside this app's
own process:

- **Shortcuts "Open URLs" action** (`unminimize://` or `unminimize://<bundle-id>`).
  Shortcuts' background runner (`Shortcuts Events`) resolves the URL via
  LaunchServices and hands it to whichever app owns the `unminimize://`
  scheme — this app. `Shortcuts Events` never touches the AX API itself; it
  just launches/activates us and we handle `application(_:open:)`. The
  keyboard shortcut is bound directly on the Shortcut (no System Settings
  detour needed): open the shortcut in Shortcuts, click the **i** / Details
  button, and use the "Add Keyboard Shortcut" field.

- **macOS Service** (registered natively via `NSServices` in Info.plist, no
  Automator workflow involved). The service has no required send/return
  types, so it's always enabled, listed under the "General" category in
  System Settings → Keyboard → Keyboard Shortcuts → Services, where you
  assign the key combo. Invoking it launches/activates this app and calls
  straight into `ServiceProvider.unminimizeFrontmost` in-process — not
  through any Automator or Script Editor host.

Either path only unminimizes the frontmost app's windows (the Service has no
way to take a parameter). If you want several shortcuts each pinned to a
specific app, use the Shortcuts path with `unminimize://<bundle-id>` per
shortcut.

## Build & install

```sh
./build.sh
cp -R build/UnminimizeWindows.app /Applications/
```

`build.sh` ad-hoc signs by default. Ad-hoc signatures are a hash of the
binary, so Accessibility trust can be invalidated by every rebuild. If
you'll iterate on this, create a self-signed certificate once (Keychain
Access → Certificate Assistant → "Code Signing" type) and build with:

```sh
SIGN_IDENTITY="Your Cert Name" ./build.sh
```

That keeps the same signing identity across rebuilds, so the Accessibility
grant sticks.

## Grant Accessibility permission

Launch the app once (`open /Applications/UnminimizeWindows.app`), then:
System Settings → Privacy & Security → Accessibility → enable
**Unminimize Windows**. Only this app appears — not Automator, not
Shortcuts.

## Set up the shortcut

Pick one:

**Shortcuts app**
1. New Shortcut → add "Open URLs" action → URL: `unminimize://`
   (frontmost app) or `unminimize://com.some.bundleid`.
2. Open the shortcut's Details (i) → "Add Keyboard Shortcut" → record your
   combo.

**Services (no Shortcuts app needed)**
1. System Settings → Keyboard → Keyboard Shortcuts → Services → General →
   "Unminimize All Windows" → assign a key combo.

## Testing without a shortcut

```sh
open -a UnminimizeWindows.app --args com.apple.TextEdit   # specific app
open /Applications/UnminimizeWindows.app                   # frontmost app via Service/URL
```

Logs go to the unified log (`log stream --predicate 'eventMessage contains "Unminimize Windows"'`).

## Caveats

- Tested against macOS 26 (Tahoe). The underlying APIs (Accessibility, AX
  attributes, `NSServices`, Shortcuts URL actions, `LSUIElement`) have been
  stable for many major versions; exact System Settings wording may shift
  in future releases.
- This is a plain unsigned/ad-hoc or self-signed app — Gatekeeper may warn
  on first launch from Finder (right-click → Open once to bypass) since
  it's not notarized.
