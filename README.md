# ESP Locator v1.0

**Dylib ESP định vị nhân vật** cho game Unity IL2CPP trên iOS.  
Vẽ **hình vuông (box)** quanh nhân vật + hiển thị khoảng cách.

> ⚠️ **Chỉ có chức năng ESP** — không aim, không wallhack xuyên tường, không speed hack, không bất kỳ chức năng nào khác.

## Cách hoạt động

```
Game load → Dylib inject → Resolve IL2CPP API → Tìm Camera + Player objects
→ World-to-Screen projection → Vẽ hộp ESP lên transparent overlay (60fps)
```

1. Dylib tự động khởi tạo khi được load vào process game
2. Resolve IL2CPP runtime API bằng `dlsym` (hỗ trợ Unity 2019 – 2023)
3. Tìm tất cả nhân vật qua `FindObjectsOfType`
4. Lấy vị trí world → chuyển sang toạ độ màn hình qua `Camera.WorldToScreenPoint`
5. Vẽ hộp ESP trên transparent `UIWindow` overlay bằng Core Graphics

## Cài đặt & Sử dụng

### 1. Tải dylib
Tải `ESPLocator-arm64.zip` từ tab **[Releases](../../releases)** hoặc **[Actions](../../actions)**.

### 2. Inject vào IPA game

```bash
# Giải nén
unzip ESPLocator-arm64.zip

# Inject vào IPA game
chmod +x inject.sh
./inject.sh GameName.ipa ESPLocator.dylib

# → Tạo ra: GameName_ESP.ipa
```

### 3. Cài IPA
Cài `GameName_ESP.ipa` qua:
- **TrollStore** (iOS 14 – 16.6.1)
- **AltStore** / **Sideloadly**
- **ESign** / **Scarlet**

### 4. Chỉnh cấu hình (tuỳ chọn)
Sửa file `esp_config.json` trước khi inject, hoặc đặt vào `Documents/esp_config.json` trong app:

| Tham số | Mặc định | Mô tả |
|---------|----------|-------|
| `targetClassName` | `"Player"` | Tên class nhân vật trong game |
| `targetNamespace` | `""` | Namespace (thường để trống) |
| `targetAssembly` | `"Assembly-CSharp"` | Tên assembly chứa class |
| `boxColorR/G/B/A` | `0,1,0,1` | Màu hộp RGBA (mặc định: xanh lá) |
| `lineWidth` | `2.0` | Độ dày đường kẻ |
| `characterHeight` | `2.0` | Chiều cao nhân vật (Unity units) |
| `boxWidthRatio` | `0.6` | Tỷ lệ rộng/cao hộp |
| `maxDistance` | `300` | Khoảng cách tối đa hiển thị (m) |
| `showDistance` | `true` | Hiện số mét dưới hộp |
| `showName` | `false` | Hiện tên object |
| `scanInterval` | `0.2` | Giây giữa mỗi lần quét (tiết kiệm CPU) |

## Cấu trúc project

```
src/
├── main.mm              ← Entry point (constructor)
├── il2cpp_api.h         ← IL2CPP type definitions
├── il2cpp_bridge.h/mm   ← Resolve IL2CPP functions (dlsym)
├── unity_engine.h/mm    ← Unity Camera/Transform/GameObject wrapper
├── esp_engine.h/mm      ← Quét entity + tính toạ độ ESP
├── esp_overlay.h/mm     ← Vẽ hộp trên transparent overlay
├── esp_config.h/mm      ← Load config từ JSON
└── math_utils.h         ← Vector/Matrix math
scripts/
└── inject.sh            ← Script inject dylib vào IPA
esp_config.json          ← Config mặc định
Makefile                 ← Build local (macOS + Xcode)
.github/workflows/
└── build.yml            ← GitHub Actions auto-build + retry
```

## Build

### GitHub Actions (tự động)
Push lên `main` → tự động build → artifact + release.  
Nếu build fail (hết runner...), tự retry mỗi 30 phút.

### Build local (macOS)
```bash
make          # Build dylib
make clean    # Xoá build
make inject IPA=game.ipa   # Build + inject
```

## Yêu cầu
- **Target**: Game Unity IL2CPP trên iOS (arm64)
- **iOS**: 14.0+
- **Build**: macOS + Xcode 15+ (hoặc GitHub Actions)
- **Inject tools**: `insert_dylib` hoặc `optool`

## Lưu ý
- Nếu game dùng tên class khác cho nhân vật, cần sửa `targetClassName` trong config
- Dylib tự thử 10+ tên class phổ biến nếu tên chính không tìm thấy
- Overlay không chặn touch — game vẫn chơi bình thường
- Config được tạo tự động tại `Documents/esp_config.json` lần đầu chạy

## License
MIT
