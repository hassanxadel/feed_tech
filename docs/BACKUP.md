# Backups

Every night GitHub Actions copies the whole Firestore database into one encrypted file and keeps it for 14 days
([.github/workflows/backup.yml](../.github/workflows/backup.yml), [tool/backup.mjs](../tool/backup.mjs)). It is free:
the free plan (Spark) has no managed export, so the script reads each document with a read-only key.

- **What is in it:** every document of every collection and subcollection, with its exact types (dates, references,
  bytes). Photos too, since the app keeps them in Firestore.
- **What is not:** the Firebase Auth logins (Firebase keeps those apart; losing Firestore does not lose them) and
  the dashboard's settings in the Firebase console.
- **Cost:** one read per document, against the 50,000 free reads a day. The script counts first (one read per
  1,000 documents) and stops if the copy would be over 30,000 documents (`BACKUP_MAX_DOCS`), so the app keeps its reads.
- **Safety:** AES-256-GCM with a key from your passphrase. Without the passphrase the file is useless, even to
  someone who can see the repository's Actions.

## Set it up (once, about 10 minutes)

1. **A read-only key.** [Google Cloud console](https://console.cloud.google.com/iam-admin/serviceaccounts?project=feedtech-prod)
   → *Create service account* → name `feedtech-backup` → role **Cloud Datastore Viewer** (read-only, nothing else)
   → *Done*. Open it → *Keys* → *Add key* → *JSON*. A `.json` file downloads.
   - If Google says key creation is disabled by an organization policy, the project sits in an organization:
     *IAM & Admin → Organization policies → Disable service account key creation* → allow it for this project.
2. **The passphrase.** Make a long one (for example six random words) and save it in your password manager.
   Without it, no backup can ever be opened.
3. **GitHub.** Repository → *Settings → Secrets and variables → Actions → New repository secret*, twice:
   - `FIREBASE_BACKUP_KEY`: the whole content of the `.json` file;
   - `BACKUP_PASSPHRASE`: the passphrase.
4. **Delete the `.json` file from your computer** (and from the Downloads folder's recycle bin).
5. *Actions → Daily backup → Run workflow*. After a minute or two the run shows an artifact `firestore-<date>`.

Until the two secrets exist, the nightly run only prints a warning; it does not fail.

## Open a backup and restore it

Download the artifact from the run (*Actions → Daily backup → the run → Artifacts*) and unzip it: inside is
`feedtech-<date>.ftbk`. Then, in PowerShell, in the project's `tool` folder:

```powershell
$env:BACKUP_PASSPHRASE = Read-Host 'Passphrase'
```

**First, always, into the local emulators** (`firebase emulators:start --only auth,firestore` in another window),
to see what the file holds:

```powershell
node backup.mjs restore C:\path\to\feedtech-2026-12-21.ftbk --emulator
```
```powershell
node backup.mjs restore C:\path\to\feedtech-2026-12-21.ftbk --emulator --apply
```

The first command only lists how many documents of each collection the file has. The second writes them into the
emulators; open the emulator build of the app or dashboard (docs/ADMIN.md) to look around.

**Into production**, only when data was really lost. A restore writes every saved document back as it was at the time
of the backup: a document changed since goes back to the old version, and a document made since stays (nothing is
deleted). It needs a key that can write (the read-only backup key cannot), such as your admin key:

```powershell
$env:GOOGLE_APPLICATION_CREDENTIALS = 'C:\keys\feedtech-prod-key.json'
```
```powershell
node backup.mjs restore C:\path\to\feedtech-2026-12-21.ftbk --production
```
```powershell
node backup.mjs restore C:\path\to\feedtech-2026-12-21.ftbk --production --apply
```

To bring back only part of the data (one business, one collection), restore into the emulators, then copy what you
need by hand in the Firebase console, rather than overwriting everything.

## Tested

`cd tool` then `node --test backup.test.mjs` (with the emulators running): 312 documents of every kind, nested
collections, a collection the rules don't name and more than one page each go out and come back identical; the file
holds no readable text; a wrong passphrase is refused; a restore without `--apply` writes nothing, and with it deletes
nothing. See docs/TEST_CASES.md, TC-BACKUP-001 and 002.
