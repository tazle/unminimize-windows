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

Frontmost detection has to work around one wrinkle: invoking this app (via a
Service or a Shortcuts URL action) activates *it*, so by the time its code
runs, `NSWorkspace.frontmostApplication` often reports itself rather than
the app you were actually using. It resolves the real target in three
steps, in order: (1) the current frontmost app, if it isn't this app; (2)
otherwise, the last externally-activated app it observed via
`NSWorkspace.didActivateApplicationNotification` (tracked continuously
while running); (3) on a cold start, with no tracking history yet, the
owner of the topmost on-screen window per `CGWindowListCopyWindowInfo` —
safe to use as a fallback because this app never creates a window itself,
so it can never be mistaken for "the real" frontmost one there.

## Why a standalone app, not Automator/Script Editor

macOS grants Accessibility trust to the specific signed binary that calls
the AX APIs — whatever process is actually executing at the moment of the
call. If that call happens inside Automator.app, Script Editor.app, or the
system's `Shortcuts Events` helper, *that* process is what shows up (and
needs approval) in System Settings → Privacy & Security → Accessibility —
not some app you merely tell them to run. Wrapping the AX calls in their own
tiny app bundle (`UnminimizeWindows.app`) means that's the only entry you
ever have to approve. The grant does get invalidated by every rebuild
unless you sign consistently (see below).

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
killall UnminimizeWindows 2>/dev/null   # it stays running in the background; a plain
                                         # file copy over it has no effect until relaunched
ditto build/UnminimizeWindows.app /Applications/UnminimizeWindows.app
open /Applications/UnminimizeWindows.app
```

Only ever build/install into one location — if an old copy lingers
elsewhere (e.g. you launched straight from `build/` once), both can end up
registered with Launch Services and it becomes unpredictable which one
actually answers a Service/URL request. `lsregister -dump | grep -A2
UnminimizeWindows.app` shows every registered copy.

`build.sh` ad-hoc signs by default. Ad-hoc signatures are a hash of the
binary, so Accessibility trust gets invalidated by every rebuild — you'll
need to re-toggle the permission each time. If you'll iterate on this,
create a self-signed certificate once (Keychain Access → Certificate
Assistant → "Code Signing" type) and build with:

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

## Debugging

Every trust check, target resolution, and per-window decision goes to the
unified log under its own subsystem — no logfile to manage. Watch live
with:

```sh
log stream --predicate 'subsystem == "net.laurinolli.UnminimizeWindows"'
```

Or browse past activity in Console.app (search for the subsystem, or just
"UnminimizeWindows").

## Caveats

- Tested against macOS 26 (Tahoe). The underlying APIs (Accessibility, AX
  attributes, `NSServices`, Shortcuts URL actions, `LSUIElement`) have been
  stable for many major versions; exact System Settings wording may shift
  in future releases.
- This is a plain unsigned/ad-hoc or self-signed app — Gatekeeper may warn
  on first launch from Finder (right-click → Open once to bypass) since
  it's not notarized.
