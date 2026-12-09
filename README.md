# Fitted

An iPhone app that picks what to wear from clothes you already own.

Photograph your clothes (the background is removed on the phone), then open **Today**, pick a style, and get 3 outfits that suit the weather and skip what you wore in the last few days. Lock the pieces you like and shuffle the rest. Build and save outfits by hand, and keep a history of what you wore.

- Works offline and without an account. Your closet lives on your phone.
- Optional backup: sign in with your email to back up your closet and get it back on a new phone.
- No ads, no tracking. The only third-party code is the [Supabase](https://supabase.com) library for backup.

## What you need

- A Mac with **Xcode 27** (free from the Mac App Store, about 40 GB of free disk space).
- An iPhone with **iOS 26** or newer, and its cable.
- A free **Apple Account** (the one you use for the App Store is fine).

## Install it on your iPhone

1. **Download the code.** On this page, click the green **Code** button, then **Download ZIP**, and double-click the ZIP to unpack it. (Or, if you use git: `git clone` this repository.)
2. **Open it.** Double-click `Fitted.xcodeproj`. Xcode opens and downloads the Supabase library (this takes a minute the first time).
3. **Sign in to Xcode.** In the menu bar choose **Xcode → Settings → Accounts**, click **+**, choose **Apple Account**, and sign in.
4. **Make the app yours.** Apple needs each person's copy to have its own name.
   1. In the left sidebar, click the blue **Fitted** project icon at the top.
   2. Under **Targets**, click **Fitted**, then the **Signing & Capabilities** tab.
   3. **Team:** choose your name (Personal Team).
   4. **Bundle Identifier:** change `com.vynn.fitted` to something only you would use, like `com.yourname.fitted`.
   5. Click the **FittedTests** target and do the same, using `com.yourname.fitted.tests`.
5. **Get the iPhone ready.** Plug it into the Mac and tap **Trust** on the phone if asked. Then on the phone go to **Settings → Privacy & Security → Developer Mode**, turn it on, and let the phone restart.
6. **Run it.** At the top of Xcode, pick your iPhone from the device list, then press **▶** (or ⌘R).
7. **Trust the app the first time.** If the phone says "Untrusted Developer", go to **Settings → General → VPN & Device Management**, tap your Apple Account, and tap **Trust**. Then open Fitted.

### Every 7 days

With a free Apple Account the app stops opening after 7 days. Plug in and press **▶** in Xcode again. **Don't delete the app first**: reinstalling over it keeps your closet. (To skip the cable: with the phone plugged in once, open **Window → Devices and Simulators**, select the phone, and tick **Connect via network**.)

## Backup and sync

Open **Settings** (gear on the Today tab) → **Backup**, type your email, and tap **Email me a sign-in link**. Open the email **on the same iPhone** and tap **Sign in**. After that, the app backs up by itself whenever you open it or change something.

Good to know:
- Each person's closet is private from every other person: the database only lets you read and change your own rows and photos.
- The backup lives in the project owner's Supabase project, and **the project owner can see it** from the Supabase dashboard. If that's not OK for you, use the app without signing in, or run your own backend (below).
- Once a phone has backed up to one account, it won't sync with a different account.
- Supabase pauses free projects after a week with no use. If backup stops working, ask the project owner to restore it.

### Run your own backend (optional)

1. Create a free project at [supabase.com](https://supabase.com).
2. In its **SQL Editor**, run everything in [`supabase/schema.sql`](supabase/schema.sql).
3. Under **Authentication → URL Configuration → Redirect URLs**, add `fitted://login-callback`.
4. To email people other than yourself, set up custom SMTP under **Authentication → Emails → SMTP Settings** (the built-in email only reaches your own Supabase team, 2 emails an hour).
5. In [`Fitted/Sync.swift`](Fitted/Sync.swift), replace the project URL and the publishable key with yours (Project Settings → API Keys). Never put the `service_role` or secret key in the app.

## How it's built

SwiftUI and SwiftData, no other frameworks apart from Supabase. Vision removes photo backgrounds on the phone, Core Image finds each item's color, and [Open-Meteo](https://open-meteo.com) provides the weather (no key needed). See [SPEC.md](SPEC.md) for what the app does and [PLAN.md](PLAN.md) for how it was built.

Run the tests in Xcode with **Product → Test** (⌘U).

## License

MIT. See [LICENSE](LICENSE).
