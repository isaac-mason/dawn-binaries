#!/usr/bin/env bash
# Builds one target and packs it into dist/dawn-<target>.tar.gz. Run build/fetch.sh first.
#
#   build/build.sh macos-arm64 | macos-x64 | linux-x64 | linux-arm64 | windows-x64 | windows-arm64 | android-arm64 | android-x64 |
#                  ios-arm64 | ios-arm64-simulator
#
# macOS and iOS build all of their targets from either kind of Mac. Linux and Windows build for the machine they run on.
# Android builds both of its targets with the NDK in ANDROID_NDK_ROOT.
set -euo pipefail
cd "$(dirname "$0")/.."
source ./versions
target=${1:?name a target}
out=out/$target
pack=dist/dawn-$target

# An iPhone app takes a shared library only as a signed framework, so its library is static.
kind=SHARED
if [[ $target = ios-* ]]; then kind=STATIC; fi

options=(
    -DCMAKE_BUILD_TYPE=Release
    -DDAWN_BUILD_MONOLITHIC_LIBRARY=$kind
    -DDAWN_FETCH_DEPENDENCIES=OFF
    -DDAWN_BUILD_SAMPLES=OFF
    -DDAWN_BUILD_TESTS=OFF
    -DDAWN_BUILD_PROTOBUF=OFF
    -DDAWN_USE_GLFW=OFF
    -DDAWN_ENABLE_NULL=OFF
    -DDAWN_ENABLE_DESKTOP_GL=OFF
    -DDAWN_ENABLE_OPENGLES=OFF
    -DTINT_BUILD_TESTS=OFF
    -DTINT_BUILD_CMD_TOOLS=OFF
    -DTINT_BUILD_SPV_READER=ON
)
case $target in
macos-*)
    arch=${target#macos-}
    [ "$arch" = x64 ] && arch=x86_64
    options+=(
        -G Ninja
        -DCMAKE_OSX_ARCHITECTURES="$arch"
        -DCMAKE_OSX_DEPLOYMENT_TARGET=12.0
        -DCMAKE_SHARED_LINKER_FLAGS="-Wl,-exported_symbol,_wgpu* -Wl,-dead_strip -Wl,-x"
    )
    ;;
ios-*)
    sdk=iphoneos
    if [[ $target = *-simulator ]]; then sdk=iphonesimulator; fi
    options+=(
        -G Ninja
        -DCMAKE_SYSTEM_NAME=iOS
        -DCMAKE_OSX_SYSROOT="$sdk"
        -DCMAKE_OSX_ARCHITECTURES=arm64
        -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0
    )
    ;;
linux-*)
    # The C++ library goes inside, so a program needs only glibc.
    options+=(
        -G Ninja
        -DDAWN_USE_X11=ON
        -DDAWN_USE_WAYLAND=ON
        -DCMAKE_C_FLAGS="-ffunction-sections -fdata-sections"
        -DCMAKE_CXX_FLAGS="-ffunction-sections -fdata-sections"
        -DCMAKE_SHARED_LINKER_FLAGS="-static-libstdc++ -static-libgcc -Wl,--gc-sections -Wl,--version-script=$PWD/build/exports.map -s"
    )
    ;;
android-*)
    abi=${target#android-}
    case $abi in arm64) abi=arm64-v8a ;; x64) abi=x86_64 ;; esac
    # The C++ library goes inside, and newer phones load only libraries laid out for 16 KB pages.
    options+=(
        -G Ninja
        -DCMAKE_TOOLCHAIN_FILE="${ANDROID_NDK_ROOT:?set it to the folder of an Android NDK}/build/cmake/android.toolchain.cmake"
        -DANDROID_ABI="$abi"
        -DANDROID_PLATFORM=android-29
        -DANDROID_STL=c++_static
        -DANDROID_SUPPORT_FLEXIBLE_PAGE_SIZES=ON
        -DCMAKE_SHARED_LINKER_FLAGS="-Wl,--gc-sections -Wl,--version-script=$PWD/build/exports.map -s"
    )
    ;;
windows-*)
    # The C++ runtime goes inside, so a program needs nothing installed.
    options+=(
        -A "${target#windows-}"
        -DCMAKE_POLICY_DEFAULT_CMP0091=NEW
        -DCMAKE_MSVC_RUNTIME_LIBRARY=MultiThreaded
        -DABSL_MSVC_STATIC_RUNTIME=ON
        -DDAWN_ENABLE_D3D11=OFF
        -DDAWN_ENABLE_VULKAN=OFF
        -DDAWN_USE_BUILT_DXC=ON
        -DDAWN_DXC_ENABLE_ASSERTS_IN_NDEBUG=OFF
        -DDAWN_FORCE_SYSTEM_COMPONENT_LOAD=ON
    )
    ;;
*)
    echo "unknown target: $target" >&2
    exit 1
    ;;
esac

cmake -S dawn -B "$out" "${options[@]}"
targets=(webgpu_dawn)
[[ $target = windows-* ]] && targets+=(dxcompiler)
cmake --build "$out" --config Release --parallel --target "${targets[@]}"

rm -rf "$pack"
mkdir -p "$pack"
case $target in
macos-*) files=(libwebgpu_dawn.dylib) ;;
ios-*) files=(libwebgpu_dawn.a) ;;
linux-* | android-*) files=(libwebgpu_dawn.so) ;;
windows-*) files=(webgpu_dawn.dll webgpu_dawn.lib dxcompiler.dll) ;;
esac
for file in "${files[@]}"; do
    found=$(find "$out" -name "$file" -type f | head -1)
    [ -n "$found" ] || { echo "the build made no $file" >&2; exit 1; }
    cp "$found" "$pack/"
done
# A Windows build writes Windows line endings, and every download should hold the same header.
mkdir "$pack/dawn"
tr -d '\r' < "$out/gen/include/dawn/webgpu.h" > "$pack/webgpu.h"
tr -d '\r' < "$out/gen/include/dawn/dawn_version.h" > "$pack/dawn/dawn_version.h"
printf '%s\n%s\n' "$DAWN_VERSION" "$DAWN_COMMIT" > "$pack/VERSION"
{
    echo "Dawn"
    echo
    cat dawn/LICENSE
    for part in abseil-cpp spirv-tools/src spirv-headers/src vulkan-headers/src vulkan-utility-libraries/src webgpu-headers/src directx-shader-compiler/src directx-headers/src; do
        [[ $part = directx* && $target != windows-* ]] && continue
        for name in LICENSE LICENSE.txt LICENSE.TXT LICENSE.md ThirdPartyNotices.txt; do
            [ -f "dawn/third_party/$part/$name" ] || continue
            printf '\n\n%s\n%s: %s\n\n' "================" "${part%/src}" "$name"
            cat "dawn/third_party/$part/$name"
        done
    done
} | tr -d '\r' > "$pack/LICENSE"
tar -czf "$pack.tar.gz" -C dist "dawn-$target"
ls -l "$pack"
