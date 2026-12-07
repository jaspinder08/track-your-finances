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

## 3. Theme Rules
- Default accent: `AccentColor.blue` (`#2E6BE6`).
- **Dark mode surfaces must stay neutral charcoal** (`#0D0F14` canvas, `#13161E`–`#282E3D` surfaces) with **no accent wash**.
- Semantic money colours: `FinanceColors.incomeOf(context)` and `FinanceColors.expenseOf(context)` for readable contrast in both light and dark modes.

## Settings Rows

Leading icons use `IconBadge.icon` at 40px to match Categories and Accounts, with the row's color as a 14% background tint and a 12px gap before the label.

`OptionRow` uses a 40px minimum content height (64px including vertical padding) and a 10px bottom gap. Switches use compact tap-target padding to avoid increasing the base row height. Settings lists should not add extra gaps between these rows. Text stays vertically centered and can wrap or expand for accessibility; do not impose a fixed height or truncate descriptions.

Drawer destination cards use 20px corners (`AppRadius.listCard`) and 10px gaps (`AppSpace.cardGap`), matching Accounts and Categories. Profile actions and drawer navigation use 40px tinted icon badges. Help and goal cards keep content-driven heights with 16px horizontal and 12px vertical padding.

## Notifications

Do not show snackbars. Keep form validation and existing inline status/progress indicators; transaction deletion no longer offers a snackbar Undo action.
