/*
 * il2cpp_bridge.h — ESP Locator
 * Resolve IL2CPP API functions từ game binary lúc runtime bằng dlsym.
 */

#ifndef IL2CPP_BRIDGE_H
#define IL2CPP_BRIDGE_H

#include "il2cpp_api.h"

namespace IL2CPPBridge {

/* Khởi tạo — resolve tất cả function pointers. Trả về true nếu OK. */
bool initialize();

/* Trả về true nếu đã khởi tạo thành công. */
bool isReady();

/* Truy cập API singleton đã resolve. */
const IL2CPP_API& api();

/* ── Helpers tiện lợi ─────────────────────────────────────────── */

/* Tìm Il2CppImage* theo tên assembly (ví dụ "Assembly-CSharp"). */
Il2CppImage* findImage(const char* assemblyName);

/* Tìm Il2CppClass* theo image + namespace + class name. */
Il2CppClass* findClass(Il2CppImage* image, const char* namespaze, const char* name);

/* Tìm MethodInfo* trên class, với tên method và số args. */
const MethodInfo* findMethod(Il2CppClass* klass, const char* methodName, int argCount);

/* Gọi method qua runtime_invoke (an toàn, chậm hơn direct call). */
Il2CppObject* invokeMethod(const MethodInfo* method, void* obj, void** params);

/* Lấy function pointer từ MethodInfo (direct call, nhanh). */
template <typename T>
inline T getMethodPointer(const MethodInfo* method) {
    return method ? reinterpret_cast<T>(method->methodPointer) : nullptr;
}

} /* namespace IL2CPPBridge */

#endif /* IL2CPP_BRIDGE_H */
