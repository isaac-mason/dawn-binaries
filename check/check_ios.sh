#!/usr/bin/env bash
# Links a program that uses every function of webgpu.h with a packed iPhone library. A simulator's program also runs, and
# makes an instance.
#
#   check/check_ios.sh dist/dawn-ios-arm64-simulator
set -euo pipefail
pack=${1:?name a packed library}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

functions=$(grep -E '^WGPU_EXPORT' "$pack/webgpu.h" | grep -oE '\bwgpu[A-Za-z0-9]+\(' | tr -d '(' | sort -u)
count=$(echo "$functions" | wc -l | tr -d ' ')
[ "$count" -ge 200 ] || { echo "found only $count functions in webgpu.h"; exit 1; }
{
    echo '#include <stdio.h>'
    echo '#include "webgpu.h"'
    echo 'void *const functions[] = {'
    for function in $functions; do echo "    (void *)$function,"; done
    echo '};'
    echo 'int main(void) {'
    echo '    for (unsigned i = 0; i < sizeof functions / sizeof *functions; i++) if (!functions[i]) return 1;'
    echo '    WGPUInstance instance = wgpuCreateInstance(NULL);'
    echo '    if (!instance) { puts("wgpuCreateInstance gave null"); return 1; }'
    echo '    wgpuInstanceRelease(instance);'
    echo '    puts("instance made");'
    echo '}'
} > "$work/check.c"

case $pack in
*-simulator) sdk=iphonesimulator system=arm64-apple-ios14.0-simulator ;;
*) sdk=iphoneos system=arm64-apple-ios14.0 ;;
esac
frameworks=()
for framework in Foundation IOSurface Metal QuartzCore; do frameworks+=(-framework "$framework"); done
xcrun --sdk "$sdk" clang -target "$system" -I "$pack" "$work/check.c" "$pack/libwebgpu_dawn.a" -lc++ "${frameworks[@]}" \
    -Wl,-dead_strip -o "$work/check"
echo "$(basename "$pack"): $count functions linked, the program is $(($(stat -f %z "$work/check") / 1000)) kB"

if [ "$sdk" = iphonesimulator ]; then
    phone=$(xcrun simctl list devices available | grep -E 'iPhone' | grep -oE '[0-9A-F-]{36}' | head -1 || true)
    [ -n "$phone" ] || { echo "no iPhone simulator here"; exit 1; }
    xcrun simctl bootstatus "$phone" -b > /dev/null
    xcrun simctl spawn "$phone" "$work/check"
fi
