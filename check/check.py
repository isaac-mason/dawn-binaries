"""Loads a packed library on the system it is for: every function of its webgpu.h is there, and an instance can be made.

    python3 check/check.py dist/dawn-macos-arm64
"""
import ctypes
import os
from pathlib import Path
import re
import sys

pack = Path(sys.argv[1]).resolve()
names = ["libwebgpu_dawn.dylib", "libwebgpu_dawn.so", "webgpu_dawn.dll"]
library = next(pack / name for name in names if (pack / name).exists())
header = (pack / "webgpu.h").read_text(encoding="utf-8")
functions = sorted(set(re.findall(r"^WGPU_EXPORT\s.*?\b(wgpu\w+)\(", header, re.M)))
if len(functions) < 200:
    sys.exit(f"found only {len(functions)} functions in webgpu.h")

if os.name == "nt":
    os.add_dll_directory(str(pack))
dawn = ctypes.CDLL(str(library))
missing = [name for name in functions if not hasattr(dawn, name)]
if missing:
    sys.exit(f"{library.name} lacks {len(missing)} functions: {' '.join(missing)}")

dawn.wgpuCreateInstance.restype = ctypes.c_void_p
dawn.wgpuCreateInstance.argtypes = [ctypes.c_void_p]
instance = dawn.wgpuCreateInstance(None)
if not instance:
    sys.exit("wgpuCreateInstance gave null")
dawn.wgpuInstanceRelease.argtypes = [ctypes.c_void_p]
dawn.wgpuInstanceRelease(instance)
print(f"{library.name}: {library.stat().st_size / 1e6:.1f} MB, {len(functions)} functions, instance made")
