# BÁO CÁO KIỂM THỬ & NGHIỆM THU TOÀN DIỆN — FANTASY RPG (`TEST_REPORT.md`)

**Engine kiểm thử**: Godot Engine `v4.7.2.stable.official.ed1daf0bf` (Windows Headless & macOS GitHub Actions Runner + Xcode `iphoneos arm64`).

---

## 1. Bảng Kết quả Checklist Nghiệm thu 24 Hạng mục (Mục 18)

| STT | Hạng mục kiểm thử | Kết quả | Bằng chứng & Phương thức xác minh |
| :-: | :--- | :---: | :--- |
| 1 | Game khởi động sạch | **ĐẠT** | Nạp `project.godot` + Autoloads (`GameManager`, `ObjectPool`, `SaveManager`, `AudioManager`) không lỗi. |
| 2 | Main Menu hoạt động | **ĐẠT** | Kiểm thử khởi tạo `scenes/ui/main_menu.tscn`, dựng nền 3D Hiệp Sĩ + HDRI 4K, các nút Chơi Mới / Tiếp Tục / Cài Đặt / Bản Quyền. |
| 3 | Chuyển sang Gameplay 3D | **ĐẠT** | Chuyển cảnh vào `scenes/main/game_world.tscn` nạp nhân vật, camera, HUD và bản đồ Rừng Thiêng. |
| 4 | Joystick di chuyển 8 hướng / Nước rút | **ĐẠT** | Mô phỏng đầu vào `TouchMoveJoystick.set_simulated_input()`, xác nhận dịch chuyển vật lý thực tế (Walk / Run / Sprint). |
| 5 | Camera góc nhìn thứ ba xoay & né tường | **ĐẠT** | Mô phỏng `ThirdPersonCamera.apply_look_delta()`, kẹp góc Pitch `-46°..+22°`, `SpringArm3D` `collision_mask=1` né vật cản. |
| 6 | Đánh thường hoạt động | **ĐẠT** | Kích hoạt `request_attack()`, vùng va chạm `Hitbox3D` trừ máu mục tiêu thực tế + vệt kiếm Shader. |
| 7 | Chuỗi Combo 3 đòn hoạt động | **ĐẠT** | Đệm lệnh `_combo_buffered` chuyển tiếp mượt qua 3 animation `Slice_Horizontal → Slice_Diagonal → Chop`. |
| 8 | Dodge & thời gian bất tử (i-frames) | **ĐẠT** | Xác nhận `request_dodge()` bật `is_invincible() == true` và miễn nhiễm 100% sát thương trong khung bất tử. |
| 9 | 3 Kỹ năng chủ động hoạt động | **ĐẠT** | Kiểm thử thực tế cả 3 chiêu: Xoáy Kiếm AoE 360°, Đạn Kiếm Quang tầm xa (6.5m), Thiên Phạt Lôi Kiếm gây Choáng 0.9s. |
| 10 | Cooldown & Năng lượng chống spam | **ĐẠT** | Xác nhận trừ đúng Năng lượng và từ chối kích hoạt lặp (`request_skill == false`) khi đang hồi chiêu. |
| 11 | Quái phát hiện người chơi (`DETECT → CHASE`) | **ĐẠT** | Kiểm thử tự động cả 3 chủng loại quái rời trạng thái `IDLE` phát hiện và đuổi theo người chơi trong bán kính Detect. |
| 12 | Quái tấn công & lùi chiến thuật (`ATTACK / RETREAT`) | **ĐẠT** | Chiến Binh Xương chém cận chiến, Nhện Độc đánh rút lui, Pháp Sư Hắc Ám bắn cầu phép `Projectile3D` và giữ khoảng cách. |
| 13 | Quái chết & trao thưởng | **ĐẠT** | Khi `HP ≤ 0` chuyển sang `AIState.DEATH`, phát hiệu ứng linh hồn, cộng EXP/Vàng/Nhiệm vụ và sinh `LootDrop`. |
| 14 | Boss có 3 giai đoạn chiến đấu | **ĐẠT** | Kiểm thử trừ máu tuần tự xác nhận chuyển `Phase 1 (100%) → Phase 2 (≤65%) → Phase 3 (≤30%) → Death` kèm thanh máu HUD riêng. |
| 15 | Hệ thống EXP & Lên cấp | **ĐẠT** | Cộng EXP vượt ngưỡng tự động tăng Cấp, cộng HP/NL/ATK/DEF/Crit, hồi đầy máu, hiện thông báo tiếng Việt & cột sáng Lên cấp. |
| 16 | Nhặt vật phẩm, Túi đồ & Trang bị | **ĐẠT** | Nhặt `LootDrop` ngoài bản đồ, dùng bình thuốc và trang bị `Đại Kiếm Hoàng Kim` tăng trực tiếp chỉ số `get_total_attack()` + đổi kiếm 3D. |
| 17 | Cổng chuyển bản đồ 2 chiều (`MapPortal`) | **ĐẠT** | Kiểm thử chuyển thực tế `forest → cave → forest`, giải phóng map cũ, thu hồi `ObjectPool` và đặt đúng vị trí Spawn. |
| 18 | Lưu game cục bộ (`SaveManager.save_game`) | **ĐẠT** | Ghi nguyên tử kèm mã kiểm tra toàn vẹn SHA-256 và tự tạo bản sao lưu `.bak`. |
| 19 | Nạp game & phục hồi tệp Save hỏng | **ĐẠT** | Cố ý ghi hỏng `fantasy_rpg_save.json` → `load_game()` tự phát hiện lỗi checksum và khôi phục nguyên vẹn từ `.bak`. |
| 20 | Màn hình Cài đặt (`SettingsMenu`) | **ĐẠT** | Điều chỉnh trực tiếp âm lượng 3 bus, độ nhạy Camera, hiển thị FPS và 3 mức đồ họa `LOW / MEDIUM / HIGH`. |
| 21 | Hệ thống Âm thanh (`AudioManager`) | **ĐẠT** | Nạp và chuyển mượt toàn bộ 7 bản nhạc nền OGG + 20 SFX trên 4 bus (`Music`, `SFX`, `UI`, `CaveSFX` có vang âm hang động). |
| 22 | Chế độ màn hình ngang (Landscape) | **ĐẠT** | Khóa `window/handheld/orientation = 4` (Sensor Landscape), tỷ lệ mở rộng `canvas_items` + `expand`. |
| 23 | Bố cục Safe Area không tràn màn hình | **ĐẠT** | Kiểm tra tọa độ toàn cục của mọi nút cảm ứng nằm gọn trong `Viewport.get_visible_rect()` kèm lề Safe Area iPhone. |
| 24 | Không có lỗi biên dịch / thiếu tài nguyên | **ĐẠT** | Quét nạp tự động toàn bộ 16 `.tscn`, 5 `.gdshader`, toàn bộ GDScript và 96 tài nguyên CC0 đạt 100%, thoát sạch 0 rò rỉ. |

---

## 2. Lịch sử Phát hiện Lỗi & Tự động Sửa Tận gốc trong Quá trình Phát triển

| Giai đoạn | Lỗi phát hiện thực tế từ Log | Nguyên nhân gốc | Cách khắc phục triệt để | Kết quả kiểm tra lại |
| :---: | :--- | :--- | :--- | :---: |
| **Giai đoạn 1 → 2** | `Compile Error: Identifier not found: GameManager` khi chạy `-s test.gd` | Chạy script kế thừa `SceneTree` qua cờ `-s` bỏ qua bước khởi tạo Autoload Singletons của Godot. | Chuyển bộ kiểm thử sang chạy Scene chuẩn `res://tests/test_runner.tscn` giống hệt môi trường runtime thực tế trên iPhone. | **ĐẠT 100%** |
| **Giai đoạn 2** | `Parse Error: Class "VirtualJoystick" hides a native class` trên Godot 4.7.2 | Godot 4.7 bổ sung lớp C++ nội tại trùng tên `VirtualJoystick`. | Đổi tên lớp GDScript sang `TouchMoveJoystick` tại `virtual_joystick.gd` và `hud_controller.gd`. | **ĐẠT 100%** |
| **Giai đoạn 1 → 2 (CI)** | `xcodebuild` từ chối build không ký khi có tệp Entitlements | Xcode trên `macos-latest` yêu cầu Team ID nếu `CODE_SIGN_ENTITLEMENTS` khác rỗng. | Truyền tường minh `CODE_SIGN_STYLE=Manual CODE_SIGN_ENTITLEMENTS="" CODE_SIGNING_ALLOWED=NO` cho nhánh build chưa ký. | **`** BUILD SUCCEEDED **`** |
| **Giai đoạn 2 → 4 (CI)** | `codesign --deep` trả mã lỗi trên macOS 15 / Xcode 26 | Cờ `--deep` bị từ chối khi còn thuộc tính mở rộng (`xattr`) trên gói `.app` chưa ký. | Chạy `xattr -cr "$APP_BUNDLE"` trước khi ký giả lập `codesign --force --sign -` lên tệp thực thi Mach-O `arm64` và `.app`. | **ĐẠT 100%** |
| **Giai đoạn 4 → 5 (CI)** | `ditto` báo không thấy thư mục `dist/` | Biến `$PWD` tự thay đổi bên trong subshell sau lệnh `cd "$PWD/build/package_payload"`. | Cố định biến `ROOT_DIR="$PWD"` trước khi vào subshell đóng gói `Payload/FantasyRPG.app` → `FantasyRPG-Unsigned.ipa`. | **Xuất IPA thành công** |
| **Giai đoạn 7** | `Invalid cast` khi nạp `pause_menu.tscn` & `result_screen.tscn` | Gốc của 2 scene là `CanvasLayer` (kế thừa `Node`, không kế thừa `Control`). | Sửa kiểu tham chiếu trong `game_world.gd` sang `Node` và kiểm tra kết nối. | **ĐẠT 100%** |

---

## 3. Phạm vi Môi trường Kiểm thử & Các Giới hạn Minh bạch

1. **Môi trường đã xác minh trực tiếp**:
   - Kiểm thử tự động toàn bộ logic gameplay, vật lý 3D, AI 9 trạng thái, Boss 3 giai đoạn, chuyển bản đồ, âm thanh, UI và lưu/khôi phục save bằng **Godot 4.7.2 Stable** trên Windows & macOS (`macos-latest`).
   - Biên dịch thực tế mã gốc iOS **`arm64` (`Release-iphoneos`)** bằng **Xcode 26.6** trên **GitHub Actions `macos-latest`**, kiểm chứng cấu trúc Mach-O bằng `file` / `otool -L` và đóng gói thành công tệp **`FantasyRPG-Unsigned.ipa`**.
2. **Giới hạn chưa xác minh trực tiếp**:
   - **Thiết bị vật lý iPhone 16 Pro thật**: Môi trường CI không kết nối trực tiếp với phần cứng iPhone 16 Pro vật lý nên chưa đo FPS trực tiếp trên màn hình cảm ứng thật (chỉ kiểm chứng trên máy tính và bản biên dịch Xcode `iphoneos arm64`).
   - **Chữ ký Apple Developer trả phí**: Kho lưu trữ hiện chưa cấu hình chứng chỉ `.p12` và `.mobileprovision` của Apple Developer Program nên tệp xuất ra là **IPA chưa ký (`FantasyRPG-Unsigned.ipa`)**, cần ký bằng **Sideloadly / AltStore / ESign / Xcode** trước khi cài đặt lên iPhone thương mại.
