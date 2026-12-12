#!/bin/zsh
# 앱 만들기: ./build.sh      계산 테스트만: ./build.sh test
set -e
cd "$(dirname "$0")"
mkdir -p .build

# Command Line Tools에 남은 옛 module.modulemap이 충돌하는 문제를 피한다 (시스템 파일은 건드리지 않음).
: > .build/empty.modulemap
cat > .build/vfs.yaml <<YAML
{ "version": 0, "case-sensitive": "false", "roots": [ {
    "type": "file",
    "name": "/Library/Developer/CommandLineTools/usr/include/swift/module.modulemap",
    "external-contents": "$PWD/.build/empty.modulemap" } ] }
YAML
FLAGS=(-vfsoverlay .build/vfs.yaml -parse-as-library -swift-version 5)

swiftc $FLAGS -o .build/tests Sources/Reminder.swift Tests/ReminderTests.swift
.build/tests
[[ "$1" == "test" ]] && exit 0

# 애플 실리콘과 인텔 Mac 둘 다에서 돌도록 만들어 하나로 합친다.
for arch in arm64 x86_64; do
    swiftc -O $FLAGS -target $arch-apple-macos14.0 -o .build/ReminderMVP-$arch Sources/*.swift
done

APP=ReminderMVP.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
lipo -create -output "$APP/Contents/MacOS/ReminderMVP" .build/ReminderMVP-arm64 .build/ReminderMVP-x86_64
cp Resources/Info.plist "$APP/Contents/"
codesign --force --sign - "$APP"
echo "완성: $PWD/$APP"
