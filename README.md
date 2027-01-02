# Rì Cáp — iOS IPA Builds

- **Latest:** `RiCap-v1.4.1.ipa` (unsigned, `1.4.1+8`, từ GitHub Actions run `53271902325`)
  - Tải trực tiếp: https://github.com/dusi146/2027/raw/ipa/RiCap-v1.4.1.ipa
  - Đã sửa: Chặn văng app khi bấm liên kết Google Drive trên iOS (do thiếu `GIDClientID`), sửa lỗi cắt mép thanh tab ở 2 tab ngoài cùng (`Hôm nay`, `Tôi`) bằng hiệu ứng droplet co giãn giới hạn khung, và nâng cấp hiệu ứng chuyển tab **Depth-Deck bo góc mượt**.
- Previous: `RiCap-v1.4.0.ipa`, `RiCap-v1.3.1.ipa`, `RiCap-v1.2.1.ipa`

> Lưu ý: Bản IPA chưa ký (unsigned) — cần ký bằng chứng chỉ còn hạn hoặc cài qua Sideloadly / AltStore / SideStore.
> Để bật đăng nhập Google Drive trên iOS, tạo 1 OAuth Client ID loại **iOS** (`com.duvansi.duvansi`) trong project Google Cloud `Ri Cap 2027` rồi gửi ID để gắn vào `Info.plist`.
