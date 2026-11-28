# ESP Locator v1.0 — MiniWorldRoyale

**Dylib ESP định vị nhân vật** cho game MiniWorldRoyale (Unity IL2CPP, iOS arm64).

> ⚠️ **CHỈ ESP** — Vẽ hình vuông quanh nhân vật + khoảng cách. Không aim, không wallhack, không speed hack, không bất kỳ chức năng nào khác.

## 🎮 Target Game
- **Game**: MiniWorldRoyale v1.0.73
- **Bundle**: `com.vn.miniworldroyale.sparkgame`
- **Engine**: Unity IL2CPP (arm64)
- **Binary**: `UnityFramework.framework/UnityFramework`
- **Metadata**: Encrypted (không dùng global-metadata)

## ⚡ Tính năng ESP

| Tính năng | Mô tả |
|-----------|-------|
| **Box ESP** | Hình vuông/chữ nhật quanh nhân vật |
| **Corner Highlights** | 4 góc hộp sáng trắng |
| **Distance** | Hiển thị khoảng cách (mét) |
| **Color by Distance** | Đỏ (<30m) → Vàng (<80m) → Xanh |
| **Snapline** | Đường nối từ chân màn hình tới hộp |
| **Menu UI** | Thanh ngang ở top, 7 tab tuỳ chỉnh |

## 📱 Menu UI (ngang)

```
┌──────────────────────────────────────────────┐
│ ☰  ESP LOCATOR          Entities: 12  FPS: 60│
│    MiniWorldRoyale                            │
├──────────────────────────────────────────────┤
│ ⚡MAIN │ ◻BOX │ ╲LINE │ 📏DIST │ 🎨COLOR │ ...│
├──────────────────────────────────────────────┤
│  ESP Enabled        [ON ]                     │
│  Show Box           [ON ]                     │
│  Show Distance      [ON ]                     │
│  Show Name          [OFF]                     │
│  Show Snapline      [OFF]                     │
└──────────────────────────────────────────────┘
```

7 tab: **MAIN** • **BOX** • **LINE** • **DISTANCE** • **COLOR** • **SCAN** • **INFO**

## 🏗 Kiến trúc

```
Direct Offset Hooking (không cần global-metadata)
    ↓
UnityFramework base + offset → function pointer
    ↓
Camera.main → WorldToScreenPoint → ESP Box
    ↓
CoreGraphics overlay (60fps CADisplayLink)
```

## 📂 Cấu trúc

```
src/
├── main.mm              ← Entry point
├── offsets.h             ← MiniWorldRoyale offset bảng (thực tế)
├── unity_engine.h/mm    ← Unity API (direct offset call)
├── il2cpp_api.h          ← IL2CPP types
├── il2cpp_bridge.h/mm   ← IL2CPP runtime (cho FindObjectsOfType)
├── esp_engine.h/mm      ← Quét entity + tính toạ độ
├── esp_overlay.h/mm     ← Vẽ ESP boxes + corner + snapline
├── esp_menu.h/mm        ← Menu UI ngang (7 tab, toggle, slider)
├── esp_config.h/mm      ← Config JSON runtime
└── math_utils.h         ← Vector/Matrix math
scripts/
└── inject.sh            ← Inject dylib vào IPA
```

## 🔧 Offset chính (MiniWorldRoyale v1.0.73)

| API | Offset |
|-----|--------|
| Camera::get_main | 0xC557AC |
| Camera::WorldToScreenPoint_Injected | 0xC55694 |
| Camera::get_pixelWidth | 0xC554B4 |
| Camera::get_pixelHeight | 0xC554C8 |
| Transform::get_position_Injected | 0xC5AB58 |
| Component::get_transform | 0xC5985C |
| Component::get_gameObject | 0xC59870 |
| GameObject::get_transform | 0xC599D8 |
| Object::FindObjectsOfType | 0xC59D70 |
| CharacterController::get_height | 0xD44294 |
| Screen::get_width | 0xC55DB0 |

## 📦 Cài đặt

```bash
# Tải ESPLocator-arm64.zip từ Releases
unzip ESPLocator-arm64.zip
chmod +x inject.sh
./inject.sh MiniWorldRoyale.ipa ESPLocator.dylib
# → Tạo: MiniWorldRoyale_ESP.ipa
```

Cài qua **TrollStore** / **AltStore** / **Sideloadly** / **ESign**

## ⚙ Config

Sửa `esp_config.json` để tuỳ chỉnh target class, màu sắc, khoảng cách, v.v.
Config tự tạo tại `Documents/esp_config.json` lần đầu chạy.

## 🔄 Build

- **GitHub Actions**: Push → tự build → artifact + release
- **Auto-retry**: Nếu fail → retry mỗi 30 phút
- **Local**: `make` (cần macOS + Xcode)

## License
MIT
