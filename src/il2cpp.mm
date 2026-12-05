// il2cpp.mm - resolver v1.1.0
// Nguyen tac: chi dung API that (dlsym). Offset chi la fallback va CHI dung khi
// dia chi do nam trong __TEXT cua image - khong bao gio "doan" bang image[0].
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>

#include <string>
#include <vector>

#include "mwre/il2cpp.h"
#include "mwre/log.h"
#include "mwre/safe_mem.h"

namespace il2c {

typedef void *(*fn_domain_get)();
typedef const void **(*fn_domain_get_assemblies)(void *, size_t *);
typedef void *(*fn_assembly_get_image)(const void *);
typedef const char *(*fn_image_get_name)(void *);
typedef void *(*fn_class_from_name)(void *, const char *, const char *);
typedef void *(*fn_class_get_method_from_name)(void *, const char *, int);
typedef void *(*fn_class_get_field_from_name)(void *, const char *);
typedef size_t (*fn_field_get_offset)(void *);
typedef void *(*fn_class_get_type)(void *);
typedef void *(*fn_class_get_parent)(void *);
typedef void *(*fn_type_get_object)(const void *);
typedef uint32_t (*fn_gchandle_new)(void *, bool);
typedef void *(*fn_gchandle_get_target)(uint32_t);
typedef void *(*fn_thread_attach)(void *);

static fn_domain_get pDomainGet = nullptr;
static fn_domain_get_assemblies pGetAssemblies = nullptr;
static fn_assembly_get_image pAssemblyImage = nullptr;
static fn_image_get_name pImageName = nullptr;
static fn_class_from_name pClassFromName = nullptr;
static fn_class_get_method_from_name pMethodFromName = nullptr;
static fn_class_get_field_from_name pFieldFromName = nullptr;
static fn_field_get_offset pFieldOffset = nullptr;
static fn_class_get_type pClassGetType = nullptr;
static fn_class_get_parent pClassGetParent = nullptr;
static fn_type_get_object pTypeGetObject = nullptr;
static fn_gchandle_new pGCHandleNew = nullptr;
static fn_gchandle_get_target pGCHandleTarget = nullptr;
static fn_thread_attach pThreadAttach = nullptr;

static bool g_ok = false;
static bool g_tried = false;
static void *g_base = nullptr;

// MethodInfo header: methodPointer la con tro dau tien
struct MethodInfoHead { void *ptr; };

static void *sym(const char *n) { return dlsym(RTLD_DEFAULT, n); }

bool Resolve() {
    if (g_ok) return true;
    g_tried = true;

    sm::Init();
    g_base = sm::ImageBase();

    pDomainGet       = (fn_domain_get)sym("il2cpp_domain_get");
    pGetAssemblies   = (fn_domain_get_assemblies)sym("il2cpp_domain_get_assemblies");
    pAssemblyImage   = (fn_assembly_get_image)sym("il2cpp_assembly_get_image");
    pImageName       = (fn_image_get_name)sym("il2cpp_image_get_name");
    pClassFromName   = (fn_class_from_name)sym("il2cpp_class_from_name");
    pMethodFromName  = (fn_class_get_method_from_name)sym("il2cpp_class_get_method_from_name");
    pFieldFromName   = (fn_class_get_field_from_name)sym("il2cpp_class_get_field_from_name");
    pFieldOffset     = (fn_field_get_offset)sym("il2cpp_field_get_offset");
    pClassGetType    = (fn_class_get_type)sym("il2cpp_class_get_type");
    pClassGetParent  = (fn_class_get_parent)sym("il2cpp_class_get_parent");
    pTypeGetObject   = (fn_type_get_object)sym("il2cpp_type_get_object");
    pGCHandleNew     = (fn_gchandle_new)sym("il2cpp_gchandle_new");
    pGCHandleTarget  = (fn_gchandle_get_target)sym("il2cpp_gchandle_get_target");
    pThreadAttach    = (fn_thread_attach)sym("il2cpp_thread_attach");

    g_ok = pDomainGet && pGetAssemblies && pAssemblyImage && pClassFromName &&
           pMethodFromName && pClassGetType && pTypeGetObject;

    mwlog("il2c:resolve ok=%d base=%p api=%d", (int)g_ok, g_base, (int)(pFieldOffset != nullptr));
    return g_ok;
}

bool ApiOk() { return g_ok; }
void *Sym(const char *name) { return name ? dlsym(RTLD_DEFAULT, name) : nullptr; }
void *Base() { return g_base; }

void AttachThread() {
    if (!pThreadAttach || !pDomainGet) return;
    void *d = pDomainGet();
    if (d) pThreadAttach(d);
}

void *Class(const char *ns, const char *name) {
    if (!g_ok || !name) return nullptr;
    void *domain = pDomainGet();
    if (!domain) return nullptr;
    size_t n = 0;
    const void **asms = pGetAssemblies(domain, &n);
    if (!asms || n == 0 || n > 4096) return nullptr;
    for (size_t i = 0; i < n; i++) {
        void *img = pAssemblyImage(asms[i]);
        if (!img) continue;
        void *k = pClassFromName(img, ns, name);
        if (k) return k;
    }
    return nullptr;
}

static bool executablePtr(void *p) {
    if (!p) return false;
    // chi nhan con tro nam trong vung co quyen thuc thi
    return sm::IsExecutable(p);
}

void *Method(void *klass, const char *name, int argc) {
    if (!g_ok || !klass || !name) return nullptr;

    // tim tren chinh class roi len cac lop cha (class_get_method_from_name khong tu len)
    void *k = klass;
    for (int depth = 0; k && depth < 12; depth++) {
        void *mi = pMethodFromName(k, name, argc);
        if (mi) {
            MethodInfoHead h{};
            if (!sm::ReadAt(mi, &h)) return nullptr;
            if (executablePtr(h.ptr)) return h.ptr;
            return nullptr;
        }
        if (!pClassGetParent) break;
        k = pClassGetParent(k);
    }
    return nullptr;
}

void *MethodRva(uint64_t rva) {
    if (!g_base || rva == 0) return nullptr;
    if (!sm::ImageHas((uintptr_t)rva, 4, true)) return nullptr;   // chi trong __TEXT
    return (void *)((uintptr_t)g_base + rva);
}

size_t FieldOffset(void *klass, const char *name) {
    if (!g_ok || !klass || !name) return (size_t)-1;
    void *k = klass;
    for (int depth = 0; k && depth < 12; depth++) {
        void *f = pFieldFromName ? pFieldFromName(k, name) : nullptr;
        if (f && pFieldOffset) {
            size_t off = pFieldOffset(f);
            if (off > 0x10 && off < 0x4000) return off;
        }
        if (!pClassGetParent) break;
        k = pClassGetParent(k);
    }
    return (size_t)-1;
}

// --- reflection type, root bang GC handle de khong bi GC thu hoi ---
struct TypeSlot { void *klass; uint32_t handle; };
static TypeSlot g_slots[16];
static int g_nslot = 0;

void *TypeObj(void *klass) {
    if (!g_ok || !klass || !pGCHandleNew) return nullptr;

    for (int i = 0; i < g_nslot; i++) {
        if (g_slots[i].klass == klass) {
            void *t = pGCHandleTarget ? pGCHandleTarget(g_slots[i].handle) : nullptr;
            if (t) return t;
            g_slots[i].klass = nullptr;
        }
    }
    void *type = pClassGetType(klass);
    if (!type) return nullptr;
    void *obj = pTypeGetObject(type);
    if (!obj) return nullptr;
    uint32_t h = pGCHandleNew(obj, true);
    if (h == 0) return nullptr;
    if (g_nslot < 15) {
        g_slots[g_nslot].klass = klass;
        g_slots[g_nslot].handle = h;
        g_nslot++;
    }
    return obj;
}

std::string Str(void *s) {
    if (!s || !sm::CanRead(s, 0x14)) return std::string();
    int32_t len = 0;
    if (!sm::ReadObj(s, 0x10, &len)) return std::string();
    if (len <= 0 || len > 256) return std::string();
    std::string out;
    out.reserve((size_t)len);
    const uint16_t *p = (const uint16_t *)((const char *)s + 0x14);
    if (!sm::CanRead(p, (size_t)len * 2)) return std::string();
    for (int i = 0; i < len; i++) {
        uint16_t c = p[i];
        if (c < 0x80) {
            if (c == 0 || c == '\n' || c == '\r') break;
            out.push_back((char)c);
        } else if (c < 0x800) {
            out.push_back((char)(0xC0 | (c >> 6)));
            out.push_back((char)(0x80 | (c & 0x3F)));
        } else {
            out.push_back((char)(0xE0 | (c >> 12)));
            out.push_back((char)(0x80 | ((c >> 6) & 0x3F)));
            out.push_back((char)(0x80 | (c & 0x3F)));
        }
    }
    return out;
}

int ArrLen(void *arr) {
    if (!arr) return 0;
    uint64_t n = 0;
    if (!sm::ReadObj(arr, offsetof(Arr, maxLen), &n)) return 0;
    if (n == 0 || n > 4096) return 0;
    return (int)n;
}

void *ArrAt(void *arr, int i) {
    if (!arr || i < 0) return nullptr;
    int n = ArrLen(arr);
    if (i >= n) return nullptr;
    void *p = nullptr;
    if (!sm::ReadObj(arr, offsetof(Arr, vec) + (size_t)i * sizeof(void *), &p)) return nullptr;
    return p;
}

}  // namespace il2c
