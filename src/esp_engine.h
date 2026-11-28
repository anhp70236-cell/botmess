/*
 * esp_engine.h — ESP Locator
 * Core ESP logic: quét entity, tính toạ độ màn hình, quản lý danh sách.
 * CHỈ có chức năng ESP định vị (hình vuông quanh nhân vật).
 */

#ifndef ESP_ENGINE_H
#define ESP_ENGINE_H

#include "math_utils.h"
#include "esp_config.h"
#include <vector>

/* ── Dữ liệu 1 entity trên màn hình ─────────────────────────── */
struct ESPEntity {
    float   screenX;      /* Góc trên-trái hộp (screen coords) */
    float   screenY;
    float   boxWidth;     /* Kích thước hộp trên màn hình */
    float   boxHeight;
    float   distance;     /* Khoảng cách từ camera */
    Vector3 worldPos;     /* Vị trí trong game world */
    char    name[64];     /* Tên object (nếu showName) */
};

namespace ESPEngine {

    /* Khởi tạo — gọi sau UnityEngine::initialize() */
    bool initialize(const ESPConfig& config);
    bool isReady();

    /* Cập nhật config runtime */
    void updateConfig(const ESPConfig& config);

    /* Quét lại danh sách entity — gọi mỗi scanInterval */
    void scanEntities();

    /* Cập nhật toạ độ màn hình — gọi mỗi frame */
    void updateScreenPositions();

    /* Lấy danh sách entity đã tính toạ độ màn hình */
    const std::vector<ESPEntity>& getEntities();

    /* Có cần quét lại chưa (theo scanInterval) */
    bool needsRescan();

} /* namespace ESPEngine */

#endif /* ESP_ENGINE_H */
