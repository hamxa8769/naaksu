# Naaksu: Play Store aur App Store par release

Ye guide batati hai ke app store par dalne ke liye kya tayyar hai, kya aap ko karna hai, aur store ke forms mein kya jawab dene hain.

Listing ke texts: [`docs/store/listing.md`](store/listing.md) · Icon aur feature graphic: [`docs/store/`](store)

---

## 0. Pehle ye zaroori hai

| Cheez | Kyun | Haal |
|---|---|---|
| Server online (`https://naaksu.duckdns.org` ya apna domain) | App aur store ke reviewers ko server chahiye | ⏳ Oracle VM ([server/DEPLOY.md](../server/DEPLOY.md)) |
| `/privacy`, `/terms`, `/delete-account`, `/support` pages | Dono stores in links ko maangte hain | ✅ server mein bane hue |
| Account delete (app ke andar) | Dono stores ki shart | ✅ Settings → Account delete karein |
| Block aur Report | User content wali apps ke liye shart | ✅ contact screen par |
| Reviewer login | Reviewer ke paas OTP nahi aata | ✅ `REVIEW_LOGIN` (neeche dekhein) |
| Push notifications | | ✅ Android (Firebase); iOS ke liye Mac par setup |
| App band ho to call ki ghanti | | ✅ Android; iPhone par abhi sirf notification |

---

## 1. App ko server ke pate ke saath build karna

Har release build mein server aur TURN ka pata dena zaroori hai:

```powershell
flutter build appbundle --release `
  --dart-define SERVER=https://naaksu.duckdns.org `
  --dart-define TURN_URL=turn:naaksu.duckdns.org:3478 `
  --dart-define TURN_USER=naaksu `
  --dart-define TURN_PASS=<server ki /etc/naaksu/turn.cred se>
```

iOS ke liye `flutter build ipa --release` wahi `--dart-define` ke saath (Mac par).

**Seedha installers (store ke baghair):** ek command Windows ka `Naaksu-Setup-<version>.exe` aur Android ki `.apk` bana kar `dist/` folder mein rakhti hai:

```powershell
powershell -ExecutionPolicy Bypass -File app\tool\build_installers.ps1
```

Sirf ek chahiye to `-Only windows` ya `-Only android`. Doosra server ho to `-Server https://...`. Zaroori tools script ke shuru mein likhe hain (Windows ke liye Visual Studio Build Tools mein C++ ke saath **ATL** bhi).

**Version:** `app/pubspec.yaml` mein `version: 1.0.0+1`. Har naye upload par `+` ke baad wala number badhana zaroori hai (`1.0.1+2`, `1.0.2+3` ...).

---

## 2. Google Play (Android)

### 2.1 Ek dafa ka kaam
1. **Play Console account**: https://play.google.com/console ($25 ek dafa). Naaksu email se banayein.
   - Naye personal accounts ko production se pehle **closed testing** karni hoti hai (12 testers, 14 din). Is liye testers pehle se tayyar rakhein.
2. **Upload key** banayein (Android Studio ke saath `keytool` aata hai):
   ```powershell
   & "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -genkey -v -keystore D:\Programmig\naaksu-secrets\naaksu-upload.jks -keyalg RSA -keysize 4096 -validity 10000 -alias upload
   ```
   - Password yaad rakhein aur `CREDENTIALS.local.md` mein likhein.
   - `app/android/key.properties.example` ko `app/android/key.properties` mein copy kar ke bharein. Ye file git mein nahi jati.
   - ⚠️ `.jks` file aur password kho gaye to updates ka masla hoga. Inhein backup mein bhi rakhein.
3. Play Console mein **App signing by Google Play** on rehne dein (default).

### 2.2 App banayein
- App name: `Naaksu: Private Messenger`, default language English, App, Free.
- Package: `com.naaksu.naaksu` (code mein set hai, kabhi na badlein).

### 2.3 Store listing
- Texts: [`listing.md`](store/listing.md)
- Test APK: GitHub → Actions → aakhri CI run → Artifacts → `naaksu-android-test` (push ke baghair, sirf testing ke liye)
- App icon: [`docs/store/icon-512.png`](store/icon-512.png) (512×512)
- Feature graphic: [`docs/store/feature-graphic-1024x500.png`](store/feature-graphic-1024x500.png)
- Phone screenshots: [`docs/store/screenshots/`](store/screenshots), 8 tasveerein, 1080×1920 (tayyar)

### 2.4 App content (forms)

**Privacy policy:** `https://naaksu.duckdns.org/privacy`

**App access:** "All or some functionality is restricted" → instructions:
> Sign in with the email naaksu8769+review@gmail.com and the code 246810 (no email is sent). The account already has a sample chat and group to try messages, voice notes, calls, block, report and account deletion.

(Server par `REVIEW_LOGIN=naaksu8769+review@gmail.com:246810` set karein, apna naya code chunein. Phir khud ek dafa is account se login kar ke apne doosre account ke saath chand messages aur ek group bana dein.)

**Ads:** No ads.

**Content rating (IARC questionnaire):** Category: *Social / Communication*.
- Users can interact or exchange content: **Yes**
- Shares user location: **Yes** (only when the user sends a location in a chat, end-to-end encrypted) · Digital purchases: No · Violence/sex/drugs/gambling in the app's own content: No
- Expected result: roughly *Teen / 12+* (user-to-user communication).

**Target audience:** 13 and older (not designed for children). Do not select under-13 groups.

**News app:** No. **COVID / government:** No.

**Account deletion:** Yes, in-app and at `https://naaksu.duckdns.org/delete-account`.

**Data safety** (end-to-end encrypted chat content does not count as "collected" because Naaksu cannot read it):

| Data type | Collected | Shared | Required? | Purpose |
|---|---|---|---|---|
| Personal info → Phone number | Yes | No | Optional (phone or email) | Account management, App functionality |
| Personal info → Email address | Yes | No | Optional (phone or email) | Account management, App functionality |
| Personal info → Name | Yes | No | Required | App functionality |
| Photos → Photos (profile photo only) | Yes | No | Optional | App functionality |
| Messages → Other in-app messages | Yes | No | Optional | App functionality (only Smart mode requests and messages a user chooses to attach to a report) |
| Device or other IDs (push token) | Yes | No | Required for notifications | App functionality |
| Personal info → Other info (account ids of people you chat with, for "My contacts" privacy) | Yes | No | Required | App functionality |

Location bhi end-to-end encrypted jati hai aur Naaksu use parh nahi sakta, is liye "collected" nahi. Link preview bhejne wale ka phone banata hai.

- Data encrypted in transit: **Yes**
- Users can request deletion: **Yes**
- Smart mode sends request text to Google Gemini as a **service provider** acting for Naaksu. Play's definition of "shared" excludes service providers, so "Shared: No" is correct, but the privacy policy names it.

**Permissions declarations:** Play Console → App content. No SMS, call log or "all files" access. Location is asked only when the user taps "Location" in a chat (foreground only, never in the background). These forms apply:

**Photo and video permissions** (`READ_MEDIA_IMAGES`, `READ_MEDIA_VIDEO`): Play asks why the system photo picker is not enough.
> Naaksu is a messaging app. Its own gallery inside a chat shows recent photos, videos and albums, so people can choose several and add a caption to each before sending. Nothing leaves the phone unless it is picked. Android's "selected photos only" choice is supported.

**Full-screen intent** (`USE_FULL_SCREEN_INTENT`): choose *Making and receiving calls*.
> Naaksu is a messaging and calling app. The full-screen intent shows an incoming voice or video call on a locked phone, with answer and decline buttons. It is used for nothing else.

**Foreground service types** (phone call, microphone, camera). Play asks for a short screen recording of a call for these: record an incoming call being answered, then another app being opened while the call continues.
> Phone call: keeps a voice or video call the user started or answered connected while another app is open or the screen is off. A notification with a hang-up button is shown the whole time.
> Microphone: the other person keeps hearing the user during that call. It stops when the call ends.
> Camera: the same for video calls.

**Foreground service: media projection** (screen sharing in a call). Recording: start a video call, tap "Share screen", allow Android's prompt, show the notification, then stop sharing.
> Media projection: while the user shares their screen in a call they started or answered, the screen is sent to the other person. A notification says the screen is being shared until the user stops.

**Biometric** (`USE_BIOMETRIC`): App lock and locked chats ask for the device's own fingerprint/face/PIN. Nothing is stored by Naaksu.

### 2.5 Testing → Production
1. **Internal testing** track: `.aab` upload karein, apne phones par test.
2. **Closed testing**: 12+ testers, 14 din (naye accounts ke liye shart).
3. Phir **Production** ke liye apply.

---

## 3. App Store (iPhone)

⚠️ Store wali iOS build sirf **Mac** par Xcode se banti hai. (CI har push par baghair signing ke build kar ke check karta hai.)

### 3.1 Ek dafa ka kaam
1. **Apple Developer Program**: https://developer.apple.com/programs/ ($99 saal).
2. Xcode mein `app/ios/Runner.xcworkspace` kholein:
   - Signing & Capabilities: apni Team chunein. Bundle ID `com.naaksu.naaksu` pehle se set hai.
   - **+ Capability → Push Notifications**
   - **+ Capability → Background Modes**: "Audio" aur "Remote notifications" (Info.plist mein pehle se hain).
3. **Push (APNs)**: Apple Developer → Keys → naya key, "Apple Push Notifications service" on → `.p8` download. Firebase console → Project settings → Cloud Messaging → Apple app configuration → upload karein.
4. Firebase console → **Add app → iOS**, bundle ID `com.naaksu.naaksu` → `GoogleService-Info.plist` download → Xcode mein `Runner/` folder mein drag karein (git mein nahi jati).

### 3.2 App Store Connect
- New App → iOS → name `Naaksu: Private Messenger` → bundle `com.naaksu.naaksu` → SKU `naaksu-ios`.
- Texts: [`listing.md`](store/listing.md). Support URL aur Privacy URL wahan likhe hain.
- Screenshots: 6.9" (1320×2868) ya 6.5" (1284×2778) iPhone ke. Simulator se lein.
- Age rating: "Unrestricted web access: No", "User-generated content / messaging: Yes" → 12+ ya 17+ jo Apple de.

**Sign-in for review (App Review Information):**
> Email: naaksu8769+review@gmail.com, code: 246810 (no email is sent).

**App Privacy (nutrition labels):**
- Contact Info → Phone Number, Email Address: *App Functionality*, linked to user, not used for tracking
- User Content → Photos (profile photo): *App Functionality*, linked
- User Content → Other User Content (Smart mode requests, report attachments): *App Functionality*, linked
- Identifiers → Device ID (push token): *App Functionality*, linked
- Tracking: **No**

**Encryption (export compliance):** Naaksu uses encryption (Signal protocol, AES, TLS). App Store Connect upload ke waqt ye sawal poochta hai. Standard algorithms istemal hote hain aur aksar messaging apps "mass market" exemption mein aati hain, lekin pehle Apple ki guide parhein aur zaroorat ho to kisi mahir se poochein: https://developer.apple.com/documentation/security/complying-with-encryption-export-regulations. Jawab pakka ho jaye to `Info.plist` mein `ITSAppUsesNonExemptEncryption` set kar dein taake har upload par na poochha jaye.

---

## 4. Review se pehle checklist

- [ ] Server online, `https://<domain>/healthz` → `ok`
- [ ] Server par `-dev=false`
- [ ] `REVIEW_LOGIN` set, aur us account mein ek namoona chat aur group
- [ ] Email codes aa rahe hain (Brevo)
- [ ] Push: `FCM_CREDENTIALS_FILE` server par
- [ ] Privacy, Terms, Delete account, Support pages khul rahe hain
- [ ] Release build `SERVER=https://...` ke saath bani (localhost nahi)
- [ ] Asli phone par: app band kar ke, aur phone lock kar ke, call aane par ghanti baje; uthana, reject, missed call
- [ ] Asli phone par: signup, message, voice note, photo, call, notification, block, report, account delete
- [ ] Gemini ki **nayi** key server par (purani chat mein aa chuki thi)
- [ ] Review ke baad `REVIEW_LOGIN` hata dein

---

## 5. Code mein kya set hai (reference)

| Platform | Setting | Kahan |
|---|---|---|
| Android | Permissions: internet, mic, camera, notifications, bluetooth, calls (full screen, foreground service) | `app/android/app/src/main/AndroidManifest.xml` |
| Android | Cloud backup band (keys phone se bahar na jayen) | `res/xml/data_extraction_rules.xml` |
| Android | Notification icon / colour | `res/drawable/ic_stat_naaksu.xml`, `res/values/colors.xml` |
| Android | Release signing | `app/android/app/build.gradle.kts` + `key.properties` |
| Android | Firebase sirf tab jab `google-services.json` ho | `app/android/app/build.gradle.kts` |
| iOS | Mic, camera, photos, speech ke texts; background audio + push | `app/ios/Runner/Info.plist` |
| Server | Store pages | `server/legal/*.html` |
| Server | Reviewer login | `REVIEW_LOGIN` env (`server/review.go`) |
