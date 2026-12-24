# dawn-binaries

[Dawn](https://dawn.googlesource.com/dawn) (WebGPU) as one shared library with a plain C interface. Use it from any language, build for any system.

Each download holds the library, Dawn's `webgpu.h` and the licenses. Your build needs only the C function names, so it needs no C++ library, no Metal or Direct3D setup, and no compiling of Dawn.

| Download | Library | Draws with | Built for |
|---|---|---|---|
| `dawn-macos-arm64`, `dawn-macos-x64` | `libwebgpu_dawn.dylib` | Metal | macOS 12 and later |
| `dawn-linux-x64`, `dawn-linux-arm64` | `libwebgpu_dawn.so` | Vulkan, on X11 or Wayland | glibc 2.28 and later |
| `dawn-windows-x64`, `dawn-windows-arm64` | `webgpu_dawn.dll` | Direct3D 12 | Windows 10 and later |

These are not official Dawn or Google builds.

## Use

Link the library and ship it with your program:

- macOS: link `libwebgpu_dawn.dylib`. Its install name is `@rpath/libwebgpu_dawn.dylib`, so give your program a run path.
- Linux: link `libwebgpu_dawn.so` and give your program a run path such as `$ORIGIN/../lib`.
- Windows: link `webgpu_dawn.lib`. Ship `webgpu_dawn.dll` and `dxcompiler.dll` beside your `.exe`.

A release's tag is Dawn's own version. `SHA256SUMS` lists its files, and a published file never changes.

## Build

```sh
build/fetch.sh
build/build.sh macos-arm64
python3 check/check.py dist/dawn-macos-arm64
```

It needs CMake, Python 3 and a C++ compiler, and Ninja outside Windows.

To move to a newer Dawn, change `dawn.env` and run the `build` workflow with the tag to release. It makes a draft to look over and publish.

## License

The scripts here are under the MIT license. Dawn and the code inside it keep their own licenses, which each download holds in its `LICENSE`.
