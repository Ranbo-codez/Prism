#!/bin/bash
# Builds Prism.app — a menu-bar display panel for Apple silicon Macs, macOS 14+.
#
#   ./build.sh            build into build/Prism.app
#   ./build.sh --install  build, copy to ~/Applications and launch
#   ./build.sh --dmg      build and package build/Prism.dmg
#   ./build.sh --release  build, package and sign build/Prism.dmg (+ Prism.dmg.sig) for a GitHub release;
#                         needs the release key in the keychain, so only the maintainer can run it
#
# Needs only Apple's Command Line Tools (xcode-select --install). No Xcode project, no dependencies.
set -e
cd "$(dirname "$0")"
VERSION=1.3.1
BUNDLE_ID=com.ranbirdhall.prism
APP=build/Prism.app
rm -rf build && mkdir -p $APP/Contents/MacOS $APP/Contents/Resources build/obj

swiftc -swift-version 5 -O -wmo -target arm64-apple-macos14 Sources/*.swift -o $APP/Contents/MacOS/Prism \
  -framework AppKit -framework SwiftUI -framework IOKit -framework ColorSync -framework ServiceManagement \
  -framework ApplicationServices

# The icon is drawn in code (DevTools.drawIcon), so there are no binary assets in the repo.
$APP/Contents/MacOS/Prism --icon build/obj/Prism.iconset
iconutil -c icns build/obj/Prism.iconset -o $APP/Contents/Resources/AppIcon.icns

cat > $APP/Contents/Info.plist <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
<key>CFBundleName</key><string>Prism</string>
<key>CFBundleDisplayName</key><string>Prism</string>
<key>CFBundleExecutable</key><string>Prism</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$VERSION</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
<key>NSAppleEventsUsageDescription</key><string>Prism uses System Events only as a fallback to switch Dark Mode.</string>
<key>NSHumanReadableCopyright</key><string>© Ranbir Dhall. PolyForm Noncommercial 1.0.0.</string>
</dict></plist>
EOF

# Ad-hoc signature with a fixed designated requirement (the bundle ID) instead of the per-build hash,
# so the Accessibility permission survives rebuilds.
codesign --force --sign - -r="designated => identifier \"$BUNDLE_ID\"" $APP
echo "Built $APP ($VERSION)"

case "$1" in
  --install)
    pkill -x Prism 2>/dev/null || true
    for i in $(seq 50); do pgrep -x Prism >/dev/null || break; sleep 0.1; done   # wait until it has fully quit
    mkdir -p ~/Applications && rm -rf ~/Applications/Prism.app && cp -R $APP ~/Applications/
    sleep 0.3 && open ~/Applications/Prism.app
    echo "Installed to ~/Applications/Prism.app" ;;
  --dmg|--release)
    STAGE=build/dmg && rm -rf $STAGE build/Prism.dmg build/Prism.dmg.sig
    mkdir -p $STAGE && cp -R $APP $STAGE/ && ln -s /Applications $STAGE/Applications
    hdiutil create -quiet -volname Prism -srcfolder $STAGE -fs HFS+ -format UDZO -ov build/Prism.dmg
    echo "Packaged build/Prism.dmg"
    if [ "$1" = --release ]; then
      # The private key goes from the keychain to Prism over a pipe: never into a file or onto a command line.
      security find-generic-password -s "Prism release signing key" -a Prism -w \
        | $APP/Contents/MacOS/Prism --sign-update build/Prism.dmg
    fi ;;
esac
