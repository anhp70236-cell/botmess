# TIÊM DYLIB VÀO IPA — hướng dẫn thật

Trả lời ngắn: **được**. Dylib này tiêm vào IPA rồi ký lại là chạy, không cần jailbreak,
không cần CydiaSubstrate. Dưới đây là lý do (đã kiểm tra trên chính file build) và
từng bước làm.

---

## 1. Vì sao dylib này tiêm được (kiểm tra thật, không đoán)

| Hạng mục | Kết quả kiểm tra |
|---|---|
| Loại file | Mach-O 64-bit **arm64** dynamically linked shared library |
| MinOS | **15.0** |
| Thư viện phụ thuộc | UIKit, Foundation, CoreFoundation, QuartzCore, CoreGraphics, `/usr/lib/libobjc.A.dylib` — **toàn bộ là framework của Apple** |
| CydiaSubstrate / libhooker / ellekit | **KHÔNG có** trong bảng symbol. Hook dùng inline hook tự viết (`src/hook_arm64.mm`) |
| Điểm vào | `__attribute__((constructor))` trong `src/main.mm` → dyld tự gọi khi load, **không cần substrate** |
| Lọc bundle id trong code | **Không có** → không cần sửa gì theo bundle id |

Hệ quả:

- `MWREESP.plist` (Filter Bundles/Executables) **chỉ có tác dụng với máy jailbreak**
  (MobileSubstrate đọc file này). Chế độ tiêm IPA **bỏ qua** nó hoàn toàn.
- Vì vậy bạn **không cần biết bundle id thật** của game để tiêm. Cứ tiêm vào binary chính.

---

## 2. Điều kiện bắt buộc

1. **IPA đã decrypt.** IPA tải từ App Store bị FairPlay mã hoá — tiêm vào là chết ngay
   (`dyld: encrypted` / crash lúc mở). Phải dùng IPA đã giải mã (từ máy đã JB, hoặc tool
   decrypt mà bạn đang có).
2. **iOS ≥ 15.0** trên máy cài (dylib minos 15.0).
3. **Ký lại toàn bộ nested code** bằng cùng 1 cert. Xoá `_CodeSignature` cũ.
4. Dylib phải nằm ở **gốc `<App>.app/`** và load command là
   `@executable_path/MWREESP.dylib`.

---

## 3. Cách A — ESign (dễ nhất, làm ngay trên iPhone)

1. Mở ESign → **Sign** → chọn file IPA (bản đã decrypt).
2. Kéo xuống phần **Inject dylib** / **Insert dylib** → chọn `MWREESP.dylib`.
3. Kiểm tra lại: **Remove existing signature** phải ON (để ESign ký lại hết).
4. Bấm **Sign** → cài bản vừa ký.
5. Mở game → vào trận → nút tròn nổi hiện góc phải.

Nếu ESign bản của bạn không có mục inject: dùng Cách B rồi đưa IPA đã tiêm vào ESign ký.

---

## 4. Cách B — script có sẵn trong bộ này (PC / Mac / Linux)

```bash
python3 inject_ipa.py GameDecrypted.ipa --dylib MWREESP.dylib --out Game-mod.ipa
```

Script tự: giải nén → đọc `Info.plist` lấy `CFBundleExecutable` → copy dylib vào `.app/`
→ chèn `LC_LOAD_DYLIB` → xoá `_CodeSignature` cũ → đóng gói lại IPA.

Kết quả in ra kiểu:

```
      bundle id : com.xxx.xxx
      executable: MiniWorldRoyale
  + da chen LC_LOAD_DYLIB @executable_path/MWREESP.dylib
OK -> Game-mod.ipa
```

Rồi mang `Game-mod.ipa` đi ký (ESign / Sideloadly / TrollStore).

Không có Python? Dùng `inject_dylib.py` (chỉ chèn load command vào 1 binary) hoặc
trên macOS:

```bash
insert_dylib --strip-codesig --inplace @executable_path/MWREESP.dylib \
  Payload/MiniWorldRoyale.app/MiniWorldRoyale
ldid -S Payload/MiniWorldRoyale.app/MiniWorldRoyale
```

---

## 5. Cách C — TrollStore (nếu máy hỗ trợ)

iOS 14.0–16.6.1 (và 17.0) có thể dùng TrollStore: cài thẳng IPA đã tiêm, **không bị revoke**,
không cần cert. Đây là đường ổn định nhất cho máy không jailbreak.
Sau khi cài, vào TrollStore → app → bật **Enable JIT** nếu cần.

---

## 6. Kiểm tra dylib đã load chưa

- Mac: `otool -L Payload/MiniWorldRoyale.app/MiniWorldRoyale | grep MWRE` → thấy dòng
  `@executable_path/MWREESP.dylib`.
- Trên máy: mở Console.app (hoặc dùng app xem log), lọc process `MiniWorldRoyale`,
  tìm chuỗi `MWRE`.
- Không thấy menu mà game vẫn chạy bình thường = dylib chưa load (sai load path,
  hoặc ký nested code lỗi). Không thấy menu và game **crash ngay** = IPA chưa decrypt,
  hoặc kiến trúc sai, hoặc minos thấp hơn 15.

---

## 7. Nói thẳng về chỗ khác nhau giữa JB và không JB

Cái này quan trọng, đừng bỏ qua:

- **ESP (đọc vị trí, vẽ box/tên/máu/bot)** = chỉ **đọc** bộ nhớ → chạy như nhau ở cả 2 môi trường.
- **Patch ACTk (anti-cheat)** và **hook libc** (ẩn dấu jailbreak, ẩn dylib, chặn
  `DYLD_INSERT_LIBRARIES`) = phải **ghi vào trang code**. Trên máy **không jailbreak**,
  iOS có thể từ chối `vm_protect` → patch **âm thầm không có tác dụng** (code đã kiểm tra
  return value, nên **không crash**, chỉ là không patch được).
- Muốn anti-cheat patch ăn chắc: **jailbreak** (Dopamine / palera1n) + cài `.deb`.
- Và nói cho rõ: **không có "không bao giờ bị phát hiện"**. ESP chỉ đọc nên số liệu server
  không lệch, nhưng hành vi (prefire, xuyên tường, ngắm xuyên map) vẫn bị report tay và
  model server bắt. Test acc phụ trước.

---

## 8. Lỗi thường gặp

| Hiện tượng | Nguyên nhân |
|---|---|
| Cài xong mở là văng | IPA chưa decrypt (FairPlay) |
| Cài không được / "integrity could not be verified" | Chưa ký lại nested code, hoặc cert hết hạn |
| Vào game không có menu, game vẫn chạy | Dylib không load: sai load path, hoặc chưa copy dylib vào `.app/` |
| Có menu nhưng box không hiện | Sai offset (game update), hoặc đang ở lobby chứ chưa vào trận |
| Máy iOS < 15 | Dylib minos 15.0 → không load được, phải build lại minos thấp hơn |
| Vào trận 1–2s sau menu mới hiện | Bình thường: code chờ Unity + key window |

---

## 9. Lưu ý

- Update game từ App Store sẽ **ghi đè** bản đã tiêm — phải tiêm lại.
- Đừng chia sẻ IPA đã ký công khai, cert của bạn bị thu hồi là mất cả bộ.
- Bản `.deb` trong bộ này chỉ dùng cho máy jailbreak, đừng cài lẫn với bản IPA.
