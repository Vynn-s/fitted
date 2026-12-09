# Product

<!-- impeccable:product-schema 1 -->

## Platform

ios

## Users
The owner first: one person who opens Fitted most mornings to decide what to wear from clothes they already own. A few friends may install it from GitHub with a free Apple account. Design for one person's real, growing closet (tens to a few hundred items), not a mass-market audience.

## Product Purpose
Choosing an outfit every morning wastes time. Fitted turns photos of your own clothes into ready outfits: pick a style, get 3 wearable outfits that suit the weather and skip what you wore recently, then log what you wore. Success is picking an outfit in under 30 seconds and enjoying the closet enough to keep it up to date.

## Positioning
Your own clothes, cut out on the phone. Backgrounds are removed on-device (Vision), outfit suggestions come from rules plus Apple's on-device model, and the closet lives on the phone first, with optional private backup. No ads, no tracking, no social feed, no shopping funnel.

## Operating Context
- Morning ritual: Today tab, style chips, shuffle, lock pieces, "Wearing This".
- Adding clothes: photograph an item on a plain surface, the background is removed, then category, color, styles, warmth and optional details.
- Building outfits by hand on a flat-lay, saving them, and keeping a wear history.
- Wishlist from store links or screenshots, with a budget and "goes with N items you own".
- Inspiration photos imported from Photos and tagged by style.
- Used one-handed on an iPhone, in light and dark mode, indoors at home.

## Capabilities and Constraints
- Native SwiftUI + SwiftData, iOS 26 minimum, iPhone only. The only third-party code is supabase-swift.
- Tabs: Today, Closet (with Wishlist), Build, Saved, Inspo; Settings sheet from Today.
- Clothing categories: Top, Bottom, One-piece, Outerwear, Shoes, Accessory. Styles: Casual, Smart Casual, Formal, Athleisure, Loungewear, Streetwear, plus custom.
- Outfit flat-lay: cut-out photos on a fixed 3:4 canvas.
- Free Apple signing: the app is reinstalled from Xcode every 7 days.
- Optional Supabase backup with row-level security; one user accent color chosen in Settings.

## Brand Commitments
- Feel: playful and fashion-forward, while staying simple to use.
- Sound: subtle, on by default, silent in silent mode, with an off switch. Haptics on by default, with an off switch.
- Native iOS navigation and controls stay; the identity lives in type, color, density, motion and one signature move.

## Evidence on Hand
Real content is the user's own clothing cut-outs and photos. There are no testimonials, metrics, press or logos; do not invent any.

## Product Principles
1. Your own clothes are the hero: every screen shows real pieces, never stock imagery.
2. Fast mornings first: delight never slows the pick.
3. Local and private by default.
4. Feedback confirms real actions; nothing celebrates an ordinary tap.

## Accessibility & Inclusion
Dynamic Type through system text styles, VoiceOver labels on photos and controls (already in the code), Reduce Motion respected with crossfades, sounds and haptics optional.
