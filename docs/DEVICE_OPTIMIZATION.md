# Tối ưu Camera & Hiệu năng theo thiết bị mục tiêu

> Mục tiêu: Đạt độ nét, màu sắc, chống rung và tốc độ chụp **tiệm cận/ngang camera gốc** trên **vivo X200 Pro** và **iPhone 14 Pro Max**, đồng thời xây dựng cơ chế **Capability Detection (tự nhận diện phần cứng)** để mọi máy Android/iOS khác vẫn hoạt động ổn định, không crash.

---

## 1. Kiến trúc Profile thiết bị (Device Capability Layer)

Không hard-code logic chỉ cho 2 máy khiến máy khác bị lỗi. Thay vào đó, tách làm 3 tầng:

```
CameraEngine
 ├── Profile: vivo_x200_pro   (Android — tuned presets & Camera2/Extensions flags)
 ├── Profile: iphone_14_pm    (iOS — tuned presets & AVFoundation Pro settings)
 └── Profile: generic_fallback (Tự dò lens, HDR, max resolution, OIS từ OS API)
```

Mỗi profile chỉ định nghĩa **ưu tiên phần cứng & preset an toàn**, luôn có fallback nếu OS/ROM trả về danh sách khác.

---

## 2. Profile #1: vivo X200 Pro (Android — APK)

### Thông số phần cứng tham chiếu
- **SoC:** MediaTek Dimensity 9400
- **Màn hình:** 6.78" LTPO AMOLED 120Hz (1260 × 2800)
- **Hệ thống camera sau:**
  - **Ultra-wide (`0.6x`):** 50 MP, ~15mm equiv, f/2.0, có AF (1/2.76")
  - **Main (`1x`):** 50 MP Sony LYT-818, ~23mm equiv, f/1.57, 1/1.28", PDAF, OIS
  - **Telephoto (`3.7x`):** 200 MP Samsung S5KHP9 ZEISS APO Periscope, ~85mm equiv, f/2.67, 1/1.4", PDAF, OIS, floating macro
- **Camera trước:** 32 MP (~20mm equiv, f/2.0)
- **Hệ điều hành:** Android 15 (có thể lên Android 16), OriginOS / FuntouchOS

### Chiến lược tối ưu độ nét & chống mờ trên X200 Pro
1. **Ưu tiên `CameraX` + `Camera2Interop` & `ExtensionsManager`:**
   - Dùng `ImageCapture.CAPTURE_MODE_MAXIMIZE_QUALITY` (không bao giờ dùng `MINIMIZE_LATENCY` cho ảnh chính).
   - **Kiểm tra Vendor Extensions lúc khởi chạy:**
     - `ExtensionMode.HDR`: bật nếu máy báo hỗ trợ để giữ chi tiết vùng sáng/tối tốt như app gốc.
     - `ExtensionMode.NIGHT`: tự gợi ý bật (hoặc mode Auto Night) khi môi trường thiếu sáng.
     - `ExtensionMode.AUTO`: test thực tế trên firmware OriginOS/FuntouchOS (một số bản vivo mở rộng ISP tốt qua `AUTO`/`HDR`, số khác `Camera2` chuẩn sắc nét hơn khi không bị over-sharpen).
2. **Xử lý cụm đa ống kính (Logical vs Physical Cameras):**
   - vivo thường expose một **logical multi-camera ID** cho phép zoom mượt và một số **physical ID** ẩn/hiện tùy phiên bản ROM.
   - Ở lớp `DeviceProfile`:
     - Quét `CameraCharacteristics.PHYSICAL_CAMERA_IDS` để lập bảng ống kính thực tế.
     - Preset nút bấm nhanh trên UI: **`0.6x` (15mm) · `1x` (23mm) · `2x` (46mm crop cảm biến chính) · `3.7x` (85mm periscope)**.
     - Nếu ROM không cho mở trực tiếp physical ID của ống kính tele 200MP trong `Camera2`, fallback mượt sang **zoom ratio (`CONTROL_ZOOM_RATIO`)** trên logical camera (chắc chắn không crash).
3. **Định dạng lưu & dung lượng hợp lý:**
   - Mặc định lưu **JPEG 95%** (hoặc **HEIF** nếu `HEIC` encoder ổn định trên bản ROM đó — cần benchmark thực tế trên X200 Pro).
   - Khóa độ phân giải ở **bản binned chất lượng cao nhất (~12.5 MP / 50 MP tùy khả năng Camera2 expose)** ở tỉ lệ chuẩn cảm biến **`4:3`** để chi tiết tốt mà không làm app nặng/đơ khi xử lý.
   - Tùy chọn **High-Res / RAW (DNG)** chỉ hiển thị nếu camera device báo `REQUEST_AVAILABLE_CAPABILITIES_RAW`.
4. **Chống mờ (Anti-blur) & lấy nét:**
   - Bật **OIS (`LENS_OPTICAL_STABILIZATION_MODE_ON`)** cho Main & Telephoto.
   - Tắt EIS trong chế độ chụp ảnh tĩnh (tránh crop & giảm nét).
   - Hỗ trợ **Tap-to-Focus + AF/AE Lock** (`FOCUS_MODE_AUTO` khi chạm, `CONTINUOUS_PICTURE` khi thả).
   - Khi thiếu sáng mà phát hiện rung tay (dựa trên gyroscope / accelerometer nhẹ lúc bấm chụp), ưu tiên giới hạn shutter không quá chậm ở chế độ Handheld.
5. **Lưu ý đặc thù OriginOS / FuntouchOS (Rất quan trọng!):**
   - **Tối ưu pin & chạy nền:** vivo quản lý background process rất gắt → cần màn hình hướng dẫn nhẹ để user cho phép:
     - **Autostart / Background Activity** (để notification nhắc nhở hằng ngày & WorkManager sync Google Drive không bị kill).
     - `Exact Alarm` permission (`SCHEDULE_EXACT_ALARM` / fallback `AlarmManager` hoặc `WorkManager` linh hoạt) để nhắc đúng giờ mỗi tối.
   - **Tần số quét 120Hz:** Set preferred refresh rate mượt cho màn hình Timeline/Calendar, nhưng giới hạn Preview frame rate hợp lý (30/60fps tùy ánh sáng) để không nóng máy và không tối preview.
   - **Edge-to-edge & Display cutout:** Căn chỉnh UI camera tránh vùng camera nốt ruồi và thanh gesture bar.

### Checklist test thực tế trên vivo X200 Pro (khi có bản build)
- [ ] So sánh độ nét/dải sáng ảnh 1x chụp từ app vs app Camera gốc (ngoài trời, trong nhà, ngược sáng, ban đêm).
- [ ] Kiểm tra chuyển `0.6x ↔ 1x ↔ 3.7x` có bị lag, đen màn hình, hoặc nhảy sai ống kính không.
- [ ] Kiểm tra chụp cận cảnh (macro) với ống kính 3.7x periscope / ultrawide.
- [ ] Test thông báo nhắc chụp sau khi màn hình tắt 8–12 tiếng trên OriginOS/FuntouchOS.
- [ ] Test upload Google Drive nền qua Wi-Fi khi app ở trạng thái background.

---

## 3. Profile #2: iPhone 14 Pro Max (iOS — IPA)

### Thông số phần cứng tham chiếu
- **SoC:** Apple A16 Bionic
- **Màn hình:** 6.7" LTPO Super Retina XDR OLED 120Hz (ProMotion)
- **Hệ thống camera sau:**
  - **Ultra-wide (`0.5x`):** 12 MP, 13mm equiv, f/2.2, 120° FOV, 100% Focus Pixels (có Macro)
  - **Main (`1x` / `2x` crop):** 48 MP Quad-Pixel, 24mm equiv, f/1.78, sensor-shift OIS gen 2, 100% Focus Pixels; hỗ trợ `2x` 12 MP (48mm equiv) chất lượng quang học
  - **Telephoto (`3x`):** 12 MP, 77mm equiv, f/2.8, OIS
- **LiDAR Scanner:** hỗ trợ lấy nét nhanh thiếu sáng
- **Camera trước:** 12 MP, 23mm equiv, f/1.9, AF
- **Định dạng gốc:** HEIF, JPEG, DNG (Apple ProRAW)

### Chiến lược tối ưu độ nét & màu sắc trên iPhone 14 Pro Max
1. **Dùng `AVCaptureDevice.DeviceType.builtInTripleCamera`:**
   - Cho phép chuyển đổi siêu mượt giữa `0.5x`, `1x`, `2x`, `3x` và tận dụng **auto macro switching** ở khoảng cách gần (kèm nút bật/tắt Macro thủ công để user chủ động).
   - Thiết lập preset `sessionPreset = .photo` (tự khai thác **Photonic Engine + Deep Fusion + Smart HDR 4**).
2. **Ưu tiên chất lượng chụp cao nhất:**
   - `photoOutput.maxPhotoQualityPrioritization = .quality`
   - `settings.photoQualityPrioritization = .quality`
   - **Độ phân giải 12 MP vs 48 MP:**
     - Mặc định chụp **12 MP HEIF** (tận dụng đầy đủ Photonic Engine + dung lượng nhẹ ~2–3 MB, sync Google Drive nhanh).
     - Tùy chọn **Pro Mode (48 MP ProRAW / DNG hoặc High-Res)** cho những khoảnh khắc đặc biệt (cảnh báo dung lượng lớn ~25–75 MB/ảnh khi bật).
   - Bật `settings.isHighResolutionPhotoEnabled` (hoặc `maxPhotoDimensions` trên iOS 16+) theo khả năng của từng lens.
3. **Chống mờ & trải nghiệm pro:**
   - `isAutoStillImageStabilizationEnabled = true` (kết hợp sensor-shift OIS gen 2).
   - Hỗ trợ **Tap-to-Focus + Exposure Bias Slider** (`setExposureTargetBias`), **AE/AF Lock** khi nhấn giữ.
   - Bật **Zero Shutter Lag / responsive capture** (`isResponsiveCaptureEnabled` trên iOS 17+ nếu máy chạy OS mới) nhưng vẫn giữ ưu tiên `.quality` cho ảnh lưu chính.
   - Phản hồi xúc giác (**Haptic Feedback**) sắc nét khi bấm chụp và khi chuyển tiêu cự (`0.5x / 1x / 2x / 3x`) nhờ Taptic Engine.
4. **Màu sắc & Hiển thị ProMotion:**
   - Giữ **Wide Color (Display P3)** từ lúc chụp đến lúc hiển thị (tránh convert nhầm về sRGB làm ảnh xỉn màu).
   - Tối ưu ảnh thumbnail và cache cuộn danh sách bằng `NSCache` + decode off-main-thread để Calendar/Timeline luôn đạt **120fps ProMotion**.
5. **Chạy nền & Thông báo trên iOS:**
   - `UNUserNotificationCenter` với `UNCalendarNotificationTrigger` (nhắc hằng ngày) + tự động gọi `removePendingNotificationRequests` khi đã chụp đủ ≥1 ảnh trong ngày.
   - Google Drive Sync nền dùng `BGAppRefreshTask` / `BGProcessingTask` (chạy khi cắm sạc & có Wi-Fi) + đồng bộ chủ động mỗi khi mở app/vừa chụp xong.

### Checklist test thực tế trên iPhone 14 Pro Max (khi có bản build)
- [ ] So sánh màu P3 & độ nét HEIF chụp từ app vs app Camera gốc (Photonic Engine / Smart HDR 4).
- [ ] Kiểm tra chuyển `0.5x ↔ 1x ↔ 2x ↔ 3x` và chuyển Macro tự động khi đưa gần vật thể (< 10–15cm).
- [ ] Kiểm tra chụp đêm thiếu sáng với LiDAR AF.
- [ ] Kiểm tra `PHPhotoLibrary` (nếu user bật chế độ lưu thêm vào album riêng `2027`).
- [ ] Kiểm tra cuộn Calendar 365 ảnh ở 120fps không drop frame, không vọt RAM.

---

## 4. Fallback chuẩn cho mọi thiết bị khác (`generic_fallback`)

Khi app chạy trên máy **không phải** vivo X200 Pro hoặc iPhone 14 Pro Max:
- **Android:**
  - Dùng `CameraX` mặc định, tự phát hiện `hasBackCamera`, `hasUltraWide`, `zoomState.minZoomRatio / maxZoomRatio`.
  - Chỉ bật `ExtensionsManager` khi `isExtensionAvailable(selector, mode)` trả về `true`.
  - Nếu thiết bị yếu (RAM < 6GB), giảm kích thước cache ảnh và thumbnail xuống mức an toàn để tránh `OutOfMemoryError`.
  - Fallback `JPEG 92%` nếu `HEIF` encoder không có sẵn hoặc lỗi.
- **iOS:**
  - Thử `builtInTripleCamera` → nếu không có thì `builtInDualWideCamera` → `builtInDualCamera` → `builtInWideAngleCamera`.
  - Chỉ hiển thị nút zoom theo các tiêu cự máy thực sự có (`0.5x`, `1x`, `2x`, `3x`...).
  - Chỉ hiển thị tùy chọn ProRAW/48MP nếu `availableRawPhotoPixelFormatTypes` / `supportedMaxPhotoDimensions` hỗ trợ.
- **Tất cả máy:**
  - Lưu **EXIF device tag** (`deviceModel`, `lensLabel`, `focalLengthMm`) vào metadata để sau này lọc/recap biết ảnh nào chụp bằng máy nào.
