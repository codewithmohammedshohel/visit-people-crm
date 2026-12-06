# Android update / signing

Android can only install an updated APK over an existing install when **all** are true:

1. Same `applicationId` / package name (`com.visitpeople.visit_people_crm`).
2. **versionCode is strictly higher** in the new APK. CI sets `--build-number=${GITHUB_RUN_NUMBER}`.
3. **Same signing key** as the already-installed APK. If the installed APK was signed with a random/CI debug key, a new APK signed with a different key **cannot** update it; you must uninstall once, then all future APKs must use the same release key.

## Stable release key for this app

The CI workflow does **not** commit a secret keystore. Create one once locally and store it in GitHub repo secrets:

```bash
keytool -genkey -v -keystore release-key.jks -keyalg RSA -keysize 2048 \
  -validity 10000 -alias visitpeople
base64 -i release-key.jks -o release-key.jks.b64   # macOS/Linux; on Windows use certutil
```

GitHub → Settings → Secrets and variables → Actions:

- `ANDROID_KEYSTORE_BASE64` = contents of `release-key.jks.b64`
- `ANDROID_KEYSTORE_PASSWORD`
- `ANDROID_KEY_ALIAS` = `visitpeople`
- `ANDROID_KEY_PASSWORD`

CI writes `android/key.properties` + `android/upload-keystore.jks` and signs release with `signingConfigs.release`. Keep `release-key.jks` private; never commit it.

If no secrets are set, CI falls back to debug signing for testing only; those APKs cannot update over a production-signed install.
