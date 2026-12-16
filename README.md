# IL2CPPDumper (iOS arm64 Full Source)

Full source code để build `IL2CPPDumper.dylib` (iOS `arm64`), tiêm vào IPA để xuất toàn bộ class, field offset và method RVA ra `dump.cs`, `script.json`, `summary.txt` rồi nén thành `IL2CPPDump.zip` kèm nút **Chia sẻ ZIP** lưu vào Tệp (Files) trên iPhone.

## Cấu trúc mã nguồn (`src/`)
- `src/safe_mem.hpp`, `src/safe_mem.cpp` — Đọc bộ nhớ an toàn qua `mach_vm_read_overwrite` (không bao giờ gây `EXC_BAD_ACCESS`) và tìm image Mach-O (`UnityFramework` / `libil2cpp`).
- `src/zip_writer.hpp`, `src/zip_writer.cpp` — Nén ZIP streaming bằng `zlib` (tốn ít RAM, xử lý file `dump.cs` + `script.json` lớn).
- `src/mhy_scanner.hpp`, `src/mhy_scanner.cpp` — Tự động quét mã ARM64 của `UnityFramework` trong RAM để trích xuất toàn bộ offset bảng metadata, khoá giải mã chuỗi/struct và bảng RVA cho mọi bản build `MHY\x01` của Petit Planet.
- `src/mhy_dumper.hpp`, `src/mhy_dumper.cpp` — Bộ giải mã `MHY\x01` kèm kiểm tra tự xác thực trước khi dump và cơ chế dự phòng Live RAM Class Walker (không gọi vào hàm nội bộ của `UnityFramework`, chống văng tuyệt đối).
- `src/std_dumper.hpp`, `src/std_dumper.cpp` — Bộ dump cho các IPA Unity IL2CPP chuẩn (tự `il2cpp_thread_attach` trước khi đọc).
- `src/overlay_ui.h`, `src/overlay_ui.mm` — Giao diện menu nổi UIKit (`/start`, thanh tiến trình, thu gọn/kéo thả, `Chia sẻ ZIP` qua `UIActivityViewController`).
- `src/main.mm` — Constructor entrypoint tự cài menu khi app active.
- `Makefile` — Biên dịch toàn bộ project thành `build/IL2CPPDumper.dylib` và ký ad-hoc.

## Cách build
```bash
make
```
Hoặc chạy tự động qua GitHub Actions (`.github/workflows/build.yml`).

## Cách dùng trên iPhone
1. Tiêm `IL2CPPDumper.dylib` vào IPA và cài lên máy.
2. Mở game, bấm **`/start`** trên menu nổi.
3. Khi quét xong (100%), bấm **`Chia sẻ ZIP`** → **Lưu vào Tệp (Save to Files)** để lưu `IL2CPPDump.zip`.
