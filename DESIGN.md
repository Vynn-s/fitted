---
name: Fitted
description: Your own closet, laid out like a lookbook page on a standard iPhone.
colors:
  ink: "#000000"
  paper: "#FFFFFF"
  look-panel: "#F2F2F7"
  look-panel-dark: "#2C2C2E"
  disabled-fill: "#E5E5EA"
  secondary-text: "#3C3C4399"
  accent-red: "#FF3B30"
typography:
  look-number:
    fontFamily: "SF Pro (system), Dynamic Type .title"
    fontSize: "28pt"
    fontWeight: 700
  headline:
    fontFamily: "SF Pro (system), Dynamic Type .headline"
    fontSize: "17pt"
    fontWeight: 600
  body:
    fontFamily: "SF Pro (system), Dynamic Type .body"
    fontSize: "17pt"
    fontWeight: 400
  subheadline:
    fontFamily: "SF Pro (system), Dynamic Type .subheadline"
    fontSize: "15pt"
    fontWeight: 400
  footnote:
    fontFamily: "SF Pro (system), Dynamic Type .footnote"
    fontSize: "13pt"
    fontWeight: 400
  caption:
    fontFamily: "SF Pro (system), Dynamic Type .caption"
    fontSize: "12pt"
    fontWeight: 400
rounded:
  thumb: "12pt"
  button: "14pt"
  photo: "16pt"
spacing:
  thumb-inset: "8pt"
  grid-gap: "12pt"
  panel-vertical: "12pt"
  screen: "16pt"
components:
  button-ink:
    backgroundColor: "{colors.ink}"
    textColor: "{colors.paper}"
    typography: "{typography.headline}"
    rounded: "{rounded.button}"
    height: "50pt"
    width: "100%"
  button-ink-disabled:
    backgroundColor: "{colors.disabled-fill}"
    textColor: "{colors.secondary-text}"
    rounded: "{rounded.button}"
  item-thumb:
    backgroundColor: "{colors.look-panel}"
    rounded: "{rounded.thumb}"
    padding: "{spacing.thumb-inset}"
  look-panel:
    backgroundColor: "{colors.look-panel}"
    padding: "12pt 0"
    width: "100%"
---

# Design System: Fitted

## Overview

**Creative North Star: "The Pocket Lookbook"**

Fitted is a calm black-and-white lookbook living inside a standard iPhone app. The clothes are the only real color on screen: cut-outs sit on a light grey sheet, the main action is a solid ink button, and everything else (tabs, lists, sheets, pickers, toggles) is plain iOS. The identity comes from type weight, the grey look panel, one user-chosen accent, and gentle motion, never from custom chrome.

Density is iOS-normal. Motion is short and springy when pieces arrive and turns into a simple crossfade when Reduce Motion is on. Feedback is earned: haptics for small taps, Apple's own chime only for the three big completions.

**Key Characteristics:**
- Black, white and system greys; one accent tint, red by default, user-selectable.
- System font (SF) only, through Dynamic Type styles.
- Rounded continuous corners on thumbs, buttons and photos.
- Native navigation, lists, sheets and controls left standard.
- Sound only on major completions, haptics on small taps, both switchable.

## Colors

Monochrome ink and paper with system greys, plus one accent the user picks. All colors are iOS semantic colors, so light and dark mode come for free; hex values are the light-mode reference.

### Primary
- **Ink** (`Color.primary`, #000000 light / white dark): the Ink Button fill, the lock outline on locked pieces. Inverts in dark mode.
- **Accent Tint** (`.tint`, default `.red` #FF3B30): selection outlines, the chosen style tab and its underline, checkmarks, the closet arrival highlight. Choices: Blue, Indigo, Purple, Pink, Red, Orange, Green, Teal.

### Neutral
- **Paper** (`systemBackground`): Ink Button text, the "Saved" capsule background.
- **Look Panel Grey** (`systemGray6` light / `systemGray5` dark): the sheet behind outfits and every item thumbnail. Dark mode steps one grey lighter so it still separates from list rows.
- **Disabled Grey** (`systemGray5`): Ink Button fill when disabled.
- **Secondary Text** (`.secondary`, `.tertiary`): captions, empty-state hints, the "of 3" in look titles.

### Named Rules
**The Clothes Are the Color Rule.** Surfaces stay black, white and grey so the user's own pieces carry the color.

**The One Tint Rule.** There is exactly one accent, set once at the app root with `.tint`. It marks selection and state, never decoration.

## Typography

**Font:** SF Pro, the system font, through Dynamic Type text styles only. No serif or custom faces.

**Character:** Bold system title for the look number, everything else at standard iOS weights. Hierarchy comes from weight and the secondary/tertiary text colors, not from extra families.

### Hierarchy
- **Look Number** (`Font.lookNumber`: `.title`, bold): "Look 1 of 3" above each outfit; the "of 3" drops to tertiary.
- **Headline** (`.headline`): Ink Button labels.
- **Subheadline semibold** (`.subheadline.weight(.semibold)`): style tabs on Today, the "Saved to your outfits" capsule.
- **Body** (`.body`): list rows and forms, system default.
- **Footnote** (`.footnote`): notes under outfits and in the item editor.
- **Caption** (`.caption`, `.caption2`): closet grid captions (wishlist, cost per wear) and small badges.

### Named Rules
**The System Font Rule.** Only SF through text styles, so Dynamic Type scales every word.

## Layout

Standard iOS lists and scroll views. Outfits bleed edge to edge inside the list (`listRowInsets(EdgeInsets())`) on a full-width look panel with 12pt top and bottom padding; the flat-lay is a fixed 3:4 canvas, 320pt tall in lists. Item grids are adaptive columns with a 105pt minimum and 12pt gaps (inspiration photos: 110pt minimum, 4pt gaps). Thumbnails are square. Screen padding is the system default (16pt).

## Elevation & Depth

Flat. No custom shadows. Depth comes from tonal layering: the grey look panel and thumbnails sit on white list rows, and system materials (`.bar`, `.thinMaterial`) for floating bars and photo badges.

## Shapes

Continuous rounded rectangles: 12pt for item thumbnails and their selection outlines, 14pt for the Ink Button, 16pt for the photo preview while adding an item. Capsules for small floating labels. No hard corners on content.

## Components

### Ink Button (`InkButtonStyle`)
The one main action on a look ("Wearing This").
- **Shape:** gently rounded, 14pt continuous corners, full width, at least 50pt tall.
- **Color:** ink fill with paper text, which inverts in dark mode. Disabled: grey fill with secondary text.
- **Press:** scales to 0.98 and fades to 75% with a quick snappy spring (0.15s).
- **Secondary actions** beside it use the standard `.bordered` style, large size.

### Item Thumb (`ItemThumb`)
A square grey tile with the cut-out inset 8pt, 12pt corners. Selected or new: a 3pt accent outline. Locked on Today: a 2pt ink outline plus a lock symbol drawn on.

### Look Panel / Flat-Lay (`lookPanel()`, `FlatLayView`)
The signature: the outfit's cut-outs placed like a styled flat-lay on a 3:4 canvas over the full-width grey panel. Pieces spring in (bouncy, 0.4s, from 0.8 scale with a fade) and fade out when removed.

### Outfit Card (`OutfitCard`)
Flat-lay on the look panel, a footnote line, then the Ink Button and an optional bordered secondary button.

### Saved Capsule (BuildView)
A paper-colored capsule with a check symbol and semibold subheadline, which slides up from the bottom of the outfit and fades in.

### Native Controls
Tab bar, navigation stacks, lists, sheets, pickers, toggles, alerts and menus are the system versions, unstyled apart from the tint.

### Motion
- Today shuffle: new looks swap with a blur-replace; style tabs move with snappy.
- Build trays: the chosen piece scales to 1.06 with a bouncy spring (0.3s).
- Closet grid: smooth reflow on filter changes; a new or bought item gets an accent outline and 1.05 scale for 1.6s.
- Add item: a white scan line sweeps the photo during background removal (1.4s loop), then blur-replace into the editor.
- Every movement swaps to an opacity fade or a plain ease when Reduce Motion is on.

### Feedback
- **Haptics** (`.haptic`): selection for tab and shuffle taps, light or rigid impact for picks and locks, success when something is saved, warning before deletes. Off switch in Settings.
- **Sound** (`Sound.done()`): Apple's payment-success chime, only for Wearing This, saving a built outfit, and I Bought It. It follows the silent switch and has an off switch.

## Do's and Don'ts

### Do:
- **Do** use `Font.lookNumber`, `lookPanel()`, `InkButtonStyle` and `ItemThumb` for new outfit surfaces.
- **Do** use `.tint` for selection and state, and only there.
- **Do** keep native navigation, lists, sheets and controls standard.
- **Do** give every animation a Reduce Motion fallback (opacity or a plain ease).
- **Do** use `.haptic` for small taps and keep `Sound.done()` for major completions only.

### Don't:
- **Don't** add serif, custom or non-system fonts.
- **Don't** add custom sound files; use Apple's system sounds.
- **Don't** play a sound on ordinary taps.
- **Don't** introduce a second accent or hard-coded brand colors for chrome.
- **Don't** restyle system navigation, tab bars or form controls.
- **Don't** use square-cornered buttons or thumbnails.
