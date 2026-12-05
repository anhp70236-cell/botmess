// hook_arm64.h — inline hook ARM64 toi gian (16 byte patch + trampoline)
#pragma once
#include <cstdint>
#include <cstddef>

// Cai hook: ghi de 16 byte dau cua target bang nhay tuyet doi sang replacement.
// Tra ve con tro trampoline (goi duoc nhu ham goc) hoac nullptr neu that bai.
void* HookInstall(void* target, void* replacement);

// Ghi de byte truc tiep (tu dong mo quyen trang).
bool PatchBytes(void* addr, const void* data, size_t len);

// Bien ham thanh `return;` / `return 0;` (chi dung cho ham void hoac ham tra ve con tro)
bool PatchRet(void* addr);
