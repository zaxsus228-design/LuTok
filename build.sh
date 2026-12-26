#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
sdk=$(xcrun --sdk iphoneos --show-sdk-path)
target=arm64-apple-ios26.0
xcodebuild -version
mkdir -p build packages Resources
cp Info.plist LuTokIcon*.png Resources/
curl --retry 3 -fLsS -o build/TikTok.ipa 'https://github.com/apptesters-org/AppTesters_Repo/releases/download/12-03-2026/TikTok_44.2.0_Premium_%40thisismanpreets_apptesters.org.ipa'
python3 check.py build/TikTok.ipa
python3 resources.py build/TikTok.ipa

git clone -q https://github.com/theos/logos.git build/logos
git -C build/logos checkout -q d48669aabce3c6e14ccf28a9895ff6ceebfb41fd
git clone -q https://github.com/Tyilo/insert_dylib.git build/insert
git -C build/insert checkout -q ce8b08ccc71bf3dd832b5b0c3296284dd2940f86
xcrun --sdk macosx clang build/insert/insert_dylib/main.c -o build/insert_dylib
xcrun --sdk iphoneos swiftc -sdk "$sdk" -target "$target" -swift-version 5 \
  -parse-as-library -module-name LuTok -emit-module -emit-module-path build/LuTok.swiftmodule \
  -emit-objc-header -emit-objc-header-path build/LuTok-Swift.h Panel.swift Schedule.swift
perl build/logos/bin/logos.pl -c generator=internal Tweak.xm > build/Tweak.m
xcrun --sdk iphoneos clang -target "$target" -isysroot "$sdk" -fobjc-arc -fmodules \
  -c build/Tweak.m -o build/Tweak.o
xcrun --sdk iphoneos swiftc -sdk "$sdk" -target "$target" -swift-version 5 \
  -parse-as-library -module-name LuTok -emit-library -O Panel.swift Schedule.swift build/Tweak.o \
  -framework UIKit -framework CoreTelephony -framework AVFoundation -framework UserNotifications \
  -Xlinker -install_name -Xlinker @rpath/LuTok.dylib -o build/LuTok.dylib
python3 package.py
python3 check.py packages/LuTok.ipa --output
shasum -a 256 packages/LuTok.ipa > packages/SHA256SUMS.txt
