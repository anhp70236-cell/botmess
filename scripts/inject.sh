#!/bin/bash
# ── inject.sh — KeyBypass v2.0 ───────────────────────────────
# Inject KeyBypass dylib vào IPA đã có mod menu.
#
# Cách dùng:
#   ./inject.sh <game.ipa> [path/to/KeyBypass.dylib]
#
# Script sẽ:
# 1. Giải nén IPA
# 2. Copy dylib vào .app/Frameworks/
# 3. Thêm LC_LOAD_DYLIB vào binary chính (SAU mod menu)
# 4. Đóng gói lại IPA mới
#
# Yêu cầu: insert_dylib hoặc optool
# ──────────────────────────────────────────────────────────────

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

info()  { echo -e "${GREEN}[*]${NC} $*"; }
warn()  { echo -e "${YELLOW}[!]${NC} $*"; }
error() { echo -e "${RED}[✗]${NC} $*"; exit 1; }
title() { echo -e "${CYAN}$*${NC}"; }

# ── Tham số ───────────────────────────────────────────────────
IPA_PATH="${1:-}"
DYLIB_PATH="${2:-KeyBypass.dylib}"

if [ -z "$IPA_PATH" ]; then
    title "═══════════════════════════════════════════"
    title "  KeyBypass v2.0 — IPA Injector"
    title "  Universal Mod Menu Key/License Bypass"
    title "═══════════════════════════════════════════"
    echo ""
    echo "Cách dùng:"
    echo "  $0 <game.ipa> [KeyBypass.dylib]"
    echo ""
    echo "Ví dụ:"
    echo "  $0 GameModded.ipa build/KeyBypass.dylib"
    echo ""
    echo "Lưu ý: IPA cần đã có mod menu (dylib) bên trong."
    echo "KeyBypass sẽ bypass cơ chế bắt nhập key của mod menu đó."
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
    warn "Đang thử build insert_dylib..."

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
OUTPUT_IPA="${IPA_NAME}_Bypass.ipa"

info "Giải nén IPA..."
unzip -q "$IPA_PATH" -d "$WORK_DIR"

APP_DIR=$(find "$WORK_DIR/Payload" -maxdepth 1 -name "*.app" -type d | head -1)
[ -d "$APP_DIR" ] || error "Không tìm thấy .app trong IPA"
APP_NAME=$(basename "$APP_DIR" .app)
info "App: $APP_NAME"

# ── Tìm binary chính ─────────────────────────────────────────
BINARY_PATH="$APP_DIR/$APP_NAME"
if [ ! -f "$BINARY_PATH" ]; then
    EXEC_NAME=$(defaults read "$APP_DIR/Info.plist" CFBundleExecutable 2>/dev/null || echo "")
    BINARY_PATH="$APP_DIR/$EXEC_NAME"
fi
[ -f "$BINARY_PATH" ] || error "Không tìm thấy binary: $BINARY_PATH"
info "Binary: $(basename "$BINARY_PATH")"

# ── Liệt kê dylib đã có (mod menu) ─────────────────────────
info "Dylibs đã có trong IPA:"
FRAMEWORKS_DIR="$APP_DIR/Frameworks"
if [ -d "$FRAMEWORKS_DIR" ]; then
    ls -1 "$FRAMEWORKS_DIR"/*.dylib 2>/dev/null | while read f; do
        echo "  → $(basename "$f")"
    done
else
    echo "  (không có)"
fi

# ── Copy KeyBypass dylib ─────────────────────────────────────
mkdir -p "$FRAMEWORKS_DIR"
DYLIB_NAME=$(basename "$DYLIB_PATH")
cp "$DYLIB_PATH" "$FRAMEWORKS_DIR/$DYLIB_NAME"
info "Copied $DYLIB_NAME → Frameworks/"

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

# ── Xoá code signature ──────────────────────────────────────
rm -rf "$APP_DIR/_CodeSignature"
rm -f "$APP_DIR/embedded.mobileprovision"
info "Removed code signature"

# ── Đóng gói IPA mới ─────────────────────────────────────────
info "Packaging $OUTPUT_IPA..."
cd "$WORK_DIR"
zip -qr "$OLDPWD/$OUTPUT_IPA" Payload
cd "$OLDPWD"

rm -rf "$WORK_DIR"

echo ""
title "═══════════════════════════════════════════════════"
info "✅ DONE: $OUTPUT_IPA"
info "Size: $(du -sh "$OUTPUT_IPA" | cut -f1)"
echo ""
info "Cài đặt bằng:"
info "  • TrollStore (iOS 14-16.6.1)"
info "  • AltStore / Sideloadly"
info "  • ESign / Scarlet"
echo ""
info "KeyBypass sẽ tự động bypass key/license khi mở app."
title "═══════════════════════════════════════════════════"
