# Memory Orb / SoulSphere: app điện thoại + firmware đồng bộ

Dùng chung Supabase của web (bảng `sphere_media`, `sphere_settings`, bucket `sphere-media`).
Ảnh hoặc video gửi từ web, từ app đều nằm chung một danh sách, và quả cầu đồng bộ theo mã sản phẩm.

## Luồng hoạt động
1. Quả cầu cài WiFi + mã sản phẩm qua Bluetooth từ app (1 lần).
2. Người dùng gửi ảnh, video từ app (hoặc từ web).
3. App tải **bản gốc** (web xem được) và **bản nhỏ cho quả cầu** (`CODE/orb/<id>.jpg` 240x240, hoặc `.mjpeg`).
4. Quả cầu mỗi `CLOUD_POLL_MS` bật WiFi, đọc `sphere_media` theo mã sản phẩm, tải bản nhỏ về thẻ nhớ,
   xoá tệp đã bị xoá trên cloud, giữ đúng thứ tự `sort_order`, rồi tắt WiFi. Thời gian chiếu mỗi ảnh lấy từ `slide_duration` trong `sphere_settings`.

## Bước 1: vá web (để ảnh gửi từ WEB cũng có bản cho quả cầu)
Trong `index.html`, hàm `CloudSync.uploadMedia`, thêm đoạn sau ngay SAU khối tải tệp gốc (sau dòng `if (!upRes.ok) throw ...`) và TRƯỚC dòng `const row = {` (để quả cầu chỉ thấy dòng khi bản nhỏ đã có sẵn):

```js
if (type && type.startsWith('image/')) {
  try {
    const objUrl = URL.createObjectURL(blob);
    const bytes = await UsbOrb.imageUrlTo240Jpeg(objUrl, 100);
    URL.revokeObjectURL(objUrl);
    await fetch(`${url}/storage/v1/object/sphere-media/${code}/orb/${id}.jpg`, {
      method: 'POST',
      headers: this.headers({ 'Content-Type': 'image/jpeg', 'x-upsert': 'true' }),
      body: bytes
    });
  } catch (e) { console.warn('Không tạo được bản cho quả cầu', e); }
}
```
Và trong `CloudSync.deleteMedia`, thêm trước dòng xoá bảng:
```js
for (const ext of ['jpg', 'mjpeg']) {
  fetch(`${url}/storage/v1/object/sphere-media/${item.productCode}/orb/${item.id}.${ext}`, { method: 'DELETE', headers: this.headers() }).catch(() => {});
}
```
Video gửi từ web chưa có bản `.mjpeg`, nên quả cầu sẽ bỏ qua video đó. Video phải gửi từ app.

## Bước 2: chạy app Flutter
```bash
flutter create --org com.soulsphere soulsphere_app
cd soulsphere_app
# chép đè thư mục lib/ và pubspec.yaml trong thư mục memory_orb_app vào đây, rồi:
flutter pub get
```
Sửa `lib/config.dart` (URL + anon key của Supabase, giống web).

### Quyền Android: `android/app/src/main/AndroidManifest.xml` (trong thẻ `<manifest>`, trước `<application>`)
```xml
<uses-permission android:name="android.permission.INTERNET"/>
<uses-permission android:name="android.permission.CAMERA"/>
<uses-permission android:name="android.permission.BLUETOOTH_SCAN" android:usesPermissionFlags="neverForLocation"/>
<uses-permission android:name="android.permission.BLUETOOTH_CONNECT"/>
<uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30"/>
<uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30"/>
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" android:maxSdkVersion="30"/>
```
### Quyền iOS: `ios/Runner/Info.plist` (trong `<dict>`)
```xml
<key>NSCameraUsageDescription</key><string>Quét mã QR trên quả cầu</string>
<key>NSPhotoLibraryUsageDescription</key><string>Chọn ảnh, video gửi lên quả cầu</string>
<key>NSBluetoothAlwaysUsageDescription</key><string>Cài WiFi cho quả cầu</string>
```
Chạy thử: `flutter run` (cắm điện thoại thật; Bluetooth và camera không chạy trên máy ảo). Build bản cài: `flutter build apk` (Android), `flutter build ipa` (iOS, cần máy Mac và tài khoản Apple Developer).

## Bước 3: nạp firmware ESP32-C3
1. Chép `ble_provision.h` và `cloud_sync.h` cạnh file code chính.
2. Trong file code chính:
   - Đổi `constexpr unsigned long imageDelayMs = 1500;` thành `unsigned long imageDelayMs = 1500;`
   - Thêm `#include "cloud_sync.h"` ngay sau dòng `bool pending() {...}`
   - Trong `setup()`: gọi `cloudBegin();` ngay sau `scanMedia();` và cả trước dòng `if (!ready) {...return;}` nếu muốn BLE vẫn chạy khi chưa có thẻ.
   - Trong `loop()`: ngay sau `if (total || hlen || pending()) { delay(1); return; }` thêm `cloudSyncIfDue();`
3. Sửa `SUPABASE_URL`, `SUPABASE_KEY` trong `cloud_sync.h`.
4. Arduino IDE: bảng **ESP32C3 Dev Module**, USB CDC On Boot **Enabled**, Partition Scheme **Huge APP (3MB No OTA/1MB SPIFFS)** (WiFi + BLE + HTTPS làm firmware lớn hơn mức mặc định).

## Sử dụng
- Cấp nguồn quả cầu mới. Nếu chưa cài, màn hình hiện `Setup XXXX`.
- Trong app: thêm quả cầu (quét QR) → biểu tượng WiFi ở góc trên → nhập WiFi nhà → Gửi.
- Gửi ảnh/video. Lần đồng bộ kế tiếp (tối đa `CLOUD_POLL_MS`) quả cầu sẽ nhận.

## Giới hạn cần biết
- **Chưa biên dịch và chưa thử trên máy thật**, cả app lẫn firmware. Rất có thể cần chỉnh nhỏ khi build lần đầu (phiên bản thư viện, quyền Android/iOS). Gửi mình thông báo lỗi nếu gặp.
- Video: app dùng FFmpeg (`ffmpeg_kit_flutter_new_min`) đổi sang MJPEG 240x240, tối đa 8 giây đầu, 15 khung/giây. Thư viện này làm APK nặng thêm khoảng vài chục MB và cần Android 7.0 (API 24) trở lên.
- BLE cài đặt ai ở gần cũng thực hiện được trong 5 phút đầu sau khi cấp nguồn. Bảo mật đủ cho dùng gia đình.
- Thứ tự phát giữ theo `sort_order`; các tệp do USB nạp vào (`ORB_*`) phát riêng, không nằm trong thứ tự này.
- Bảng và bucket của web đang cho **mọi người đọc/ghi** (policy `using (true)`). Ai biết mã sản phẩm và URL Supabase đều xem hoặc xoá được ảnh. Nếu sau này bán sản phẩm, nên thêm xác thực.

---

## Build app bằng GitHub (không cần cài Flutter)

1. Tạo repo mới trên github.com (để **Private** nếu không muốn công khai), rồi tải toàn bộ nội dung thư mục này lên (nút **Add file > Upload files**, kéo thả cả thư mục, nhớ có thư mục ẩn `.github`).
2. Vào **Settings > Secrets and variables > Actions > New repository secret**, thêm 2 secret:
   - `SUPABASE_URL`: ví dụ `https://abcd.supabase.co`
   - `SUPABASE_ANON_KEY`: khoá anon public
3. Vào tab **Actions > Build Android APK > Run workflow**. Khoảng 5-8 phút sau, mở lần chạy đó, kéo xuống mục **Artifacts** và tải `soulsphere-apk`.
4. Giải nén, chép `app-release.apk` vào điện thoại Android, mở lên cài (cho phép "cài từ nguồn không xác định").

Muốn có link tải cố định để gửi cho người khác: đẩy một tag, ví dụ `git tag v1.0 && git push --tags`. APK sẽ tự đính vào mục **Releases**.

**iOS:** workflow này chỉ build Android. iPhone bắt buộc có tài khoản Apple Developer (99 USD/năm) và ký ứng dụng, rồi phát qua TestFlight. Cần thì thêm job macOS hoặc dùng Codemagic.

Thư mục `android/` không nằm trong repo, vì workflow tự sinh bằng `flutter create` mỗi lần build rồi thêm quyền bằng `tools/patch_android.py`.
