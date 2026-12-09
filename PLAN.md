# Fitted — v1 Build Plan

See [SPEC.md](SPEC.md) for the what. This is the how and the order.

## Verified facts (2026-12-08)
- Mac: Apple silicon, macOS 26.6.2 → meets Xcode 27's minimum (macOS Tahoe 26.6+). Xcode 27 ships the iOS 27 SDK.
- **Disk: only ~9.9 GB free.** Xcode needs ~15 GB to download and much more installed. Free up **~40 GB** first.
- Supabase free: 2 active projects, 500 MB database, 1 GB file storage, 5 GB egress, 50k MAU, pauses after 1 week inactive. Plenty for one person + a few friends.

## Tech choices
| Need | Choice | Why |
|---|---|---|
| UI | SwiftUI, `TabView` | native, no deps |
| Local data | SwiftData | built in |
| Background removal | Vision `VNGenerateForegroundInstanceMaskRequest` | free, on-device |
| Dominant color | Core Image `CIKMeans` on the masked image | built in |
| Weather | Open-Meteo via `URLSession` | free, no key |
| Location | CoreLocation, reduced accuracy | built in |
| Backend | `supabase-swift` (Swift Package Manager) | the **only** third-party dependency |
| Tests | Swift Testing | built in |

- Deployment target: **iOS 26** (friends on slightly older iOS can still run it; v2 AI needs 26 anyway).
- Images: cut-out PNG, longest side 1000 px, stored as files on disk; SwiftData stores the filename.

## Data model (sync-ready from day one)
Every record: `id: UUID`, `updatedAt: Date`, `deletedAt: Date?` (soft delete so deletions sync), `isDirty: Bool` (local only).

- **Item** — imageFile, category, colorHex, colorFamily (neutral / bold), styles [String], warmth, name?, brand?, pricePaid?, notes?
- **Outfit** — itemIDs, style?, savedAt
- **WearLog** — itemIDs, wornOn (date)
- **CustomStyle** — name

Adding these fields now means M4 adds sync without migrating data.

## Milestones
Each one ends with something usable on the phone.

### M0 — Setup (you + me, ~1 evening)
1. Free ~40 GB of disk, install Xcode 27 from the Mac App Store, open it once to install components.
2. Xcode → Settings → Accounts → add your Apple ID (free signing).
3. I create the `Fitted` Xcode project in this folder, `git init`, and a `.gitignore`.
4. You enable Developer Mode on the iPhone, then build and run "Hello Fitted" on it.
**Done when:** the empty app launches on your iPhone.

### M1 — Closet
- SwiftData models above.
- Add item: camera or Photos picker → Vision cut-out → category → auto color (editable) → styles (6 defaults + custom) → warmth → optional fields.
- Closet grid; filter by category, style and color; edit and delete.
**Done when:** you've added 10 real items in under a minute each, and they survive relaunching the app.

### M2 — Flat-lay, Build, Saved
- `FlatLayView`: arranges cut-outs (outerwear and top up top, bottom in the middle, shoes at the bottom, accessory on the side).
- Build tab: pick an item per slot; validate completeness (Top+Bottom+Shoes or One-piece+Shoes); save.
- Saved tab: saved outfits and wear history; "Wearing this" from a saved outfit.
**Done when:** you can manually build, save and log an outfit.

### M2.5 — Styled flat-lay and AI picture
- Flat-lay on a fixed 3:4 canvas with per-category boxes.
- "AI Picture" on saved outfits via Image Playground (Apple's cloud). Remove it if results aren't good enough.

### M3 — Today (rule-based)
- `SuggestionEngine`: a **pure function** `(items, style, weather, wearLog, locked) -> [Outfit]` returning 3 outfits.
  - filter by style; drop items worn within N days (default 3)
  - weather: below ~15 °C add outerwear; warmth by temperature bands
  - color: neutrals match anything; at most one bold color
  - randomized, deduped; honors locked items
- Unit tests for the engine (complete outfits only, no-repeat respected, at most one bold color, locks kept, graceful fallback when the closet is too small).
- Weather service (Open-Meteo), location once per day, manual city fallback in Settings.
- Today tab: style chips → 3 flat-lays → lock / reshuffle → Wearing this.
**Done when:** tomorrow morning you pick an outfit from Today in under 30 seconds.

### M4 — Supabase backup and sync
- You: create the Supabase project, then paste its URL and anon key into the config file.
- Me: SQL migration for `items`, `outfits`, `wear_logs`, `custom_styles` with `user_id` + RLS `auth.uid() = user_id`; storage bucket `item-images` with per-user folder policies.
- Email OTP sign-in screen (optional: the app works fully signed out).
- Sync engine: push dirty records + images; pull rows where `updated_at > lastSync`; newest `updatedAt` wins; run on launch, on foreground and after edits.
- Tests: newer-wins conflict rule; deleted items stay deleted.
**Done when:** delete the app, reinstall, sign in, and the closet comes back.

### M5 — Polish and publish
- Settings: account, city, no-repeat days, accent color.
- Empty states (e.g. "Add 3 tops, 3 bottoms, 2 shoes to get suggestions"), light/dark check.
- README: what it is, screenshots, how to build (Xcode, free signing, 7-day re-install), Supabase notes.
- Public GitHub repo.
**Done when:** a friend can clone the repo and run it on their phone from the README alone.

## Risks
- **Disk space** blocks M0.
- Free signing: app expires every 7 days and needs a reinstall from Xcode.
- Vision cut-outs can struggle with clothes on a busy background → advise shooting on a plain surface; allow retake.
- Supabase project pauses after 7 days idle → first sync after a pause may fail until it's restored from the dashboard.
- Shipping the anon key in a public repo is normal for Supabase **only** because RLS is on. RLS must be enabled before the repo goes public.

---

# v2 Plan (drafted 2026-12-09)

Order: **cost per wear → wishlist → AI suggestions → inspiration.** Each milestone gets its own branch and pull request.

| # | Feature | Changes Supabase? | Why this spot |
|---|---|---|---|
| M6 | Cost per wear | No | Uses `pricePaid` and `WearLog`, which we already save and sync. Smallest. |
| M7 | Wishlist and budget | Yes: 2 new columns on `items` | A wishlist piece is just an `Item` with a flag, so it reuses the camera cut-out, editor, grid, photo upload and sync. |
| M8 | AI suggestions | No | Makes the morning pick better (the app's main job). The rules stay as the safety net. |
| M9 | Inspiration folder | Yes: new table | Least tied to "what do I wear today", and full photos are the biggest drain on the 1 GB free storage. |

### M6 — Cost per wear
- Times worn = saved wear logs that include the item (deleted logs don't count).
- Item screen shows times worn, and cost per wear when it has a price ("Not worn yet" at 0 wears).
- Closet: sort by cost per wear (to spot what's not earning its keep).
- Money shown in the phone's own currency.
- Small test: the math, 0 wears, no price, deleted logs ignored.
- Limit: wears before you started using Fitted aren't counted.
**Done when:** an item with a price shows the right cost per wear on your iPhone, and it drops after you tap "Wearing this" on an outfit with that item.

### M7 — Wishlist and budget
- Supabase migration `supabase/m7_wishlist.sql`: `items` gets `wishlist boolean not null default false` and `link text`. Every existing row becomes `wishlist = false`, so your current clothes stay in the closet. **Run it before installing the M7 build**, otherwise syncing fails until you do.
- Paste a store link → Apple's LinkPresentation (the same thing Messages uses for link previews) fetches the title and picture: one request for the page you pasted, no crawling. You type the price; stores don't hand it out without scraping. If the store blocks the preview, take a screenshot and use the normal photo cut-out instead.
- Same editor as closet items (category, color, styles, warmth), and the price goes in the existing price field.
- Wishlist list (in the Closet tab, Closet / Wishlist switch): a budget, saved on the phone, hides anything over budget.
- "Goes with N items you own": counts closet items in the other slots that share a style and pass the color rule (at most one bold color). Same rules as Today.
- "Bought it" turns it into a closet item; the price becomes the price paid.
- Today, Build, Saved and cost per wear skip wishlist items.
**Done when:** you paste a real store link, see the picture, set a budget that hides it, then "Bought it" moves it into your closet, and after deleting and reinstalling the app both lists come back from the backup.

### M8 — AI suggestions (on-device)
- Apple Foundation Models, on the phone, no cloud. Needs Apple Intelligence turned on (your iPhone 17 has it).
- The rules engine still builds the outfits (always complete, weather-aware, no repeats). The AI picks the best 3 from about 20 of them and writes one short line for each ("Navy coat keeps the bold sneakers in check").
- That way the AI can't invent an item or hand back half an outfit.
- No Apple Intelligence (friends' older phones, or the model is still downloading): Today quietly uses the rules, like now.
- Setting to switch AI picks on or off.
**Done when:** Today shows 3 AI-picked outfits with a reason each on your iPhone, and with AI turned off in Settings you get the rule-based ones.

### M9 — Inspiration folder
- New **Inspo** tab: import outfit photos from Photos (up to 20 at once), tag them with styles, browse them by style or "Untagged".
- Photos are shrunk to about 1200 px JPEG to save space.
- Supabase migration `supabase/m9_inspiration.sql`: new `inspirations` table with the same row security and newest-wins rule as the others; photos go in your existing private folder.
- Optional extra (decide later): "Closest from my closet" uses the photo's main colors to suggest a matching outfit.
**Done when:** you import 5 photos, tag them, filter by a style, and they come back after a reinstall.

### Not in v2
- A "times worn before Fitted" field (would need a migration; say if you want it in M6).
- Reading prices from store pages, share extension, sending photos to the AI.

## v3: look and feel (M10–M12)
Look chosen in December 2026: **Lookbook on the standard iOS base**. Black and white, a bold "Look 1 of 3" title in the standard iPhone font, rounded black buttons, Apple's own chime on the big buttons only, outfits laid out on a light grey panel, and one accent colour (red by default) for what's selected. Tabs, lists and buttons stay standard iPhone. More design changes can come later.

### M10 — Look, sounds and haptics
- Today in the lookbook style, with animated shuffles and a black "Wearing This" bar.
- Three short sounds made for Fitted (tick, lock, done); silent when the phone is on silent.
- Haptics on shuffle, style change, lock and Wearing This.
- Settings: Sounds and Haptics switches, both on by default.
**Done when:** on your iPhone, shuffle ticks and taps, locking clicks, "Wearing This" chimes, and both Settings switches turn them off.

### M11 — Adding clothes feels good
Background removal shows its progress and ends with the cut-out lifting off the photo; saving drops the item into the Closet.

### M12 — Building outfits feels good
Pieces in trays under the flat-lay spring into place; a complete outfit chimes; Saved, Closet and Inspo get the same look. DESIGN.md records the finished system.

---

# v4 Plan (drafted 2026-12-09)
Three additions. A test build on 2026-12-09 confirmed the free Apple account can use an App Group (`group.com.vynn.fitted`), which the widget and share extension need to talk to the app.

### M13 — Home Screen widget
- Small and medium widgets showing Look 1 from Today, the style and the temperature, with a check once it's worn.
- The app saves a picture of Look 1 into the shared App Group folder whenever Today changes; the widget only reads that picture. No closet data leaves the app.
- After midnight the widget asks you to open Fitted until Today picks the new day's outfit.
**Done when:** the widget on your Home Screen shows the same look as Today, and updates after you shuffle.

### M14 — Save from other apps
- A "Fitted" option in the Share sheet for photos and links (Safari, Photos, Instagram, screenshots).
- It asks: Closet, Wishlist or Inspo. The item waits in the shared folder; the next time Fitted opens, it continues in the usual add screen (cut-out, details).
**Done when:** sharing a store link from Safari opens Fitted's wishlist add screen with the picture.

### M15 — Closet stats
- A Stats screen (from the Closet tab): most and least worn, not worn in 3+ months, spend by category, cost per wear.
- Charts with Swift Charts; designed with the impeccable skill in the app's existing look (DESIGN.md).
**Done when:** the Stats screen shows your real numbers and helps you spot clothes you never wear.

# v5 Plan (drafted 2026-12-09)

### M16 — Polish pass
- Tapping the Home Screen widget opens the Today tab.
- A design and accessibility check of every screen with the impeccable skill (large text, VoiceOver labels, dark mode, Reduce Motion, tap sizes), fixing what it finds.
**Done when:** every screen reads well at the largest text size and in dark mode, and VoiceOver names every button.

### M17 — Plan the week
- From Today, plan outfits for the next 7 days (pick a look per day, using the usual suggestions for that day's weather).
- On a planned day, Today and the widget show the planned outfit instead of a fresh suggestion.
- Plans sync with your backup like saved outfits.
**Done when:** you plan Tuesday's outfit on Sunday, and on Tuesday the Today tab and widget show it.
