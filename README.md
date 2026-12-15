# IL2CPPDumper.dylib (iOS arm64)

Dylib tiêm vào IPA iOS để dump toàn bộ class, field offset và method RVA/offset khi game chạy, xuất ra `dump.cs`, `script.json`, `summary.txt` và nén thành `IL2CPPDump.zip` kèm nút **Chia sẻ ZIP** ngay trong game.

## Hỗ trợ
- **Petit Planet (`com.HoYoverse.Planet` / `MHY01`):** Tự động giải quyết trường hợp `UnityFramework` bị strip `il2cpp_*` symbols và `global-metadata.dat` dùng định dạng `MHY\x01`, đọc trực tiếp bảng `s_TypeInfoDefinitionTable` (`528,630` classes) và tự calibrate offset `Il2CppClass` / `MethodInfo` / `FieldInfo` an toàn qua `mach_vm_read_overwrite`.
- **Các IPA Unity IL2CPP chuẩn khác:** Tự động dùng IL2CPP C API (`il2cpp_domain_get`, `il2cpp_domain_get_assemblies`, v.v.).

## Cách dùng
1. Tiêm `IL2CPPDumper.dylib` vào IPA (bằng Sideloadly / ESign / Feather / `insert_dylib` + ký lại IPA).
2. Mở game, menu nổi **IL2CPP Dumper** sẽ hiện ở góc màn hình.
3. Vào game xong bấm **`/start`** để quét toàn bộ class & offset.
4. Khi hoàn tất, bấm **`Chia sẻ ZIP`** để lưu `IL2CPPDump.zip` ra Tệp (Files).
