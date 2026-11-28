/*
 * il2cpp_bridge.mm — ESP Locator
 * Resolve IL2CPP runtime API bằng dlsym.
 */

#import "il2cpp_bridge.h"
#import <dlfcn.h>
#import <cstring>
#import <os/log.h>

static os_log_t espLog() {
    static os_log_t log = os_log_create("com.esp.locator", "IL2CPP");
    return log;
}

#define LOG_INFO(fmt, ...)  os_log_info(espLog(), fmt, ##__VA_ARGS__)
#define LOG_ERR(fmt, ...)   os_log_error(espLog(), fmt, ##__VA_ARGS__)

namespace IL2CPPBridge {

static IL2CPP_API  g_api  = {};
static bool        g_ready = false;

/* ── Resolve một symbol bằng dlsym ────────────────────────────── */
template <typename T>
static bool resolveSym(const char* name, T& out) {
    void* sym = dlsym(RTLD_DEFAULT, name);
    if (!sym) {
        LOG_ERR("dlsym failed: %{public}s", name);
        return false;
    }
    out = reinterpret_cast<T>(sym);
    return true;
}

/* ── Public API ───────────────────────────────────────────────── */

bool initialize() {
    if (g_ready) return true;

    bool ok = true;

    /* Core domain / assembly / image */
    ok &= resolveSym("il2cpp_domain_get",             g_api.domain_get);
    ok &= resolveSym("il2cpp_domain_get_assemblies",   g_api.domain_get_assemblies);
    ok &= resolveSym("il2cpp_assembly_get_image",      g_api.assembly_get_image);
    ok &= resolveSym("il2cpp_image_get_name",          g_api.image_get_name);

    /* Class */
    ok &= resolveSym("il2cpp_class_from_name",             g_api.class_from_name);
    ok &= resolveSym("il2cpp_class_get_method_from_name",  g_api.class_get_method_from_name);
    ok &= resolveSym("il2cpp_class_get_methods",           g_api.class_get_methods);
    ok &= resolveSym("il2cpp_class_get_parent",            g_api.class_get_parent);
    ok &= resolveSym("il2cpp_class_get_name",              g_api.class_get_name);
    ok &= resolveSym("il2cpp_class_get_namespace",         g_api.class_get_namespace);
    ok &= resolveSym("il2cpp_class_get_type",              g_api.class_get_type);

    /* Runtime invoke / object */
    ok &= resolveSym("il2cpp_runtime_invoke",   g_api.runtime_invoke);
    ok &= resolveSym("il2cpp_object_unbox",     g_api.object_unbox);
    ok &= resolveSym("il2cpp_object_get_class", g_api.object_get_class);

    /* Type / String */
    ok &= resolveSym("il2cpp_type_get_object",  g_api.type_get_object);
    ok &= resolveSym("il2cpp_string_new",       g_api.string_new);

    /* ICall */
    ok &= resolveSym("il2cpp_resolve_icall",    g_api.resolve_icall);

    /* Class from type */
    ok &= resolveSym("il2cpp_class_from_type",  g_api.class_from_type);

    /* Fields (optional — không fail nếu thiếu) */
    resolveSym("il2cpp_field_get_offset",  g_api.field_get_offset);
    resolveSym("il2cpp_class_get_fields",  g_api.class_get_fields);
    resolveSym("il2cpp_field_get_value",   g_api.field_get_value);

    if (ok) {
        g_ready = true;
        LOG_INFO("IL2CPP bridge initialized OK");
    } else {
        LOG_ERR("IL2CPP bridge init FAILED — some symbols missing");
    }
    return ok;
}

bool isReady() { return g_ready; }

const IL2CPP_API& api() { return g_api; }

/* ── Helpers ──────────────────────────────────────────────────── */

Il2CppImage* findImage(const char* assemblyName) {
    if (!g_ready) return nullptr;

    Il2CppDomain* domain = g_api.domain_get();
    if (!domain) return nullptr;

    size_t count = 0;
    Il2CppAssembly** assemblies = g_api.domain_get_assemblies(domain, &count);

    for (size_t i = 0; i < count; i++) {
        Il2CppImage* img = g_api.assembly_get_image(assemblies[i]);
        if (!img) continue;
        const char* name = g_api.image_get_name(img);
        if (name && strstr(name, assemblyName)) {
            LOG_INFO("Found image: %{public}s", name);
            return img;
        }
    }
    LOG_ERR("Image not found: %{public}s", assemblyName);
    return nullptr;
}

Il2CppClass* findClass(Il2CppImage* image, const char* namespaze, const char* name) {
    if (!g_ready || !image) return nullptr;
    Il2CppClass* klass = g_api.class_from_name(image, namespaze, name);
    if (!klass) LOG_ERR("Class not found: %{public}s.%{public}s", namespaze, name);
    return klass;
}

const MethodInfo* findMethod(Il2CppClass* klass, const char* methodName, int argCount) {
    if (!g_ready || !klass) return nullptr;
    const MethodInfo* method = g_api.class_get_method_from_name(klass, methodName, argCount);
    if (!method) LOG_ERR("Method not found: %{public}s (args=%d)", methodName, argCount);
    return method;
}

Il2CppObject* invokeMethod(const MethodInfo* method, void* obj, void** params) {
    if (!g_ready || !method) return nullptr;
    Il2CppException* exc = nullptr;
    Il2CppObject* result = g_api.runtime_invoke(method, obj, params, &exc);
    if (exc) {
        LOG_ERR("Exception in method invoke");
        return nullptr;
    }
    return result;
}

} /* namespace IL2CPPBridge */
