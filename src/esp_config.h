/*
 * esp_config.h — ESP Locator
 * Cấu hình ESP đọc từ file JSON lúc runtime.
 */

#ifndef ESP_CONFIG_H
#define ESP_CONFIG_H

#include <cstdint>

struct ESPConfig {
    /* ── Target ───────────────────────────────────────────────── */
    char   targetClassName[128];     /* Tên class nhân vật (VD: "Player") */
    char   targetNamespace[128];     /* Namespace (VD: "", "Assembly-CSharp") */
    char   targetAssembly[128];      /* Assembly (VD: "Assembly-CSharp") */

    /* ── ESP Drawing ──────────────────────────────────────────── */
    float  boxColorR, boxColorG, boxColorB, boxColorA;  /* Màu hộp RGBA 0-1 */
    float  lineWidth;               /* Độ dày đường kẻ (pt) */
    float  characterHeight;         /* Chiều cao nhân vật (Unity units) */
    float  boxWidthRatio;           /* Tỷ lệ rộng/cao hộp */
    float  maxDistance;             /* Khoảng cách tối đa hiển thị ESP */
    bool   showDistance;            /* Hiện khoảng cách bên dưới hộp */
    bool   showName;                /* Hiện tên object */
    float  fontSize;                /* Cỡ chữ (pt) */
    float  snaplineWidth;           /* Nếu > 0, vẽ đường nối từ chân màn hình tới hộp */

    /* ── Scan ─────────────────────────────────────────────────── */
    float  scanInterval;            /* Giây giữa mỗi lần quét objects (tiết kiệm CPU) */
    int    maxEntities;             /* Số entity tối đa hiển thị */

    /* ── Defaults ─────────────────────────────────────────────── */
    static ESPConfig defaults();
};

namespace ESPConfigLoader {
    /* Load config từ file JSON. Trả về defaults nếu file không tồn tại. */
    ESPConfig load();

    /* Đường dẫn file config trên thiết bị */
    const char* configPath();
}

#endif /* ESP_CONFIG_H */
