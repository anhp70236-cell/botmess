/*
 * esp_overlay.h — ESP Locator
 * Transparent overlay UIWindow để vẽ ESP boxes lên trên game.
 */

#ifndef ESP_OVERLAY_H
#define ESP_OVERLAY_H

#include "esp_config.h"
#include "esp_engine.h"

namespace ESPOverlay {

/* Tạo overlay window + bắt đầu render loop.
 * Gọi trên main thread, SAU khi ESPEngine::initialize(). */
void initialize(const ESPConfig& config);

/* Cập nhật config (màu sắc, font, v.v.) */
void updateConfig(const ESPConfig& config);

/* Bật/tắt overlay */
void setEnabled(bool enabled);
bool isEnabled();

/* Dọn dẹp */
void shutdown();

} /* namespace ESPOverlay */

#endif /* ESP_OVERLAY_H */
