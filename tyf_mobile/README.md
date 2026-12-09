# tyf_mobile (Track Your Finances Mobile App)

The cross-platform mobile client for **Track Your Finances (TYF)**, built with **Flutter** and **Material 3**.

---

## 📱 Features

- **Cross-Platform**: Runs seamlessly on iOS and Android.
- **Modern UI**: Clean, intuitive interface with Material 3 styling.
- **Offline first**: SQLite on the phone, with optional Firebase sync and encrypted backups.

---

## 📁 Folder Structure

```text
tyf_mobile/
├── android/                  # Native Android configuration
├── ios/                      # Native iOS configuration
├── lib/                      # Flutter source code
│   └── main.dart             # Application entrypoint
├── test/                     # Widget and unit tests
│   └── widget_test.dart
├── pubspec.yaml              # Flutter dependencies and assets
└── analysis_options.yaml     # Dart analysis and linting rules
```

---

## 🚀 Getting Started

### 1. Prerequisites
- [Flutter SDK](https://docs.flutter.dev/get-started/install) (version `3.x` with Dart `3.8+`)
- **iOS**: macOS with Xcode & CocoaPods installed (`sudo gem install cocoapods`)
- **Android**: Android Studio with Android SDK & emulator configured

Check your Flutter environment health:
```bash
flutter doctor
```

---

### 2. Install Dependencies
```bash
cd tyf_mobile
flutter pub get
```

---

### 3. Run the App

#### List available simulators/devices:
```bash
flutter devices
```

#### Run on a connected device / simulator:
```bash
flutter run
```

#### Run on a specific target:
```bash
# iOS Simulator
flutter run -d iPhone

# Android Emulator
flutter run -d emulator-5554

# Chrome (Web)
flutter run -d chrome
```

---

## 🧪 Running Tests

Run Flutter unit and widget tests:
```bash
flutter test
```

---

## 🔗 Data and cloud

TYF keeps all data on the phone in SQLite. Signing in with Google is optional and turns on cloud sync to Firebase (Firestore, see `docs/sync.md`) and encrypted Google Drive backups (see `docs/local-backups.md`). Firebase is configured for Android only (`com.jassi.tyf_mobile`).

## 📦 Release builds

Create an upload keystore and put its details in `android/key.properties` (ignored by git):

```properties
storeFile=/absolute/path/to/upload-keystore.jks
storePassword=...
keyAlias=upload
keyPassword=...
```

Then `flutter build appbundle`. Without `key.properties`, release builds fall back to the debug key and can't be uploaded to Play.
