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

## Giai đoạn 2 — Player, Animations, Camera & Touch Controls
| Hạng mục | Kết quả | Chi tiết kiểm chứng |
| :--- | :---: | :--- |
| Tích hợp mô hình Hiệp Sĩ 3D (`Knight.glb`) | ĐẠT | Đầy đủ 16 trạng thái animation (Idle, Walk, Run, Sprint, Jump, Fall, Land, Combo 1-2-3, Dodge, Hit, Skill 1-2-3, Death) từ bộ 76 animation gốc. |
| Gắn vũ khí vào xương bàn tay (`BoneAttachment3D`) | ĐẠT | Kết nối trực tiếp vào xương `handslot.r` của `Skeleton3D`. |
| Camera góc nhìn thứ ba & né tường (`SpringArm3D`) | ĐẠT | Tách biệt vùng vuốt xoay bên phải màn hình, giới hạn góc Pitch `-46°..+22°`, `collision_mask=1` không xuyên địa hình. |
| Joystick 8 hướng & Cụm nút cảm ứng đa điểm | ĐẠT | Tách riêng `touch_index` cho từng ngón tay (Joystick trái + Vuốt camera phải + Nút Đánh/Né/Nhảy/Skill 1-2-3). |

## Giai đoạn 3 — Combat System, 3-Hit Combo, Skills & Object Pool
| Hạng mục | Kết quả | Chi tiết kiểm chứng |
| :--- | :---: | :--- |
| Chuỗi Combo 3 đòn & vùng va chạm `Hitbox3D` | ĐẠT | Chống trùng đòn mỗi nhịp vung kiếm, đệm lệnh combo tiếp theo, kích hoạt Hit-Stop mượt. |
| Công thức Sát thương, Phòng thủ & Chí mạng | ĐẠT | Xác nhận toán học giảm trừ phòng thủ `100/(100+DEF)` và nhân sát thương Chí mạng. |
| 3 Kỹ năng riêng biệt & chống spam hồi chiêu | ĐẠT | Skill 1 AoE 360°, Skill 2 Đạn xuyên tầm xa, Skill 3 Cột sét gây Choáng 0.9s, khóa chặt khi hồi chiêu/thiếu năng lượng. |
| Tái sử dụng hiệu ứng qua `ObjectPool` | ĐẠT | Tái sử dụng hạt tia lửa, số sát thương nổi và đạn kỹ năng không tạo rác bộ nhớ. |

## Giai đoạn 4 — Enemies (9-State AI) & Multi-Phase Bosses
| Hạng mục | Kết quả | Chi tiết kiểm chứng |
| :--- | :---: | :--- |
| 3 Loại quái ngoại hình, chỉ số & hành vi riêng | ĐẠT | Chiến Binh Xương (cận chiến), Nhện Độc Rừng Sâu (đánh nhanh rút lui), Pháp Sư Hắc Ám (bắn phép tầm xa & giữ khoảng cách). |
| AI 9 trạng thái & né vật cản | ĐẠT | IDLE → PATROL → DETECT → CHASE → ATTACK → RETREAT → TAKE_DAMAGE → STUN → DEATH + cảm biến tia chống kẹt địa hình. |
| 2 Boss riêng có 3 giai đoạn chiến đấu | ĐẠT | Chúa Tể Rừng Thiêng & Minh Vương Hắc Động chuyển mượt Giai đoạn 1 (100%) → Giai đoạn 2 (≤65%) → Giai đoạn 3 (≤30%) kèm thanh máu HUD riêng & phần thưởng EXP/Vàng/Thánh vật. |

## Giai đoạn 5 — World: Map 1 (Fantasy Forest), Map 2 (Dark Cave) & Portals
| Hạng mục | Kết quả | Chi tiết kiểm chứng |
| :--- | :---: | :--- |
| Bản đồ 1 — Rừng Thiêng Huyền Ảo (Fantasy Forest) | ĐẠT | 72 cây rừng 3D, đá phủ rêu, cỏ/hoa LOD, PBR 2K `forest_leaves_02` + `medieval_blocks_05`, HDRI `forest_slope_2k.hdr`, hạt lá rơi, 3 khu vực quái + Đấu trường Chúa Tể Rừng Thiêng. |
| Bản đồ 2 — Hang Động Hắc Ám (Dark Cave) | ĐẠT | Trần vòm ngầm khép kín, PBR 2K `aerial_rocks_02`, 12 cụm Tinh thể phát sáng Shader Fresnel, 8 đuốc lửa, hạt bụi lơ lửng, vang âm `CaveSFX`, 3 buồng quái + Minh Vương Hắc Động. |
| Cổng chuyển bản đồ 2 chiều (`MapPortal`) | ĐẠT | Kiểm thử tự động chuyển cảnh `forest` ↔ `cave`, thu hồi `ObjectPool`, giải phóng RAM map cũ & đặt đúng `Spawn_from_forest` / `Spawn_from_cave`. |

## Giai đoạn 6 — RPG Systems, Inventory, Equipment, Quests & SaveManager
| Hạng mục | Kết quả | Chi tiết kiểm chứng |
| :--- | :---: | :--- |
| Lên cấp & tăng chỉ số thực tế (HP/NL/ATK/DEF/Crit) | ĐẠT | Xác nhận cộng điểm tự động khi đủ EXP, hồi đầy HP/NL và phát tín hiệu HUD. |
| Vật phẩm rơi 3D (`LootDrop`), Túi đồ & Trang bị | ĐẠT | Nhặt vật phẩm thực tế ngoài bản đồ, dùng bình hồi máu/năng lượng, trang bị kiếm mới cập nhật chỉ số & mesh 3D trên tay. |
| Lưu Local SHA-256 & phục hồi tệp Save lỗi (`.bak`) | ĐẠT | Cố tình làm hỏng `fantasy_rpg_save.json` trong kiểm thử tự động → `SaveManager` tự phát hiện sai checksum và khôi phục nguyên vẹn từ `.bak`. |

## Giai đoạn 7 — Vietnamese UI Suite & AudioManager
| Hạng mục | Kết quả | Chi tiết kiểm chứng |
| :--- | :---: | :--- |
| `AudioManager` 7 bản nhạc OGG & 20 SFX | ĐẠT | Chuyển nhạc mượt (Crossfade) không chồng âm, điều chỉnh độc lập 3 bus `Music`, `SFX`, `UI` + tiếng vang `CaveSFX`. |
| Giao diện Main Menu, HUD, Pause/Túi đồ, Settings, Victory & Game Over | ĐẠT | Toàn bộ tiếng Việt chuẩn Safe Area iPhone Landscape, hỗ trợ mở Túi đồ dùng thuốc/đổi trang bị ngay trong trận. |

## Giai đoạn 8 — Visual Polish (2K PBR, 4K HDRI, Shaders & Particles)
| Hạng mục | Kết quả | Chi tiết kiểm chứng |
| :--- | :---: | :--- |
| Mở rộng 12 bộ vật liệu PBR 2K & HDRI 4K | ĐẠT | Toàn bộ Albedo + NormalGL + AO/Roughness/Metallic gắn trực tiếp lên đường đá, vỏ đại thụ, lòng suối, vòm hang, bệ sắt và sảnh Menu 3D. |
| Shader nước sóng đôi & vệt kiếm phát sáng | ĐẠT | `water_stream.gdshader` + `weapon_slash_arc.gdshader` biên dịch sạch trên Mobile/Metal renderer. |
| Hiệu ứng Lên cấp & Tan biến linh hồn khi chết | ĐẠT | Kết nối trực tiếp vào sự kiện `gain_experience` và `AIState.DEATH`. |

## Giai đoạn 9 — iOS Performance Optimization (LOW / MEDIUM / HIGH, LOD, Culling & Pooling)
| Hạng mục | Kết quả | Chi tiết kiểm chứng |
| :--- | :---: | :--- |
| Pre-warm `ObjectPool` chiến đấu | ĐẠT | Nạp sẵn ≥28 đối tượng hiệu ứng tia lửa & số sát thương trước khi giao chiến (triệt tiêu giật đòn đầu). |
| 3 Mức đồ họa `LOW / MEDIUM / HIGH` thực chất | ĐẠT | Tùy chỉnh thực tế `scaling_3d_scale` (`0.80` / `0.92` / `1.0`), MSAA, Shadow Atlas (`1024..4096`), Occlusion Culling, khoảng cách mờ dần `OmniLight3D` & hạt môi trường mà giữ nguyên 100% số lượng quái. |
| Tối ưu AI tầm xa & giải phóng tài nguyên khi đổi bản đồ | ĐẠT | Tắt tính toán RVO avoidance ở khoảng cách >22m, thu hồi toàn bộ ObjectPool và giải phóng map cũ khi qua `MapPortal`. |
