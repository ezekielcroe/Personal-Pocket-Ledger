# Privacy Policy

**Pocket Ledger**
Last updated: February 2026

---

## The Short Version

Pocket Ledger does not collect, transmit, or share any of your data. Everything you enter stays on your device.

---

## What Data the App Stores

Pocket Ledger stores the following data locally on your device:

- Account names, types, and balances
- Transaction records (amounts, dates, categories, tags, notes)
- Categories, tags, and templates you create
- App preferences and settings

All data is written to your device's local storage using iOS file protection (`NSFileProtectionComplete`). This means your data is encrypted at rest and inaccessible while your device is locked.

---

## What Data Leaves Your Device

**None — by default.**

Pocket Ledger has no backend server of its own, and no analytics or crash-reporting SDKs. It does not require an account to use.

Data leaves your device only when **you explicitly turn on or choose** one of these:

- **iCloud Sync** (off by default) — When you switch it on in Settings, your books are stored in your own private iCloud database so they stay in step across your devices. The contents of each record are kept in CloudKit's encrypted fields, which only your devices can read. The developer has no access to this data. Turning sync off stops it; "Delete Data from iCloud" removes it from iCloud.
- **Automatic Backups** (off by default) — If you turn these on and choose iCloud Drive as the location, backup files are saved to the Pocket Ledger folder in your iCloud Drive. Those files are protected by your iCloud account but are not end-to-end encrypted unless you use Advanced Data Protection. Backups saved "On This Device" never leave it.
- **JSON Backup** — You can export a backup file to any location you choose (your Files app, iCloud Drive, AirDrop, etc.). This is entirely under your control.
- **CSV Export** — You can export a report of your transactions to a spreadsheet file. Again, the destination is your choice entirely.

Nothing is sent anywhere unless you turn one of these on or take the action yourself.

---

## Notifications

If you create a Template with a scheduled reminder, Pocket Ledger will use iOS local notifications to alert you at the time you set. These notifications are generated entirely on-device. No notification data is sent to any server.

You can disable notifications for Pocket Ledger at any time in your iOS Settings.

---

## Third-Party Services

Pocket Ledger uses no third-party services, SDKs, advertising networks, or analytics platforms. There are no trackers of any kind.

---

## Children's Privacy

Pocket Ledger does not knowingly collect any information from anyone, including children. As no data leaves the device, the app presents no particular risk in this regard.

---

## Changes to This Policy

If this policy changes in a future version, the updated date at the top of this document will reflect that, and a summary of changes will be noted in the release notes.

---

## Contact

This is a personal project. If you have questions or concerns about privacy, please open an issue on the [GitHub repository](../../issues).
