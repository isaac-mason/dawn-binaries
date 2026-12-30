# dawn-binaries

[Dawn](https://dawn.googlesource.com/dawn) (WebGPU) as one static library with a plain C interface. Link it, and Dawn is inside your program: there is nothing to ship beside it.

| Download | Backend | Runs on | Also link |
|---|---|---|---|
| `dawn-macos-arm64`, `dawn-macos-x64` | Metal | macOS 12 | `libc++`, `libobjc`, Cocoa, CoreFoundation, Foundation, IOKit, IOSurface, Metal, QuartzCore |
| `dawn-ios-arm64`, `dawn-ios-arm64-simulator` | Metal | iOS 17.4 | `libc++`, `libobjc`, CoreFoundation, Foundation, IOSurface, Metal, QuartzCore |
| `dawn-linux-x64`, `dawn-linux-arm64` | Vulkan | any Linux, in a program that uses musl | nothing |
| `dawn-windows-x64`, `dawn-windows-arm64` | Direct3D 12 | Windows 10 | `advapi32`, `user32`, `ole32`, `oleaut32`, `version`, `api-ms-win-core-handle-l1-1-0` |
| `dawn-android-arm64`, `dawn-android-x64` | Vulkan | Android 10 | `liblog`, `libandroid` |

Each holds `libwebgpu_dawn.a`, `webgpu.h`, the header it includes and the licenses. Only the functions of `webgpu.h` can be seen from outside. The Linux, Windows and Android libraries hold the C++ library too, and the Windows ones hold Microsoft's shader compiler. Releases are tagged with Dawn's version. These are not official Dawn builds.

## Build

```sh
build/fetch.sh
build/build.sh macos-arm64
check/link.sh macos-arm64
dist/draw-macos-arm64
```

A Mac builds every target, and Linux builds all but Apple's. It needs CMake, Ninja and Python; the compiler, [tonic](https://github.com/isaac-mason/tonic), is fetched. `versions` sets the versions of Dawn and tonic.

## License

MIT for the scripts. Dawn's licenses are in each download.
