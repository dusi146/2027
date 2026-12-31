# Kiến trúc Hệ thống, Dữ liệu & Đồng bộ Google Drive

> Trạng thái: **Draft v1.0 (Chưa code)**  
> Định hướng: **Offline-first**, bảo toàn chất lượng ảnh gốc, không mất dữ liệu, đồng bộ đa thiết bị (**vivo X200 Pro ↔ iPhone 14 Pro Max**) thông qua Google Drive cá nhân.

---

## 1. Lựa chọn kiến trúc phát triển (APK + IPA)

| Phương án | Camera X200 Pro / 14 PM | Tốc độ dev | Chi phí bảo trì | Phù hợp khi |
|---|---|---|---|---|
| **A. Dual Native (Kotlin + Jetpack Compose & Swift + SwiftUI)** | **10/10** — kiểm soát trực tiếp Camera2/Extensions & AVFoundation | Chậm hơn (2 codebase) | Cao hơn | Muốn chất lượng camera, 120Hz & pin tối đa nhất |
| **B. Flutter + Native Camera Module (Platform View/Channel)** | **9/10** — nếu viết riêng camera bằng Kotlin/Swift thay vì dùng plugin camera mặc định | **Nhanh nhất** — chung toàn bộ Calendar, Note, Drive Sync, Recap | Thấp | Muốn làm nhanh cả APK + IPA với 1 codebase UI/logic |

> **Khuyến nghị thực tế:**  
> Nếu bạn làm cá nhân hoặc team nhỏ, **Phương án B (Flutter cho UI/DB/Sync + 2 module Camera Native viết riêng bằng Kotlin `CameraX/Camera2` và Swift `AVFoundation`)** cho tỉ lệ hiệu quả cao nhất: camera vẫn nét như native, trong khi phần Calendar/Timeline/Google Drive Sync/Recap chỉ cần viết 1 lần cho cả APK và IPA.  
> Nếu bạn ưu tiên độ mượt & độ "chuẩn hãng" tuyệt đối và sẵn sàng tách 2 project riêng, chọn **Phương án A**.

---

## 2. Cấu trúc lưu trữ Offline (Local Vault)

Ảnh được lưu **tách biệt khỏi thư viện máy** (trừ khi người dùng chủ động bật tùy chọn sao chép sang album riêng `2027`).

```text
<AppPrivateRoot>/vault/
├── originals/
│   └── 2027/
│       └── 01/
│           ├── 2027-01-01_<photoId>.heic   # hoặc .jpg (chất lượng gốc)
│           └── 2027-01-01_<photoId2>.heic
├── thumbs/
│   └── 2027/
│       └── 01/
│           ├── 2027-01-01_<photoId>_sm.jpg  # 480px (dùng cho Calendar grid)
│           └── 2027-01-01_<photoId>_md.jpg  # 1080px (dùng cho Timeline / Recap preview)
├── meta/
│   └── sync_queue.db                        # SQLite / local DB
└── exports/                                 # File tạm khi xuất recap/video
```

### Quy tắc dung lượng & tốc độ
- **Calendar Grid** chỉ load `_sm.jpg` (~30–60 KB/ảnh) → 365 ảnh chỉ ~18 MB RAM/disk cache, cuộn cực mượt.
- **Mở chi tiết ảnh** mới load file gốc trong `originals/`.
- **Mỗi ảnh lưu `sha256`** ngay lúc tạo để phát hiện trùng lặp và kiểm tra toàn vẹn khi upload/tải về từ Google Drive.

---

## 3. Data Model (Sẵn sàng cho nhiều ảnh/ngày & Recap)

### `DayEntry` (1 bản ghi cho mỗi ngày)
```json
{
  "dayKey": "2027-01-01",
  "timezone": "Asia/Ho_Chi_Minh",
  "coverPhotoId": "ph_01j...",
  "dailyNote": "Ngày đầu năm đi cà phê sáng, trời mát.",
  "mood": "happy",
  "tags": ["coffee", "new-year"],
  "photoCount": 2,
  "updatedAtUtc": "2027-01-01T14:22:10Z"
}
```

### `PhotoItem` (1..N ảnh trong mỗi ngày)
```json
{
  "photoId": "ph_01j...",
  "dayKey": "2027-01-01",
  "capturedAtUtc": "2027-01-01T02:15:40Z",
  "timeSource": "ntp_verified",
  "note": "Ly bạc xỉu đầu năm",
  "relativePath": "originals/2027/01/2027-01-01_ph_01j....heic",
  "thumbPath": "thumbs/2027/01/2027-01-01_ph_01j..._sm.jpg",
  "mimeType": "image/heic",
  "width": 4032,
  "height": 3024,
  "sizeBytes": 2845120,
  "sha256": "a3f9...",
  "device": {
    "model": "iPhone 14 Pro Max",
    "platform": "ios",
    "lensLabel": "1x",
    "focalLengthMm": 24,
    "iso": 64,
    "shutterSpeed": "1/120"
  },
  "syncState": "synced",
  "driveFileId": "1AbC...",
  "isDeleted": false
}
```

> Lưu ý thiết kế: Dùng **Soft Delete (`isDeleted: true`)** để đồng bộ xóa giữa 2 máy an toàn, tránh trường hợp máy này xóa mà máy kia upload lại.

---

## 4. Đồng bộ Google Drive (REST API v3)

### Chọn Scope phù hợp
| Scope | Hiển thị trên Google Drive | Ưu điểm | Nhược điểm |
|---|---|---|---|
| **`drive.file`** *(Khuyên dùng)* | Thấy thư mục `2027_Backup/` ngay trên Drive | User tự kiểm tra, tự tin không mất ảnh, dễ tải zip thủ công khi cần | Nếu user lỡ tay xóa file trong folder Drive thì mất bản backup đó |
| **`drive.appdata`** | Ẩn hoàn toàn trong vùng riêng của app | An toàn khỏi thao tác xóa nhầm | User không mở Drive xem ảnh trực tiếp được |

### Cấu trúc thư mục trên Google Drive (`drive.file`)
```text
My Drive/
└── 2027_Backup/
    ├── manifest/
    │   └── 2027-01.json          # Tổng hợp DayEntry & PhotoItem của tháng
    └── photos/
        └── 2027/
            └── 01/
                ├── <photoId>.heic
                └── <photoId>_sm.jpg
```

### Luồng đồng bộ an toàn (Sync Engine)
1. **Khi chụp xong ảnh mới:**
   - Lưu file gốc + thumbnail + record local DB ngay lập tức (`syncState = "pending"`).
   - Đưa vào hàng đợi upload nền (`WorkManager` trên Android / `BGProcessingTask` trên iOS).
2. **Điều kiện chạy nền:**
   - Mặc định: **Chỉ Wi-Fi** (tùy chọn cho phép dùng 4G/5G trong Settings).
   - Upload thumbnail + manifest JSON trước (nhẹ, đồng bộ rất nhanh), sau đó mới upload ảnh gốc.
3. **Chống xung đột (Multi-device: X200 Pro ↔ 14 Pro Max):**
   - `photoId` sinh theo UUID/ULID duy nhất → 2 máy chụp cùng ngày vẫn **gộp chung** vào `DayEntry`, không ghi đè mất ảnh nhau.
   - `dailyNote`, `mood`, `tags`, `coverPhotoId` giải quyết theo **Last-Write-Wins (`updatedAtUtc`)**.
4. **Xác thực:**
   - OAuth 2.0 (Google Sign-In SDK cho Android & iOS).
   - **Không lưu client secret nhạy cảm trong app** (dùng PKCE / platform OAuth client ID riêng cho Android SHA-1 và iOS Bundle ID).
5. **Khôi phục khi cài mới / đổi máy:**
   - Đăng nhập Google → tải `manifest/*.json` trước → hiển thị ngay toàn bộ Calendar với thumbnail `_sm.jpg` (nhanh, tốn ít dung lượng).
   - Ảnh gốc (`originals/`) tải **on-demand khi mở xem** hoặc bấm **"Tải toàn bộ ảnh gốc về máy"**.

---

## 5. Quy tắc "Không chụp bù" & Nhắc nhở hằng ngày

- **Anti-backdating:**
  - Khi mở app có mạng, tính độ lệch `clockOffset = serverUtc - deviceUtc` (lưu tạm).
  - Nếu người dùng chỉnh đồng hồ máy lệch quá ±15 phút so với mốc gần nhất hoặc server time → cảnh báo và dùng thời gian đáng tin cậy khi gắn `dayKey`.
  - Không có UI import từ Gallery, không có UI chọn ngày khi chụp.
- **Smart Notification Engine:**
  - Lập lịch lặp hằng ngày (mặc định `20:00` và `22:30` giờ địa phương).
  - Khi `DayEntry(today).photoCount >= 1`: tự động hủy notification nhắc của ngày hôm nay, giữ nguyên lịch từ ngày mai.
  - Khi mất streak hôm qua: sáng hôm sau **không spam tiêu cực**, chỉ nhẹ nhàng *"Bắt đầu chuỗi mới hôm nay nhé"*.

---

## 6. Lộ trình Build & Triển khai tiếp theo

1. **Bước 1 — Chốt quyết định kiến trúc** (xác nhận Flutter+Native bridge hay Dual-native, và `drive.file` hay `drive.appdata`).
2. **Bước 2 — Dựng khung project & Local Vault + DB** (đúng schema ở mục 3).
3. **Bước 3 — Hoàn thiện Camera Module & test sớm trên máy thật:**
   - Android APK test trước trên **vivo X200 Pro**.
   - iOS IPA test trên **iPhone 14 Pro Max**.
4. **Bước 4 — Hoàn thiện Calendar / Timeline / Note / Reminders.**
5. **Bước 5 — Tích hợp Google Drive Sync & test đồng bộ chéo X200 Pro ↔ 14 Pro Max.**
6. **Bước 6 — Đóng gói release APK + IPA (TestFlight / sideload) & bắt đầu Recap v2.**
