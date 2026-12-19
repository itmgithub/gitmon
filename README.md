# GITmon

*GIT - In the Middle of Nowhere*

An app for iPhone (iOS 18+, iPhone 15 and newer), iPad and Mac with Apple
silicon for working with git repositories on the go: clone, browse, view and
edit files, add, commit, pull and push.

Version **v1.1**. Settings → About shows the exact version you have.

## Features

### Repositories and sign-in

- Repositories over **HTTPS** (anonymous, or username + password/token) and
  **SSH** (username + password, or private key with an optional passphrase).
- Import a private key from the Files app or paste it. OpenSSH and PEM keys
  work, including RSA, ECDSA and Ed25519. Keys damaged by copy & paste
  (extra spaces, Windows line endings, everything on one line) are repaired
  automatically.
- The passphrase of an SSH key is only stored when you choose "Save
  passphrase". Otherwise GITmon asks for it each time it connects and
  forgets it when the operation is done.
- **Copy** a repository (long-press or right-click it in the list, or use
  the ⋯ menu) to add another repository from the same server without
  entering the sign-in details again. A copy that you did not change is not
  saved.
- The first time GITmon connects to an SSH server, it remembers the server's
  key. If that key changes later, the connection is refused, and you can
  choose to trust the new key.

### Files

- Browse the files of a repository. Changed files are marked: **U** updated,
  **N** new, **A** added, **D** deleted, **C** conflict. Orange means not
  staged, green means staged.
- Text is shown as text, other files as a hex dump. Markdown, images (PNG,
  JPEG, GIF, HEIC, WebP, BMP, TIFF, ICO) and PDF have a **Raw / Preview**
  switch. Images can be zoomed and animated GIFs play. The last choice is
  remembered.
- Long-press a file to edit it as **text** or as **hex**, or to stage it.
  The **+** button creates a file or folder, or imports files from the Files
  app.
- Large files are no problem. Text files of many megabytes open and scroll
  smoothly; above 25 MB GITmon warns that editing may be slow. Hex editing is
  limited to 2 MB.

### Git

- Clone, stage (one file or everything), commit, pull and push. A pull
  fast-forwards or merges; conflicts stay in the files until you resolve and
  commit them.
- **History** of the current branch, with the full message, author, date and
  changed files of each commit.
- **Force clone** (⋯ menu of a repository) replaces your local copy with a
  fresh copy of the remote. GITmon first shows what you will lose (local
  changes and commits that were not pushed). If the connection fails, your
  files stay as they were.
- Delete a repository by swiping it in the list, or with the button in its
  edit form. This removes it from your device, including its passwords and
  keys. The remote repository is not affected.

### Language

English and Dutch. The app follows the language of your device, or you can
choose one in Settings.

### Mac

On a Mac with Apple silicon, GITmon runs as the iPad app. Right-click works
like a long press, and there are keyboard shortcuts: ⌘N new repository,
⌘R refresh, ⌘S save, ⌘↩ commit and ⌘, settings.

## Getting started

1. On first start, GITmon asks you to add a repository: a name, the URL of
   the remote and how to sign in.
2. Open the repository and tap **Clone** to download it to your device.
3. Browse and edit files, then commit your changes and push them.

## Privacy and security

- Passwords, private keys and passphrases are stored in the iOS Keychain,
  only on this device. They are not synced with iCloud.
- Repository settings and files stay on your device. GITmon only connects to
  the git servers you configure.
- See the [privacy policy](gitmon-privacy-policy.md).

## Known limitations

- SSH keyboard-interactive authentication is not supported. Password login
  over SSH requires the server to allow the `password` method.
- Only the checked-out branch and the `origin` remote are used. Branches are
  planned.
- Videos, audio and SVG have no preview yet.

## License

GITmon is licensed under the [BSD 3-Clause License](LICENSE.txt). The libraries
it is built on have their own licenses (libgit2: GPL-2.0 with linking
exception, libssh2: BSD-3-Clause, OpenSSL: Apache-2.0). The app shows all of
them under Settings → About.

## Contact

Questions or feedback: **gitmon -a-t- notmi -d-o-t- nl**
