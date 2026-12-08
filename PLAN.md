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
