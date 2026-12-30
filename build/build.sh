#!/usr/bin/env bash
# Builds one target and packs it into dist/dawn-<target>.tar.gz. Run build/fetch.sh first.
#
#   build/build.sh macos-arm64 | macos-x64 | linux-x64 | linux-arm64 | windows-x64 | windows-arm64 | android-arm64 | android-x64 |
#                  ios-arm64 | ios-arm64-simulator
#
# Every target builds on macOS. Linux builds all but macOS and iOS, which need Apple's SDK.
set -euo pipefail
cd "$(dirname "$0")/.."
source ./versions
target=${1:?name a target}
out=$PWD/out/$target
pack=dist/dawn-$target
export TONIC_GLOBAL_CACHE_DIR=$PWD/out/tonic

case $target in *-arm64*) arch=aarch64 ;; *) arch=x86_64 ;; esac
options=(
    -G Ninja
    -DCMAKE_BUILD_TYPE=Release
    -DCMAKE_TOOLCHAIN_FILE="$PWD/tonic/cmake/tonic.cmake"
    # Only webgpu.h's functions are for others: a program must not see, or clash with, what is inside.
    -DCMAKE_C_VISIBILITY_PRESET=hidden
    -DCMAKE_CXX_VISIBILITY_PRESET=hidden
    -DCMAKE_OBJCXX_VISIBILITY_PRESET=hidden
    -DCMAKE_VISIBILITY_INLINES_HIDDEN=ON
    -DCMAKE_POLICY_DEFAULT_CMP0063=NEW
    -DDAWN_BUILD_MONOLITHIC_LIBRARY=STATIC
    -DDAWN_SUPPORTS_CXX_MODULES=OFF
    -DDAWN_ENABLE_INSTALL=OFF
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
# What the library needs besides the system's own libraries goes inside it.
inside=(libc++.a libc++abi.a libunwind.a libcompiler_rt.a)
case $target in
macos-* | ios-*)
    case $target in
    macos-*) system=$arch-macos.12.0 sdk=macosx ;;
    ios-*-simulator) system=$arch-ios-simulator sdk=iphonesimulator ;;
    ios-*) system=$arch-ios sdk=iphoneos ;;
    esac
    # Every Mac and iPhone has Apple's C++ library, so it is built with that one's headers.
    sdk=$(xcrun --sdk "$sdk" --show-sdk-path)
    headers="-nostdinc++ -isystem $sdk/usr/include/c++/v1"
    options+=(-DCMAKE_OSX_SYSROOT="$sdk" -DCMAKE_CXX_FLAGS="$headers" -DCMAKE_OBJCXX_FLAGS="$headers")
    inside=()
    ;;
linux-*)
    system=$arch-linux-musl
    options+=(-DDAWN_USE_X11=ON -DDAWN_USE_WAYLAND=ON -DX11_X11_INCLUDE_PATH="$PWD/x11" -DX11_X11_LIB="$PWD/x11")
    ;;
android-*) system=$arch-linux-android ;;
windows-*)
    system=$arch-windows-gnu
    inside+=(libmingw32.a)
    shaders=$PWD/dawn/third_party/directx-shader-compiler/src
    # The shader compiler's build runs two generators of its own on this machine.
    tools=$PWD/out/shader-tools
    if [ ! -x "$tools/bin/clang-tblgen" ]; then
        cmake -S "$shaders" -B "$tools" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_TOOLCHAIN_FILE="$PWD/tonic/cmake/tonic.cmake" \
            -DDIRECTX_HEADER_INCLUDE_DIR="$PWD/dawn/third_party/directx-headers/src/include" \
            -DDXC_SPIRV_HEADERS_DIR="$PWD/dawn/third_party/spirv-headers/src" -DDXC_SPIRV_TOOLS_DIR="$PWD/dawn/third_party/spirv-tools/src" \
            -DSPIRV_BUILD_TESTS=OFF -DHLSL_INCLUDE_TESTS=OFF -DCMAKE_C_FLAGS=-w -DCMAKE_CXX_FLAGS=-w \
            -C "$shaders/cmake/caches/PredefinedParams.cmake"
        cmake --build "$tools" --parallel ${JOBS:-} --target llvm-tblgen clang-tblgen
    fi
    options+=(
        -DDAWN_ENABLE_D3D11=OFF
        -DDAWN_ENABLE_VULKAN=OFF
        -DDAWN_USE_WINDOWS_UI=OFF
        -DDAWN_USE_BUILT_DXC=ON
        -DDAWN_DXC_ENABLE_ASSERTS_IN_NDEBUG=OFF
        -DDAWN_FORCE_SYSTEM_COMPONENT_LOAD=ON
        -DDXC_DISABLE_ALLOCATOR_OVERRIDES=ON
        -DLLVM_NATIVE_BUILD="$tools"
        -DLLVM_TABLEGEN="$tools/bin/llvm-tblgen"
        -DCLANG_TABLEGEN="$tools/bin/clang-tblgen"
    )
    ;;
*)
    echo "unknown target: $target" >&2
    exit 1
    ;;
esac

cmake -S build -B "$out" -DTONIC_TARGET="$system" "${options[@]}"
cmake --build "$out" --parallel ${JOBS:-} --target dawn_inside

rm -rf "$pack"
mkdir -p "$pack"
library=$PWD/$pack/libwebgpu_dawn.a
runtime() {
    local file
    if [ "$1" = libcompiler_rt.a ]; then file=$(tonic/tonic cc -target "$system" -print-libgcc-file-name); else file=$(tonic/tonic c++ -target "$system" -print-file-name="$1"); fi
    [ -f "$file" ] || { echo "tonic has no $1 for $system" >&2; exit 1; }
    echo "$file"
}
if [ ${#inside[@]} -gt 0 ]; then
    {
        echo "create $library"
        echo "addlib $out/inside/libwebgpu_dawn.a"
        for name in "${inside[@]}"; do echo "addlib $(runtime "$name")"; done
        echo save
        echo end
    } | tonic/tonic ar -M
else
    # Apple's libraries lack one function of the compiler's, the check behind @available.
    cp "$out/inside/libwebgpu_dawn.a" "$library"
    helpers=$(runtime libcompiler_rt.a)
    check=$(tonic/tonic ar t "$helpers" | grep os_version_check)
    (cd "$out" && "$OLDPWD/tonic/tonic" ar x "$helpers" "$check" && "$OLDPWD/tonic/tonic" ar rcs "$library" "$check")
fi
mkdir "$pack/dawn"
cp "$out/dawn/gen/include/dawn/webgpu.h" "$pack/webgpu.h"
cp "$out/dawn/gen/include/dawn/dawn_version.h" "$pack/dawn/dawn_version.h"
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
    # The C++ library and the compiler's helpers are inside too, and on Windows a part of MinGW-w64.
    runtimes=(lib/llvm/compiler-rt/LICENSE.TXT lib/llvm/libunwind/LICENSE.TXT)
    [[ $target = windows-* ]] && runtimes+=(lib/libc/mingw/COPYING.MinGW-w64-runtime.txt lib/libc/mingw/DISCLAIMER.PD)
    for file in "${runtimes[@]}"; do
        printf '\n\n%s\n%s\n\n' "================" "${file#lib/}"
        cat "tonic/$file"
    done
} > "$pack/LICENSE"
tar -czf "$pack.tar.gz" -C dist "dawn-$target"
ls -l "$pack"
