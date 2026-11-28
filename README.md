# KeyBypass v2.0 — Universal Mod Menu Key/License Bypass

> **arm64 iOS dylib** — Vượt qua cơ chế bắt nhập key/license của các mod menu đã được tiêm vào IPA.

## Tính năng

Dylib này tự động bypass các dạng key/license protection phổ biến:

| Layer | Mô tả |
|-------|-------|
| 🌐 **Network** | Chặn request verify key gửi lên server, trả response giả "success" |
| 💾 **UserDefaults** | Fake stored key/license status trong NSUserDefaults |
| 🖥️ **UI Interceptor** | Tự động dismiss alert/overlay nhập key |
| 🔍 **UI Scanner** | Quét và xoá blocking views liên tục trong 2 phút đầu |
| ⚙️ **Runtime Patcher** | Scan tất cả ObjC classes, patch methods xác thực → return YES |

## Hỗ trợ bypass

- ✅ UIAlertController nhập key (tự động dismiss + trigger OK handler)
- ✅ Custom UIViewController overlay chặn toàn màn hình
- ✅ Server-side key verification (NSURLSession / NSURLConnection)
- ✅ NSUserDefaults stored license status
- ✅ ObjC runtime verification methods (isActivated, isVerified, checkKey...)
- ✅ DNS-based verification (intercept tại network layer)
- ✅ Custom UIWindow overlay

## Cách dùng

### 1. Tải dylib

Tải `KeyBypass-arm64.zip` từ [Releases](../../releases).

### 2. Inject vào IPA

```bash
# Cần IPA đã có mod menu bên trong
./inject.sh GameModded.ipa KeyBypass.dylib
```

Output: `GameModded_Bypass.ipa`

### 3. Cài đặt

Cài IPA bằng:
- **TrollStore** (iOS 14-16.6.1)
- **AltStore** / **Sideloadly**
- **ESign** / **Scarlet**

### 4. Sử dụng

Mở app → KeyBypass tự động:
1. Chặn network verify → trả success
2. Fake UserDefaults key status
3. Dismiss/xoá alert nhập key
4. Patch runtime verification methods
5. Quét & xoá blocking overlay views

**Không cần nhập key — menu mod hiển thị bình thường.**

## Build

### GitHub Actions (tự động)

Push code → workflow tự build trên macOS runner → release dylib.

### Local build (cần macOS + Xcode)

```bash
make          # Build dylib
make clean    # Xoá build
make inject IPA=game.ipa  # Inject vào IPA
```

## Cấu trúc source

```
src/
├── bypass.h           # Header: logging, swizzle, pattern matching
├── main.mm            # Entry point: constructor + init thread
├── bypass_hooks.mm    # System hooks: network, UI, UserDefaults
└── bypass_scanner.mm  # Runtime class scanner + UI view scanner
```

## Lưu ý

- Dylib chỉ hoạt động khi **sideload** (TrollStore, AltStore, ESign...)
- **Không hoạt động** khi ký lên signing service/server của bên thứ 3
- Cần inject **SAU** mod menu dylib (inject.sh tự xử lý thứ tự)

## License

Private — chỉ sử dụng cá nhân.
