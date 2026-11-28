/*
 * esp_menu.h — ESP Locator for MiniWorldRoyale
 * ═══════════════════════════════════════════════
 * Menu UI ngang đẹp — hiển thị ở top màn hình.
 * Vuốt/tap để bật/tắt các phần ESP.
 *
 * CHỈ có các tuỳ chọn liên quan ESP định vị.
 * KHÔNG aim, KHÔNG wallhack, KHÔNG speed hack.
 */

#ifndef ESP_MENU_H
#define ESP_MENU_H

#include "esp_config.h"

namespace ESPMenu {

/* Khởi tạo menu — gọi trên main thread */
void initialize(ESPConfig* configPtr);

/* Bật/tắt menu */
void toggle();
bool isVisible();

/* Cập nhật stats hiển thị trên menu */
void updateStats(int entityCount, float fps);

/* Dọn dẹp */
void shutdown();

} /* namespace ESPMenu */

#endif /* ESP_MENU_H */
