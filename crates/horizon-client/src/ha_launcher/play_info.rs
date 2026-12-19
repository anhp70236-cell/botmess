use super::*;

pub(super) fn draw(ui: &mut Ui, _targets: &mut Vec<([f32; 4], Action)>, [x, y, w, h]: [f32; 4]) {
    let left = x + 22.;
    let width = w - 44.;
    let wide = width >= 500.;
    let top = y + 79.;
    let bottom = y + h - 22.;
    let split = width * 0.5;
    let device = horizon_gamecontroller::pocket::hardware()
        .split(" (")
        .next()
        .unwrap_or_default();
    let os = horizon_gamecontroller::pocket::system_version();
    let badge = "Metal · 90–120 FPS Mở khóa cứng";
    if wide {
        let bx = left + width - ui.measure(Face::SemiBold, 13.5, badge);
        ui.text(Face::SemiBold, 13.5, bx, y + 20., my3_accent(), badge);
    }
    let info = format!("{device}  ·  {os}");
    let label = ui.fit_text(Face::Medium, 13., &info, if wide { width - 248. } else { width });
    let dx = if wide {
        left + width - ui.measure(Face::Medium, 13., &label)
    } else {
        left
    };
    ui.text(
        Face::Medium,
        13.,
        dx,
        if wide { y + 49. } else { y + 52. },
        my3_muted(),
        &label,
    );
    ui.fill(left, top - 7., width, 1., my3_border());

    let features_left = [
        "•  Mở khóa cứng 90–120 FPS mượt mà",
        "•  Giao diện kính mờ trong suốt chuẩn iOS",
        "•  Tự động yêu cầu xoay ngang khi vào game",
        "•  Hỗ trợ iPhone 8 trở lên & iOS thấp",
    ];
    let features_right = [
        "•  Đồ họa Cao cấp, ánh sáng mượt & mây 3D",
        "•  Mod tích hợp sẵn, bật là chạy ngay",
        "•  Hỗ trợ cài thêm gói tài nguyên & shader",
        "•  Toàn bộ giao diện Tiếng Việt 100%",
    ];
    let columns = [
        ("HIỆU NĂNG & HIỂN THỊ", left, split - 10., features_left),
        ("ĐỒ HỌA & MOD", left + split, width - split, features_right),
    ];
    let step = ((bottom - top - 20.) / 4.).max(18.);
    for (title, cx, cw, items) in columns {
        ui.text(Face::SemiBold, 11., cx, top, my3_accent(), title);
        for (i, text) in items.iter().enumerate() {
            let row = top + 18. + step * i as f32;
            let size = (step - 3.).clamp(10., 13.);
            let fitted = ui.fit_text(Face::Regular, size, text, cw);
            ui.text(
                Face::Regular,
                size,
                cx,
                row + (step - size) * 0.5 - 1.,
                my3_text(),
                &fitted,
            );
        }
    }
}
