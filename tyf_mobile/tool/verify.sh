#!/bin/sh
# Runs the analyzer and the full test suite, saving the results to
# build/verify/ so they can be read without a terminal.
cd "$(dirname "$0")/.." || exit 1
mkdir -p build/verify
echo "running" > build/verify/status.txt
flutter pub get > build/verify/pub.txt 2>&1
dart format lib test > build/verify/format.txt 2>&1
flutter analyze > build/verify/analyze.txt 2>&1
echo "analyze exit: $?" > build/verify/status.txt
flutter test --reporter expanded > build/verify/test.txt 2>&1
echo "test exit: $?" >> build/verify/status.txt
date >> build/verify/status.txt
echo "Done. Results are in build/verify/."
