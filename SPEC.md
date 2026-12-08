# Fitted — Spec

**Problem:** choosing an outfit every morning wastes time.
**Goal:** open the app, pick a style, get 3 wearable outfits from clothes I already own.

## Platform & sharing
- Native iPhone app, **SwiftUI**. Target: iPhone 17 / iOS 27 (dev device).
- Open source on GitHub. Run on device with a free Apple account (re-sign every 7 days).
- App Store ($99/yr) only after a month of daily use.

## Data & backend
- **Local-first:** SwiftData on the phone is the source of truth; app works offline.
- **Supabase** (free tier) as background backup/sync. Newest change wins.
- Auth: Supabase email magic link / OTP. No Sign in with Apple yet (needs paid account).
- Friends use the same Supabase project; **row-level security** isolates each user's rows and files.
- Note: free Supabase projects pause after 7 days of inactivity.

## Clothing item
- Capture: take photo → Apple **Vision** removes background on-device → pick category → dominant color auto-detected (editable) → tick styles + warmth.
- Categories: Top, Bottom, One-piece, Outerwear, Shoes, Accessory.
- Styles (multi-select): Casual, Smart Casual, Formal, Athleisure, Loungewear, Streetwear, + custom.
- Warmth: light / mid / heavy.
- Optional: name, brand, price paid, notes.

## Outfit
- Required: Top + Bottom + Shoes, **or** One-piece + Shoes.
- Optional: Outerwear, one Accessory.
- Preview: **flat-lay** of cut-out item photos (no 3D).
- Optional **AI picture** of a saved outfit worn, via Apple Image Playground (free with a usage limit, runs on Apple's cloud, clothes may differ). This is an exception to the on-device-only AI rule.

## Suggestion modes
1. **Manual** — pick an item per slot.
2. **Rule-based** (v1) — inputs:
   - chosen style
   - weather from **Open-Meteo** (free, no key) → outerwear / warmth
   - wear history: items worn are skipped for **3 days** (configurable)
   - color rules: neutrals match anything, max one bold color
   - Returns 3 outfits; lock items and reshuffle the rest; "Wearing this" logs history.
3. **AI** (v2) — Apple **Foundation Models** on-device. No cloud fallback for now.

## Location
- Coarse location once per day (asked once). Fallback: manual city in Settings.

## v1 screens (tab bar)
- **Today** — style picker → 3 flat-lay suggestions → lock / reshuffle → Wearing this
- **Closet** — grid, filter by category / style / color, + to add
- **Build** — manual builder, save outfit
- **Saved** — saved outfits + wear history
- Settings (gear): account, location/city, no-repeat days
- Standard iOS look, light/dark, one accent color.

## Roadmap
- **v1:** closet + capture, flat-lay, manual, rule-based, wear history, Supabase sync.
- **v2:** AI suggestions; inspiration folder (import from Photos, tag by style); wishlist via pasted store link (image + price) with budget filter and "goes with N items you own"; cost per wear.
- **Later:** share extension (Pinterest → Fitted), social/sharing outfits, Sign in with Apple, App Store.

## Cut
- Scraping Uniqlo/Zara/H&M (ToS, bot protection, brittle).
- Pinterest API (gated, own boards only).
- 3D mannequin (garment reconstruction + cloth sim is out of scope).

## Before building
- Install **Xcode** (Mac App Store, free). Not currently installed.
- Create a free **Supabase** account.
- Verify current Supabase free-tier limits and Xcode's iOS 27 SDK support.
