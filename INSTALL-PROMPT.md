# Prompt: add the onboarding screens to tyf_mobile

Paste this into Claude Code opened in the `tyf_mobile` folder.

Copy these files in first:
- `onboarding_screen.dart` → `lib/features/onboarding/onboarding_screen.dart`
- `onboarding-light.png` and `onboarding-dark.png` → `docs/mockups/`

---

Wire in the new 3-page onboarding in `lib/features/onboarding/onboarding_screen.dart`. It must match `docs/mockups/onboarding-light.png` and `onboarding-dark.png`. The file was written without a compiler, so fix any errors it has, but keep the design.

1. **Show it once, on first launch,** before the existing welcome / sign-in flow (`lib/features/account/screens/account_gate.dart` and `welcome_screen.dart`).
   - Store a `shared_preferences` flag, `onboarding_seen`.
   - Set the flag when the user taps "Get started", "Skip" or "I already have an account".
   - Returning users and signed-in users never see it.
2. **Wire up the buttons:**
   - `onGetStarted` (also used by "Skip") continues to the existing welcome flow: guest start / name entry.
   - `onSignIn` opens the existing sign-in screen.
3. **Avoid duplicate copy.** `welcome_screen.dart` currently has the "TRACK  YOUR  FINANCES" caps label and a three-feature list, and the onboarding now covers those points. Remove both, and keep only the name entry and the guest/sign-in choice.
4. **Match the app's theme.**
   - Category colours and icons: if the app already has shared category colours and icons (`core/design/category_icons.dart` and `app_icons.dart`), use them in place of the private `_Cat` enum.
   - Colours: if a shared surface/colour helper exists, swap it in for `_OnbColors`.
5. **Test it.** Build with `flutter build bundle` and check that:
   - it looks right in light and dark;
   - swiping and Next both work;
   - the illustrations animate in on each page;
   - with "Remove animations" on, everything appears instantly.

Back up each changed file to `.impeccable/backup-onboarding/`, don't commit, and then list the files you changed.
