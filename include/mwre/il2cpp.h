// il2cpp.h - truy cap IL2CPP runtime qua API that (khong phu thuoc offset)
#pragma once
#include <cstddef>
#include <cstdint>
#include <string>

#include "math.h"

namespace il2c {

struct Arr {
    void *klass;
    void *monitor;
    void *bounds;
    uint64_t maxLen;
    void *vec[1];
};

bool Resolve();     // tim export il2cpp_* + image base
bool ApiOk();       // du API de chay
void *Sym(const char *name);
void *Base();

// --- class / method / field ---
void *Class(const char *ns, const char *name);
void *Method(void *klass, const char *name, int argc);   // con tro ham (da kiem tra)
void *MethodRva(uint64_t rva);                            // base+rva neu nam trong __TEXT

// offset field tinh tu dau object; (size_t)-1 neu khong tim thay
size_t FieldOffset(void *klass, const char *name);

// Reflection type (System.Type) da root GC - dung cho FindObjectsOfType / GetComponent
void *TypeObj(void *klass);

// --- tien ich ---
std::string Str(void *monoString);
void *ArrAt(void *arr, int i);
int ArrLen(void *arr);
void AttachThread();

}  // namespace il2c
