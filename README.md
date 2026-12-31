# DUVANSI (2027)

App nhật ký ảnh mỗi ngày — riêng tư, trẻ trung, bo góc mượt mà, đầy chuyển động, tối ưu ngầm phần cứng cho **vivo X200 Pro** và **iPhone 14 Pro Max** (tự fallback an toàn cho các máy khác).

## Phiên bản v1.1.0

- **Intro chữ ký `DuVanSi` sống động (`lib/widgets/duvansi_signature.dart`):**
  - Tái hiện sắc nét `DUVANSI_chữ_ký_(2)-g9g8vc.html` (7 nét thư pháp, bề rộng ngòi biến thiên, bóng mềm, ánh xà cừ chảy liên tục).
  - Sau khi viết xong, chữ ký **bay mượt lên góc trái header Trang chủ** và **tiếp tục chuyển động mãi** nhờ `ValueNotifier` + `RepaintBoundary` (0 widget rebuild, khóa 120fps).
- **Vào thẳng `Hôm nay`:** bỏ màn hình đăng nhập; chỉnh tên hiển thị, `@username`, và vibe màu ở tab **Tôi**.
- **Giao diện sạch gọn:** bỏ hoàn toàn các text kỹ thuật thừa (`vivo X200 Pro`, `không lưu lẫn thư viện`, `hồ sơ tối ưu`) khỏi UI — việc tối ưu camera vẫn chạy ngầm theo phần cứng.
- **Chuyển động mượt mà toàn app:**
  - Mở **Camera** từ bất kỳ tab nào: toàn bộ thẻ/khung trên tab hiện tại **tách bay sang 2 bên**, thanh nav trượt xuống, camera mở ra từ tâm; đóng camera thì bay ngược lại vị trí cũ.
  - Chuyển tab theo hướng trượt ngang: tab cũ bay ra, tab mới bay vào.
- **CameraX thật trên Android (`DuvansiCameraView.kt`):**
  - `CAPTURE_MODE_MAXIMIZE_QUALITY`, bật `OIS`, tắt EIS tĩnh, hỗ trợ `0.6x / 1x / 2x / 3.7x`, Flash, Timer (`0s / 3s / 10s`), `4:3 / 1:1 / 16:9`, lưới `3×3`, Tap-to-Focus + nhấn giữ `AE/AF Lock`, thanh kéo `EV`, lật camera trước/sau.
  - `PreviewView.ImplementationMode.COMPATIBLE` để bo góc + scale/fade không nháy đen khi mở camera.
  - Tự động trích xuất EXIF (ISO, tốc độ màn trập, kích thước), tạo thumbnail `480px`, tính `SHA-256`, lưu vào **Vault riêng** (`context.filesDir/vault/`).
- **Lưu vị trí (GPS + Geocoder):** tự lưu tọa độ & địa điểm tiếng Việt kèm ảnh (có công tắc bật/tắt ở tab **Tôi**).
- **Xin quyền 1 lần + Quản lý quyền ở tab `Tôi`:** xin Camera, Vị trí, Thông báo cùng lúc ngay sau khi vào app; nếu lỡ bỏ qua sẽ hiển thị trạng thái và nút cấp lại / mở cài đặt máy ngay trong **Tôi** (kèm chấm đỏ báo hiệu trên tab **Tôi**).
- **Nhắc nhở hằng ngày tùy chỉnh:** thêm, sửa giờ, sửa lời nhắc, bật/tắt, xóa không giới hạn ngay trong tab **Tôi** (tự tắt nhắc hôm nay khi đã có ≥ 1 ảnh).

## Tài liệu thiết kế
- [`docs/PRODUCT_SPEC.md`](docs/PRODUCT_SPEC.md)
- [`docs/DEVICE_OPTIMIZATION.md`](docs/DEVICE_OPTIMIZATION.md)
- [`docs/ARCHITECTURE_AND_SYNC.md`](docs/ARCHITECTURE_AND_SYNC.md)

## Build & Chạy

```bash
flutter pub get
flutter analyze
flutter test

# Build APK (arm64)
flutter build apk --release --target-platform android-arm64

# Build IPA (macOS / Xcode)
flutter build ipa --release
```
