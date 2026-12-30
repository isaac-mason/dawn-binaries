#!/usr/bin/env bash
# Fetches everything a build needs at the versions in versions: Dawn with its third-party code into dawn/, tonic, the
# compiler, into tonic/, and the X11 headers that the Linux builds read into x11/.
set -euo pipefail
cd "$(dirname "$0")/.."
source ./versions

# download <url> <sha256> <file>
download() {
    curl -fsSL --retry 3 "$1" -o "$3"
    if command -v sha256sum > /dev/null; then sum=$(sha256sum "$3"); else sum=$(shasum -a 256 "$3"); fi
    [ "${sum%% *}" = "$2" ] || { echo "$1 does not match its hash" >&2; exit 1; }
}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

if [ "$(cat dawn/.fetched 2> /dev/null)" != "$DAWN_COMMIT" ]; then
    rm -rf dawn
    git init -q dawn
    git -C dawn remote add origin https://dawn.googlesource.com/dawn
    git -C dawn fetch -q --depth 1 --no-recurse-submodules origin "$DAWN_COMMIT"
    git -C dawn -c advice.detachedHead=false checkout -q FETCH_HEAD
    python3 dawn/tools/fetch_dawn_dependencies.py --directory dawn
    git -C dawn/third_party/directx-shader-compiler/src apply "$PWD/build/windows/dxc.patch"
    echo "$DAWN_COMMIT" > dawn/.fetched
fi

if [ "$(cat tonic/.fetched 2> /dev/null)" != "$TONIC_VERSION" ]; then
    case $(uname -s) in Darwin) host=macos ;; Linux) host=linux ;; *) echo "builds run on macOS and Linux" >&2; exit 1 ;; esac
    case $(uname -m) in arm64 | aarch64) host=aarch64-$host ;; *) host=x86_64-$host ;; esac
    hash=TONIC_SHA256_${host/-/_}
    download "https://github.com/isaac-mason/tonic/releases/download/v$TONIC_VERSION/tonic-$host-$TONIC_VERSION.tar.xz" "${!hash}" "$work/tonic.tar.xz"
    rm -rf tonic
    mkdir tonic
    tar -xJf "$work/tonic.tar.xz" -C tonic --strip-components 1
    echo "$TONIC_VERSION" > tonic/.fetched
fi

# Debian 12's packages, by the names its archive keeps for good.
if [ ! -f x11/.fetched ]; then
    rm -rf x11
    mkdir x11
    while read -r file hash; do
        download "https://snapshot.debian.org/file/$file" "$hash" "$work/package.deb"
        (cd "$work" && "$OLDPWD/tonic/tonic" ar x package.deb data.tar.xz)
        tar -xJf "$work/data.tar.xz" -C x11 --strip-components 3 ./usr/include
    done << 'END'
b708930db76b3bbab542ae1b397b9dce52b27eec 8493220d4309af1907a1f2f6eeb204c8103dafcc368394fbc4a0858c28612ff9
247d86707acc68b918d20746a95d44300ed6c2bb c078c024114fdada06d3158af1771d7ed8763ab434cfbcbe6a334aa8a9cae358
c74c97a45aece8f62f809e62a652246bbf90d262 3cab66a6591774188a568f9b54c4e7956f18da76e0e0fc4a779db5f6bcc3f148
0f4127abcd743b95151e2284307e0fd680777856 47e203c32aea08b81dc8fb3c25052b2431da184f7716b7d4ff92628dfe675534
END
    touch x11/.fetched
fi
