# SoulSphere App (Ứng dụng di động riêng biệt)

Thư mục này là **dự án App riêng biệt** (`crystal-sphere-app`), tách rời hoàn toàn với trang **Web** (`crystal-sphere-portal`).

## Điểm khác biệt giữa Web và App
- **Web (`crystal-sphere-portal`)**: Giao diện trang web cho khách hàng quét mã QR trên trình duyệt, tạo tem QR cho sản phẩm, xem trước và phát 24/7.
- **App (`crystal-sphere-app`)**: Giao diện ứng dụng di động với thanh điều hướng dưới đáy (4 tab: **Quả cầu**, **Quét QR**, **Chỉnh ảnh 240×240**, **Kết nối USB & Cloud**), tối ưu thao tác cảm ứng trên điện thoại và đóng gói sẵn cấu trúc **Capacitor** để xuất ra file cài đặt `.apk` (Android) / `.ipa` (iOS).

## Cách đóng gói thành App Android (.apk) hoặc iOS (.ipa)
1. Cài đặt **Node.js** (https://nodejs.org) và **Android Studio** (nếu build Android).
2. Mở Terminal tại thư mục `crystal-sphere-app` và chạy:
   ```bash
   npm install
   npx cap add android
   npx cap sync
   npx cap open android
   ```
3. Trong Android Studio, chọn **Build → Build Bundle(s) / APK(s) → Build APK(s)** để xuất file `.apk` cài đặt lên điện thoại.
