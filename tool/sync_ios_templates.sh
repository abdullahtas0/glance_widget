#!/usr/bin/env bash
# Copies the iOS widget extension templates into the glance_widget package,
# where `dart run glance_widget:setup` reads them from.
#
# The source of truth is packages/glance_widget_ios/example/ios/GlanceWidgets:
# that is the copy the example app builds and RunnerTests compiles. Run this
# after changing a template; test/setup/templates_in_sync_test.dart fails
# until the two match.
set -euo pipefail

cd "$(dirname "$0")/.."
src="packages/glance_widget_ios/example/ios/GlanceWidgets"
dst="packages/glance_widget/lib/templates/ios/GlanceWidgets"

rm -rf "$dst"
mkdir -p "$dst"
cp "$src"/*.swift "$src/Info.plist" "$src/GlanceWidgets.entitlements" "$dst/"
echo "Synced $(ls "$dst" | wc -l | tr -d ' ') files into $dst"
