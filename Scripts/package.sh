#!/bin/bash
set -e

# package.sh - Build unified BENDR.app + BENDRService.pluginkit (8 core FxPlug 4 plugins: 7 effects + 1 transition),
# install to ~/Applications/BENDR, register with PlugInKit, and install Motion Templates.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

echo "=================================================="
echo "📦 BENDR for Final Cut Pro - Unified Release Build"
echo "=================================================="
echo "Workspace: $ROOT_DIR"
echo ""

cd "$ROOT_DIR"

# 1. Generate Xcode Project
echo "--- 1. Generating Xcode Project (XcodeGen) ---"
xcodegen generate
echo ""

# 2. Build Unified BENDR.app + BENDRService.pluginkit (Release)
echo "--- 2. Building BENDR.app + BENDRService.pluginkit (8 Core Plugins, Precompiled Metallib) ---"
xcodebuild -project BENDREffects.xcodeproj \
           -scheme BENDRApp \
           -configuration Release \
           -derivedDataPath "$ROOT_DIR/build/DerivedData" \
           build
echo ""

PRODUCTS_DIR="$ROOT_DIR/build/DerivedData/Build/Products/Release"
APP_SRC="$PRODUCTS_DIR/BENDR.app"
INSTALL_DIR="$HOME/Applications/BENDR"
APP_DST="$INSTALL_DIR/BENDR.app"
PLUGINKIT_DST="$APP_DST/Contents/PlugIns/BENDRService.pluginkit"

if [ ! -d "$APP_SRC" ]; then
    echo "❌ Build output missing: $APP_SRC"
    exit 1
fi

# 3. Clean legacy per-plugin apps and install unified BENDR.app
echo "--- 3. Installing BENDR.app to $INSTALL_DIR ---"
mkdir -p "$INSTALL_DIR"
for old_app in "$INSTALL_DIR"/BENDR*App.app; do
    if [ -d "$old_app" ]; then
        echo "  -> Removing legacy wrapper: $(basename "$old_app")"
        for old_xpc in "$old_app"/Contents/PlugIns/*.xpc "$old_app"/Contents/PlugIns/*.pluginkit; do
            if [ -d "$old_xpc" ]; then
                pluginkit -r "$old_xpc" 2>/dev/null || true
            fi
        done
        rm -rf "$old_app"
    fi
done
rm -rf "$APP_DST"
cp -R "$APP_SRC" "$APP_DST"

# Verify precompiled default.metallib and embedded FxPlug/PluginManager frameworks
if [ ! -f "$PLUGINKIT_DST/Contents/Resources/default.metallib" ]; then
    echo "❌ Missing precompiled default.metallib in $PLUGINKIT_DST/Contents/Resources/"
    exit 1
fi
for fw in FxPlug.framework PluginManager.framework; do
    if [ ! -d "$PLUGINKIT_DST/Contents/Frameworks/$fw" ]; then
        echo "❌ Missing embedded framework $fw in $PLUGINKIT_DST/Contents/Frameworks/"
        exit 1
    fi
done

# 4. Register with LaunchServices & PlugInKit
echo "--- 4. Registering BENDRService.pluginkit with LaunchServices & PlugInKit ---"
/System/Library/Frameworks/CoreServices.framework/Versions/Current/Frameworks/LaunchServices.framework/Versions/Current/Support/lsregister -f -R -trusted "$APP_DST"
pluginkit -v -a "$PLUGINKIT_DST"
echo ""
echo "PlugInKit Verification:"
pluginkit -m -v -i com.bendr.fxplug.service
echo ""

# 5. Generate & Install Motion Templates (and prune legacy dropped templates)
echo "--- 5. Installing Final Cut Pro Motion Templates (8 Core Plugins) ---"
python3 "$SCRIPT_DIR/make_templates.py"
echo ""

echo "=================================================="
echo "🎉 BENDR UNIFIED PACKAGING COMPLETE!"
echo "   Installed: $APP_DST"
echo "   PlugInKit: $PLUGINKIT_DST (7 Effects + 1 Native A/B Transition)"
echo "=================================================="
