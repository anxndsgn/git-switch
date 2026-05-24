# AGENTS.md

This file provides guidance to Codex (Codex.ai/code) when working with code in this repository.

## Project

`git-switch` is a macOS menu bar app (LSUIElement / `.accessory` activation policy) that detects the workspace currently focused in a supported editor and lets the user switch the git `user.name` / `user.email` — locally for that repo or globally — from a saved list of identity profiles. Bundle ID `dev.xinan.git-switch`, deployment target macOS 13.0, Swift 5.

The target uses an Xcode 16 `PBXFileSystemSynchronizedRootGroup` for `git-switch/`, so the project auto-picks up files from disk — there are no per-file `PBXFileReference` entries to keep in sync when adding/removing/moving sources.

## Build / Run

```bash
xcodebuild -project git-switch.xcodeproj -scheme git-switch -configuration Debug build
xcodebuild -project git-switch.xcodeproj -scheme git-switch -configuration Debug clean build
```

There is no test target. Run the app from Xcode (⌘R) — it has no main window; look for the "git" status item in the menu bar.

On first launch the app prompts for Accessibility permission. Without it, AX-based workspace resolution is disabled and the menu surfaces a "Grant Accessibility access" affordance. Toggle in System Settings → Privacy & Security → Accessibility.

## Architecture

Entry point is `App/AppDelegate.swift` (`@main`, custom `main()` that sets `.accessory` policy before creating the delegate). The delegate owns one of each subsystem and wires them together; there is no DI container.

**Focus → Workspace → Identity pipeline** (driven by `AppDelegate.refreshMenuState`):

1. `Focus/FocusTracker` subscribes to `NSWorkspace.didActivateApplicationNotification`, filters out self + dock/control-center, and publishes `frontBundleID` / `frontPID`. Posts `.gitSwitchFrontmostChanged`.
2. `Focus/EditorRegistry` decides whether the front app is a "supported editor" (built-ins: VS Code, Cursor; users can add more). Persisted in `UserDefaults` under `dev.xinan.git-switch.editors` (custom entries only — built-ins are always re-merged on load).
3. `Focus/WorkspaceResolver.resolve(pid:bundleID:)` is the heart of the app. It tries three tiers and tags the result with `ResolutionConfidence`:
   - **`.exact`** — Accessibility `kAXDocumentAttribute` on the focused window → walk up to find `.git`.
   - **`.manual`** — user previously picked a folder via "Pick repo manually…"; cached per-pid.
   - **`.heuristic`** — parse the AX window title (strip `●`/`•` dirty marker, split on ` — ` / ` - `, drop trailing app-name segment), match the leaf against the editor's recents list, then walk up to `.git`.
4. `Focus/RecentsReader` reads VS Code-family recents from `~/Library/Application Support/<AppFolder>/User/globalStorage/state.vscdb` (SQLite, key `history.recentlyOpenedPathsList`) with a 5s cache, falling back to `storage.json`. `appFolders` map in `WorkspaceResolver` is what binds bundle IDs → on-disk app folder names ("Code", "Cursor"); adding a new VS Code-family editor requires entries in **both** `EditorRegistry.builtIns` *and* `WorkspaceResolver.appFolders`.
5. `Git/GitService` (an `actor`) shells out to `git` (resolves `/opt/homebrew/bin/git` → `/usr/local/bin/git` → `/usr/bin/git` → `xcrun -f git`) for `config --global` / `config --local` reads/writes and `rev-parse --show-toplevel`. All git work is funnelled through `GitService.shared`.
6. `Menu/MenuState` is the immutable snapshot the menu renders from; `Menu/MenuBuilder` rebuilds the `NSMenu` from it. The builder talks back to the app via `MenuBuilderDelegate` (implemented by `AppDelegate`) for switch/unset/pick/quit actions. The menu is rebuilt on `menuNeedsUpdate` from `cachedState`, then a fresh `refreshMenuState()` is kicked off for the *next* open — so the menu is always one click behind unless focus changed.
7. `Profiles/IdentityStore` persists `[Identity]` (label/name/email) in `UserDefaults` under `dev.xinan.git-switch.profiles`. `Settings/SettingsWindowController` hosts the SwiftUI `SettingsView` / `ProfileEditorView` for managing them.

**Concurrency model:** `AppDelegate`, `FocusTracker`, `WorkspaceResolver`, `EditorRegistry`, `IdentityStore` are all `@MainActor`. `GitService` is its own actor. `refreshMenuState()` cancels the in-flight `Task` before launching a new one — the result is only assigned to `cachedState` if the task wasn't cancelled.

## Conventions

- New editor support = add to `EditorRegistry.builtIns` + `WorkspaceResolver.appFolders` + (if not VS Code-family) a new `RecentsReader` implementation.
- AX permission gating: any new code that calls `AXUIElement*` APIs must check `AXIsProcessTrusted()` first, the same way `WorkspaceResolver.resolveAXDocument` / `resolveAXTitle` do.
- The app currently ships outside the Mac App Store with `ENABLE_APP_SANDBOX = NO`; `git-switch.entitlements` is intentionally empty. If sandboxing is enabled later, re-check shelling out to `git` and reading editor recents from Application Support paths.
