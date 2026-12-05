# OFFSETS — dump, sinh header, thêm symbol mới

## 1. Format dump

```
Assembly | Class | Kind | Signature | Offset
```

- `Kind = METHOD` → offset là **RVA từ image base** (header). Con trỏ thật = `_dyld_get_image_header(0) + RVA`
- `Kind = FIELD` → offset **từ đầu object**, đã gồm 16 byte header (`Il2CppObject`)
- `Kind = GENERIC_INSTANCE` → RVA của method đã specialize (dùng cho generic như `ACTkDetectorBase<T>`)

## 2. Sinh lại header

```bash
python3 tools/gen_offsets.py \
    offsets_all.txt \
    offsets_generic_instances.txt \
    -o include/mwre/offsets_fallback.h
```

Ra `46/46 symbols` = đủ. Thiếu thì script in tên từng cái.

## 3. Thêm symbol mới

Mở `tools/gen_offsets.py`, thêm 1 dòng vào `WANTED`:

```python
("MTH_NETPLAYER_GET_CAMP", "WildWest.NetControllers.NetPlayer", "METHOD", "string GetFromCampFlag()"),
```

Signature phải **khớp từng ký tự** với dump (kể cả `static `, `void `, tham số). Chạy lại script, rồi trong code:

```cpp
auto fn = (void*(*)(void*))il2c::Method(
    "WildWest.NetControllers", "NetPlayer", "GetFromCampFlag", 0,
    off::MTH_NETPLAYER_GET_CAMP);
```

## 4. Symbol đang dùng

| Nhóm | Symbol | Giá trị |
|---|---|---|
| Camera | `get_main` | 0x6B9E098 |
| Camera | `WorldToScreenPoint(Vector3)` | 0x6B9D8E0 |
| Camera | `get_pixelWidth/Height` | 0x6B9C964 / 0x6B9C9A4 |
| Object | `FindObjectsOfType(Type)` | 0x6BC43D8 |
| Transform | `get_position` | 0x6BF5818 |
| NetPlayer | `GetPlayerName` | 0x390A90C |
| NetPlayer | `IsAiPlayer` | 0x3905864 |
| NetPlayer | `GetTeamId` | 0x390A850 |
| NetPlayer | `IsNetPlayerOwner` | 0x39030D4 |
| NetPlayerBase | `<mTransform>` field | 0x30 |
| DamageableBase | `Health` / `_initHealth` | 0x8C / 0x90 |
| ACTk | `ACTkDetectorBase<T>::OnCheatingDetected` | 0x54EA528 |

Giá trị thật luôn nằm trong `include/mwre/offsets_fallback.h` — file đó là nguồn duy nhất, đừng chép tay.

## 5. Runtime ưu tiên tên, không ưu tiên offset

`il2cpp.mm` làm theo thứ tự:

1. `il2cpp_class_from_name` + `il2cpp_class_get_method_from_name` → lấy `MethodInfo.methodPointer`
2. `il2cpp_class_get_field_from_name` + `il2cpp_field_get_offset`
3. nếu bước 1/2 fail → `image_base + RVA` từ header

Nghĩa là khi game update chỉ đổi offset (không đổi tên), dylib vẫn chạy đúng mà không cần build lại.

## 6. Dump lại khi game lên version

Dùng Il2CppDumper (mode `--no-method-body`), chọn đúng `global-metadata.dat` + `UnityFramework`/binary arm64. Xuất đủ 3 file như bạn đã gửi.
