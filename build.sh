#!/bin/bash
# Black Screen.app 을 빌드해서 ~/Applications 에 설치하고, black 명령을 ~/.local/bin 에 복사한다.
set -e
cd "$(dirname "$0")"
# 실행 중인 앱은 새 바이너리로 바뀌지 않으므로 먼저 끝낸다 (끝나면 감마도 원래대로 돌아온다)
if pgrep -x BlackScreen >/dev/null; then
  pkill -x BlackScreen || true
  for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -x BlackScreen >/dev/null || break; sleep 0.3; done
  echo "실행 중이던 Black Screen 을 종료했습니다."
fi
APP="$HOME/Applications/Black Screen.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$HOME/.local/bin"
swiftc -O BlackScreen.swift -o "$APP/Contents/MacOS/BlackScreen"
ICONSET="$(mktemp -d)/AppIcon.iconset"
swift make-icon.swift "$ICONSET"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$(dirname "$ICONSET")"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Black Screen</string>
<key>CFBundleDisplayName</key><string>Black Screen</string>
<key>CFBundleIdentifier</key><string>com.hunkii.blackscreen</string>
<key>CFBundleExecutable</key><string>BlackScreen</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundleVersion</key><string>2</string>
<key>CFBundleShortVersionString</key><string>2.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
install -m 755 black "$HOME/.local/bin/black"
echo "installed: $APP"
case ":$PATH:" in
  *":$HOME/.local/bin:"*|*":$HOME/.local/bin/:"*) ;;
  *) echo "CLI: ~/.local/bin/black (PATH에 ~/.local/bin 이 있어야 합니다)" ;;
esac
