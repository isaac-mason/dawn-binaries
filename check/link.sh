#!/usr/bin/env bash
# Links check/draw.c, which draws and computes off screen, with a packed library into one program, and looks at what the
# library shows and the program needs. The program is dist/draw-<target>, and .exe for Windows.
#
#   check/link.sh macos-arm64
set -euo pipefail
cd "$(dirname "$0")/.."
target=${1:?name a target}
pack=dist/dawn-$target
program=dist/draw-$target
export TONIC_GLOBAL_CACHE_DIR=$PWD/out/tonic

# Every function of webgpu.h is in the library.
functions=$(grep -E '^WGPU_EXPORT' "$pack/webgpu.h" | grep -oE '\bwgpu[A-Za-z0-9]+\(' | tr -d '(' | sort -u)
[ "$(echo "$functions" | wc -l)" -ge 200 ] || { echo "found too few functions in webgpu.h"; exit 1; }
tonic/tonic ar t "$pack/libwebgpu_dawn.a" > /dev/null
{
    echo '#include "webgpu.h"'
    echo 'void *const everyFunction[] = {'
    for function in $functions; do echo "    (void *)$function,"; done
    echo '};'
} > out/every_function.c

case $target in *-arm64*) arch=aarch64 ;; *) arch=x86_64 ;; esac
sources=(-O2 -w -I "$pack" check/draw.c out/every_function.c "$pack/libwebgpu_dawn.a")
frameworks=()
for name in CoreFoundation Foundation IOSurface Metal QuartzCore; do frameworks+=(-framework "$name"); done
case $target in
macos-*)
    xcrun clang -target "${arch/aarch64/arm64}-apple-macos12.0" "${sources[@]}" -lc++ -framework Cocoa -framework IOKit "${frameworks[@]}" -o "$program"
    otool -L "$program"
    if otool -L "$program" | tail -n +2 | grep -vE '^\s(/usr/lib|/System/Library)/'; then echo "needs a library of its own"; exit 1; fi
    ;;
ios-*)
    case $target in *-simulator) sdk=iphonesimulator system=arm64-apple-ios17.4-simulator ;; *) sdk=iphoneos system=arm64-apple-ios17.4 ;; esac
    xcrun --sdk "$sdk" clang -target "$system" "${sources[@]}" -lc++ "${frameworks[@]}" -o "$program"
    ;;
linux-*)
    # Only a program that is not static can open graphics drivers with the C library's own loader.
    tonic/tonic cc -target "$arch-linux-musl" -dynamic "${sources[@]}" -o "$program"
    ;;
android-*) tonic/tonic cc -target "$arch-linux-android" "${sources[@]}" -llog -landroid -ldl -lm -o "$program" ;;
windows-*)
    program=$program.exe
    tonic/tonic cc -target "$arch-windows-gnu" "${sources[@]}" -luser32 -lole32 -loleaut32 -lversion -lapi-ms-win-core-handle-l1-1-0 -o "$program"
    if grep -aqi 'libc++.*\.dll\|vcruntime' "$program"; then echo "needs a C++ library"; exit 1; fi
    ;;
esac
ls -l "$program"
