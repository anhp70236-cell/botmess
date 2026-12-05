// log.h - ghi log ra NSTemporaryDirectory()/uge.log (de chan doan khi can)
#pragma once

#ifdef __cplusplus
extern "C" {
#endif
void mwlog(const char *fmt, ...) __attribute__((format(printf, 1, 2)));
#ifdef __cplusplus
}
#endif
