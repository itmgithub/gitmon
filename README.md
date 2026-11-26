# GITmon

*GIT - In the Middle of Nowhere*

An iPhone app (iOS 18+, iPhone 15 and newer) for working with git repositories
on the go: clone, browse, view and edit files, add, commit, pull and push.

Version **v0.9**. The build number is the first five characters of the git
commit the app was built from, shown in Settings as `v0.9 (abcde)`.

## Features

- Repositories over **HTTPS** (anonymous, or username + password/token) and
  **SSH** (username + password, or private key with an optional passphrase).
  You can import a private key from Files or paste it. OpenSSH and PEM keys
  work (also legacy encrypted PEM with `DEK-Info: AES-128-CBC`), including RSA,
  ECDSA and Ed25519. Keys damaged by copy & paste (trailing spaces, Windows
  line endings, zero-width characters, a missing blank line after the PEM
  headers, everything on one line) are repaired automatically.
- The passphrase of an SSH key is only stored when the user chooses "Save
  passphrase". Otherwise GITmon asks for it each time it connects
  (clone, pull, push) and keeps it in memory only for that operation.
- Secrets live in the iOS **Keychain** (`WhenUnlockedThisDeviceOnly`).
  Configurations without secrets are stored as JSON in Application Support.
- SSH host keys are trusted on first use (TOFU). If a host key changes later,
  the connection is refused, and the user can explicitly choose to trust the
  new key.
- On first start the app asks you to configure a repository. After that it
  shows the list of repositories. A repository that has not been cloned yet
  offers a clone.
- Above the file tree the app shows the repository information: branch, last
  commit (id, message, author, date and time), remote, ahead/behind and the
  number of changes.
- File viewer: readable text is shown as text, binary data as a hex dump.
  Markdown files, images (PNG, JPEG, GIF, HEIC, WebP, BMP, TIFF, ICO) and PDF
  have a **Raw / Preview** toggle in the navigation bar. For markdown, raw is
  the source text; for images and PDF, raw is the hex dump. Images can be
  zoomed and animated GIFs play. Formats are recognised by their content, not
  by the file extension. The last choice is remembered, and the preview is
  the default.
- Large files: the text viewer and editor handle files of many megabytes
  (UIKit text view instead of SwiftUI's `TextEditor`). Text files have no size
  limit; above 25 MB the editor warns that editing may be slow and lets you
  open the file anyway. Hex editing is limited to 2 MB; larger files show a
  "too large" warning.
- Long-press a file to edit it as **text** or as **hex**, or to stage it.
  Changed files are marked: **U** updated, **N** new, **A** added,
  **D** deleted, **C** conflict. Orange means not staged, green means staged.
- Git: clone, add (per file or `add -A`), commit (asks for a log message),
  pull (fast-forward or merge; conflicts stay in the working tree until you
  resolve and commit them) and push.
- **History** (`git log`) of the current branch, loaded in pages. Each commit
  shows its full message, id, author, date, parents and changed files
  (renames detected).
- **Force clone** (⋯ menu of a repository) replaces the local copy with a
  fresh clone of the remote, discarding local changes and unpushed commits
  after a confirmation that lists what will be lost. The new clone is made
  in a temporary folder first, so a failing connection keeps the old files.
- Delete a repository by swiping it in the list, or with the button in its
  edit form. This removes the configuration, its Keychain secrets and the
  complete local copy. The remote repository is not affected.
- English and Dutch. The language can be chosen in Settings. The default
  follows the iPhone, with English as fallback for unsupported languages.

## Getting started

```sh
brew install cmake                 # once
Scripts/build-libgit2.sh           # builds Packages/gitmonKit/Frameworks/Clibgit2.xcframework
open gitmon.xcodeproj
```

The script downloads and builds **OpenSSL 3.5 (libcrypto)**, **libssh2 1.11**
and **libgit2 1.9** for iOS and the iOS Simulator (arm64). It merges them into
one static `Clibgit2.xcframework`, which is not committed (see `.gitignore`).
The first run takes a few minutes. HTTPS uses Apple's SecureTransport and
therefore the system trust store.

## Architecture

For how the app works internally, the design patterns and the coding
conventions, see [DEVELOPER.md](DEVELOPER.md).

```
gitmon/                         App (SwiftUI, MVVM)
├── App/                        Entry point, composition root (AppDependencies), Router, version
├── Localization/               LocalizationManager + L10n facade, Localizable.xcstrings (en, nl)
├── Models/                     RepositoryConfiguration
├── Services/                   RepositoryStore (JSON), KeychainCredentialStore, Workspace, WorkingCopyFiles
├── Features/
│   ├── Log/                    History and commit details
│   ├── Onboarding/             First start
│   ├── RepositoryList/         List of repositories (+ navigation destinations)
│   ├── RepositoryForm/         Add/edit a repository (form + view model)
│   ├── Repository/             RepositorySession (view model), overview, file tree, commit
│   ├── FileViewer/             Text, hex and markdown views
│   ├── FileEditor/             Text and hex editor
│   └── Settings/               Language, about (version, developer, third party licenses)
└── Shared/                     ErrorPresentation (errors → localized text)

Packages/gitmonKit/             Local Swift package, UI independent
├── Sources/GitKit/             GitEngine protocol + LibGit2Engine (libgit2 C API bridge)
├── Sources/ContentKit/         Text/binary classification, hex formatting/parsing, markdown blocks
└── Tests/                      Swift Testing suites (engine tests against a local bare repository)
```

Design choices:

- **Dependency inversion.** The app depends on the `GitEngine` protocol, not
  on libgit2. `LibGit2Engine` runs all libgit2 calls on a private serial queue
  and exposes `async` methods.
- **Composition root.** `AppDependencies` creates every service once and
  passes them to views through the environment. Previews use in-memory
  implementations (`AppDependencies.preview()`).
- **One session per repository.** All screens of a repository share the same
  `RepositorySession`, so saving a file updates the **U** marker everywhere.
- **No UI strings in lower layers.** GitKit errors are plain enum cases, and
  `ErrorPresentation` maps them to localized messages.

## Tests

```sh
cd Packages/gitmonKit
xcodebuild test -scheme gitmonKit-Package -destination 'platform=iOS Simulator,name=iPhone 17'

# also run the tests against github.com (HTTPS clone, SSH handshake/host key)
TEST_RUNNER_GITKIT_NETWORK_TESTS=1 xcodebuild test -scheme gitmonKit-Package \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

## Build number

The target's last build phase, *Stamp Git Commit*, writes
`git rev-parse HEAD | cut -c1-5` into the built `Info.plist` (key
`GitCommitHash`). `AppVersion.displayString` combines it with
`MARKETING_VERSION` (0.9). User script sandboxing is turned off for the target
so the phase can read `.git`.

## Known limitations (v0.9)

- SSH keyboard-interactive authentication is not supported. Password login
  over SSH requires the server to allow the `password` method.
- Only the checked-out branch and the `origin` remote are used. Branching is
  planned.
- Hex editing is limited to 2 MB. Videos, audio and SVG have no preview yet.

## License

GITmon is licensed under the [BSD 3-Clause License](LICENSE.txt). The libraries
it is built on have their own licenses (libgit2: GPL-2.0 with linking
exception, libssh2: BSD-3-Clause, OpenSSL: Apache-2.0). The app shows all of
them under Settings → About.
