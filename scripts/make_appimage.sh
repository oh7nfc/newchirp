#!/usr/bin/env bash
# Build only the NewChirp AppImage on Ubuntu 20.04.
# For a full release (tests, DEB, RPM, AppImage, Pacman) use
# scripts/build_linux_release.sh instead.
#
# Usage: bash scripts/make_appimage.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$PROJECT_DIR"

case "$(uname -m)" in
  x86_64)
    APPIMAGE_ARCH="x86_64"
    ARCH_LABEL="x64"
    ;;
  aarch64)
    APPIMAGE_ARCH="aarch64"
    ARCH_LABEL="arm64"
    ;;
  *)
    echo "Unsupported host architecture: $(uname -m)" >&2
    exit 2
    ;;
esac

# Report every missing tool at once, before the slow steps.
missing=()
for tool in flutter clang g++ cmake ninja pkg-config curl file readelf python3; do
  command -v "$tool" >/dev/null 2>&1 || missing+=("$tool")
done
if command -v pkg-config >/dev/null 2>&1 && ! pkg-config --exists gtk+-3.0; then
  missing+=("libgtk-3-dev")
fi
if [[ ${#missing[@]} -gt 0 ]]; then
  echo "Missing: ${missing[*]}" >&2
  echo "On Ubuntu, install the build tools with:" >&2
  echo "  sudo apt install clang g++ cmake ninja-build pkg-config libgtk-3-dev curl file binutils python3" >&2
  echo "Flutter is installed separately: https://docs.flutter.dev/get-started/install/linux" >&2
  exit 1
fi

# Fails unless this is the Ubuntu 20.04 release baseline.
python3 "$SCRIPT_DIR/check_linux_release_abi.py" "$PROJECT_DIR/pubspec.yaml" \
  >/dev/null

VERSION="$(sed -n 's/^version:[[:space:]]*\([^+[:space:]]*\).*/\1/p' \
  "$PROJECT_DIR/pubspec.yaml" | head -1)"
if [[ -z "$VERSION" ]]; then
  echo "Could not read version from pubspec.yaml." >&2
  exit 1
fi

APPIMAGETOOL="${APPIMAGETOOL:-/tmp/newchirp-release-tools/appimagetool-${APPIMAGE_ARCH}.AppImage}"
if [[ ! -x "$APPIMAGETOOL" ]]; then
  mkdir -p "$(dirname "$APPIMAGETOOL")"
  # Download to a side file so an interrupted run leaves no partial tool.
  curl -fL --retry 3 \
    "https://github.com/AppImage/AppImageKit/releases/download/continuous/appimagetool-${APPIMAGE_ARCH}.AppImage" \
    -o "$APPIMAGETOOL.part"
  chmod 0755 "$APPIMAGETOOL.part"
  mv "$APPIMAGETOOL.part" "$APPIMAGETOOL"
fi

flutter config --enable-linux-desktop
flutter pub get
CHIRP_ROOT="$(bash "$SCRIPT_DIR/update_chirp.sh")"
flutter build linux --release

BUNDLE="$PROJECT_DIR/build/linux/$ARCH_LABEL/release/bundle"
bash "$SCRIPT_DIR/bundle_linux_runtime.sh" \
  --bundle-dir "$BUNDLE" \
  --chirp-source "$CHIRP_ROOT"

# NewChirp drivers must take precedence over CHIRP's in the built app.
"$BUNDLE/python/bin/python3" -I -B "$SCRIPT_DIR/check_bundle_drivers.py" \
  --resources "$BUNDLE" \
  --bridge "$BUNDLE/data/flutter_assets/scripts/chirp_bridge.py" \
  --vendor "$BUNDLE/data/flutter_assets/assets/python/pyserial-3.5-py2.py3-none-any.whl" \
  --expect-drivers "$PROJECT_DIR/drivers"

OUTPUT="$PROJECT_DIR/build/NewChirp-linux-$ARCH_LABEL-${VERSION}.AppImage"
APPIMAGE_EXTRACT_AND_RUN=1 \
  bash "$SCRIPT_DIR/build_linux_appimage.sh" \
    --bundle-dir "$BUNDLE" \
    --appimagetool "$APPIMAGETOOL" \
    --output "$OUTPUT"

sha256sum "$OUTPUT"
