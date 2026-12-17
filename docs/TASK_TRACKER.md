# EcoWatt AI · Giao diện và xử lý

Nguồn thiết kế là [13 ảnh ngày 09/11](../design/reference-2026-11-09/).

| Ảnh | Luồng và xử lý | Trạng thái |
|---|---|---|
| 191722 | Moodboard mint và xanh, chữ đậm, thẻ viền mảnh, icon thiết bị | Có theme Flutter ban đầu. Cần đối chiếu font, cỡ chữ và khoảng cách trên Android |
| 191735 | Thẻ thương hiệu, tab đăng nhập, trường liên hệ và mật khẩu, ghi nhớ, OAuth, quét khách | Đã dựng lại bố cục theo ZIP với Inter. Email gọi API hiện có. Ghi nhớ điều khiển lưu phiên trên máy, quét khách mở OCR. Google, Apple ID, số điện thoại và quên mật khẩu chờ tích hợp |
| 191752 | Thẻ biểu mẫu, họ tên, liên hệ, vùng, độ mạnh, xác nhận và điều khoản | Đã dựng lại bố cục theo ZIP. Đăng ký email dùng API hiện có. Vùng điện lực dùng để xem giao diện, xác nhận điều khoản bản thử chạy ở Flutter |
| 191812 | Onboarding sau khi tạo tài khoản, chuyển vào Trang chủ hoặc Quét AI | Đã dựng lại phần chào mừng, thẻ tính năng và tiến độ khởi tạo theo mẫu. Các lối tắt mở form thiết bị, đơn giá, hóa đơn. Có thể mở lại từ Hồ sơ |
| 191830 | Thẻ Hôm nay, chi phí, thiết bị tiêu thụ nhiều, xu hướng 7 ngày | Đã dựng lại bố cục thẻ và biểu đồ với trục, đường trung bình và cột Hôm nay nổi bật. Flutter dùng `GET /energy/summary`, phân biệt ngày chưa ghi với 0 kWh và chỉ so với hôm qua khi có dữ liệu |
| 191843 | Tìm tên, chip phòng, danh sách thiết bị, nút thêm | Có tìm kiếm, số lượng theo phòng, sắp xếp theo công suất, tổng công suất và kWh của danh sách lọc. Chờ phân trang phía máy chủ |
| 191853 | Chụp hoặc chọn ảnh, OCR, xác nhận công suất | Có trình chụp Android, OCR và form xác nhận, nhận diện ảnh cho bốn nhóm qua MobileNetV2 và gợi ý danh mục từ chữ trên nhãn. Chờ thử với ảnh thật và camera trực tiếp trong tab |
| 191909 | Kỳ 7/30 ngày, lịch sử và dự báo | Có thẻ tổng, biểu đồ, phần đóng góp theo danh mục và độ phủ dữ liệu từng nhóm. Kỳ 7 ngày dùng mô hình Ridge khi đủ nhật ký. Kỳ 30 ngày dùng trung bình tuần. Đã đo MAE/RMSE trên dữ liệu công tơ công khai |
| 191923 | Gợi ý có căn cứ, tác động và trạng thái áp dụng | Có quy tắc giảm tối đa 30 phút trên các ngày đã ghi, kWh và chi phí ước tính. Trạng thái áp dụng lưu trong PostgreSQL |
| 192018 | Thêm/sửa với danh mục có icon, phòng đặt sẵn hoặc tự nhập, W và Inverter | Có form Flutter và CRUD FastAPI, kiểm tra quyền sở hữu |
| 192029 | Thanh thời lượng, xem kWh/ngày, sửa hoặc xóa | Có thanh thời lượng và thẻ kWh/chi phí theo đơn giá tham khảo. Bản mã nguồn đã lưu khung giờ thường dùng qua API. Nhật ký giữ công suất lúc tạo, lưu trữ thiết bị giữ lịch sử |
| 192104 | Hồ sơ, đơn giá, ngân sách, hóa đơn và cảnh báo | Có đơn giá tham khảo, hạn mức tháng và cảnh báo trong màn Ngân sách, nhập hóa đơn, đánh dấu đã trả và trạng thái đến hạn. Chờ sửa hồ sơ, thông báo đẩy và EVN |
| 192116 | Hỗ trợ, cài đặt và đăng xuất | Có hướng dẫn quét, đổi mật khẩu và đăng xuất thu hồi phiên. Giao diện tối, sinh trắc học và đồng bộ EVN chờ tích hợp |

Luồng hóa đơn sẽ bắt đầu từ dữ liệu người dùng nhập. Đồng bộ EVN thực tế phụ thuộc tài liệu API và quyền truy cập. Các chỉ số hiệu năng AI cần kết quả đánh giá riêng.

## Kiểm chứng đợt đầu

- Flutter analyzer sạch. Hai widget test đạt, gồm bố cục đăng ký trên màn hình 320 px và cập nhật kWh khi sửa công suất.
- Luồng API đạt trên SQLite tạm và trên schema tạm của PostgreSQL. Test chạy migration từ đầu, tạo hai tài khoản, kiểm tra tính kWh, quyền sở hữu, xóa thiết bị và thu hồi phiên.
- Database PostgreSQL dành cho bản chạy thử cần cấu hình riêng theo [hướng dẫn](../README.md).
- APK debug của đợt đầu đã được thay bằng bản 1.1.0.

## Đợt tiếp tục từ prompt và ZIP

Ba migration mới nâng schema từ `0001_core` đến `0004_electricity_bills`. Mã Android tăng lên `1.1.0+2`. [Hợp đồng, công thức và luồng thử](ENERGY_AND_AI.md)

- Đối chiếu 13 ảnh trong workspace với ZIP gửi lại, cả 13 tệp trùng từng byte.
- Flutter analyzer sạch, 7 ca kiểm thử đạt. Có ca phân biệt ngày chưa ghi và 0 kWh, bố cục Trang chủ ở 320 px, đổi kỳ dự báo và tách W/kW từ văn bản.
- Backend đạt 3 ca trên SQLite và PostgreSQL tạm. Đã xác minh nâng cấp giữ tài khoản và thiết bị từ `0001_core`, kiểm tra quyền truy cập chéo tài khoản, tính chi phí và xử lý hóa đơn. Smoke Uvicorn qua HTTP thật đạt luồng đăng ký, thêm thiết bị, ghi sử dụng và đọc Trang chủ.
- Database phát triển `ecowatt_rebuild` trên máy đã nâng từ `0001_core` lên `0004_electricity_bills`.
- APK debug 1.1.0 đã build, kiểm chữ ký và SHA-256. Đã xử lý lỗi cache Kotlin cho hai plugin Android. Lúc kiểm tra ADB chưa có điện thoại, nên camera/OCR trên nhãn thật còn chờ nghiệm thu. [Log Gradle](android-build-1.1.0.log)

## Giao diện xác thực 1.1.1

- Đối chiếu ảnh `191735` và `191752`. Xem bản render từ widget Flutter với dữ liệu minh họa. [Đăng nhập](ui/dang-nhap.png) · [Đăng ký](ui/dang-ky.png)
- Flutter analyzer sạch và 10 ca kiểm thử đạt khi bật xuất ảnh. Ca xác thực kiểm tra khớp mật khẩu, dữ liệu gửi lên API, tùy chọn ghi nhớ và bố cục ở 320 px với chữ 160%.
- Điều khoản và chính sách hiện là nội dung của bản thử. Chọn vùng chưa gửi lên máy chủ. Google, Apple ID và quên mật khẩu mở thông báo tình trạng tích hợp.
- APK debug 1.1.1 đã build và kiểm chữ ký, mã ứng dụng, font Inter và URL API cổng 8012. Người dùng đã xác nhận giao diện xác thực ổn. [Log Gradle](android-build-1.1.1.log)

## Onboarding và Trang chủ 1.1.2

- Onboarding hiện tiến độ từ ba điều kiện là tài khoản sẵn sàng, đã có thiết bị và đã đặt đơn giá. Bản minh họa 1.250 W nằm trong thẻ giới thiệu OCR. Nút quét mở tab Quét AI, còn nút hóa đơn mở cảnh báo hạn thanh toán trong app.
- Trang chủ dùng dữ liệu của tài khoản. Mức trung bình dùng các ngày đã ghi, tỷ trọng từng thiết bị tính theo tổng hôm nay. Số liệu trong ảnh xem trước dùng dữ liệu minh họa của bài test.
- Google Sign-In chờ cấu hình OAuth Android và Web, kiểm tra ID token ở backend và thiết kế liên kết tài khoản đã đăng ký email.
- Flutter analyzer sạch, 11 ca đạt khi bật xuất ảnh hai màn. Onboarding và Trang chủ được thử ở 320 px, chữ 160%. [Ảnh Onboarding](ui/onboarding.png) · [Ảnh Trang chủ](ui/trang-chu.png)
- APK debug 1.1.2 đã build và xác minh chữ ký, phiên bản, mã ứng dụng và URL API. Chờ đối chiếu trực tiếp trên điện thoại. [APK](../dist/EcoWatt-AI-Moi-debug.apk) · [Log Gradle](android-build-1.1.2.log)

## Các màn còn lại 1.1.3

- Đã dựng Thiết bị, Thêm/Sửa, Quét nhãn, Dự báo, Tiết kiệm và Hồ sơ/Cài đặt theo ZIP. Nhật ký sử dụng và hóa đơn dùng chung phong cách. [Bộ ảnh duyệt](UI_REVIEW.md)
- Tài khoản chạy với API và dữ liệu hiện có. Khung giờ trong form, nhận diện loại thiết bị, một số tùy chọn tài khoản và cảnh báo đang ở bước giao diện. Quét nhãn dùng trình chụp Android và OCR hiện có. Dự báo hiển thị độ phủ dữ liệu trong phần dưới biểu đồ trong khi chờ API dự báo theo nhóm.
- Flutter analyzer sạch và 13 ca kiểm thử đạt khi bật xuất ảnh. Các tab mới và form thiết bị đã được kiểm tra ở 320 px với chữ 160%.
- APK debug 1.1.3 đã build và xác minh chữ ký, phiên bản, các màn mới và URL API cổng 8012. Chờ thử trên điện thoại thật. [APK](../dist/EcoWatt-AI-Moi-debug.apk) · [Log Gradle](android-build-1.1.3.log)

## Rà soát backend

- Đã có đăng ký và đăng nhập email, phiên đăng nhập và đăng xuất, thiết bị, nhật ký và tổng điện năng, đơn giá tham khảo, dự báo 7/30 ngày, gợi ý và hóa đơn nhập tay.
- Đã nối phần đóng góp theo nhóm thiết bị và hạn mức tháng vào API và Flutter. Ngân sách hiện cảnh báo trong app dựa trên nhật ký đã ghi.
- Đã có sửa tên hồ sơ, lưu vùng điện lực và đổi mật khẩu. Khôi phục mật khẩu, làm mới phiên và OAuth còn chờ. Đã có lịch sử điện năng theo kỳ, hộp cảnh báo trong app và trạng thái đã đọc. Hóa đơn có thể nhập tay hoặc điền nháp bằng OCR, rồi sửa, xóa và theo dõi thanh toán. Hồ sơ khách hàng điện, nhắc giờ cao điểm, thông báo đẩy và đồng bộ là các luồng riêng.
- Nhận diện ảnh đã chạy MobileNetV2 cho một số nhóm. OCR hóa đơn điền bản nháp cần xác nhận. Hai luồng còn cần thử trên bộ ảnh thực tế. Google cần cấu hình OAuth, khôi phục cần dịch vụ gửi thư, EVN cần tài liệu và quyền truy cập chính thức.
- Backend đạt 3 ca trên SQLite và schema PostgreSQL tạm. Flutter analyzer sạch, 17 ca kiểm thử đạt. Database phát triển đã lên `0006_monthly_budget`. APK 1.1.6 đã build và kiểm chữ ký. [Hợp đồng và công thức](ENERGY_AND_AI.md)

## Bản thử tổng hợp 1.1.8

- Có màn tính tiền 5 bậc trước VAT, sửa tên hồ sơ và đổi mật khẩu. Sau khi đổi mật khẩu thành công, toàn bộ phiên của tài khoản bị thu hồi và Flutter quay về màn Đăng nhập.
- Đã sửa callback tải lại dữ liệu ở Trang chủ, Thiết bị, Đơn giá, Nhật ký, Hóa đơn và Tiết kiệm. APK đã kiểm chữ ký và cần khởi động lại backend để nạp API mới. Schema tiếp tục dùng `0006_monthly_budget`. [Hướng dẫn chạy và thử](../README.md)

## Hộp thông báo, vùng điện lực và hóa đơn 1.2.1

- Migration `0007_account_alerts` đã áp dụng vào PostgreSQL phát triển. Tài khoản demo có thêm hai hóa đơn minh họa, một sắp đến hạn và một quá hạn. Cảnh báo ngân sách hiện lấy từ chi phí đã ghi trong tháng.
- Backend đạt trên SQLite và schema PostgreSQL tạm. Flutter analyzer sạch, 22 ca kiểm thử đạt. APK 1.2.1 đã kiểm chữ ký. [Hướng dẫn chạy và thử](../README.md)
