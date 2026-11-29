# FANTASY RPG — 3D Action RPG cho iOS (Godot 4.7.2 Stable)

Tựa game **3D Action RPG** góc nhìn thứ ba (Third-Person), màn hình ngang bắt buộc (Landscape), giao diện tiếng Việt hoàn chỉnh, tối ưu **60 FPS** trên backend **Apple Metal** cho iPhone đời mới (đặc biệt **iPhone 16 Pro**) và tự động biên dịch/đóng gói **IPA** thông qua **GitHub Actions (`macos-latest`)**.

---

## 1. Tổng quan Tính năng Đã Hoàn thiện (10 Giai đoạn)

- **Nhân vật Hiệp Sĩ 3D (`Knight.glb`)**: 76 hoạt ảnh chuyển động mượt (Idle, Walk, Run, Sprint, Jump, Fall, Land, Combo 3 đòn, Dodge bất tử i-frames, 3 Kỹ năng chủ động, Trúng đòn, Chết), đồng bộ tốc độ bước chân chống trượt chân và gắn vũ khí động qua `BoneAttachment3D`.
- **Camera Góc nhìn Thứ ba (`ThirdPersonCamera`)**: Bám mượt theo nhân vật, giới hạn góc Pitch `-46°..+22°`, tự động thu khoảng cách né tường/đá bằng `SpringArm3D`, xoay cảm ứng ở nửa phải màn hình hoàn toàn tách biệt với Joystick trái và các nút kỹ năng.
- **Chiến đấu & 3 Kỹ năng Chủ động (`SkillController` + `Hitbox3D` + `DamageCalculator`)**:
  1. **Combo đánh thường 3 đòn** có đệm lệnh, vệt kiếm Shader, Hit-Stop và tính toán Sát thương / Phòng thủ / Chí mạng.
  2. **Kỹ năng 1 — Vòng Xoáy Kiếm Khí**: Chém xoay 360° gây sát thương diện rộng xung quanh nhân vật.
  3. **Kỹ năng 2 — Kiếm Quang Phá Không**: Phóng luồng kiếm khí tầm xa xuyên qua hàng ngũ kẻ địch.
  4. **Kỹ năng 3 — Thiên Phạt Lôi Kiếm**: Giáng cột sét hoàng kim gây sát thương cực lớn và làm **Choáng (Stun)** diện rộng.
- **Hệ thống Quái 9 Trạng thái AI & 2 Boss Đa giai đoạn**:
  - **3 Chủng loại quái**: *Chiến Binh Xương* (cận chiến bền bỉ), *Nhện Độc Rừng Sâu* (đánh nhanh rút lui chiến thuật), *Pháp Sư Hắc Ám* (bắn phép tầm xa & lùi giữ khoảng cách). Đầy đủ 9 trạng thái: `IDLE`, `PATROL`, `DETECT`, `CHASE`, `ATTACK`, `RETREAT`, `TAKE_DAMAGE`, `STUN`, `DEATH` kèm cảm biến tia chống kẹt đường.
  - **2 Boss 3 Giai đoạn riêng biệt**: *Chúa Tể Rừng Thiêng* (Map 1) và *Minh Vương Hắc Động* (Map 2) chuyển giai đoạn tại mốc `100% → ≤65% → ≤30% HP`, thanh máu HUD riêng, hiệu ứng cuồng nộ và phần thưởng Thánh vật.
- **2 Bản đồ Thế giới 3D PBR 2K & HDRI 4K**:
  - **Map 1 — Rừng Thiêng Huyền Ảo (`map_fantasy_forest.tscn`)**: Rừng rộng 110×110m, 72 cây rừng 3D, thảm cỏ/hoa LOD, hồ suối linh khí Shader, 12 bộ vật liệu PBR 2K & HDRI 4K, lá rơi, 3 khu vực giao tranh & Thánh điện Boss.
  - **Map 2 — Hang Động Hắc Ám (`map_dark_cave.tscn`)**: Hang ngầm 100×100m khép kín, 12 cụm tinh thể phát sáng Fresnel, 8 đuốc lửa, sông ngầm phát quang, bụi lơ lửng, tiếng vang `CaveSFX` (`AudioEffectReverb`), Đấu trường Minh Vương & cổng dịch chuyển 2 chiều (`MapPortal`).
- **Hệ thống RPG & Lưu Trữ Cục Bộ (`SaveManager`)**: Cấp độ, EXP, HP, Năng lượng, Vàng, Điểm cao, Túi đồ, Trang bị (thay đổi trực tiếp chỉ số & mô hình kiếm 3D trên tay), Nhiệm vụ, kiểm tra toàn vẹn **SHA-256** và tự động khôi phục từ bản sao lưu `.bak` khi tệp save lỗi.
- **Âm thanh & Giao diện Tiếng Việt**: `AudioManager` chuyển mượt 7 bản nhạc nền OGG + 20 SFX trên 4 bus (`Music`, `SFX`, `UI`, `CaveSFX`), đầy đủ Main Menu 3D, HUD Safe Area iPhone, Pause + Túi đồ tương tác, Settings (3 mức đồ họa `THẤP / TRUNG BÌNH / CAO`), Victory & Game Over.

---

## 2. Cấu trúc Dự án (`res://`)

```text
res://
├── .github/workflows/build-ipa.yml   # CI/CD tự động build Xcode & IPA trên macos-latest + Watchdog tự build lại
├── scenes/
│   ├── main/game_world.tscn
│   ├── player/player.tscn
│   ├── enemies/ (enemy_warrior.tscn, enemy_spider.tscn, enemy_mage.tscn)
│   ├── bosses/ (boss_forest_guardian.tscn, boss_cave_overlord.tscn)
│   ├── maps/ (map_fantasy_forest.tscn, map_dark_cave.tscn)
│   └── ui/ (main_menu.tscn, hud.tscn, pause_menu.tscn, settings_menu.tscn, result_screen.tscn)
├── scripts/
│   ├── managers/ (game_manager.gd, save_manager.gd, audio_manager.gd, object_pool.gd, game_world.gd, ...)
│   ├── player/ (player_controller.gd, player_animator.gd, third_person_camera.gd)
│   ├── combat/ (damage_calculator.gd, hitbox_3d.gd, projectile_3d.gd, skill_controller.gd, combat_vfx_factory.gd)
│   ├── enemies/ (enemy_base.gd)
│   ├── bosses/ (boss_controller.gd)
│   ├── systems/ (item_database.gd, loot_drop.gd, map_portal.gd, pbr_material_helper.gd, ios_optimizer.gd)
│   └── ui/ (virtual_joystick.gd, touch_action_pad.gd, hud_controller.gd, main_menu.gd, pause_menu.gd, settings_menu.gd, result_screen.gd)
├── shaders/ (portal_swirl, crystal_glow, skill_aoe_ring, water_stream, weapon_slash_arc)
├── assets/ (characters, enemies, weapons, environments, textures 2K PBR & 4K HDRI, audio OGG/WAV, icons)
├── tests/ (test_runner.tscn, run_all_tests.gd, extended_gameplay_checks.gd)
├── CREDITS.md
├── TEST_REPORT.md
├── export_presets.cfg
└── project.godot
```

---

## 3. Phân biệt Chữ ký Ứng dụng & Hướng dẫn Cài đặt IPA lên iPhone

Workflow [`.github/workflows/build-ipa.yml`](.github/workflows/build-ipa.yml) phân biệt rõ 3 trạng thái IPA:

1. **IPA chưa ký (`FantasyRPG-Unsigned.ipa`)**: Được tạo mặc định khi kho lưu trữ chưa cấu hình chứng chỉ trả phí của Apple Developer. Đã biên dịch hoàn chỉnh mã máy `arm64` (`Release-iphoneos`) và đóng gói dữ liệu `.pck` vào `Payload/FantasyRPG.app`, nhưng **không thể cài đặt trực tiếp mặc định qua Safari/Finder** trên iPhone chưa ký.
2. **IPA đã ký (`FantasyRPG-Signed.ipa`)**: Tự động được xuất ra bởi `xcodebuild archive` + `-exportArchive` ngay khi bạn thêm 4 GitHub Secrets: `IOS_P12_BASE64`, `IOS_P12_PASSWORD`, `IOS_PROVISION_BASE64`, `APPLE_TEAM_ID`.
3. **Cách cài đặt thực tế lên iPhone 16 Pro của bạn ngay lập tức**:
   - **Cách 1 (Sideloadly / AltStore — Nhanh nhất trên Windows hoặc macOS)**: Tải `FantasyRPG-Unsigned.ipa` từ mục **Actions → Artifacts (`FantasyRPG-iOS-IPA`)** hoặc trang **Releases (`v1.0.0-latest`)**, mở Sideloadly/AltStore, đăng nhập Apple ID cá nhân để công cụ tự ký chứng chỉ cá nhân và cài thẳng vào iPhone.
   - **Cách 2 (Mở trực tiếp bằng Xcode trên macOS)**: Tải artifact `FantasyRPG-XcodeProject`, giải nén mở `FantasyRPG.xcodeproj`, chọn **Signing & Capabilities → Team (Apple ID của bạn)**, cắm iPhone và nhấn **Run**.
