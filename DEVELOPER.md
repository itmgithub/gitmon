# GITmon developer guide

This guide is for developers who are new to the GITmon codebase. It explains
how the app is put together, how the main flows work technically, and the
conventions to follow when you change something. For what the app does for
its users, see [README.md](README.md).

## Contents

1. [Quick start](#1-quick-start)
2. [Naming](#2-naming)
3. [Dependencies](#3-dependencies)
4. [Repository layout](#4-repository-layout)
5. [Architecture](#5-architecture)
6. [Technical flows](#6-technical-flows)
7. [Concurrency model](#7-concurrency-model)
8. [Persistence and security](#8-persistence-and-security)
9. [Localization](#9-localization)
10. [Error handling](#10-error-handling)
11. [Design patterns](#11-design-patterns)
12. [Coding style](#12-coding-style)
13. [Testing](#13-testing)
14. [Recipes: common changes](#14-recipes-common-changes)
15. [Pitfalls](#15-pitfalls)
16. [Publishing the source](#16-publishing-the-source)

---

## 1. Quick start

```sh
brew install cmake                 # once
Scripts/build-libgit2.sh           # once, builds Clibgit2.xcframework (takes a few minutes)
open gitmon.xcodeproj              # run the "gitmon" scheme on an iPhone or arm64 simulator
```

Requirements: Xcode 27 or newer, iOS 18 SDK, Apple Silicon Mac. The
libgit2 framework contains only `arm64` slices (device and simulator).
Building for an x86_64 simulator does not link.

The script downloads and builds OpenSSL (libcrypto), libssh2 and libgit2
(see [Dependencies](#3-dependencies)) and merges them into one static
`Clibgit2.xcframework`, which is not committed.

Version and build number: `MARKETING_VERSION` is the version (`1.2`) and
`CURRENT_PROJECT_VERSION` is the build number, `YYYYMMDD##` (build date
plus a two digit increment, for example `2026121301`). Raise the build
number by hand for every build you upload. `AppVersion.displayString`
shows both in Settings as `v1.2 (2026122402)`.

Read the code in this order:

1. [gitmonApp.swift](gitmon/App/gitmonApp.swift) and
   [AppDependencies.swift](gitmon/App/AppDependencies.swift): what is created at startup.
2. [RepositoryListView.swift](gitmon/Features/RepositoryList/RepositoryListView.swift):
   navigation and routing.
3. [RepositorySession.swift](gitmon/Features/Repository/RepositorySession.swift):
   the view model behind every repository screen. This is where most of
   the flow logic lives.
4. [GitEngine.swift](Packages/gitmonKit/Sources/GitKit/GitEngine.swift) and
   [LibGit2Engine.swift](Packages/gitmonKit/Sources/GitKit/LibGit2/LibGit2Engine.swift):
   the git layer.

## 2. Naming

The product has three names. Use each one only in its own place:

| Form | Where | Examples |
|---|---|---|
| `gitmon` | File names, folders, targets, identifiers | `gitmon/`, `gitmon.xcodeproj`, `gitmonKit`, `nl.itmon.gitmon` |
| `GITmon` | Text the user sees | Home screen name, "Used as author of commits made with GITmon." |
| `GIT - In the Middle of Nowhere` | Descriptive places, such as a tagline or the welcome screen title | README subtitle, onboarding title |

The tagline is **never translated**. It lives in
[AppBrand.swift](gitmon/App/AppBrand.swift) and is shown with
`Text(verbatim:)`, so it never ends up in the string catalog. Swift type
names follow Swift casing, so the app struct is `GitmonApp`.

## 3. Dependencies

There are no CocoaPods, Carthage or remote Swift packages. Everything is
either an Apple framework or built from source by a script.

### Native (C) libraries

These are built by [Scripts/build-libgit2.sh](Scripts/build-libgit2.sh) and
packaged into one static `Clibgit2.xcframework`:

| Library | Version | Purpose |
|---|---|---|
| libgit2 | 1.9.x | All git operations |
| libssh2 | 1.11.x + security patches | SSH transport (see [Scripts/patches/README.md](Scripts/patches/README.md)) |
| OpenSSL (libcrypto only) | 3.5.x | Crypto backend for libssh2 (RSA, ECDSA, Ed25519, encrypted keys) |

HTTPS uses Apple's SecureTransport, so it relies on the iOS system trust
store. zlib and regex use libgit2's bundled copies. The versions are
pinned at the top of the script, together with the SHA-256 checksum of
each source tarball. A tarball with another checksum is refused. The script
uses `Scripts/lib/sources.sh` (download, verify, patch) and
`Scripts/lib/builders.sh` (one function per library).

**Only use stable releases.** Do not use release candidates, betas or
unreleased commits from a main branch. For OpenSSL, stay on the current
LTS line (3.5).

The one exception is security fixes that are not in a release yet. Those
are applied as patches on top of the stable release, preferably the
backports a Linux distribution maintains, in
`Scripts/patches/<library>-<version>/`. The build script applies them
automatically. libssh2 1.11.1 currently has such patches; see
[Scripts/patches/README.md](Scripts/patches/README.md).

To upgrade a library:

1. Change its version and checksum at the top of `Scripts/build-libgit2.sh` and run
   `Scripts/build-libgit2.sh --force`.
2. Update the version in
   [ThirdPartyLibrary.swift](gitmon/Features/Settings/ThirdPartyLibrary.swift).
   libgit2 reads its version at runtime, so it needs no change there.
3. Replace the license text in `gitmon/Resources/Licenses/` with the one
   from the new release tag, so the app shows the license of the version
   it actually contains:
   - libgit2: `COPYING`
   - libssh2: `COPYING`
   - OpenSSL: `LICENSE.txt`
4. Run the package tests, including the network tests.

The app lists these libraries, with their licenses, under Settings → About
→ Third party dependencies.

The xcframework is **not committed** (see `.gitignore`). Every developer
and every CI machine has to build it once.

### Apple frameworks

SwiftUI, Observation, UIKit (for `UITextView`, `UIScrollView` and
`PDFView` wrappers), PDFKit, ImageIO, Security (Keychain) and
UniformTypeIdentifiers (file importers).

### Local Swift package: `Packages/gitmonKit`

Swift tools version 6.0, Swift 6 language mode. It has two products:

- **GitKit**: the Swift API over libgit2. It depends on the `Clibgit2`
  binary target. This is the only place that imports `Clibgit2` (tests
  excepted).
- **ContentKit**: pure Swift with no dependencies. It handles text and
  binary detection, image and PDF format sniffing, hex formatting and
  parsing, markdown block parsing, and finding the tokens for syntax
  highlighting (`Syntax/`).

Neither product imports SwiftUI or contains any user-facing text.

## 4. Repository layout

```
gitmon.xcodeproj/                 Project; the app target uses a synchronized folder (see Pitfalls)
gitmon/                           The app (SwiftUI, MVVM)
├── PrivacyInfo.xcprivacy         Privacy manifest for Apple
├── App/                          Entry point, composition root, router, theme, version, brand texts
├── Models/                       RepositoryConfiguration (Codable, no secrets)
├── Services/                     Persistence, Keychain, workspace on disk, file access
├── Features/<Feature>/           One folder per screen or flow: views + view model
│   ├── Onboarding/               First start
│   ├── RepositoryList/           Root list + navigation destinations
│   ├── RepositoryForm/           Add/edit repository (RepositoryFormModel + view)
│   ├── Repository/               RepositorySession, overview, file tree, commit sheet
│   ├── FileViewer/               Text, hex, markdown, image and PDF viewers
│   ├── FileEditor/               Text and hex editor
│   ├── Branches/                 List, switch and create branches
│   ├── Log/                      History, branch diagram and commit details
│   └── Settings/                 Language, theme, about (version, developer, third party licenses)
├── Localization/                 LocalizationManager, L10n, formatting, Localizable.xcstrings
├── Shared/                       ErrorPresentation, LargeTextView, SyntaxHighlighting, PreviewSupport (preview engine and sample data)
├── Resources/Licenses/           License texts of the third party libraries (bundled)
└── Assets.xcassets
gitmonTests/                      Tests of the app's services and view models
Packages/gitmonKit/               Local Swift package (GitKit, ContentKit + tests)
Scripts/build-libgit2.sh          Builds Clibgit2.xcframework (functions in Scripts/lib/)
docs/screenshots/                 English App Store screenshots, one folder per device
docs/promo/                       Promotional artwork for the App Store
APP_STORE.md                      Everything to fill in in App Store Connect
Assets/                           Artwork and App Store material: gitmon.svg (master), gitmon.png (1024×1024)
remove-from-publicgit.sh          Removes what does not belong in the public repository
```

The public repository does not have the App Store material and the script;
see [Publishing the source](#16-publishing-the-source).

The app icon and the logo on the welcome screen come from `Assets/`. When
the artwork changes, copy `gitmon.svg` to
`gitmon/Assets.xcassets/gitmon.imageset/` (welcome screen, vector) and
export `gitmon.png` to the three `AppIcon.appiconset` images.

## 5. Architecture

The code has three layers. Dependencies only point downward:

```
┌─────────────────────────────────────────────────────────────────────┐
│ Views (SwiftUI)          Features/*View.swift                       │
│   read observable state, call view model methods, show alerts       │
├─────────────────────────────────────────────────────────────────────┤
│ View models / stores     RepositorySession, RepositoryFormModel,    │
│ (@Observable)            LogModel, CommitDetailModel,               │
│                          FileViewerModel, FileEditorModel,          │
│                          FileBrowserModel, RepositoryStore,         │
│                          LocalizationManager                        │
│   own state, orchestrate services, turn errors into text            │
├─────────────────────────────────────────────────────────────────────┤
│ Services                 CredentialStoring (Keychain), Workspace,   │
│                          WorkingCopyFiles, RepositoryPersisting      │
├─────────────────────────────────────────────────────────────────────┤
│ gitmonKit (package)      GitKit: GitEngine ← LibGit2Engine          │
│                          ContentKit: classifier, hex, markdown      │
├─────────────────────────────────────────────────────────────────────┤
│ Clibgit2.xcframework     libgit2 + libssh2 + libcrypto (C)          │
└─────────────────────────────────────────────────────────────────────┘
```

### Key types

| Type | Role |
|---|---|
| `AppDependencies` | Composition root. Creates every service once and caches one `RepositorySession` per repository. It is injected into the environment. |
| `RepositoryStore` | The observable source of truth for the list of `RepositoryConfiguration`s. Persists through `RepositoryPersisting`. |
| `RepositorySession` | View model for one repository: git state (info, status), the running operation, progress, alerts, the passphrase prompt. All screens of that repository share it. |
| `Router` | Owns the `NavigationStack` path (`[Route]`). |
| `Route` | `Hashable` enum with all navigation destinations. Each case carries the repository id. |
| `GitEngine` | Protocol for every git operation (`async throws`). The app only knows this protocol. |
| `LibGit2Engine` | The implementation. It runs blocking libgit2 calls on a private serial queue. |
| `RemoteCallbackContext` | Bridges libgit2's C callbacks (credentials, host key, progress, push status) to Swift. |
| `ErrorPresentation` | The only place where errors from any layer become localized text. |

## 6. Technical flows

### 6.1 App start

1. `GitmonApp` creates `AppDependencies.live()` as `@State`. This sets up:
   - `Workspace.applicationSupport` at `Application Support/gitmon/WorkingCopies/`
   - `RepositoryStore`, backed by `Application Support/gitmon/repositories.json`
   - `KeychainCredentialStore` (service is the bundle id)
   - `LibGit2Engine`, which calls `git_libgit2_init()` once per process
   - `LocalizationManager.shared`
2. Four things are injected into the environment: `dependencies`,
   `repositoryStore`, `localization`, and `\.locale` (so dates follow the
   in-app language).
3. `RootView` shows `OnboardingView` while the store is empty, otherwise
   `RepositoryListView`. Because the store is observable, saving the first
   repository switches the screen automatically.
4. When the list cannot be read (damaged, or the device is still locked),
   `RepositoryStore.loadError` is set and `RootView` shows
   `StoreUnavailableView`. The store then refuses to save, because that
   would overwrite the unread list. `load()` tries again, also when the app
   becomes active. `startOver()` renames the file and starts empty.
5. `secureEmbeddedPasswords()` moves passwords in remote URLs, as v1.0
   stored them, to the Keychain and removes them from `repositories.json`
   and from the `.git/config` and reflogs of the clone.

### 6.2 Navigation

- `RepositoryListView` owns the `Router` and the `NavigationStack(path:)`.
- Screens push with `NavigationLink(value: Route.…)`. There are no
  destination closures inside rows.
- `destination(for:)` resolves each `Route` to a view. For a repository
  route it always uses `dependencies.session(for:)`, so every screen gets
  the **same** session instance.
- When a repository is deleted, an `onChange` on the store ids clears any
  path that still points to it.
- Sheets (form, settings, commit, editor) are local `@State` booleans or
  items. They are not routes.

### 6.3 Add or edit a repository

`RepositoryFormView` → `RepositoryFormModel`:

1. When the remote URL is typed, it is parsed with `RemoteURL`, which
   gives the transport (HTTPS/SSH), host and repository name. The name is
   suggested from the URL until the user types their own. The available
   auth methods follow the transport.
2. A pasted or imported private key is normalized with
   `SSHKeyInspector.normalize`, which repairs damage from copy and paste.
   A public key is detected and rejected with its own error.
3. `validationMessage` returns the first problem as localized text.
   `canSave` is derived from it.
4. `save(to:credentials:)` writes secrets to the Keychain first, then
   upserts the configuration. Secrets that do not apply to the chosen
   method are removed. If the host changed, the trusted SSH host key is
   reset.
5. A password in the URL moves to the password field while typing, so it
   ends up in the Keychain. A password together with `http://` is refused.
   The user in an SSH URL fills the username field and locks it.
6. When the URL of an existing repository changed, `updateClone(of:)` also
   sets it as `origin` of the clone, which is what pull and push use.

### 6.4 Open a repository and refresh

1. `RepositoryView` shows the clone prompt when there is no `.git`,
   otherwise `FileBrowserList` with a `RepositoryHeaderView`.
2. `session.configuration` always reads from the store, so an edit in the
   list applies to an open screen right away. `.task { await session.refresh() }`
   checks the working copy, and then runs
   `engine.repositoryInfo` and `engine.status` **in parallel**
   (`async let`).
3. `statuses` is a `[path: GitFileStatus]` dictionary. The file tree
   reads markers from it (`U`, `N`, `A`, `D`, `C`; orange means
   unstaged, green means staged). A folder is marked when
   `directoryContainsChanges` finds any path below it.
4. File lists and viewers use `.task(id: session.contentVersion)`. Every
   operation and every save increments `contentVersion`, so all open
   screens reload their files.

### 6.5 A git operation (clone, pull, push, stage, commit)

Every operation goes through `RepositorySession.run(_:_:)`:

```
View button ──► session.pull()
                  └─ run(.pulling) {                       guard: one operation at a time
                        makeRemoteOptions()                credentials + TOFU validator + progress relay
                        engine.pull(...)                   LibGit2Engine, on its serial queue
                        notice = "..."                     short confirmation banner
                     }
                     catch CancellationError → silent      (user cancelled passphrase prompt)
                     catch error → alert = ErrorPresentation(error)
                     storeFirstSeenHostKey()
                     contentVersion += 1
                     await refresh()
```

`operation` (non-nil while busy) drives the progress UI and disables the
buttons. `transferProgress` is updated from libgit2's progress callback
through `ProgressRelay`, which is throttled to whole percents.

Inside `LibGit2Engine`, every public method looks like this:

```swift
try await perform {                         // hop to the serial queue
    try self.withRepository(at: dir) { repo in   // open + free the git_repository
        let x = try make { git_xxx_new($0, repo) } // out-parameter constructor, throws GitError
        defer { git_xxx_free(x) }                  // always free C objects with defer
        try check(git_something(x))                // negative return → GitError
    }
}
```

**Pull** = `git_remote_fetch` followed by merge analysis:
- up to date → `.upToDate`
- fast-forward or unborn branch → checkout tree + move the ref → `.fastForwarded`
- otherwise a three-way `git_merge`. Without conflicts it creates a merge
  commit → `.merged`. With conflicts it throws `.mergeConflicts(paths)`
  and **leaves the repository in the merging state**. The user resolves
  the conflicts, stages and commits. `createCommit` then adds the merge
  heads as parents and cleans up the state.

**Push** pushes `refs/heads/<branch>` to `origin`. Rejections reported by
the push-update callback become `.pushRejected`. After the first
successful push, the upstream is set.

**Fetch** (`GIT_FETCH_PRUNE`) only updates `refs/remotes/origin/*`. Branches
that were deleted on the server disappear from the list; local branches
never do.

**Switching branches** (`LibGit2Engine+Branches.swift`) uses a *safe*
checkout and then moves HEAD, so uncommitted changes move along. When a
change would be overwritten, nothing happens and `.localChangesWouldBeOverwritten`
is thrown. libgit2 does not notice a staged change of which the file was
changed back, so `refuseOverwritingStagedChanges` checks that. During a merge,
switching and creating are refused, as in git. A branch that only exists on
the server gets a local branch with it as upstream.

**Branch diagram**: `CommitGraph` (GitKit) puts the commits of
`log(scope: .allBranches)` in lanes, one row per commit. It is fed page by
page by `LogModel`. `CommitGraphView` draws one row; the list rows have no
space between them, so the lines connect.

**Forced clone** clones into `<uuid>.reclone` next to the working copy.
The old copy is replaced only after the clone has succeeded.

### 6.6 Credentials, passphrase prompt and host keys

`makeRemoteOptions()` builds `GitRemoteOptions`:

- **Password**: read from the Keychain and passed as `.userPassword`.
- **SSH key**: the key is read from the Keychain. The passphrase comes from
  the Keychain when `savesPassphrase` is set. Otherwise, and only if the
  key is actually encrypted, the session **suspends** on a
  `CheckedContinuation`:
  1. `passphraseRequest` is set, and `RepositoryView` shows a prompt.
  2. `providePassphrase(_:)` resumes the continuation. `cancelPassphraseRequest()`
     resumes it with `CancellationError`, which ends the operation silently.
  3. If libssh2 then reports `.invalidPrivateKey`, the next prompt is
     shown as a retry ("wrong passphrase").
- **Host key (TOFU)**: the validator closure records every host and
  fingerprint it sees in a `HostKeyRecorder`. The first key for a host is
  accepted. After the operation, `storeFirstSeenHostKey()` saves it in the
  configuration. A different key later is rejected with
  `.hostKeyRejected`. The alert then offers `trustHostKey(_:)`, which
  trusts exactly the key that was shown.
  If the configuration cannot be saved, that error is shown, unless the
  operation itself already failed.

- **Where credentials may go**: `RemoteCallbackContext.refusal(toSendCredentialsTo:)`
  only allows the configured server (same host and port), over an encrypted
  connection. After a redirect elsewhere the operation fails with
  `.redirectedToOtherServer`, over `http://` with `.insecureConnection`.

In GitKit, `RemoteCallbackContext.acquireCredential` answers libgit2's
credential requests. Over SSH a user in the URL wins over the configured
username (`signInUser`), because libgit2 refuses any other. It gives the
username first when SSH asks for it, and
gives up after **one** rejected attempt (`.authenticationFailed`), because
libgit2 would otherwise ask forever. A Swift error raised in a callback is
stored in `context.failure` and takes precedence over libgit2's generic
error.

### 6.7 View and edit files

1. `FileViewerView` reads the file off the main thread
   (`WorkingCopyFiles.read`, a detached task).
2. `FileContentClassifier.classify` picks `.media(format)` (by magic
   bytes), `.markdown` (by extension, if readable text), `.text` or
   `.binary` (NUL byte in the first 8000 bytes, like git).
3. Markdown and media get a Raw/Preview toggle. The last choice is
   remembered with `@AppStorage`.
4. When syntax highlighting is on (`SyntaxHighlighting.defaultsKey`, off by
   default), `updateHighlights` colors the text after it is shown.
   `SyntaxLanguage` recognizes the language by file name or `#!` line.
   `SyntaxHighlighter` finds the tokens off the main thread, and
   `LargeTextView` only sets text colors, so the scroll position stays.
   The scanner is a lexer that reads the text once and never goes back:
   keep it that way, or a damaged file makes it very slow.
5. `FileEditorView` edits text or hex in `LargeTextView` (a `UITextView`
   wrapper; see Pitfalls). Saving writes atomically and calls
   `session.fileWasModified()`, which increments `contentVersion` and
   refreshes the status. The file then shows **U** everywhere.

### 6.8 Delete a repository

`AppDependencies.deleteRepository` refuses while an operation is running.
Otherwise it drops the cached session, removes all Keychain secrets,
deletes the working copy, and removes the configuration. The remote is
never touched.

## 7. Concurrency model

- **The app target is `MainActor` by default.** The build settings set
  `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` and
  `SWIFT_APPROACHABLE_CONCURRENCY = YES`. Views, view models and services
  therefore run on the main actor without annotations. Types that must
  work off the main actor are marked `nonisolated`, for example
  `HostKeyRecorder` and `ProgressRelay`, which libgit2 callbacks call from
  the engine queue.
- **The package uses the Swift 6 language mode** and is strictly checked.
  Public GitKit types are `Sendable`.
- **libgit2 is blocking and not re-entrant per repository.** `LibGit2Engine`
  runs everything on one serial `DispatchQueue` and bridges back with
  `withCheckedThrowingContinuation` (`perform`). Never call libgit2
  directly from the main actor.
- **Callbacks run on the engine queue.** Anything they touch must be
  thread-safe (`NSLock`), and UI updates must hop with
  `Task { @MainActor in … }`.
- **One operation per repository.** `RepositorySession.run` returns early
  when `operation != nil`.
- **C callback lifetime.** `RemoteCallbackContext` is handed to libgit2 as
  an *unretained* pointer. Always wrap the libgit2 call in
  `withExtendedLifetime(context)`.

## 8. Persistence and security

| What | Where | Notes |
|---|---|---|
| Repository configurations | `Application Support/gitmon/repositories.json` | Pretty-printed JSON, ISO 8601 dates, written atomically with `.completeFileProtection`. **No secrets.** |
| Passwords, private keys, passphrases | Keychain, generic password items | Service = bundle id, account = `<uuid>.<kind>`, `WhenUnlockedThisDeviceOnly` (no iCloud sync) |
| Working copies | `Application Support/gitmon/WorkingCopies/<uuid>/` | Named by id, so renaming a repository never moves files |
| UI preferences | `UserDefaults` | `selectedLanguage`, `selectedTheme`, `syntaxHighlighting`, `markdownPrefersPreview` and `mediaPrefersPreview` (kept by `FileViewerModel`), and per repository `repositoryInfoExpanded.<uuid>` (removed when the repository is deleted) |

**Privacy manifest:** `PrivacyInfo.xcprivacy` declares the "required reason"
APIs of the app and its static libraries: `UserDefaults`, file timestamps
(`stat`) and system boot time (`mach_absolute_time`). Update it when a
change or a library upgrade adds another such API.

**Backward compatibility:** `RepositoryConfiguration` has a hand-written
`init(from:)` that uses `decodeIfPresent` with defaults for every field
added after v0.1. Follow that pattern when you add a field, or existing
users lose their configuration list.

## 9. Localization

- Languages: English (development language, fallback) and Dutch. The user
  can override the system language in Settings.
- **All user-facing strings go through `L10n.tr("key")`** or
  `L10n.tr("key", args…)`. Do not use string literals in `Text("…")`.
  `LocalizationManager` resolves the key against the selected `.lproj`
  bundle, so the whole UI switches language without a restart.
- Keys are dotted and grouped by feature: `repositories.title`,
  `form.validation.url`, `error.network.timedOut`, `notice.pushed`.
- Strings live in [Localizable.xcstrings](gitmon/Localization/Localizable.xcstrings)
  with `"extractionState": "manual"`. Add **both** `en` and `nl` when you
  add a key.
- Format dates and sizes with `Date.localized(date:time:)` and
  `Int.localizedByteCount`. Plain `.formatted()` uses the *system* locale.
- Text that must never be translated (the tagline) uses
  `Text(verbatim:)` and a constant in `AppBrand`.

## 10. Error handling

- **Lower layers throw typed, text-free errors.** Examples: `GitError`
  (with `NetworkFailure`), `HexFormatter.ParseError`,
  `WorkingCopyFiles.FileOperationError`, `KeychainError`, `SessionError`,
  `RepositoryFormModel.FormError` and `RepositoryDeletionError`.
- **libgit2 errors are classified once**, in `GitError.lastError(code:)`.
  Auth, conflict, private-key and network failures become specific cases.
  Everything else becomes `.libgit2(code:message:)`.
- **`ErrorPresentation` maps every error to a localized title and
  message.** When you add an error case, add its mapping and strings
  there. Never show `error.localizedDescription` directly; unknown errors
  fall back to it inside `ErrorPresentation`.
- View models expose errors as state (`session.alert`,
  `errorMessage`). They are never thrown into views.
- Do not swallow errors with `try?` when the user would miss the result
  (for example a failed save). `try?` is fine for best-effort cleanup,
  such as removing a half-finished clone before rethrowing the original
  error.
- `CancellationError` means the user cancelled and is never shown.

## 11. Design patterns

| Pattern | Where | Why |
|---|---|---|
| Composition root and dependency injection via the environment | `AppDependencies`, `.environment(...)` | Views never create services. Previews swap in in-memory persistence and credentials and the sample-data `PreviewGitEngine` (`AppDependencies.preview()`). |
| Singleton (one exception to injection) | `LocalizationManager.shared` | `L10n.tr` is called from everywhere, including places without access to the environment. `AppDependencies` hands the same instance to the environment, so views observe language changes. |
| Dependency inversion (protocols at boundaries) | `GitEngine`, `CredentialStoring`, `RepositoryPersisting` | The UI does not depend on libgit2 or the Keychain, so implementations can be replaced and fakes used in tests. |
| MVVM with `@Observable` | `RepositorySession` (shared), `RepositoryFormModel`, `LogModel`, `CommitDetailModel`, `FileViewerModel`, `FileEditorModel`, `FileBrowserModel` (one per screen) | Views stay declarative. Loading, saving and error text live in testable classes; views keep only presentation state (sheets, prompts). |
| Shared session per entity (identity map) | `AppDependencies.session(for:)` | One source of truth per repository across screens. A running clone survives navigation. |
| Value-based navigation | `Route` + `Router` | Type-safe, programmatic navigation (pop to root after delete). |
| Repository/store | `RepositoryStore` | One observable list with one persistence strategy. |
| Adapter / anti-corruption layer | `LibGit2Engine`, `RemoteCallbacks`, `LibGit2Support` | C pointers and codes never leave GitKit. Callers only see Swift value types (`GitModels.swift`). |
| Execute around (wrapper for operations) | `RepositorySession.run` | Every operation is passed in as a closure and gets the same busy flag, error presentation, host-key storage and refresh. |
| Continuation bridge | `passphrase(for:)`, `perform` | Turns UI prompts and queue work into plain `await`. |
| Facade | `L10n`, `ErrorPresentation` | One call site for translation and for error text. |
| Trust on first use (TOFU) | `HostKeyRecorder`, `storeFirstSeenHostKey()` | SSH host keys are trusted the first time and checked on every later connection (see 6.6). |
| Adapter for UIKit | `LargeTextView`, `ZoomingScrollView`, `PDFKitView` (`UIViewRepresentable` + `Coordinator`) | UIKit and PDFKit views where SwiftUI is too slow or lacks the feature (large text, zooming, PDF). |
| Thread-safe relay | `HostKeyRecorder`, `ProgressRelay` | `NSLock`-protected state that libgit2 callbacks write from the engine queue; `ProgressRelay` throttles updates to whole percents and hops to the main actor. |
| Stateless helpers as `enum` namespaces | `HexFormatter`, `FileContentClassifier`, `SSHKeyInspector`, `AppVersion`, `AppBrand` | Pure functions, no instances. |

## 12. Coding style

There is no SwiftLint or swift-format configuration. Follow the existing
code:

- **File header:** every Swift file starts with
  ```swift
  //
  //  FileName.swift
  //  gitmon            (or GitKit / ContentKit / GitKitTests in the package)
  //
  ```
  Larger files add a short paragraph that explains *why* the file exists
  (see `LargeTextView.swift` and `RemoteCallbacks.swift`).
- **Doc comments (`///`) on every type and on every non-obvious member.**
  Explain intent and edge cases, and refer to symbols with
  ``` ``Symbol`` ```. Comments explain *why*, not *what*.
- **At most 200 lines per code file**, including comments and tests. Split
  along responsibilities: a view, model or type gets its own file, and a
  large class is divided into extensions named `Type+Topic.swift`
  (`RepositorySession+Operations.swift`, `LibGit2Engine+Syncing.swift`).
  Swift's `private` does not reach across files, so members that such an
  extension needs are internal. State that views may only read stays
  `private(set)`, and is written in the main file.
- **`// MARK: - Section`** to structure files: `Fields`, `Derived state`,
  `Loading`, `Git operations`, `Helpers`, `Private`.
- **Naming:** Swift API Design Guidelines. Use full words (`repository`,
  not `repo`), `is…`/`has…` for booleans and verbs for actions.
  Protocols for capabilities end in `-ing` (`CredentialStoring`,
  `RepositoryPersisting`).
- **Access control:** `private(set)` for observable state that views read
  but must not write. `private` for helpers. Package types are `public`
  only when the app needs them. `@ObservationIgnored` for dependencies
  inside `@Observable` classes.
- **Value types first:** models are `struct`s/`enum`s (`Codable`,
  `Hashable`, `Sendable` in the package). Classes are used only for
  observable state and shared mutable contexts.
- **Modern Swift:** `if`/`switch` expressions, `async let`, typed throws
  (`throws(GitError)`), `guard let x else`, trailing closures, implicit
  returns.
- **Resource safety with C:** acquire with `make { … }`, release with
  `defer` on the next line.
- **SwiftUI:** small private subviews (`RepositoryRow`) instead of large
  bodies, `.task(id:)` for loading, `ContentUnavailableView` for empty and
  error states, and a `#Preview` in every view file. Use
  `PreviewData.session()` for repository screens and
  `.previewEnvironment(_:)` for views that read the environment.
- **Indentation:** 4 spaces. Lines are generally ≤ 120 columns.
- **Language:** code, comments, commit messages and docs are in English.
  UI text is in the string catalog.

## 13. Testing

All tests use **Swift Testing** (`@Suite`, `@Test`, `#expect`).

### Package tests

| Suite | What it covers |
|---|---|
| `LibGit2EngineTests` | End to end against a **local bare repository** in a temp folder (libgit2 treats it as a remote): clone, status, add, commit, pull (fast-forward, merge, conflicts), push, log, changes, branches. Runs `.serialized`. |
| `CredentialSafetyTests` | Credentials only go to the configured server and not over `http://`; removing a password from a URL and from a clone. |
| `SSHAddressTests` | Full and home directory paths, a missing path, which username signs in over SSH, and recognizing a missing repository. |
| `CommitGraphTests` | The lanes of the branch diagram. |
| `SupportTests` | `RemoteURL` parsing, `SSHKeyInspector` (formats, encryption, normalization), `NetworkFailure.classify`. |
| `NetworkTests` | Against github.com: HTTPS clone, SSH host key check and rejection, wrong passphrase, repair of a damaged key, unknown host, untrusted certificate. Off by default; enabled with `TEST_RUNNER_GITKIT_NETWORK_TESTS=1`. |
| `ContentKitTests` | Classifier, media sniffing, hex formatting/parsing, markdown blocks. |
| `SyntaxHighlighterTests` | Recognizing languages, the tokens per language, damaged input, and that extreme input stays fast. |

```sh
cd Packages/gitmonKit
xcodebuild test -scheme gitmonKit-Package -destination 'platform=iOS Simulator,name=iPhone 17'
```

Code coverage (24 December 2026, including the network tests): GitKit 95%,
ContentKit 89%. Measure it by adding `-enableCodeCoverage YES
-resultBundlePath <path>.xcresult` and running
`xcrun xccov view --report --only-targets <path>.xcresult`.

### App tests

The `gitmonTests` target tests the logic of the app: services and view
models, not views. The tests run inside the app in the simulator, but
use services of their own, so they do not touch its repositories.

| Suite | What it covers |
|---|---|
| `RepositoryStoreTests` | Saving and reading the list, an unreadable list, lists of older versions. |
| `RepositoryFormTests` | What the form derives from the URL, validation, importing keys. |
| `RepositoryFormSavingTests` | Secrets only go to the Keychain, resetting the host key, copies. |
| `EmbeddedPasswordTests` | Moving passwords that v1.0 left in URLs. |
| `RepositorySessionTests` | Clone, forced clone, commit, one operation at a time, deleting. |
| `SSHConnectionTests` | Trusting and refusing host keys, asking for the passphrase. |
| `BranchTests` | The lists of branches, switching, creating, fetching, and the history of all branches. |
| `KeychainTests` | The real Keychain, under a service name of its own. |
| `WorkingCopyFilesTests` | Listing, creating and importing files, unsafe names. |
| `ScreenModelTests` | View models of the history, file list, viewer and editor. |
| `SyntaxHighlightingTests` | Turning the colors on and off, readable colors in both themes. |
| `LocalizationTests` | Both languages have the same texts and placeholders; every git error has a text. |

`TestApp` builds the app's services on top of fakes and a temporary
folder. `FakeGitEngine` records the git calls and answers with what the
test prepared (an error, a host key, a pause). `TestKeys` holds throw-away
SSH keys that give access to nothing.

```sh
xcodebuild test -scheme gitmon -destination 'platform=iOS Simulator,name=iPhone 17'
```

Coverage of the services and view models is mostly above 80%. Views are
not tested, and neither is saving in the editor: `LargeTextController`
reads the text from a text view on screen. Keep logic out of views and in
view models or the package, so it stays testable.

## 14. Recipes: common changes

### Add a git operation (for example "delete branch")

1. Add the method to the `GitEngine` protocol with a `///` comment that
   names the git command.
2. Implement it in `LibGit2Engine` with the
   `perform` → `withRepository` → `make`/`defer`/`check` pattern. For
   remote access, use `RemoteCallbackContext` + `withExtendedLifetime`.
3. Add any new failure as a `GitError` case and give it a `description`.
4. Add a test in `LibGit2EngineTests` against the local bare remote.
5. Add a case to `RepositorySession.Operation` and a method that calls
   `run(.newCase) { … }` and sets a `notice`.
6. Map new errors in `ErrorPresentation`, and add `notice.*` and `error.*`
   strings in both languages.
7. Add the button in the view (usually `GitActionsToolbar` or the `⋯`
   menu in `RepositoryView`).

### Add a screen

1. Create `gitmon/Features/<Feature>/<Name>View.swift`. The project uses a
   synchronized folder, so the file is in the target automatically.
2. If it is a push destination, add a case to `Route` (with the
   repository id), extend `Route.repositoryID`, and resolve it in
   `RepositoryListView.destination(for:)`.
3. Take the `RepositorySession` as a `let` parameter. Do not create one.
4. Put loading, saving and error handling in a `<Name>Model`
   (`@Observable`, next to the view) that the view keeps in `@State`.
   See `LogModel` for a small example.
5. Add a `#Preview` (see Coding style).

### Add a configuration field

1. Add the property to `RepositoryConfiguration`, its `init`,
   `CodingKeys`, and `init(from:)` **with `decodeIfPresent` and a
   default**.
2. Add the field to `RepositoryFormModel` (load in `init`, write in
   `save`) and to the form view.
3. If it is a secret, add a `SecretKind` instead. `removeAllSecrets`
   then picks it up automatically.

### Add a translated string

Add the key with `en` and `nl` values to `Localizable.xcstrings` and use
`L10n.tr("feature.key")`. Format arguments use `%@` for strings and
`%ld` for integers.

### Add a language to syntax highlighting

1. Add a case to `SyntaxLanguage`, with its file extensions.
2. Describe it as `SyntaxRules` in `SyntaxRules+Compiled.swift` or
   `SyntaxRules+Scripting.swift`, and add it to `SyntaxRules.all`.
3. Add an example to `SyntaxHighlighterTests` and the name to README.md.

### Add a language of the app

1. Add the translations to `Localizable.xcstrings`. A key without a
   translation falls back to English.
2. Add the language code to `localizations` → `supported` in
   `gitmon.xcodeproj/project.xcproj` (in Xcode: project → Info →
   Localizations).
3. Add a case to `AppLanguage` and the code to
   `LocalizationManager.supportedLanguageCodes`.
4. Add the name of the language, in that language, to
   `SettingsView.title(of:)`.

## 15. Pitfalls

- **Project file format.** `gitmon.xcodeproj/project.xcproj` is Xcode's
  JSON project format. The app target membership is a synchronized folder
  (`"kind": "folder"`), so do not add files to the target by hand.
- **x86_64 simulator.** `Clibgit2.xcframework` is arm64 only. Run on an
  Apple Silicon simulator. When building from the command line, pass
  `ARCHS=arm64`.
- **Email address in documents.** Never write the contact address in
  plain text in Markdown files (spam harvesting). Write it as
  `gitmon -a-t- notmi -d-o-t- nl`. The app itself uses
  `AppBrand.developerEmail` for the mail link in Settings → About.
- **Build number.** `CURRENT_PROJECT_VERSION` is `YYYYMMDD##` (build date
  plus a two digit increment) and is set by hand. App Store Connect
  rejects an upload whose build number is not higher than the previous
  one for the same version.
- **The app's own license.** `LICENSE.txt` in the repository root is the
  only copy of the app's license. The project adds it to the app target as
  a resource (`"target-membership": [ "gitmon/resources" ]`), and the app
  shows it under Settings → About → License. Do not add a second copy to
  `Resources/`.
- **Large files.** Do not use SwiftUI `TextEditor` for file content. It
  copies and diffs the whole string on every keystroke. Use
  `LargeTextView` with a `LargeTextController` and read `controller.text`
  only when saving. Hex editing is capped at 2 MB, and text files above
  25 MB show a warning first.
- **`contentVersion`, not notifications.** If you change files on disk
  outside `run(_:)`, call `session.fileWasModified()`, or open screens
  will show stale content.
- **Bundle identifier.** Keychain items and the app container are tied to
  `nl.itmon.gitmon`. Changing it means users lose their stored secrets and
  working copies.
- **The `origin` remote only.** Every network operation hardcodes `origin`;
  pull and push use the checked-out branch.
- **SSH auth methods.** Keyboard-interactive is not supported. Password
  login over SSH needs the server to allow the `password` method.

## 16. Publishing the source

The development repository also holds App Store material and internal notes.
`remove-from-publicgit.sh` removes those from a copy that will be made public.
The lists at the top of the script say what goes (`REMOVE`, `SECRETS`) and what
always stays (`KEEP`). Update them in the same change that adds a new kind of
promotional, internal or sensitive file, and run the script without options to
check the result. That changes nothing.

Never use `--apply` in the development repository, and never push its history
to a public repository: the removed files are still in it. Publish a copy
without history instead:

1. Clone the development repository into a new folder and run
   `./remove-from-publicgit.sh --apply` there.
2. Build the app and run the tests in that folder (see
   [Quick start](#1-quick-start)).
3. Copy the files that `git ls-files` lists into a clone of the public
   repository, delete the files there that are no longer in the list, and
   commit. For a new public repository, use `git checkout --orphan public` in
   the folder of step 1, commit, and push only that branch.
