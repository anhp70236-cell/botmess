/*
 * esp_engine.h — ESP Locator for MiniWorldRoyale
 * ═══════════════════════════════════════════════════
 * Core ESP: quét entity, tính toạ độ, quản lý danh sách.
 * CHỈ ESP định vị — KHÔNG aim, KHÔNG hack khác.
 */

#ifndef ESP_ENGINE_H
#define ESP_ENGINE_H

#include "math_utils.h"
#include "esp_config.h"
#include <vector>

struct ESPEntity {
    float   screenX;       /* Top-left X (screen) */
    float   screenY;       /* Top-left Y (screen) */
    float   boxWidth;      /* Box width (screen) */
    float   boxHeight;     /* Box height (screen) */
    float   distance;      /* Distance from camera */
    Vector3 worldPos;      /* World position */
    char    name[64];      /* Object name */
    bool    isGrounded;    /* Đang đứng trên mặt đất */
    float   velocity;      /* Tốc độ di chuyển */
};

namespace ESPEngine {
    bool initialize(ESPConfig* config);
    bool isReady();

    void scanEntities();
    void updateScreenPositions();
    bool needsRescan();

    const std::vector<ESPEntity>& getEntities();
    int getEntityCount();
    float getCurrentFPS();
}

#endif /* ESP_ENGINE_H */
