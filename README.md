# dawn-binaries

[Dawn](https://dawn.googlesource.com/dawn) (WebGPU) as one library with a plain C interface: shared, or static on iOS. Use it from any language, build for any system.

| Download | Ship with your program | Backend | Needs |
|---|---|---|---|
| `dawn-macos-arm64`, `dawn-macos-x64` | `libwebgpu_dawn.dylib` | Metal | macOS 12 |
| `dawn-linux-x64`, `dawn-linux-arm64` | `libwebgpu_dawn.so` | Vulkan | glibc 2.28 |
| `dawn-windows-x64`, `dawn-windows-arm64` | `webgpu_dawn.dll`, `dxcompiler.dll` | Direct3D 12 | Windows 10 |
| `dawn-android-arm64`, `dawn-android-x64` | `libwebgpu_dawn.so` | Vulkan | Android 10 |
| `dawn-ios-arm64`, `dawn-ios-arm64-simulator` | nothing: link `libwebgpu_dawn.a` | Metal | iOS 14 |

Each also holds `webgpu.h`, the header it includes and the licenses. On Windows, link `webgpu_dawn.lib`. On iOS, also link `libc++` and the frameworks Foundation, IOSurface, Metal and QuartzCore. Releases are tagged with Dawn's version. These are not official Dawn builds.

## Build

```sh
build/fetch.sh
build/build.sh macos-arm64
python3 check/check.py dist/dawn-macos-arm64
```

`versions` sets the Dawn version.

## License

MIT for the scripts. Dawn's licenses are in each download.
