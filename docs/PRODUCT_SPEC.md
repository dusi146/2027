# 2027 — Tài liệu Đặc tả Sản phẩm (Product Specification)

> Trạng thái: **Draft v1.0 (Giai đoạn thiết kế, chưa code)**  
> Mục tiêu: App nhật ký ảnh mỗi ngày — chụp nét như camera gốc, tối ưu chuẩn cho **vivo X200 Pro** và **iPhone 14 Pro Max** (đồng thời tương thích tốt các máy khác), không chụp bù, lưu offline và đồng bộ **Google Drive**.

---

## 1. Tầm nhìn & Nguyên tắc cốt lõi

1. **Ít nhất 1 ảnh mỗi ngày, có thể chụp nhiều ảnh:**
   - Mỗi ngày (`DayEntry`) chấp nhận **1..N ảnh**.
   - Người dùng chọn 1 ảnh làm **ảnh bìa (`coverPhotoId`)** hiển thị trên lịch tháng.
   - Các ảnh còn lại trong ngày vẫn được lưu đầy đủ để làm **Recap** (tháng / quý / năm / video slideshow / collage).
2. **Không chụp bù (No Backdating):**
   - **Không có nút import ảnh từ thư viện** vào nhật ký.
   - Ảnh chỉ được tạo từ màn hình camera trực tiếp trong app.
   - Thời gian ghi nhận (`capturedAtUtc`) lấy từ đồng hồ hệ thống kết hợp đối chiếu **server/NTP time offset** (khi có mạng) để hạn chế chỉnh giờ máy gian lận.
   - Ngày quá khứ không có ảnh sẽ hiển thị ô trống (không cho thêm ảnh ngược ngày).
3. **Chất lượng ảnh gốc là ưu tiên số 1:**
   - Sử dụng trực tiếp capture pipeline gốc của hệ điều hành (`Camera2`/`CameraX` trên Android, `AVFoundation` trên iOS).
   - Tuyệt đối **không chụp lại preview frame**, không nén quá tay làm bệt chi tiết.
4. **Nhẹ nhàng nhưng kỷ luật:**
   - Hệ thống thông báo nhắc nhở tự động nếu hôm nay chưa có ảnh nào.
   - Ngay khi chụp xong ảnh đầu tiên của ngày → tự động hủy các nhắc nhở còn lại của ngày đó.

---

## 2. Giải đáp & Thiết kế lưu trữ: "Có lưu vào album riêng được không?"

**Trả lời ngắn: CÓ**, làm được trên cả Android và iOS, nhưng **hành vi hệ điều hành khác nhau** nên cần hiểu rõ để chọn chế độ mặc định đúng:

| Nền tảng | Cách tạo album riêng | Có hiện ở "Tất cả ảnh / Recents" không? | Ghi chú kỹ thuật |
|---|---|---|---|
| **Android (vivo X200 Pro)** | Lưu vào `MediaStore` với `RELATIVE_PATH = Pictures/2027` (hoặc `DCIM/2027`) | Không bị lẫn nặng nếu user xem theo tab **Album** (vivo Gallery tự gom thành album `2027`). Tuy nhiên vẫn hiện trong tab **Tất cả ảnh** của Google Photos trừ khi người dùng tắt backup folder đó. | Nếu thêm file `.nomedia` thì Gallery ẩn **hoàn toàn** (kể cả album riêng). |
| **iOS (iPhone 14 Pro Max)** | Dùng `PHPhotoLibrary` tạo custom album tên `2027` và gắn `PHAsset` ngay sau khi chụp | **Có — bắt buộc bởi Apple.** Trên iOS, custom album chỉ là *tham chiếu (pointer)*; ảnh gốc vẫn luôn nằm trong **Recents / Library**. | Không app nào có thể tạo album trong Photos mà giấu khỏi Recents được. |

### Giải pháp đề xuất: 2 chế độ lưu trữ (Cài đặt trong Settings)

1. **Chế độ A — Private In-App Vault (Khuyên dùng làm mặc định)**
   - Ảnh lưu trong vùng riêng của app (`filesDir` trên Android / `Application Support` trên iOS).
   - **Thư viện gốc sạch 100%**, không dính vào Recents hay Google Photos.
   - Trong app vẫn có sẵn **Album theo Tháng / Năm / Tag / Mood** cực đẹp và mở cực nhanh nhờ thumbnail dựng sẵn.
   - Đồng bộ an toàn lên **Google Drive** để không mất ảnh khi đổi máy hoặc xóa app.
2. **Chế độ B — Auto-Save vào Album riêng của máy (Tùy chọn bật thêm)**
   - Khi chụp xong: **vẫn lưu vào Vault của app** (đảm bảo offline-first, note, metadata, Google Drive sync).
   - Đồng thời **tự động ghi thêm 1 bản sao** vào album riêng (`2027`) của Thư viện/Photos.
   - Cần cảnh báo ngắn khi bật trên iOS: *"Trên iPhone, ảnh trong album 2027 cũng sẽ xuất hiện trong mục Gần đây (Recents)."*

> **Kết luận:** Nên mặc định **Chế độ A** để giữ đúng mục tiêu ban đầu (*không làm rác thư viện*), và thêm công tắc **Chế độ B** (*Tự động lưu bản sao vào album riêng `2027`*) cho người dùng muốn xem trực tiếp trên Gallery/Photos.

---

## 3. Phân phối APK, IPA & Backend API

Bạn nhắc *"làm cả apk và api"* — cần phân biệt rõ 2 phần để không nhầm kế hoạch:

- **APK (Android):** File cài đặt cho **vivo X200 Pro** và các máy Android khác (arm64-v8a tối ưu riêng, kèm universal APK nếu cần).
- **IPA (iOS):** File cài đặt cho **iPhone 14 Pro Max** và các máy iPhone khác (cài qua Xcode / AltStore / TestFlight / Apple Developer account). *Lưu ý: có thể bạn gõ nhầm "api" thành từ "ipa" khi đi cùng "apk".*
- **Backend API (Nếu cần thật sự):**
  - Ở **v1.0 với Google Drive Sync**, app **KHÔNG bắt buộc phải tự dựng server Backend API** vì ảnh + metadata JSON đồng bộ trực tiếp giữa thiết bị và Google Drive của người dùng (OAuth 2.0 + Drive REST API v3). Lợi ích: 0đ chi phí server, dữ liệu thuộc hoàn toàn về người dùng.
  - Ở **v2.0** (nếu muốn thêm chia sẻ link recap, bạn bè, đa thiết bị không cần Google Drive, hoặc đồng bộ thông báo push từ server) mới cần Backend API (REST/JSON).

---

## 4. Bộ tính năng theo giai đoạn

### Phase 1 — MVP (Chuẩn chỉ, dùng hằng ngày thật sự)
- **Camera chụp trực tiếp (mở app vào thẳng camera):**
  - Chuyển nhanh ống kính tối ưu theo máy (xem `DEVICE_OPTIMIZATION.md`).
  - Khóa/chạm lấy nét (Tap-to-focus + AE/AF Lock).
  - Thanh kéo bù sáng (EV compensation), lưới 3×3, hẹn giờ (3s / 10s), Flash (Auto / On / Off), tỉ lệ khung hình (`4:3` chuẩn cảm biến, `1:1`, `16:9`).
  - Tùy chỉnh chất lượng lưu (`Gốc HEIF/JPEG cao` hoặc `Tiết kiệm`).
- **Màn hình xác nhận & Ghi chú ngay sau khi chụp:**
  - Chụp xong có thể **Lưu ngay** hoặc **Chụp lại** (vẫn nằm trong ngày hiện tại).
  - Thêm `Note` ngắn/dài, `Mood` (chọn nhanh emoji/trạng thái), `Tag` (vd: `#cafe`, `#di-lam`, `#gia-dinh`), bật/tắt tọa độ GPS (chỉ lưu local/Drive).
  - Tự động đặt ảnh đầu tiên của ngày làm ảnh bìa; nếu chụp thêm ảnh 2, 3... có thể đổi ảnh bìa.
- **Màn hình "Nhìn lại" (Review):**
  - **Lịch tháng (Calendar Grid):** mỗi ngày 1 ô thumbnail sắc nét + badge số lượng ảnh (vd `3`) nếu ngày đó chụp nhiều hơn 1 ảnh.
  - **Dòng thời gian (Timeline):** cuộn dọc xem lại ảnh kèm ghi chú, mood, ngày giờ.
  - **Chi tiết ngày (Day Detail):** vuốt ngang các ảnh trong ngày, sửa note, đổi ảnh bìa, xem thông số EXIF (tiêu cự, ISO, tốc độ màn trập, máy chụp).
- **Thông báo nhắc nhở thông minh (Local Notifications):**
  - Nhắc lần 1 (mặc định `20:00`, cho phép chỉnh giờ): *"Hôm nay bạn chưa lưu khoảnh khắc nào 📸"*.
  - Nhắc lần 2 (mặc định `22:30`, tùy chọn bật/tắt): *"Sắp hết ngày rồi, chụp nhanh 1 tấm giữ streak nhé!"*.
  - **Tự động hủy** nhắc nhở ngay khi ngày hôm nay có ít nhất 1 ảnh.
- **Offline-first & Google Drive Sync:**
  - Hoạt động 100% không cần mạng.
  - Liên kết tài khoản Google, tự động đồng bộ nền (mặc định **Chỉ khi có Wi-Fi**, có nút **Đồng bộ ngay**).
  - Khôi phục dữ liệu khi cài lại app hoặc đăng nhập trên máy thứ 2 (cả qua lại giữa **vivo X200 Pro ↔ iPhone 14 Pro Max**!).
- **Cài đặt & Riêng tư:**
  - Chế độ lưu trữ (Vault riêng / Tự lưu thêm vào album riêng `2027`).
  - Khóa app (FaceID / Vân tay / PIN).
  - Xem thống kê dung lượng đang dùng trên máy và trên Google Drive.

### Phase 2 — Recap & Nâng cấp trải nghiệm
- **Recap tự động:**
  - Recap cuối tháng / cuối năm: grid ảnh đẹp + thống kê số ngày chụp, streak dài nhất, mood phổ biến.
  - Xuất video slideshow ngắn (có nhạc nền nhẹ / chuyển cảnh) hoặc ảnh collage (chỉ xuất ra thư viện khi người dùng bấm Xuất).
- **Nhìn lại thông minh:** *"Ngày này năm trước"* (On This Day).
- **Tìm kiếm & lọc:** tìm theo nội dung note, mood, tag, thiết bị chụp (`X200 Pro` / `14 Pro Max`), khoảng thời gian.
- **Widget màn hình chính:** hiển thị ảnh hôm nay hoặc trạng thái chưa chụp.

---

## 5. Câu hỏi cần chốt trước khi bắt đầu code

1. **Chế độ lưu trữ mặc định:** Chốt **Vault riêng trong app** (mặc định) + **công tắc lưu thêm vào Album riêng `2027`** chứ?
2. **Thư mục Google Drive:** Chọn **`drive.file`** (người dùng nhìn thấy thư mục `2027_Backup/` trong Drive để tự yên tâm kiểm tra) hay **`drive.appdata`** (ẩn hoàn toàn trong Drive, chỉ app thấy)?
3. **Hướng code nền tảng:** Làm **2 app native riêng** (Kotlin cho APK + Swift cho IPA để đạt chất lượng camera tối đa cho cả 2 máy) hay **Flutter + Native Camera Bridge** (chung UI/logic/Drive sync, viết riêng 2 module camera native cho X200 Pro và 14 Pro Max)?
