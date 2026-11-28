/*
 * il2cpp_api.h — ESP Locator
 * Khai báo kiểu dữ liệu và function-pointer cho IL2CPP runtime API.
 * Tương thích IL2CPP Unity 2019 – 2023.
 */

#ifndef IL2CPP_API_H
#define IL2CPP_API_H

#include <cstdint>
#include <cstddef>

/* ── Opaque forward declarations ─────────────────────────────── */
typedef struct Il2CppDomain    Il2CppDomain;
typedef struct Il2CppAssembly  Il2CppAssembly;
typedef struct Il2CppImage     Il2CppImage;
typedef struct Il2CppClass     Il2CppClass;
typedef struct Il2CppType      Il2CppType;
typedef struct Il2CppObject    Il2CppObject;
typedef struct Il2CppString    Il2CppString;
typedef struct Il2CppArray     Il2CppArray;
typedef struct Il2CppException Il2CppException;

/* ── MethodInfo — first field is always the function pointer ── */
typedef struct MethodInfo {
    void*           methodPointer;    /* callable function pointer */
    void*           invoker_method;
    const char*     name;
    Il2CppClass*    klass;
    const Il2CppType* return_type;
    const void*     parameters;
    /* ... thêm các field khác tuỳ phiên bản IL2CPP,
       ta chỉ cần methodPointer + name */
} MethodInfo;

/* ── Il2CppObject layout ──────────────────────────────────────── */
#ifndef IL2CPP_OBJECT_DEFINED
#define IL2CPP_OBJECT_DEFINED
struct Il2CppObject {
    void* klass;   /* Il2CppClass* */
    void* monitor;
};
#endif

/* ── Il2CppString layout ──────────────────────────────────────── */
#ifndef IL2CPP_STRING_DEFINED
#define IL2CPP_STRING_DEFINED
struct Il2CppString {
    Il2CppObject object;
    int32_t      length;
    uint16_t     chars[1]; /* UTF-16 */
};
#endif

/* ── Il2CppArray layout ───────────────────────────────────────── */
#ifndef IL2CPP_ARRAY_DEFINED
#define IL2CPP_ARRAY_DEFINED
struct Il2CppArray {
    Il2CppObject object;
    void*        bounds;      /* Il2CppArrayBounds* */
    uintptr_t    max_length;
    /* void* vector[0] — phần tử bắt đầu ngay sau max_length */
};
#endif

/* Lấy con trỏ mảng phần tử (void**) từ Il2CppArray* */
#ifndef IL2CPP_ARRAY_ADDR_DEFINED
#define IL2CPP_ARRAY_ADDR_DEFINED
static inline void** il2cpp_array_addr(Il2CppArray* arr) {
    return (void**)((uint8_t*)arr + sizeof(Il2CppArray));
}
#endif

/* ── Function-pointer typedefs cho IL2CPP C API ───────────────── */
typedef Il2CppDomain*    (*il2cpp_domain_get_t)(void);
typedef Il2CppAssembly** (*il2cpp_domain_get_assemblies_t)(Il2CppDomain* domain, size_t* count);
typedef Il2CppImage*     (*il2cpp_assembly_get_image_t)(const Il2CppAssembly* assembly);
typedef const char*      (*il2cpp_image_get_name_t)(const Il2CppImage* image);

typedef Il2CppClass*     (*il2cpp_class_from_name_t)(const Il2CppImage* image, const char* namespaze, const char* name);
typedef const MethodInfo*(*il2cpp_class_get_method_from_name_t)(Il2CppClass* klass, const char* name, int argsCount);
typedef const MethodInfo*(*il2cpp_class_get_methods_t)(Il2CppClass* klass, void** iter);
typedef Il2CppClass*     (*il2cpp_class_get_parent_t)(Il2CppClass* klass);
typedef const char*      (*il2cpp_class_get_name_t)(Il2CppClass* klass);
typedef const char*      (*il2cpp_class_get_namespace_t)(Il2CppClass* klass);
typedef const Il2CppType*(*il2cpp_class_get_type_t)(Il2CppClass* klass);

typedef Il2CppObject*    (*il2cpp_runtime_invoke_t)(const MethodInfo* method, void* obj, void** params, Il2CppException** exc);
typedef void*            (*il2cpp_object_unbox_t)(Il2CppObject* obj);
typedef Il2CppClass*     (*il2cpp_object_get_class_t)(Il2CppObject* obj);

typedef Il2CppObject*    (*il2cpp_type_get_object_t)(const Il2CppType* type);
typedef Il2CppString*    (*il2cpp_string_new_t)(const char* str);
typedef const char*      (*il2cpp_string_chars_t)(Il2CppString* str);

typedef void*            (*il2cpp_resolve_icall_t)(const char* name);
typedef Il2CppClass*     (*il2cpp_class_from_type_t)(const Il2CppType* type);
typedef int32_t          (*il2cpp_field_get_offset_t)(void* field);
typedef void*            (*il2cpp_class_get_fields_t)(Il2CppClass* klass, void** iter);
typedef void             (*il2cpp_field_get_value_t)(Il2CppObject* obj, void* field, void* value);

/* ── Singleton holder — resolved at runtime ───────────────────── */
struct IL2CPP_API {
    il2cpp_domain_get_t                  domain_get;
    il2cpp_domain_get_assemblies_t       domain_get_assemblies;
    il2cpp_assembly_get_image_t          assembly_get_image;
    il2cpp_image_get_name_t              image_get_name;
    il2cpp_class_from_name_t             class_from_name;
    il2cpp_class_get_method_from_name_t  class_get_method_from_name;
    il2cpp_class_get_methods_t           class_get_methods;
    il2cpp_class_get_parent_t            class_get_parent;
    il2cpp_class_get_name_t              class_get_name;
    il2cpp_class_get_namespace_t         class_get_namespace;
    il2cpp_class_get_type_t              class_get_type;
    il2cpp_runtime_invoke_t              runtime_invoke;
    il2cpp_object_unbox_t                object_unbox;
    il2cpp_object_get_class_t            object_get_class;
    il2cpp_type_get_object_t             type_get_object;
    il2cpp_string_new_t                  string_new;
    il2cpp_resolve_icall_t               resolve_icall;
    il2cpp_class_from_type_t             class_from_type;
    il2cpp_field_get_offset_t            field_get_offset;
    il2cpp_class_get_fields_t            class_get_fields;
    il2cpp_field_get_value_t             field_get_value;
};

#endif /* IL2CPP_API_H */
