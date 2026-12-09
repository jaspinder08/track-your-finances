# Mobile UI & Design System Guide (`MOBILE_UI_GUIDE.md`)

Single Source of Truth for UI components, tokens, and theming in `tyf_mobile/`.

## 1. Always Import the Design Barrel
```dart
import 'package:tyf_mobile/core/design/design.dart';
```
*(Or relative `core/design/design.dart`.)*

## 2. Reusable Components (Use Before Creating New Ones)
| Component | File | Usage |
| :--- | :--- | :--- |
| **Background** | `app_background.dart` | `AppBackground` (neutral `#F5F6FA` light / `#0D0F14` dark canvas). |
| **Buttons** | `app_button.dart` | `AppButton` (`primary`, `tonal`, `outlined`, `text`, `loading`, `icon`). |
| **Cards** | `app_card.dart`, `hero_card.dart`, `option_row.dart` | `AppCard`, `HeroCard`, `OptionPanel`, `OptionRow`, `OptionSection`. |
| **Text Fields** | `app_text_field.dart` | `AppTextField` (`0.75px` border, `1.2px` focused, `cardFill()`). |
| **Dropdowns** | `app_dropdown.dart` | `AppDropdown<T>` (matches `AppTextField` hairline borders). |
| **Icons & Badges** | `app_icons.dart`, `category_icons.dart`, `icon_badge.dart` | `AppIcons` (Phosphor), `CategoryIcons`, `CategoryTile`, `IconBadge`. |
| **Layout & Motion** | `tokens.dart`, `surface.dart`, `motion.dart`, `section_header.dart` | `AppSpace`, `AppRadius`, `CardSurface`, `FadeSlideIn`, `AnimatedMoney`, `SectionHeader`. |
| **Sheets & States** | `app_sheet.dart`, `empty_state.dart`, `date_sheet.dart` | `showAppSheet` (`20px` top radius, drag handle, safe area), `EmptyState`, `showDateSheet`. |

## 3. Colours, Radii and Motion
- **No hex values in screens.** Use the theme, `FinanceColors`, or `AppPalette` (`core/design/palette.dart`) for decorative hues, warnings (`AppPalette.warningOf(context)`), calendar heat and shadows. Brand assets (the Google logo) are the only exception.
- **Accent:** the theme's `primary` is the user's accent adjusted to reach 4.5:1 on light and dark surfaces (`lightAccent` / `darkAccent`), with `onPrimary` picked for contrast. Use `scheme.primary` for accent text and icons, never `AccentColor.color` (that's only for the swatches in Appearance).
- **Radii:** only `AppRadius` values (4, 6, 8, 10, 12, 18, 20, pill).
- **Motion:** use `motionDuration(context, d)` for any animation and check `reduceMotion(context)` before entrance effects. Money amounts never count up from ₹0.
- **Text:** no font size below 11 outside the PDF report and the onboarding preview mock.
- **Touch targets:** at least 48dp; don't use `VisualDensity.compact` or `MaterialTapTargetSize.shrinkWrap` on controls.

## 4. Theme Rules
- Default accent: `AccentColor.blue` (`#2E6BE6`).
- **Dark mode surfaces must stay neutral charcoal** (`#0D0F14` canvas, `#13161E`–`#282E3D` surfaces) with **no accent wash**.
- Semantic money colours: `FinanceColors.incomeOf(context)` and `FinanceColors.expenseOf(context)` for readable contrast in both light and dark modes.

## Settings Rows

Leading icons use `IconBadge.icon` at 40px to match Categories and Accounts, with the row's color as a 14% background tint and a 12px gap before the label.

`OptionRow` uses a 40px minimum content height (64px including vertical padding) and a 10px bottom gap. Switches keep their full 48dp tap target, which fits inside the 64dp row. Settings lists should not add extra gaps between these rows. Text stays vertically centered and can wrap or expand for accessibility; do not impose a fixed height or truncate descriptions.

Drawer destination cards use 20px corners (`AppRadius.listCard`) and 10px gaps (`AppSpace.cardGap`), matching Accounts and Categories. Profile actions and drawer navigation use 40px tinted icon badges. Help and goal cards keep content-driven heights with 16px horizontal and 12px vertical padding.

## Notifications

Do not show snackbars. Keep form validation and existing inline status/progress indicators. Deleting a transaction (swipe or menu) asks for confirmation first (`confirmDeleteEntry`), since there is no Undo.

## Profile Menu Navigation

The main header uses a top-left Profile icon (`TopBar.onProfile`) to push `ProfileMenuScreen`, titled Profile & Settings. There is no navigation drawer or edge-swipe drawer gesture. The page retains profile access, Accounts, Categories, Savings goals, Settings, How to use TYF, Rate TYF, and Recommend TYF. Child pages return to this menu; Back returns to the original tab.

The header Profile button displays the first character of the trimmed local name (uppercase), or Y for You when unset, in a 42px circle with the Profile avatar’s 14% accent tint and bold accent text. It updates with profile name changes.

The header Scan SMS button shows an 8px red dot when pending bank/UPI transactions remain in the scan window (30 days, latest 600 inbox messages). Both income and expenses count; handled messages and matching local transactions do not. Viewing the scan page alone does not clear the dot.

Profile & Settings owns the editable `ProfileCard` and direct Backup & Restore, CSV export, and PDF report cards. There is no separate Profile screen. All menu actions use `OptionRow` cards in a single scrolling list. Name editing opens a sheet from the profile card.

Profile & Settings groups related actions into one AppCard per section (Your Data, Your Finances, Application). Use `OptionRow(grouped: true)` inside these cards to retain icon, text and tap behavior without nested card borders or gaps; separate rows with inset dividers.
