# STATUS - MWRE ESP (Mini World Royale 1.0.74)

## Build hien tai: 1.0.74-r3 (2025-12-05)

### Da lam
- Offset: tools/gen_offsets.py doc 3 file dump -> include/mwre/offsets_fallback.h (46/46 symbol khop).
- ESP: box 2D, ten, khoang cach, thanh mau, line, vong FOV, tag BOT (IsAiPlayer), dong doi mau xanh, slider 30-800 m.
- Menu: doi sang kieu HUD nhu video tham khao (nut tron gradient + panel blur + 3 tab ESP / AIM / CAI DAT), luu cai dat.
- Antiban: hook stat/lstat/access/fopen/opendir, an dylib khoi dyld image list, chan DYLD_INSERT_LIBRARIES, xoa P_TRACED, patch 6 diem StartDetection + OnCheatingDetected cua ACTk, jitter 70-140 ms, panic 3 ngon, chan chup man hinh.
- Server Go (web hub nhap key + 4 buoc) da build: dist/mwre-server-linux-amd64, -arm64.

### Da kiem tra that
- Bien dich 9/9 file .mm/.cpp bang clang cua toolchain iOS (zig cc, -target aarch64-ios): 0 error.
- Trong qua trinh do da sua 3 loi that: include lap namespace trong esp.mm, thieu include <string> trong menu.mm, patch stealth.mm khong ap dung (script abort truoc khi ghi file).

### Chua lam duoc o day
- Link ra .dylib: linker MachO cua zig trong sandbox crash (segfault) khi link du symbol.
  => Build bang GitHub Actions (.github/workflows/build.yml) hoac Theos tren macOS.
- Chua co IPA decrypted / bundle ID that cua game.

### Lan sau
- Build Actions -> lay .dylib + .deb, test tren may that, tinh chinh head offset / scale box theo do phan giai.
