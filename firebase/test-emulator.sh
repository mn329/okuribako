#!/bin/sh
# エミュレータを起動し、アプリの送受信をまとめて確かめる
set -e
cd "$(dirname "$0")"
export TEST_RUNNER_OKURIBAKO_EMULATOR=1
exec firebase emulators:exec --only auth,firestore --project demo-okuribako \
  "cd .. && xcodebuild test -project Okuribako.xcodeproj -scheme Okuribako -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath build -parallel-testing-enabled NO"
