#!/usr/bin/env bash
# Kiem tra bien dich toan bo source (khong link). Chay duoc tren Linux nho toolchain zig.
set -u
ZIG=${ZIG:-/opt/deepbot-toolchain/shared-cli-1130-r1/bin/zig}
SDK=${SDK:-$(ls -d /opt/deepbot-toolchain/ios-sdk-*/darwin.artifactbundle/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS.sdk 2>/dev/null | head -1)}
[ -x "$ZIG" ] || { echo "khong thay zig: $ZIG"; exit 1; }
[ -d "$SDK" ] || { echo "khong thay iOS SDK: $SDK"; exit 1; }
W=$(cd "$(dirname "$0")/.." && pwd)
OUT=$(mktemp -d)
FLAGS="-target aarch64-ios -c -isysroot $SDK -I$SDK/usr/include/c++/v1 -I$SDK/usr/include -F$SDK/System/Library/Frameworks -F$SDK/System/Library/PrivateFrameworks -F$SDK/System/Library/SubFrameworks -I$W/include -I$W/include/mwre -fno-exceptions -fno-rtti -fobjc-arc -Wno-nullability-completeness -Wno-deprecated-declarations"
fail=0
for f in src/*.mm src/*.cpp src/*.m; do
  [ -e "$f" ] || continue
  err=$($ZIG cc $FLAGS "$W/$f" -o "$OUT/$(basename "$f").o" 2>&1 | grep -c "error:")
  if [ "$err" -eq 0 ]; then echo "OK   $f"; else echo "FAIL $f ($err errors)"; fail=1; fi
done
rm -rf "$OUT"
exit $fail
