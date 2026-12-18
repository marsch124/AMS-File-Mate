#!/bin/bash
# Builds AMS File Mate from nothing and puts it in ~/Applications, then starts it.
set -e
cd "$(dirname "$0")/.."
xcodegen generate >/dev/null
rm -rf build
xcodebuild -scheme "AMS File Mate" -configuration Release -derivedDataPath build build 2>&1 | grep -E "error:|BUILD"
# One place for the version (project.yml MARKETING_VERSION); stop if the built app or What's new disagrees.
WANT=$(grep -m1 'MARKETING_VERSION: "' project.yml | sed 's/.*"\(.*\)".*/\1/')
GOT=$(plutil -extract CFBundleShortVersionString raw "build/Build/Products/Release/AMS File Mate.app/Contents/Info.plist")
NEWS=$(grep -m1 'Release(version:' App/Sources/Guide.swift | sed 's/.*version: "\([^"]*\)".*/\1/')
if [ "$WANT" != "$GOT" ] || [ "$WANT" != "$NEWS" ]; then echo "STOP: version mismatch — project.yml $WANT, built app $GOT, What's new $NEWS"; exit 1; fi
[ "$1" = "--build-only" ] && exit 0
osascript -e 'tell application id "com.schabbauer.AMSFileMate" to quit' 2>/dev/null || true
sleep 1
mkdir -p "$HOME/Applications"
ditto "build/Build/Products/Release/AMS File Mate.app" "$HOME/Applications/AMS File Mate.app"
# 0.5: only the installed copy offers the desktop widgets (not also the build copy, which would show them twice).
pluginkit -r "build/Build/Products/Release/AMS File Mate.app/Contents/PlugIns/AMSFileMateWidgets.appex" 2>/dev/null || true
# 0.7: the same for the Share sheet, and the installed one is made known and switched on for Safari's Share menu.
pluginkit -r "build/Build/Products/Release/AMS File Mate.app/Contents/PlugIns/AMSFileMateShare.appex" 2>/dev/null || true
pluginkit -a "$HOME/Applications/AMS File Mate.app/Contents/PlugIns/AMSFileMateShare.appex" 2>/dev/null || true
pluginkit -e use -i com.schabbauer.AMSFileMate.Share 2>/dev/null || true
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "build/Build/Products/Release/AMS File Mate.app" 2>/dev/null || true
open "$HOME/Applications/AMS File Mate.app"
echo "Installed AMS File Mate $WANT"
