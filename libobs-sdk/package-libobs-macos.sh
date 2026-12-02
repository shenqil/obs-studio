#!/bin/sh
set -eu

repo_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
build_dir=${1:-"$repo_dir/build_host_macos_33_0_3"}
deps_dir=${2:-"$repo_dir/.deps/obs-deps-2026-10-23-universal"}
config=RelWithDebInfo
archive=libobs-33.0.3-macos-arm64.tar.gz

if [ ! -f "$build_dir/CMakeCache.txt" ] ||
   [ ! -f "$deps_dir/include/simde/simde-common.h" ]; then
    echo 'Expected a configured macOS build and matching obs-deps (see libobs-sdk/libobs-build.zh-CN.md).' >&2
    exit 1
fi

build_dir=$(CDPATH= cd -- "$build_dir" && pwd)
release_dir="$build_dir/release"
mkdir -p "$release_dir"
work_dir=$(mktemp -d "$release_dir/.package.XXXXXXXX")
trap 'rm -rf "$work_dir"' EXIT
trap 'exit 1' HUP INT TERM
stage="$work_dir/sdk"
mkdir -p "$stage/include" "$stage/licenses" "$stage/PlugIns" "$stage/MacOS" \
    "$stage/Library/SystemExtensions"

cmake --install "$build_dir/libobs" --config "$config" --component Development --prefix "$stage"
framework="$stage/Frameworks/libobs.framework/Versions/A"
lipo -verify_arch arm64 "$framework/libobs"
test -f "$framework/Resources/default.effect"
test -f "$framework/Resources/cmake/libobsConfig.cmake"
cp -RP "$deps_dir/include/simde" "$stage/include/"
cp -RP "$deps_dir/licenses" "$stage/licenses/obs-deps"
cp "$repo_dir/COPYING" "$stage/licenses/OBS-COPYING"

cp -RP "$build_dir/libobs-opengl/$config/libobs-opengl.dylib" \
    "$build_dir/libobs-metal/$config/libobs-metal.dylib" \
    "$build_dir/frontend/api/$config/obs-frontend-api.dylib" "$stage/Frameworks/"
cp -RP "$deps_dir"/lib/*.dylib "$deps_dir"/lib/*.framework "$stage/Frameworks/"
cp -p "$build_dir/plugins/obs-ffmpeg/ffmpeg-mux/$config/obs-ffmpeg-mux" "$stage/MacOS/"

for module in "$build_dir"/plugins/*/"$config"/*.plugin; do
    [ -d "$module" ] || continue
    case ${module##*/} in
        frontend-tools.plugin|aja-output-ui.plugin|decklink-output-ui.plugin|decklink-captions.plugin|obs-websocket.plugin|obs-vst.plugin|obs-browser.plugin)
            continue ;;
    esac
    cp -RP "$module" "$stage/PlugIns/"
done

for extension in "$build_dir"/plugins/*/"$config"/*.systemextension; do
    [ -d "$extension" ] || continue
    cp -RP "$extension" "$stage/Library/SystemExtensions/"
done

for module in image-source obs-ffmpeg obs-outputs obs-x264; do
    test -f "$stage/PlugIns/$module.plugin/Contents/MacOS/$module"
done

find "$stage" -type f -exec sh -ec '
    for binary do
        case $(file -b "$binary") in
            *Mach-O*) otool -L "$binary" ;;
        esac
    done
' sh {} + > "$work_dir/dependencies"
if grep -E '^[[:space:]]+.*(Qt[^/[:space:]]*\.framework/|libQt[56])' "$work_dir/dependencies"; then
    echo 'Qt dependency found in staged binaries.' >&2
    exit 1
fi

(
    cd "$work_dir"
    tar -czf "$archive" -C "$stage" .
    shasum -a 256 "$archive" > "$archive.sha256"
)
mv "$work_dir/$archive" "$work_dir/$archive.sha256" "$release_dir/"
printf '%s\n' "$release_dir/$archive" "$release_dir/$archive.sha256"
