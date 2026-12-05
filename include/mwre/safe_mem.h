// safe_mem.h - doc bo nho co kiem tra (khong bao gio crash vi con tro rac)
#pragma once
#include <cstddef>
#include <cstdint>

namespace sm {

// >= 0: ok. Tra ve false neu khong doc duoc.
bool Init();

// vung nho [addr, addr+len) co doc duoc khong (cache theo page)
bool CanRead(const void *addr, size_t len);
inline bool CanRead(const void *p) { return CanRead(p, 1); }

bool ReadBytes(const void *addr, void *out, size_t len);

template <typename T>
inline bool ReadAt(const void *addr, T *out) {
    return ReadBytes(addr, out, sizeof(T));
}

// doc field o offset `off` cua object `obj`
template <typename T>
inline bool ReadObj(const void *obj, size_t off, T *out) {
    if (!obj) return false;
    return ReadBytes((const char *)obj + off, out, sizeof(T));
}

bool IsExecutable(const void *addr);

// image (Mach-O) chua il2cpp: base + vung __TEXT
void *ImageBase();
bool ImageReady();
// addr = base + off co nam trong image va dung quyen khong
bool ImageHas(uintptr_t off, size_t len, bool needExec);

}  // namespace sm
