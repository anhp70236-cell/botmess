# BÁO CÁO KIỂM THỬ & NGHIỆM THU — FANTASY RPG (TEST REPORT)

Báo cáo ghi nhận kết quả kiểm thử tự động và thực nghiệm qua từng giai đoạn phát triển (Giai đoạn 1 → 10).

## Giai đoạn 1 — Project Foundation
| Hạng mục | Kết quả | Chi tiết kiểm chứng |
| :--- | :---: | :--- |
| Khởi tạo cấu trúc dự án Godot 4.7.2 | ĐẠT | Phân tách đầy đủ `scenes/`, `scripts/`, `assets/`, `resources/`, `shaders/`, `tests/`. |
| Cấu hình Landscape iOS & ASTC/Metal | ĐẠT | `orientation=4`, `driver.ios="metal"`, `import_etc2_astc=true`, `max_fps=60`. |
| Cấu hình App Icon 1024x1024 RGB | ĐẠT | Kiểm tra tự động `Image.ALPHA_NONE`, đúng kích thước `1024x1024`. |
| Cấu hình Audio Bus (`Music`, `SFX`, `UI`, `CaveSFX`) | ĐẠT | Xác nhận 5 bus hoạt động trong `AudioServer`. |
| Kiểm thử `MainMenu` & `GameManager` | ĐẠT | Chạy thành công `tests/test_stage1_foundation.gd` trên Godot 4.7.2 headless. |
