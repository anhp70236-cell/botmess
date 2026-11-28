#!/bin/bash
# ── inject.sh — ESP Locator ──────────────────────────────────
# Inject dylib vào IPA file sử dụng insert_dylib hoặc optool.
#
# Cách dùng:
#   ./inject.sh <game.ipa> [path/to/ESPLocator.dylib]
#
# Script sẽ:
# 1. Giải nén IPA
# 2. Copy dylib vào .app/Frameworks/
# 3. Thêm LC_LOAD_DYLIB vào binary chính
# 4. Đóng gói lại IPA mới
#
# Yêu cầu: insert_dylib hoặc optool (tự cài)
# ──────────────────────────────────────────────────────────────

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

info()  { echo -e "${GREEN}[*]${NC} $*"; }
warn()  { echo -e "${YELLOW}[!]${NC} $*"; }
error() { echo -e "${RED}[✗]${NC} $*"; exit 1; }

# ── Tham số ───────────────────────────────────────────────────
IPA_PATH="${1:-}"
DYLIB_PATH="${2:-ESPLocator.dylib}"

if [ -z "$IPA_PATH" ]; then
    echo "ESP Locator — IPA Injector"
    echo ""
    echo "Cách dùng:"
    echo "  $0 <game.ipa> [ESPLocator.dylib]"
    echo ""
    echo "Ví dụ:"
    echo "  $0 MiniWorld.ipa build/ESPLocator.dylib"
    exit 1
fi

[ -f "$IPA_PATH" ]   || error "Không tìm thấy IPA: $IPA_PATH"
[ -f "$DYLIB_PATH" ] || error "Không tìm thấy dylib: $DYLIB_PATH"

# ── Tìm inject tool ──────────────────────────────────────────
INJECT_TOOL=""
if command -v insert_dylib &>/dev/null; then
    INJECT_TOOL="insert_dylib"
elif command -v optool &>/dev/null; then
    INJECT_TOOL="optool"
else
    warn "Không tìm thấy insert_dylib hoặc optool"
    warn "Đang thử tải insert_dylib..."

    # Thử build insert_dylib từ source
    if command -v git &>/dev/null && command -v clang &>/dev/null; then
        TMPDIR=$(mktemp -d)
        git clone https://github.com/tyilo/insert_dylib.git "$TMPDIR/insert_dylib" 2>/dev/null
        if [ -d "$TMPDIR/insert_dylib" ]; then
            cd "$TMPDIR/insert_dylib"
            clang -o insert_dylib insert_dylib/main.c -framework Foundation 2>/dev/null
            if [ -f insert_dylib ]; then
                INJECT_TOOL="$TMPDIR/insert_dylib/insert_dylib"
                info "Built insert_dylib OK"
            fi
            cd - >/dev/null
        fi
    fi

    [ -n "$INJECT_TOOL" ] || error "Cần cài insert_dylib hoặc optool:
  brew install optool
  # hoặc
  git clone https://github.com/tyilo/insert_dylib && cd insert_dylib && clang -o insert_dylib insert_dylib/main.c -framework Foundation"
fi

info "Inject tool: $INJECT_TOOL"

# ── Giải nén IPA ─────────────────────────────────────────────
WORK_DIR=$(mktemp -d)
IPA_NAME=$(basename "$IPA_PATH" .ipa)
OUTPUT_IPA="${IPA_NAME}_ESP.ipa"

info "Giải nén IPA..."
unzip -q "$IPA_PATH" -d "$WORK_DIR"

# Tìm .app directory
APP_DIR=$(find "$WORK_DIR/Payload" -maxdepth 1 -name "*.app" -type d | head -1)
[ -d "$APP_DIR" ] || error "Không tìm thấy .app trong IPA"
APP_NAME=$(basename "$APP_DIR" .app)
info "App: $APP_NAME"

# Tìm binary chính
BINARY_PATH="$APP_DIR/$APP_NAME"
if [ ! -f "$BINARY_PATH" ]; then
    # Thử đọc từ Info.plist
    EXEC_NAME=$(defaults read "$APP_DIR/Info.plist" CFBundleExecutable 2>/dev/null || echo "")
    BINARY_PATH="$APP_DIR/$EXEC_NAME"
fi
[ -f "$BINARY_PATH" ] || error "Không tìm thấy binary: $BINARY_PATH"
info "Binary: $(basename "$BINARY_PATH")"

# ── Copy dylib vào Frameworks ────────────────────────────────
FRAMEWORKS_DIR="$APP_DIR/Frameworks"
mkdir -p "$FRAMEWORKS_DIR"
DYLIB_NAME=$(basename "$DYLIB_PATH")
cp "$DYLIB_PATH" "$FRAMEWORKS_DIR/$DYLIB_NAME"
info "Copied $DYLIB_NAME → Frameworks/"

# ── Copy config file nếu có ──────────────────────────────────
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
if [ -f "$SCRIPT_DIR/../esp_config.json" ]; then
    cp "$SCRIPT_DIR/../esp_config.json" "$APP_DIR/Documents/esp_config.json" 2>/dev/null || true
elif [ -f "esp_config.json" ]; then
    mkdir -p "$APP_DIR/Documents"
    cp "esp_config.json" "$APP_DIR/Documents/esp_config.json"
    info "Copied esp_config.json → Documents/"
fi

# ── Inject dylib vào binary ──────────────────────────────────
DYLIB_INSTALL_PATH="@executable_path/Frameworks/$DYLIB_NAME"

info "Injecting dylib..."
if [[ "$INJECT_TOOL" == *"insert_dylib"* ]]; then
    "$INJECT_TOOL" --strip-codesig --all-yes \
        "$DYLIB_INSTALL_PATH" "$BINARY_PATH" "$BINARY_PATH"
elif [[ "$INJECT_TOOL" == *"optool"* ]]; then
    "$INJECT_TOOL" install -c load -p "$DYLIB_INSTALL_PATH" -t "$BINARY_PATH"
fi
info "Inject OK"

# ── Xoá code signature (sẽ ký lại khi cài) ──────────────────
rm -rf "$APP_DIR/_CodeSignature"
rm -f "$APP_DIR/embedded.mobileprovision"
info "Removed code signature"

# ── Đóng gói IPA mới ─────────────────────────────────────────
info "Packaging $OUTPUT_IPA..."
cd "$WORK_DIR"
zip -qr "$OLDPWD/$OUTPUT_IPA" Payload
cd "$OLDPWD"

# Dọn dẹp
rm -rf "$WORK_DIR"

echo ""
info "════════════════════════════════════════════════"
info " ✅ DONE: $OUTPUT_IPA"
info " Size: $(du -sh "$OUTPUT_IPA" | cut -f1)"
info ""
info " Cài đặt bằng:"
info "   • TrollStore (iOS 14-16.6.1)"
info "   • AltStore / Sideloadly"
info "   • ESign / Scarlet"
info "════════════════════════════════════════════════"
