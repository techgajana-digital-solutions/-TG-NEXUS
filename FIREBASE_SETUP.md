# TG NEXUS — Firebase & Windows Build Setup

## 1. Create a Dedicated Firebase Project for TG NEXUS
Do **not** reuse the ADN Admin Panel Firebase project.

```powershell
firebase projects:create tg-nexus-prod --display-name "TG NEXUS"
```

Enable **Email/Password** sign-in in Firebase Console:
`Authentication -> Sign-in method -> Email/Password -> Enable`

Create **Cloud Firestore** database in production mode in Firebase Console.

## 2. Configure FlutterFire for Windows
```powershell
flutterfire configure --project=tg-nexus-prod --platforms=windows
```
This populates `lib/firebase_options.dart` with TG NEXUS's own Windows Firebase credentials.

## 3. Deploy Firestore & Storage Security Rules
```powershell
firebase deploy --only firestore:rules,firestore:indexes,storage --project=tg-nexus-prod
```

## 4. Bootstrap the First Admin Account (`36seran@gmail.com`)
1. In Firebase Console (`tg-nexus-f11dd`) -> **Authentication -> Users -> Add user**, add:
   - Email: `36seran@gmail.com`
   - Password: (set a temporary password or send a password reset email via **Forgot / Set Password?** on the login screen)
   Copy the generated **User UID**.
2. In Firebase Console (`tg-nexus-f11dd`) -> **Firestore Database**, create document `users/<ADMIN_UID>` with:
   - `uid`: `"<ADMIN_UID>"`
   - `name`: `"Admin"`
   - `email`: `"36seran@gmail.com"`
   - `role`: `"admin"`
   - `status`: `"active"`
   - `passwordSetupStatus`: `"completed"`
   - `createdAt`: (server timestamp)
   - `updatedAt`: (server timestamp)

## 5. Build Windows Release (.exe)
Requires **Visual Studio** with the **"Desktop development with C++"** workload installed:
```powershell
flutter build windows --release
```
Output executable: `build\windows\x64\runner\Release\tg_nexus.exe`
