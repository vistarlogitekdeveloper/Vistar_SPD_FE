# Android release signing and Google Play (Vistar SPD)

Play app id: `com.vistarlogitek.spd_frontend`. Play takes a release **app bundle** (`.aab`) signed with
this app's own **upload key**. The first bundle uploaded to a Play app fixes its
upload key for good, so every bundle for this app must be signed with the key
below and no other.

## One-time: create the upload key (keep it forever)

Run this on the machine that builds the bundles, in PowerShell. `keytool` is
not on PATH; it ships inside Android Studio. It asks for a password, and for
your name and organisation. Pick a strong password and **store it in the
company password manager**.

```powershell
& "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -genkeypair -v -keystore C:\keys\vistar-spd-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias vistar-spd
```

Then create `android/key.properties` (git-ignored, never commit it) with
**Notepad**, not PowerShell: PowerShell `echo`/`Set-Content` save the file in
an encoding or quoting Gradle misreads, and they leave the password in the
shell history. Open Notepad, paste these four lines, type the password in both
places, and save as `key.properties` (Save as type: *All files*, Encoding:
*UTF-8*) in this repository's `android` folder:

```
storeFile=C:/keys/vistar-spd-release.jks
storePassword=<the password>
keyAlias=vistar-spd
keyPassword=<the password>
```

Use forward slashes in `storeFile`. **Back up `vistar-spd-release.jks` and the password**
somewhere safe, outside this PC. If the upload key is lost, Play support can
reset it, but that takes days; keep the backup.

## Every bundle you upload

1. Raise `version:` in `pubspec.yaml`. The number after `+` (the versionCode)
   must go up for every upload, e.g. `1.0.1+2` → `1.0.2+3`; Play refuses a
   number it has seen.
2. Build: `flutter build appbundle --release` --dart-define=SPD_API=https://api.vistarlogitek.com/api/v1/spd.
   **`SPD_API` is required**: without it an Android build points at a
   developer machine (`10.0.2.2:4100`) and every request fails. Use the
   production API root above for Play; UAT is
   `https://uat-api.vistarlogitek.com/api/v1/spd`.
   The build prints which key it used. Without `key.properties` it falls back
   to the debug key, which is fine for a test build only: Play rejects it.
3. Check the signer is the upload key, not `CN=Android Debug`:
   ```powershell
   & "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -printcert -jarfile build\app\outputs\bundle\release\app-release.aab
   ```
4. Upload `build/app/outputs/bundle/release/app-release.aab` in Play Console.

On the first upload, accept *Play App Signing*: Google keeps the key that signs
the app phones download; the keystore above is only the upload key.

APKs from Play are signed by Google's key, so a hand-built APK can't install
over a Play install (or the other way round). Once Vistar SPD is on Play, install
it from Play only.

Privacy policy for the Play listing: `web/privacy-policy.html`, served at
https://vistar-spd-fe.flutter-developer.workers.dev/privacy-policy (account deletion: `#delete-account`).
