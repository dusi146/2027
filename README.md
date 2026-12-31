# DUVANSI (2027)

App nhật ký ảnh mỗi ngày — riêng tư, trẻ trung, bo góc mượt mà, đầy animation, tối ưu chuẩn cho **vivo X200 Pro** và **iPhone 14 Pro Max** (kèm `generic_fallback` tự dò phần cứng cho các máy khác).

## Điểm nổi bật đã triển khai

- **Intro & Logo thương hiệu:**
  - Tái hiện thuần Flutter 60/120fps tại [`DuvansiIntroScreen`](lib/screens/intro_screen.dart): chữ **D** và **S** tự vẽ, dải ruy-băng kính lỏng 3D đan chéo trước/sau đổ vào chữ **`v`** phát sáng cyan của **`duvansi`**, mở app bằng hiệu ứng chuyển cảnh mượt mà.
  - Kèm bản gốc WebGL tại [`assets/intro/duvansi_intro.html`](assets/intro/duvansi_intro.html).
  - Logo app tại [`assets/images/duvansi_logo.png`](assets/images/duvansi_logo.png), đã xuất sẵn icon Android (`mipmap-*`), iOS (`AppIcon.appiconset`), và Web.
- **Font đóng gói offline:** `Unbounded` (display) & `Be Vietnam Pro` (đủ dấu tiếng Việt).
- **Hệ thống chuyển động (`lib/widgets/motion.dart`):**
  - `BouncyPress` (spring + haptic trên mọi nút/thẻ).
  - `StaggeredEntrance` (hiệu ứng xuất hiện lần lượt kiểu `.r` của intro).
  - `CircularRevealRoute` (mở Camera & Recap Story dạng vòng tròn lan tỏa).
  - `AnimatedGlowHeader` (header bo cong có ánh sáng nền chuyển động liên tục).
  - `SlidingPillSwitch`, `ShimmerSweep`, `CountUpNumber`, `FloatingAmbient`.
- **Tạo tên người dùng & Vibe màu (`lib/screens/onboarding_screen.dart`):** không slide hướng dẫn rác — 1 màn gọn gàng với live `@handle` preview và 4 bộ màu trẻ trung.
- **Camera tối ưu theo thiết bị (`lib/screens/camera_screen.dart`):**
  - **vivo X200 Pro:** `0.6x (15mm) · 1x (23mm) · 2x (46mm) · 3.7x (85mm ZEISS APO)`.
  - **iPhone 14 Pro Max:** `0.5x (13mm) · 1x (24mm) · 2x (48mm) · 3x (77mm)`.
  - Khung ngắm chuyển mượt `4:3 / 1:1 / 16:9`, lưới `3×3`, Flash, Timer (`0s / 3s / 10s`), Tap-to-Focus + nhấn giữ `AE/AF Lock`, thanh kéo `EV`, chất lượng `Gốc / Nhẹ`.
  - **Không có nút import ảnh từ thư viện** (đảm bảo nguyên tắc không chụp bù).
- **Lưu trữ thông minh:**
  - Mặc định **Vault riêng trong app** (`context.filesDir/vault/` trên Android, `Application Support/vault/` trên iOS) — không lẫn thư viện ảnh cá nhân.
  - Công tắc tùy chọn **+ Album 2027** (Android `MediaStore` `Pictures/2027`, iOS `PHPhotoLibrary` album `2027`).
- **Lịch / Timeline / Day Detail / Recap Story Player:**
  - Lịch tháng có thumbnail + badge số ảnh + đổi sang Timeline bằng nút trượt.
  - Chi tiết ngày có `Hero` animation, vuốt ngang ảnh, sửa note/mood/tag, chọn ảnh bìa, xem EXIF, xóa mềm có hoàn tác.
  - Recap có thống kê count-up, biểu đồ cảm xúc, thống kê máy chụp, và **Story Slideshow Player** kiểu Ken Burns.
- **Nhắc nhở hằng ngày & Google Drive Sync (`2027_Backup/`):** tự tắt nhắc nhở hôm nay ngay khi có ≥ 1 ảnh.

## Tài liệu thiết kế
- [`docs/PRODUCT_SPEC.md`](docs/PRODUCT_SPEC.md)
- [`docs/DEVICE_OPTIMIZATION.md`](docs/DEVICE_OPTIMIZATION.md)
- [`docs/ARCHITECTURE_AND_SYNC.md`](docs/ARCHITECTURE_AND_SYNC.md)

## Build & Chạy

```bash
flutter pub get
flutter analyze
flutter test

# Build APK (arm64 tối ưu cho vivo X200 Pro & Android hiện đại)
flutter build apk --release --target-platform android-arm64

# Build IPA (chạy trên macOS / Xcode hoặc CI macOS)
flutter build ipa --release
```
