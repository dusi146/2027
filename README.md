# Rì Cáp — iOS IPA Builds

- **Latest:** `RiCap-v1.5.1.ipa` (unsigned, `1.5.1+10`, từ GitHub Actions run `53286227775`)
  - Tải trực tiếp: https://github.com/dusi146/2027/raw/ipa/RiCap-v1.5.1.ipa
  - Bao gồm: Đã gắn **iOS OAuth Client ID** (`com.duvansi.duvansi`) + URL scheme để đăng nhập & sao lưu Google Drive trực tiếp trên iOS; thêm **nút/pill EV trực tiếp trên thanh trên cùng** + kéo dọc chỉnh EV cạnh vòng lấy nét + nút chạm đặt lại `0.0`; sửa triệt để **Live Photo trên iOS** (12MP cap tránh xung đột 48MP, ghi tệp tạm chuẩn Apple `AVCam`, dùng codec phần cứng mặc định, khôi phục `AVAudioSession`, `deinit` dừng session, báo lỗi rõ nếu thiết bị từ chối); đồng bộ lại toàn bộ cài đặt camera khi `UiKitView` gắn xong.
- Previous: `RiCap-v1.5.0.ipa`, `RiCap-v1.4.1.ipa`, `RiCap-v1.4.0.ipa`, `RiCap-v1.3.1.ipa`, `RiCap-v1.2.1.ipa`

> Lưu ý: Bản IPA chưa ký (unsigned) — ký bằng chứng chỉ còn hạn (trên ESign tắt 3 nút tuỳ chọn khi ký) hoặc cài qua Sideloadly / AltStore / SideStore.
