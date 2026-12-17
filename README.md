# EcoWatt AI

Ứng dụng Android quản lý thiết bị, ghi thời lượng theo ngày, đọc nhãn công suất, xem dự báo và theo dõi hóa đơn nhập tay. Flutter gọi FastAPI ở cổng `8012`. PostgreSQL lưu dữ liệu theo tài khoản.

## 1. Chuẩn bị database và backend

Mở PowerShell. Tạo database `ecowatt_rebuild` một lần. Lệnh dưới đây dùng tài khoản PostgreSQL `ecowatt_app` đã thiết lập trên máy và sẽ hỏi mật khẩu quản trị `postgres`. Nếu database đã tồn tại, chuyển sang bước thiết lập backend.

```powershell
& 'C:\Program Files\PostgreSQL\17\bin\createdb.exe' -h 127.0.0.1 -U postgres -W -O ecowatt_app ecowatt_rebuild

Set-Location 'D:\EcoWatt_AI\backend'
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
```

Chạy khối sau để tạo `.env` lần đầu. Khi PowerShell hỏi, nhập mật khẩu PostgreSQL của `ecowatt_app`. Mật khẩu sẽ được mã hóa cho URL và JWT sẽ được sinh tự động.

```powershell
if (-not (Test-Path '.env')) {
    $password = Read-Host 'Mật khẩu PostgreSQL của ecowatt_app' -AsSecureString
    $encoded = [Uri]::EscapeDataString([Net.NetworkCredential]::new('', $password).Password)
    $jwt = .\.venv\Scripts\python.exe -c "import secrets; print(secrets.token_urlsafe(48))"
    @(
        "DATABASE_URL=postgresql+psycopg://ecowatt_app:$encoded@127.0.0.1:5432/ecowatt_rebuild"
        "JWT_SECRET=$jwt"
    ) | Set-Content -LiteralPath '.env' -Encoding ascii
    Remove-Variable password, encoded, jwt
}
```

Áp dụng migration và mở backend. Nếu đã chạy bản trước, giữ database hiện có và chạy lại `alembic upgrade head` để lên `0007_account_alerts`. Khởi động lại Uvicorn trước khi mở app cập nhật.

```powershell
.\.venv\Scripts\python.exe -m alembic upgrade head
.\.venv\Scripts\python.exe -m uvicorn main:create_app --factory --host 127.0.0.1 --port 8012 --no-access-log
```

Giữ terminal này mở. Mở [health](http://127.0.0.1:8012/api/v1/health) để thấy `{"status":"ok"}`. Xem [Swagger](http://127.0.0.1:8012/docs) để thử API.

## 2. Mở app trên điện thoại Android

Kết nối điện thoại qua gỡ lỗi không dây hoặc USB. Nếu dùng Wi‑Fi, lấy cả IP và cổng kết nối trên màn **Gỡ lỗi không dây**. Mở PowerShell thứ hai và chạy:

```powershell
$adb = 'E:\Android\SDK\platform-tools\adb.exe'
$device = Read-Host 'Nhập ID thiết bị, ví dụ 192.168.1.7:33605'
# Chạy dòng connect khi dùng gỡ lỗi không dây.
& $adb connect $device
& $adb devices
& $adb -s $device reverse tcp:8012 tcp:8012
```

Nếu dùng USB, bỏ dòng `connect` và lấy ID từ `adb devices`. Danh sách cần hiện điện thoại ở trạng thái `device`. Khi kết nối ADB lại, chạy lại lệnh `reverse`.

Chọn cách mở app:

- **Cài APK đã build.** Chạy `& $adb -s $device install -r 'D:\EcoWatt_AI\dist\EcoWatt-AI-Moi-debug.apk'`, sau đó mở **EcoWatt AI Mới** trên điện thoại. [APK debug 1.2.5](dist/EcoWatt-AI-Moi-debug.apk) · [SHA-256](dist/SHA256.txt)
- **Chạy mã nguồn Flutter.** Dùng các lệnh sau trong PowerShell thứ hai.

```powershell
Set-Location 'D:\EcoWatt_AI\mobile'
flutter pub get --offline
flutter run -d $device
```

App mặc định gọi `http://127.0.0.1:8012/api/v1/`. Nếu đã chạy một phiên Flutter với URL khác, dừng phiên đó rồi chạy lại lệnh trên. Nếu Flutter báo thiếu gói trong cache, chạy `flutter pub get` khi có Internet.

Để thử lưu khung giờ sử dụng, vào **Thiết bị → Thêm hoặc Chỉnh sửa thiết bị**, chọn một khung giờ, lưu rồi mở lại form để kiểm tra. Chạm vào khung giờ đang chọn để bỏ chọn.

Nếu app đang nhớ phiên, mở **Hồ sơ → Đăng xuất tài khoản** để xem lại Đăng nhập và chuyển sang Đăng ký. [Ảnh Đăng nhập](docs/ui/dang-nhap.png) · [Ảnh Đăng ký](docs/ui/dang-ky.png)

Màn chào mừng xuất hiện sau khi đăng ký. Với tài khoản đang dùng, mở **Hồ sơ → Xem hướng dẫn bắt đầu**. [Ảnh Onboarding](docs/ui/onboarding.png) · [Ảnh Trang chủ](docs/ui/trang-chu.png)

Trong app, thử **Thiết bị → Thêm thiết bị → Ghi sử dụng**. Sau khi ghi hôm nay, quay về Trang chủ để xem kWh và biểu đồ. Thêm bản ghi cho ít nhất 3 ngày trong 7 ngày trước hôm nay để xem Dự báo theo nhóm và đổi kỳ 7/30 ngày. Đặt đơn giá tham khảo rồi mở **Hồ sơ → Hạn mức ngân sách tháng** để thử lưu hạn mức và xem chi phí từ đầu tháng.

Mở **Trang chủ → Xem lịch sử điện năng** để chọn 7 ngày, 30 ngày hoặc tháng hiện tại. Tài khoản `demo.dubao@example.com` trong database phát triển có 45 ngày nhật ký minh họa để thử cả ba kỳ. Dự báo và lịch sử tính từ những bản ghi này như với mọi tài khoản.

Trong tab **Dự báo → 7 ngày tới**, mô hình học máy cần ít nhất 21/28 ngày đã ghi, trong đó có ít nhất 5/7 ngày gần nhất và tổng điện năng cả tuần lớn hơn 0. Với nhật ký thưa hơn hoặc khi chọn 30 ngày, app dùng trung bình tuần gần nhất khi có tối thiểu 3 ngày đã ghi. Các mốc đều tính đến hết ngày hôm qua. [Kết quả đánh giá dự báo](docs/ENERGY_AND_AI.md#đánh-giá-dự-báo)

Mở **Tiết kiệm → So sánh kịch bản**, chọn thiết bị, kỳ 7 hoặc 30 ngày rồi giữ mặc định 30/60 phút hoặc nhập hai mức giảm mới. App so sánh điện năng và phần tiết kiệm với kịch bản giữ nguyên. Nếu thiết bị có ít hơn 3 ngày đã ghi trong 7 ngày trước hôm nay, app dùng thời lượng dự kiến của thiết bị nếu đã cài. Đặt đơn giá tham khảo trong Hồ sơ để xem thêm phần chi phí.

Trong màn Ngân sách, mở **Tính tiền điện 5 bậc**. Dùng số kWh điền sẵn từ nhật ký tháng hoặc nhập tổng kWh của kỳ để xem tiền từng bậc trước VAT. Ví dụ 250 kWh cho kết quả 563.700 đ.

Để thử tài khoản, mở **Hồ sơ** rồi dùng nút bút chì để sửa tên hiển thị. Thử **Đổi mật khẩu tài khoản** sau cùng. Khi đổi thành công, app quay về Đăng nhập và bạn cần dùng mật khẩu mới.

Bấm **chuông ở Trang chủ** để xem cảnh báo hóa đơn và ngân sách, đánh dấu đã đọc hoặc mở tùy chọn bật/tắt. Vào **Hồ sơ → Hóa đơn và hạn thanh toán** để sửa hoặc xóa hóa đơn nhập tay. Vùng điện lực có thể chọn lúc đăng ký hoặc sửa trong Hồ sơ.

**OCR hóa đơn.** Vào **Hồ sơ → Hóa đơn và hạn thanh toán → Nhập hóa đơn → Đọc ảnh hóa đơn bằng OCR**. Đối chiếu các trường với ảnh rồi bấm **Lưu hóa đơn**.

**Nhận diện thiết bị.** Vào **Quét AI → Nhận diện ảnh**, chụp riêng một quạt điện, tivi, tủ lạnh hoặc máy giặt rồi xem gợi ý từ mô hình EcoWatt. Để nhận mô hình mới trên app đã cài, khởi động lại backend ở bước 1. Trong **Đọc nhãn OCR**, app chọn sẵn công suất nếu chỉ đọc được một giá trị. Nếu có nhiều giá trị, chọn số khớp với nhãn rồi bấm **Dùng … W** để điền vào form thiết bị. Khi cập nhật từ bản cũ trên một môi trường khác, chạy lại lệnh cài `requirements.txt` ở bước 1 để có ONNX Runtime. [Kết quả kiểm thử mô hình](docs/ENERGY_AND_AI.md#đánh-giá-nhận-diện-thiết-bị)

[Bộ ảnh duyệt giao diện](docs/UI_REVIEW.md) · [Tiến độ theo từng màn](docs/TASK_TRACKER.md) · [API và công thức](docs/ENERGY_AND_AI.md)
