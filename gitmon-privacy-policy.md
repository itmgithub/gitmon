# Privacy Policy for GITmon

_Last updated: December 24, 2026_

GITmon ("the App", "we") is an app for iPhone, iPad and Mac (with Apple silicon) for working with git repositories: cloning, browsing, viewing and editing files, committing, pulling and pushing.

**The short version: GITmon does not collect, track or share any of your data. Everything stays on your device or goes directly to the git servers you configure yourself. We don't even have servers.**

## Data we do not collect

- We do not collect personal information, usage data or analytics.
- We do not use cookies, trackers, advertising identifiers, or third-party analytics or advertising SDKs.
- We do not transmit any data to us or to any third party. The App only communicates with the git servers (remotes) that you configure yourself, for example `https://github.com/you/repo.git` or `ssh://git@git.example.com/repo.git`.

## Data stored on your device

To work with your repositories, the App stores the following information **locally on your device only**:

In the Keychain of your device (accessible only while your device is unlocked, never synced via iCloud Keychain and never restored to another device):

- Your password or access token, if you use one;
- Your SSH private key, if you use one;
- The passphrase of your SSH key, only if you choose "Save passphrase". Otherwise the App asks for it on every connection and keeps it in memory only for that operation.

In the App's own storage on your device:

- Per repository: its name, the remote URL, your username, the commit author name and email address you entered, and the fingerprint of the trusted SSH host key;
- The local copies (clones) of your repositories, including any changes you make to them;
- App preferences, such as the selected language, theme and display settings.

When you delete a repository in the App, its configuration, its Keychain secrets and its local copy are removed. Removing the App from an iPhone or iPad deletes the App's storage. On a Mac, removing the App can leave its storage behind. Removing the App does not always remove Keychain items right away; deleting your repositories in the App before you remove the App removes their secrets and local copies for certain.

### Backups

The App's storage (not the Keychain secrets) is part of the regular backups of your device, as made through iCloud Backup, to your computer or with Time Machine, if you have enabled these. Such backups are managed by you and Apple; we have no access to them.

## Network traffic

When you use the App, it connects only to:

- The git servers you have configured, over HTTPS or SSH, to clone, pull and push your repositories. Your credentials are sent only to those servers, to log in. When you push, your commits, including the author name and email address you entered, are sent to that server, as with any git client;
- Apple's standard system services (for example, App Store updates), which are not under our control.

We have no ability to view, intercept or store this traffic. What the git server you connect to does with your data is governed by the privacy policy of that server's provider (for example GitHub, GitLab, or your own organisation).

The About section in Settings contains links to the websites of the libraries the App uses and to our email address. These are only opened in your browser or mail app when you tap them.

## Crash reports

The App does not contain any crash reporting of its own. If you have chosen to share analytics with app developers in your device's settings (Settings → Privacy & Security → Analytics & Improvements), Apple may share anonymous crash reports with us. You control this setting, and you can turn it off at any time.

## Children

The App is not directed at children and collects no data from anyone, including children under 13.

## Changes to this policy

If we ever change this policy, we will update this page and the "Last updated" date. The App will remain a product that collects no data, unless you are clearly informed otherwise before an update.

## Contact

Questions? Contact: **gitmon -a-t- notmi -d-o-t- nl**

---

### License

To the extent possible under law, the author has waived all copyright and
related rights to this document (gitmon-privacy-policy.md) via CC0 1.0 Universal:
https://creativecommons.org/publicdomain/zero/1.0/. This dedication does not
apply to the software described in this document, which is licensed
separately under [see LICENSE.txt].
