#!/usr/bin/env bash
# Build without building ANGLE: the libraries of an upstream release instead,
# which takes minutes, no Xcode and a few GB, where ANGLE takes hours and 30 GB.
#
#   scripts/quick-build.sh
#
# Then as scripts/build.sh: QEMU in prefix/bin, firmware in prefix/share/qemu.

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

# The release whose ANGLE is used, and its checksum.
ANGLE_RELEASE=v11.1.3-1
ANGLE_RELEASE_SHA256=1ee147f680bacb01a3e251138fc5885b18a688d413d774a12b444bf16d9e429f
ANGLE_RELEASE_URL=https://github.com/Samu-K/macos-qemu-ql/releases/download/$ANGLE_RELEASE/macos-qemu-gl-${ANGLE_RELEASE#v}-macos-arm64.tar.xz

archive="$BUILD/angle-release.tar.xz"
mkdir -p "$BUILD/angle-release" "$PREFIX/lib" "$PREFIX/include"
if ! echo "$ANGLE_RELEASE_SHA256  $archive" | shasum -a 256 -c - >/dev/null 2>&1; then
    log "angle: downloading the libraries of release $ANGLE_RELEASE"
    curl -fL --progress-bar -o "$archive" "$ANGLE_RELEASE_URL"
    echo "$ANGLE_RELEASE_SHA256  $archive" | shasum -a 256 -c - >/dev/null ||
        die "angle: $archive is not the release's; delete it and try again"
fi
tar xf "$archive" -C "$BUILD/angle-release" --strip-components 1
cp "$BUILD"/angle-release/lib/lib{EGL,GLESv2}.dylib "$PREFIX/lib/"

# Its headers, which libepoxy and virglrenderer build against.
if [ ! -d "$BUILD/angle-include/EGL" ]; then
    log "angle: downloading its headers"
    mkdir -p "$BUILD/angle-include"
    curl -fsSL "$ANGLE_URL/+archive/$ANGLE_REF/include.tar.gz" | tar xz -C "$BUILD/angle-include"
fi
cp -R "$BUILD"/angle-include/{EGL,GLES2,GLES3,KHR} "$PREFIX/include/"

# meson and ninja too, in the venv scripts/build.sh makes, so as not to need Homebrew's.
venv="$BUILD/venv"
[ -x "$venv/bin/python3" ] || "$(brew --prefix)/bin/python3" -m venv "$venv"
"$venv/bin/pip" install --quiet --disable-pip-version-check meson ninja pyyaml
export PATH="$venv/bin:$PATH"
# where libepoxy and virglrenderer look for ANGLE's headers
export CFLAGS="-I$PREFIX/include${CFLAGS:+ $CFLAGS}"

"$ROOT/scripts/fetch.sh" libepoxy virglrenderer qemu
"$ROOT/scripts/build.sh" libepoxy virglrenderer qemu
