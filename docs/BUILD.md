# BUILD — từ source ra .dylib / .deb

## 0. Đưa lên GitHub (đường dẫn chuẩn)

⚠️ **Quan trọng nhất**: `.github` phải nằm ở **gốc repo**. Nếu bạn bỏ nguyên folder
`mwre-esp/` vào GitHub thì workflow **không chạy** (GitHub chỉ đọc `.github/workflows/` ở root).

Cấu trúc repo đúng:

```
ten-repo/
├── .github/
│   └── workflows/
│       └── build.yml        <- bắt buộc đúng path này
├── Makefile
├── control
├── MWREESP.plist
├── README.md
├── include/
│   └── mwre/
│       ├── hook_arm64.h
│       ├── il2cpp.h
│       ├── math.h
│       └── offsets_fallback.h
├── src/
│   ├── main.mm
│   ├── stealth.mm
│   ├── il2cpp.mm
│   ├── esp.mm
│   ├── overlay.mm
│   ├── menu.mm
│   ├── config.mm
│   └── hook_arm64.mm
├── docs/
├── tools/
└── server/          (web hub, không cần cho build dylib)
```

Các bước:

1. Vào `github.com/new` → tạo repo **Private** (đừng public, dễ bị report).
2. Mở repo → **Add file → Upload files** → kéo **nội dung bên trong** `mwre-esp/`
   (tức là kéo cả folder `.github`, `src`, `include`, `Makefile`, `control`… vào),
   **không** kéo folder cha `mwre-esp`.
3. Commit.
4. Vào tab **Actions** → nếu hiện nút "I understand my workflows, go ahead and enable them" thì bấm.
   Workflow `build` tự chạy (hoặc bấm **Run workflow**).
5. Chờ ~5–10 phút → mở run vừa xong → mục **Artifacts** → tải `MWREESP`.
6. Trong đó có:
   - `MWREESP.dylib` — file để sideload / nhét vào IPA
   - `com.mwre.esp_1.0.74_iphoneos-arm.deb` — máy JB rootful
   - `com.mwre.esp_1.0.74_iphoneos-arm64.deb` — máy JB rootless (Dopamine/palera1n)

Workflow build 2 bản (rootful + rootless). Nếu bản rootful fail, job vẫn cố build
`ARCHS=arm64` rồi mới báo lỗi, và chỉ fail khi **không có** file dylib.

## 1. Build trên máy Mac (nếu không dùng GitHub)

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/theos/theos/master/bin/install-theos)"
export THEOS=~/theos

cd mwre-esp
make clean
make package FINALPACKAGE=1 DEBUG=0
```

Kết quả:
```
packages/com.mwre.esp_1.0.74_iphoneos-arm.deb
.theos/_/Library/MobileSubstrate/DynamicLibraries/MWREESP.dylib
```

Rootless: thêm `THEOS_PACKAGE_SCHEME=rootless` (đường dẫn thành `/var/jb/Library/...`,
control arch `iphoneos-arm64`).

## 2. Lỗi hay gặp

| Lỗi | Xử lý |
|---|---|
| `error: THEOS not set` | `export THEOS=~/theos` |
| `'UIKit/UIKit.h' file not found` | chưa có Xcode CLT: `xcode-select --install` |
| `ld: framework not found X` | thêm `X` vào `MWREESP_FRAMEWORKS` |
| `arm64e` fail | đổi `ARCHS := arm64` trong Makefile |
| `undefined symbol _il2cpp_...` | bình thường — đã có `-undefined dynamic_lookup` |

## 3. Kiểm tra bundle id trước khi cài

`MWREESP.plist` đang lọc theo 2 kiểu (bundle id hoặc tên executable). Nếu cài xong
mà **không thấy menu**, gần như chắc là sai bundle id. Lấy id thật bằng 1 trong 2 cách:

- Máy Mac: `plutil -p MiniWorldRoyale.app/Info.plist | grep CFBundleIdentifier`
- Trên máy: dùng Filza vào `Payload/MiniWorldRoyale.app/Info.plist` xem `CFBundleIdentifier`

Rồi sửa file trên máy:

```bash
# rootful
plutil -replace Filter -json '[{"Bundles":["<BUNDLE_ID_THAT>"]}]' \
  /Library/MobileSubstrate/DynamicLibraries/MWREESP.plist
killall -9 SpringBoard
```

## 4. Sideload (máy không jailbreak)

Cần **IPA đã decrypt** (IPA tải App Store bị FairPlay, chèn dylib vào là chết ngay).

```bash
unzip -q MiniWorldRoyale.ipa -d app
cp MWREESP.dylib app/Payload/MiniWorldRoyale.app/
insert_dylib --strip-codesig --inplace \
  @executable_path/MWREESP.dylib \
  app/Payload/MiniWorldRoyale.app/MiniWorldRoyale
ldid -S app/Payload/MiniWorldRoyale.app/MiniWorldRoyale
cd app && zip -qry ../MWREESP.ipa Payload && cd ..
```

Rồi ký `MWREESP.ipa` bằng ESign / Sideloadly / TrollStore.

## 5. Debug trên máy thật

```bash
scp packages/*.deb root@iphone:/var/root/
ssh root@iphone "dpkg -i /var/root/*.deb && killall -9 MiniWorldRoyale"
```

Xem log: Console.app lọc process `MiniWorldRoyale`, tìm `MWRE`.
Muốn log nhanh thì chèn `NSLog(@"[MWRE] ...")` — nhớ gỡ trước khi phát hành.
