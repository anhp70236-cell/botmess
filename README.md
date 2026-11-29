# FANTASY RPG — 3D Action RPG cho iOS (Godot 4.7.2)

Tựa game **3D Action RPG** góc nhìn thứ ba (Third-Person), màn hình ngang (Landscape), giao diện tiếng Việt hoàn chỉnh, tối ưu 60 FPS với backend **Apple Metal** cho các dòng iPhone đời mới (đặc biệt **iPhone 16 Pro**) và tự động đóng gói IPA trên **GitHub Actions (`macos-latest`)**.

---

## Thông số Kỹ thuật
- **Engine**: Godot 4.7.2 Stable (`mobile` renderer + `metal` iOS driver + ASTC/ETC2 VRAM compression)
- **Ngôn ngữ**: GDScript 2.0 (kiến trúc phân tách hệ thống rõ ràng)
- **Nền tảng**: iOS 15.0+ (`arm64`, Bundle ID: `com.example.fantasyrpg`)
- **Chế độ hiển thị**: Landscape bắt buộc, tương thích Safe Area (Dynamic Island & Home Indicator)
- **Ngôn ngữ giao diện**: Tiếng Việt
- **Lưu trữ**: Local Save có kiểm tra toàn vẹn dữ liệu & khôi phục bản sao lưu

## Quy trình Build IPA Tự động (GitHub Actions)
Workflow [`.github/workflows/build-ipa.yml`](.github/workflows/build-ipa.yml) thực hiện:
1. Kiểm tra trạng thái commit hiện tại + cơ chế **Watchdog tự động build lại mỗi 20 phút** nếu hết máy Mac hoặc gặp lỗi mạng tạm thời.
2. Nạp **Git LFS** có bộ nhớ đệm `actions/cache` để bảo toàn băng thông LFS.
3. Cài đặt **Godot 4.7.2-stable** + bộ **Export Templates** chính thức trên `macos-latest`.
4. Import tài nguyên ASTC/GLB/Audio và chạy bộ **kiểm thử tự động headless** trước khi xuất bản.
5. Xuất **Xcode Project** chuẩn iOS, biên dịch `Release-iphoneos` (`arm64`) bằng `xcodebuild` và đóng gói thành **IPA** tải về trong mục **Actions → Artifacts (`FantasyRPG-iOS-IPA`)**.

## Phân biệt Chữ ký Ứng dụng iOS (IPA Signing)
- **IPA chưa ký (`FantasyRPG-Unsigned.ipa`)**: Mặc định khi kho lưu trữ chưa cấu hình chứng chỉ trả phí của Apple (`IOS_P12_BASE64`, `IOS_PROVISION_BASE64`, `APPLE_TEAM_ID`). Tệp đã biên dịch hoàn chỉnh mã máy `arm64` và dữ liệu `.pck`, nhưng **không thể cài đặt trực tiếp mặc định lên iPhone chưa ký**.
- **Cách cài đặt lên iPhone thật**:
  1. **Sideloadly / AltStore** (Windows/macOS): Chọn tệp `FantasyRPG-Unsigned.ipa`, nhập Apple ID cá nhân để tự động ký và cài lên iPhone.
  2. **Xcode trên macOS**: Tải artifact `FantasyRPG-XcodeProject`, mở `FantasyRPG.xcodeproj`, chọn **Team (Personal Team / Apple Developer)** trong mục *Signing & Capabilities* rồi nhấn **Run**.
  3. **Tự động ký trên GitHub Actions**: Thêm các GitHub Secrets `IOS_P12_BASE64`, `IOS_P12_PASSWORD`, `IOS_PROVISION_BASE64`, `APPLE_TEAM_ID` để workflow tự động xuất `FantasyRPG-Signed.ipa`.
