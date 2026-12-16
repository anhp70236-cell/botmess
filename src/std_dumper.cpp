#include "std_dumper.hpp"
#include "zip_writer.hpp"

#include <dlfcn.h>
#include <string.h>
#include <unistd.h>

namespace {

typedef void *(*fn_domain_get)(void);
typedef void **(*fn_domain_get_assemblies)(void *domain, size_t *size);
typedef void *(*fn_thread_attach)(void *domain);
typedef void (*fn_thread_detach)(void *thread);
typedef void *(*fn_assembly_get_image)(void *assembly);
typedef size_t (*fn_image_get_class_count)(void *image);
typedef void *(*fn_image_get_class)(void *image, size_t index);
typedef const char *(*fn_class_get_name)(void *klass);
typedef const char *(*fn_class_get_namespace)(void *klass);
typedef void *(*fn_class_get_parent)(void *klass);
typedef void *(*fn_class_get_methods)(void *klass, void **iter);
typedef void *(*fn_class_get_fields)(void *klass, void **iter);
typedef const char *(*fn_field_get_name)(void *field);
typedef size_t (*fn_field_get_offset)(void *field);
typedef void *(*fn_field_get_type)(void *field);
typedef const char *(*fn_method_get_name)(void *method);
typedef uint32_t (*fn_method_get_param_count)(void *method);
typedef void *(*fn_method_get_param)(void *method, uint32_t index);
typedef void *(*fn_method_get_return_type)(void *method);
typedef uint32_t (*fn_method_get_flags)(void *method, uint32_t *iflags);
typedef char *(*fn_type_get_name)(void *type);
typedef void (*fn_free)(void *ptr);

} // namespace

bool has_standard_il2cpp_api(void) {
    return dlsym(RTLD_DEFAULT, "il2cpp_domain_get") != nullptr &&
           dlsym(RTLD_DEFAULT, "il2cpp_domain_get_assemblies") != nullptr &&
           dlsym(RTLD_DEFAULT, "il2cpp_image_get_class") != nullptr;
}

bool dump_standard_il2cpp(
    const ImageRange &img,
    FILE *cs_file,
    FILE *json_file,
    FILE *sum_file,
    FILE *log_file,
    DumpStats &stats,
    DumpProgressFn progress_cb) {

    memset(&stats, 0, sizeof(stats));

    fn_domain_get domain_get = (fn_domain_get)dlsym(RTLD_DEFAULT, "il2cpp_domain_get");
    fn_domain_get_assemblies domain_get_assemblies = (fn_domain_get_assemblies)dlsym(RTLD_DEFAULT, "il2cpp_domain_get_assemblies");
    fn_thread_attach thread_attach = (fn_thread_attach)dlsym(RTLD_DEFAULT, "il2cpp_thread_attach");
    fn_thread_detach thread_detach = (fn_thread_detach)dlsym(RTLD_DEFAULT, "il2cpp_thread_detach");
    fn_assembly_get_image assembly_get_image = (fn_assembly_get_image)dlsym(RTLD_DEFAULT, "il2cpp_assembly_get_image");
    fn_image_get_class_count image_get_class_count = (fn_image_get_class_count)dlsym(RTLD_DEFAULT, "il2cpp_image_get_class_count");
    fn_image_get_class image_get_class = (fn_image_get_class)dlsym(RTLD_DEFAULT, "il2cpp_image_get_class");
    fn_class_get_name class_get_name = (fn_class_get_name)dlsym(RTLD_DEFAULT, "il2cpp_class_get_name");
    fn_class_get_namespace class_get_namespace = (fn_class_get_namespace)dlsym(RTLD_DEFAULT, "il2cpp_class_get_namespace");
    fn_class_get_parent class_get_parent = (fn_class_get_parent)dlsym(RTLD_DEFAULT, "il2cpp_class_get_parent");
    fn_class_get_methods class_get_methods = (fn_class_get_methods)dlsym(RTLD_DEFAULT, "il2cpp_class_get_methods");
    fn_class_get_fields class_get_fields = (fn_class_get_fields)dlsym(RTLD_DEFAULT, "il2cpp_class_get_fields");
    fn_field_get_name field_get_name = (fn_field_get_name)dlsym(RTLD_DEFAULT, "il2cpp_field_get_name");
    fn_field_get_offset field_get_offset = (fn_field_get_offset)dlsym(RTLD_DEFAULT, "il2cpp_field_get_offset");
    fn_field_get_type field_get_type = (fn_field_get_type)dlsym(RTLD_DEFAULT, "il2cpp_field_get_type");
    fn_method_get_name method_get_name = (fn_method_get_name)dlsym(RTLD_DEFAULT, "il2cpp_method_get_name");
    fn_method_get_param_count method_get_param_count = (fn_method_get_param_count)dlsym(RTLD_DEFAULT, "il2cpp_method_get_param_count");
    fn_method_get_param method_get_param = (fn_method_get_param)dlsym(RTLD_DEFAULT, "il2cpp_method_get_param");
    fn_method_get_return_type method_get_return_type = (fn_method_get_return_type)dlsym(RTLD_DEFAULT, "il2cpp_method_get_return_type");
    fn_method_get_flags method_get_flags = (fn_method_get_flags)dlsym(RTLD_DEFAULT, "il2cpp_method_get_flags");
    fn_type_get_name type_get_name = (fn_type_get_name)dlsym(RTLD_DEFAULT, "il2cpp_type_get_name");
    fn_free il2cpp_free = (fn_free)dlsym(RTLD_DEFAULT, "il2cpp_free");

    if (!domain_get || !domain_get_assemblies || !assembly_get_image || !image_get_class_count || !image_get_class) {
        if (log_file) fprintf(log_file, "[STD] Missing required il2cpp_* symbols.\n");
        return false;
    }

    void *domain = domain_get();
    if (!domain) {
        if (log_file) fprintf(log_file, "[STD] il2cpp_domain_get returned NULL.\n");
        return false;
    }

    void *attached_thread = thread_attach ? thread_attach(domain) : nullptr;
    if (log_file) fprintf(log_file, "[STD] Domain=0x%llX, Thread=0x%llX\n",
                          (unsigned long long)(uintptr_t)domain, (unsigned long long)(uintptr_t)attached_thread);

    size_t asm_count = 0;
    void **assemblies = domain_get_assemblies(domain, &asm_count);

    fprintf(sum_file, "Mode: Standard IL2CPP API\n");
    fprintf(sum_file, "Image: %s\n", img.name);
    fprintf(sum_file, "Base: 0x%llX | Slide: 0x%llX\n", (unsigned long long)img.base, (unsigned long long)img.slide);
    fprintf(sum_file, "Assemblies: %zu\n", asm_count);

    fputs("{\n  \"ScriptMethod\": [\n", json_file);
    bool first_json = true;

    for (size_t a = 0; a < asm_count; a++) {
        void *image = assembly_get_image(assemblies[a]);
        if (!image) continue;
        size_t cls_count = image_get_class_count(image);

        if (progress_cb) {
            char msg[128];
            float pct = asm_count > 0 ? (float)a / (float)asm_count : 0.0f;
            snprintf(msg, sizeof(msg), "Assembly %zu / %zu (%zu classes)...", a + 1, asm_count, cls_count);
            progress_cb(msg, pct);
        }

        for (size_t c = 0; c < cls_count; c++) {
            void *klass = image_get_class(image, c);
            if (!klass) continue;
            const char *cname = class_get_name ? class_get_name(klass) : "Unknown";
            const char *cns = class_get_namespace ? class_get_namespace(klass) : "";
            void *parent = class_get_parent ? class_get_parent(klass) : nullptr;
            const char *pname = (parent && class_get_name) ? class_get_name(parent) : nullptr;
            stats.classes++;

            if (pname && pname[0]) {
                fprintf(cs_file, "\n// Namespace: %s\nclass %s : %s\n{\n",
                        cns ? cns : "", cname ? cname : "Unknown", pname);
            } else {
                fprintf(cs_file, "\n// Namespace: %s\nclass %s\n{\n",
                        cns ? cns : "", cname ? cname : "Unknown");
            }

            if (class_get_fields && field_get_name && field_get_offset) {
                void *f_iter = nullptr;
                void *f = class_get_fields(klass, &f_iter);
                while (f) {
                    const char *fn = field_get_name(f);
                    size_t foff = field_get_offset(f);
                    char *ft_name = nullptr;
                    if (field_get_type && type_get_name) {
                        void *ft = field_get_type(f);
                        if (ft) ft_name = type_get_name(ft);
                    }
                    fprintf(cs_file, "\t%s %s; // 0x%zX\n",
                            ft_name ? ft_name : "var", fn ? fn : "field", foff);
                    if (ft_name && il2cpp_free) il2cpp_free(ft_name);
                    stats.fields++;
                    f = class_get_fields(klass, &f_iter);
                }
            }

            if (class_get_methods && method_get_name) {
                void *m_iter = nullptr;
                void *m = class_get_methods(klass, &m_iter);
                while (m) {
                    uintptr_t m_ptr = 0;
                    safe_read_val((uintptr_t)m, m_ptr);
                    const char *mn = method_get_name(m);
                    uintptr_t rva = (m_ptr >= img.base && m_ptr < img.text_end) ? (m_ptr - img.base) : 0;

                    char *ret_name = nullptr;
                    if (method_get_return_type && type_get_name) {
                        void *rt = method_get_return_type(m);
                        if (rt) ret_name = type_get_name(rt);
                    }

                    uint32_t mflags = method_get_flags ? method_get_flags(m, nullptr) : 0;
                    const char *static_kw = (mflags & 0x0010U) ? "static " : "";

                    fprintf(cs_file, "\t// RVA: 0x%llX Offset: 0x%llX VA: 0x%llX\n",
                            (unsigned long long)rva, (unsigned long long)rva, (unsigned long long)m_ptr);
                    fprintf(cs_file, "\t%s%s %s(",
                            static_kw, ret_name ? ret_name : "void", mn ? mn : "method");

                    if (method_get_param_count && method_get_param && type_get_name) {
                        uint32_t pc = method_get_param_count(m);
                        for (uint32_t p = 0; p < pc; p++) {
                            void *pt = method_get_param(m, p);
                            char *pt_name = pt ? type_get_name(pt) : nullptr;
                            fprintf(cs_file, "%s%s arg%u", p > 0 ? ", " : "", pt_name ? pt_name : "object", p);
                            if (pt_name && il2cpp_free) il2cpp_free(pt_name);
                        }
                    }
                    fputs(") { }\n", cs_file);
                    if (ret_name && il2cpp_free) il2cpp_free(ret_name);

                    stats.methods++;
                    if (rva > 0) {
                        stats.methods_with_rva++;
                        if (!first_json) fputs(",\n", json_file);
                        first_json = false;
                        char full_name[512];
                        if (cns && cns[0]) snprintf(full_name, sizeof(full_name), "%s.%s$$%s", cns, cname, mn);
                        else snprintf(full_name, sizeof(full_name), "%s$$%s", cname, mn);

                        fprintf(json_file, "    {\"Address\": %llu, \"Name\": ", (unsigned long long)rva);
                        write_json_escaped(json_file, full_name);
                        fputs(", \"Signature\": ", json_file);
                        write_json_escaped(json_file, mn);
                        fputs("}", json_file);
                    }
                    m = class_get_methods(klass, &m_iter);
                }
            }
            fputs("}\n", cs_file);
        }
    }

    fputs("\n  ]\n}\n", json_file);
    if (attached_thread && thread_detach) {
        thread_detach(attached_thread);
    }
    if (progress_cb) progress_cb("Đang nén ZIP...", 1.0f);
    return true;
}
