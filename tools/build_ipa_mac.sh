#!/bin/bash
# Horizon PE (bản tiếng Việt + thẻ iOSMods): dựng tệp .ipa chưa ký trên macOS có Xcode.
#
#   bash tools/build_ipa_mac.sh
#
# Cần: macOS 14+, Xcode 15.4+, Rust (rustup), python3, Java (JDK 25 cho horizon-prepare),
# xcodegen (script tự cài bằng brew nếu thiếu). Tệp ra: HorizonPE-Vi-unsigned.ipa ở gốc repo,
# cài bằng SideStore / AltStore / Sideloadly / LiveContainer (chúng ký lại bằng Apple ID của bạn).
set -euo pipefail
cd "$(dirname "$0")/.."

TARGET=aarch64-apple-ios
export PATH="$HOME/.cargo/bin:$PATH"

echo "== 1/5 Rust + thư viện chuẩn cho $TARGET"
command -v cargo >/dev/null || curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal
rustup target add "$TARGET"

echo "== 2/5 Chuẩn bị tệp game (tải từ Mojang, chạy horizon-prepare một lần)"
if [ ! -d .local/ios/assets ]; then
  python3 tools/ios_prepare.py --java-home "${JAVA_HOME:-$(/usr/libexec/java_home 2>/dev/null || true)}" \
    --minecraft .local/ios-cache/minecraft --work .local/ios-prep
else
  echo "   đã có .local/ios/assets, bỏ qua"
fi

echo "== 3/5 Dựng game (Rust, cho điện thoại)"
HORIZON_IOS_PUBLIC=1 cargo build --release --target "$TARGET" -p horizon-ios-game

echo "== 4/5 Đóng gói app (XcodeGen + xcodebuild)"
command -v xcodegen >/dev/null || brew install xcodegen
( cd packaging/ios && xcodegen generate )
HORIZON_GAME_PREBUILT=1 xcodebuild -project packaging/ios/HorizonPE.xcodeproj \
  -target HorizonPE -configuration Release -sdk iphoneos -arch arm64 \
  CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY= CODE_SIGNING_REQUIRED=NO \
  CONFIGURATION_BUILD_DIR="$PWD/build-ios" build

app=build-ios/HorizonPE.app
cmp -s "$app/HorizonPE" "target/$TARGET/release/horizon-ios-game" \
  || { echo "LỖI: trong .app không phải game Rust (script Xcode không chạy?)" >&2; exit 1; }
for asset in engine-data.zip lowbudget.zip StarlingVisuals.zip; do
  [ -f "$app/assets/$asset" ] || { echo "LỖI: thiếu assets/$asset" >&2; exit 1; }
done

echo "== 5/5 Đóng .ipa"
rm -rf ipa-out && mkdir -p ipa-out/Payload
cp -a "$app" ipa-out/Payload/
( cd ipa-out && zip -qry ../HorizonPE-Vi-unsigned.ipa Payload )
rm -rf ipa-out
ls -lh HorizonPE-Vi-unsigned.ipa
echo "Xong. Cài HorizonPE-Vi-unsigned.ipa bằng SideStore/AltStore/Sideloadly."