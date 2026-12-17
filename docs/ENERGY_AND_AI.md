# Điện năng, OCR và hóa đơn

## Dữ liệu và quyền truy cập

```mermaid
erDiagram
    ACCOUNTS ||--o{ LOGIN_SESSIONS : has
    ACCOUNTS ||--o{ DEVICES : owns
    DEVICES ||--o{ USAGE_LOGS : records
    DEVICES ||--o{ RECOMMENDATION_ACTIONS : tracks
    ACCOUNTS ||--o{ ELECTRICITY_BILLS : owns
```

JWT được kiểm tra với phiên còn tồn tại. Truy cập theo ID thiết bị hoặc hóa đơn luôn đối chiếu chủ sở hữu. Xóa thiết bị khỏi danh sách đang dùng sẽ lưu trữ thiết bị, giữ nhật ký cũ. Mỗi thiết bị có tối đa một bản ghi cho mỗi ngày Việt Nam. Lần ghi đầu giữ công suất định mức tại thời điểm đó. Ghi lại cùng ngày cập nhật số phút.

## Hợp đồng API

Các đường dẫn dưới đây bắt đầu bằng `/api/v1` và dùng bearer token. Trường số thập phân trong phản hồi biểu diễn bằng chuỗi.

| API | Hành vi |
|---|---|
| `GET/PATCH /auth/me` | Đọc hoặc sửa tên và vùng điện lực của phiên hiện tại. `region` nhận `north`, `central`, `south` hoặc `null`. Bỏ trường khi sửa tên sẽ giữ vùng đã lưu. Đăng ký cũng nhận `region` tùy chọn |
| `POST /auth/change-password` | Nhận `current_password` và `new_password`. Xác minh mật khẩu hiện tại, lưu hash mới, thu hồi toàn bộ phiên của tài khoản trong cùng giao dịch và trả `204` |
| `GET/POST /devices`, `PUT /devices/{id}` | Trả về hoặc lưu `preferred_period` với `overnight`, `evening`, `daytime` hoặc `null`. Bỏ trường khi cập nhật sẽ giữ giá trị đã lưu. Gửi `null` sẽ xóa lựa chọn |
| `GET /devices/{id}/usage` | Tối đa 30 bản ghi gần nhất, gồm ngày, phút, W và kWh |
| `PUT /devices/{id}/usage/{day}` | Nhận `{"minutes":120}`. Chấp nhận 0–1440 phút và ngày đã qua hoặc hôm nay |
| `GET /energy/summary` | Tổng hôm nay, chi phí theo giá tham khảo, số thiết bị đang dùng, 7 ngày và nhóm thiết bị dùng nhiều hôm nay |
| `GET /energy/history?period=7d` | `7d` hoặc `30d` tính lùi từ hôm nay, `month` lấy từ ngày đầu tháng đến hôm nay. Trả tổng, trung bình theo ngày có bản ghi, chi phí theo đơn giá tự nhập và chuỗi từng ngày. Ngày chưa ghi là `null` |
| `GET /forecasts?days=7` | Kỳ 7 hoặc 30 ngày bắt đầu từ ngày mai. `recorded_days` đếm bản ghi theo ngày của tuần gần nhất. `model_recorded_days` đếm số ngày mô hình học máy đã dùng hoặc là `null` khi chạy trung bình tuần. `method` là `household_ridge_v1` hoặc `recorded_day_mean_v1`. Chưa đủ dữ liệu thì tổng và chi phí là `null`, danh sách nhóm rỗng |
| `GET/PUT /settings/rate` | `rate_vnd` tùy chọn từ 0–1.000.000 đ/kWh |
| `GET/PUT /settings/budget` | PUT nhận `limit_vnd` nguyên từ 1–1.000.000.000 đ hoặc `null` để bỏ hạn mức. Trả ngày đầu tháng, số ngày đã ghi, tổng `recorded_kwh`, chi phí ước tính và trạng thái hạn mức của tài khoản |
| `POST /energy/tariff-estimate` | Nhận `{"kwh":"250"}`. Trả sản lượng, đơn giá, thành tiền từng bậc và tổng trước VAT theo Quyết định 2892/QĐ-BCT |
| `GET /recommendations` | Các thiết bị đang dùng, đủ ít nhất 3 bản ghi trong 7 ngày trước hôm nay, trung bình từ 60 phút/ngày |
| `PUT /recommendations/{device_id}/status` | Lưu `{"applied":true}` cho quy tắc hiện tại |
| `POST /energy/savings-scenarios` | Nhận `device_id`, `days` (7 hoặc 30), `first_reduction_minutes` và `second_reduction_minutes` (hai số nguyên tăng dần trong 1–1440). Trả nguồn dữ liệu, số ngày có bản ghi, đơn giá và ba kịch bản gồm mức giữ nguyên và hai mức giảm. Thiết bị phải đang dùng và thuộc tài khoản |
| `GET/POST /bills` | Xem và nhập hóa đơn với kỳ là ngày đầu tháng, hạn trả, kWh, tổng tiền VND. Mỗi tài khoản có tối đa một hóa đơn mỗi kỳ |
| `GET/PUT/DELETE /bills/{id}` | Xem, sửa hoặc xóa hóa đơn nhập tay thuộc tài khoản. Sửa thông tin giữ trạng thái thanh toán đã lưu |
| `PATCH /bills/{id}/payment` | Cập nhật `{"paid":true}`. Trạng thái đến hạn được tính lại khi đọc |
| `GET /notifications` | Danh sách cảnh báo đang áp dụng và tùy chọn của tài khoản. Gồm hóa đơn chưa trả đến hạn trong 7 ngày hoặc đã quá hạn, và ngân sách từ 80% |
| `PUT /notifications/preferences`, `PATCH /notifications/{id}/read` | Lưu bật/tắt từng nhóm cảnh báo hoặc đánh dấu một mục đã đọc. Khi mức cảnh báo thay đổi, mục mới xuất hiện riêng |
| `POST /ai/parse-bill` | Nhận `{"text":"..."}` từ OCR Android. Gợi ý kỳ, hạn trả, kWh và tổng tiền phải thanh toán. Trường thiếu hoặc có nhiều giá trị mâu thuẫn trả `null`. Lưu hóa đơn là thao tác riêng |
| `POST /ai/suggest-appliance-from-label` | Nhận văn bản OCR nhãn và gợi ý danh mục bằng từ khóa tiếng Việt hoặc tiếng Anh. Khi khớp nhiều danh mục, kết quả là `null` |
| `POST /ai/recognize-appliance` | Body là ảnh tĩnh JPEG, PNG hoặc WebP tối đa 5 MB và 16 megapixel. Trả danh mục đề xuất, điểm mô hình và mã mô hình. Ảnh được xử lý trong bộ nhớ |

## Công thức

- Điện năng theo bản ghi bằng `W × phút / 60.000` kWh. Khoảng chưa ghi là null. Người dùng có thể chủ động ghi 0 phút. Các giá trị là ước tính từ dữ liệu nhập.
- Khung giờ thường sử dụng là tùy chọn của từng thiết bị. Ước tính điện năng tiếp tục dùng số phút và công suất, còn nhật ký dùng thời lượng thực tế được ghi.
- Chi phí tham khảo bằng kWh nhân đơn giá do người dùng nhập. Hóa đơn nhập tay là dữ liệu riêng, không ghi đè các ước tính.
- Màn Tính tiền điện 5 bậc dùng tổng kWh cả hộ do người dùng xác nhận. App điền sẵn kWh từ nhật ký tháng nếu có. Mỗi đơn giá chỉ nhân với phần kWh của bậc tương ứng. Máy tính trả tiền trước VAT và hiển thị theo đồng. Màn ngân sách và dự báo vẫn dùng đơn giá tự nhập. Biểu giá trong máy tính có hiệu lực từ 01/11/2026. [Biểu giá do EVN công bố](https://evnspc.vn/CMS_BieuGiaDien?articleId=ARTICLE17070040&categoryId=F02-MNU201904-00000054&slug=cap-dien-lien-tuc-cho-huyen-dao-truong-sa)
- Dự báo `household_ridge_v1` cho kỳ 7 ngày dùng hồi quy Ridge, dựa trên điện năng gần đây và mẫu theo thứ trong tuần. Kết quả phối hợp 50% dự báo Ridge và 50% trung bình tuần. Cần ít nhất 21 ngày đã ghi trong 28 ngày trước hôm nay và 5 ngày đã ghi trong 7 ngày trước hôm nay, với tổng tuần dương. Kỳ 30 ngày và các tài khoản thiếu độ phủ dùng `recorded_day_mean_v1`, cần ít nhất 3 ngày có bản ghi trong tuần gần nhất. Ngày có ít thiết bị được ghi có thể làm tổng thấp hơn mức sử dụng của cả hộ.
- Phần đóng góp theo nhóm phân bổ dự báo tổng theo tỷ trọng kWh của từng danh mục trong tuần gần nhất, gồm nhật ký của thiết bị đã lưu trữ. Số ngày riêng trên từng nhóm cho biết độ phủ. Tổng các số hiển thị có thể lệch do làm tròn.
- Ngân sách áp dụng cùng hạn mức mỗi tháng. Chi phí lũy kế lấy kWh đã ghi từ đầu tháng đến hôm nay theo giờ Việt Nam, nhân đơn giá tham khảo hiện tại. Từ 80% hiện cảnh báo sắp chạm, từ 100% hiện đã chạm. App hiển thị riêng trạng thái chưa có đơn giá hoặc chưa có nhật ký. Hóa đơn và thông báo đẩy là các luồng riêng.
- Gợi ý lấy trung bình phần giảm tối đa 30 phút của các ngày thiết bị có bản ghi. Mức giảm dựa trên công suất của từng bản ghi. Đánh dấu đã áp dụng chỉ lưu trạng thái.
- So sánh kịch bản dùng các ngày có bản ghi trong 7 ngày lịch trước hôm nay khi có ít nhất 3 ngày. Nếu thiếu, dùng công suất và thời lượng dự kiến đã cài. Thiếu cả thời lượng dự kiến sẽ trả thông báo cần thêm dữ liệu. Mỗi kịch bản lấy trung bình kWh theo ngày sau khi trừ số phút, với thời lượng còn lại tối thiểu bằng 0, rồi nhân với kỳ 7 hoặc 30 ngày. Phần tiết kiệm là chênh lệch so với mức giữ nguyên. Chi phí tham khảo dùng đơn giá tài khoản và trả `null` nếu chưa cài. So sánh chỉ đọc dữ liệu.
- OCR chạy trên Android bằng ML Kit. Bộ trích xuất nhận W và kW, bỏ qua các đơn vị điện áp, dòng điện, tần số và điện năng. Người dùng chọn giá trị rồi xác nhận trên form thiết bị. Sửa giá trị W bằng tay sẽ chuyển nguồn về nhập tay.
- OCR hóa đơn cũng dùng ML Kit Android. Backend chỉ nhận phần chữ để tách các trường theo nhãn. Ảnh gốc có thể xem lại trong form và thông tin luôn chỉnh được trước khi lưu. Các mẫu hóa đơn khác bố cục hoặc mờ có thể cần nhập tay. [ML Kit Text Recognition](https://developers.google.com/ml-kit/vision/text-recognition/v2/android)
- Nhận diện ảnh dùng MobileNetV2 trên CPU qua ONNX Runtime. EcoWatt huấn luyện lại lớp phân loại cho quạt điện, tivi, tủ lạnh, máy giặt và nhóm ảnh khác. App chỉ gợi ý khi một trong bốn nhóm thiết bị đứng đầu, điểm đạt 0,60 và hơn nhóm thứ hai ít nhất 0,20. Điểm mô hình dùng để quyết định có hiện gợi ý. Mô hình gốc và mô hình EcoWatt đi kèm dự án trong `backend/ml_assets`. [Thẻ mô hình gốc và giấy phép Apache 2.0](https://huggingface.co/onnxmodelzoo/mobilenetv2-12)
- Hóa đơn ở trạng thái sắp đến hạn khi chưa đánh dấu trả và đến hạn trong 7 ngày tiếp theo, kể cả hôm nay. Trạng thái được xem trong app. Hóa đơn có nguồn nhập tay.
- Vùng điện lực là thông tin hồ sơ. Chi phí tiếp tục dùng đơn giá tham khảo hoặc máy tính biểu giá sinh hoạt hiện có.

## Đánh giá dự báo

Hồi quy Ridge được huấn luyện trên dữ liệu năm 2019 của 15 hộ WPuQ không có điện mặt trời. Năm hộ khác trong nửa đầu 2020 dùng để chọn mức điều chuẩn và tỷ lệ phối hợp với trung bình tuần. Năm hộ tiếp theo trong nửa cuối 2020 được giữ riêng để kiểm thử. UCI và hai hộ OPSD được dùng làm tập kiểm thử ngoài, với hệ số đã cố định trước khi chấm. Mỗi lượt dự báo dùng dữ liệu trước ngày phát dự báo và bắt đầu từ ngày mai. Các lượt có thể dùng chung một số ngày mục tiêu.

WPuQ được cộng kWh từ công suất trung bình theo giờ. UCI được cộng từ công suất trung bình theo phút. OPSD được tính bằng hiệu chỉ số công tơ giữa hai giờ liên tiếp, loại các điểm được đánh dấu nội suy. Mỗi ngày giữ đủ số điểm hợp lệ. Chuỗi Đức gom theo ngày UTC và chuỗi UCI theo ngày ghi trong nguồn. [WPuQ](https://www.nature.com/articles/s41597-022-01156-1) · [Dữ liệu WPuQ](https://doi.org/10.5281/zenodo.5642902) · [UCI của Hebrail và Berard](https://doi.org/10.24432/C58K54) · [Open Power System Data. 2020. Household Data. Version 2020-04-15](https://data.open-power-system-data.org/household_data/2020-04-15/)

| Kỳ | Tập kiểm thử | Số lượt | MAE tổng kỳ trước → sau | RMSE tổng kỳ trước → sau |
| --- | --- | ---: | ---: | ---: |
| 7 ngày | WPuQ | 848 | 7,13 → 6,37 kWh | 10,96 → 9,47 kWh |
| 7 ngày | UCI | 937 | 26,53 → 24,85 kWh | 39,74 → 35,95 kWh |
| 7 ngày | OPSD | 1.607 | 7,75 → 7,25 kWh | 10,59 → 9,81 kWh |
| 30 ngày | WPuQ | 733 | 26,34 → 20,99 kWh | 37,58 → 27,89 kWh |
| 30 ngày | UCI | 75 | 167,09 → 200,72 kWh | 202,90 → 235,62 kWh |
| 30 ngày | OPSD | 1.463 | 33,00 → 30,46 kWh | 44,05 → 38,56 kWh |

Kỳ 7 ngày đạt điều kiện bật mô hình. Kỳ 30 ngày vẫn dùng trung bình tuần vì sai số tăng trên tập UCI. Kết quả đo trên dữ liệu công tơ ở châu Âu. Cần thêm dữ liệu Việt Nam và nhật ký do người dùng nhập để đánh giá khi triển khai trong nước. [Báo cáo chi tiết và hệ số cả hai kỳ](forecast-model-evaluation.json)

### Backtest so baseline

`backend/training/backtest.py` chấm trượt từng ngày phát dự báo (rolling origin) và so bốn phương pháp trên cùng một cửa sổ: `mean7` (baseline `recorded_day_mean_v1` đang chạy trong app), `median7`, `weekday28` (trung bình cùng thứ trong 28 ngày) và `ridge_v1`. Chỉ chấm cửa sổ có đủ ngày mục tiêu và đủ 21 ngày quá khứ để model bật, nên mọi phương pháp dùng chung mốc thời gian. Chạy lại từ thư mục `backend`:

```powershell
python training/backtest.py --email user1@gmail.com --uci training/data/forecast/uci-household.zip --opsd training/data/forecast/opsd-households.csv --json training/backtest-report.json
```

| Nguồn | Kỳ | Số cửa sổ | MAE/ngày mean7 → ridge | MAE/kỳ mean7 → ridge |
| --- | --- | ---: | ---: | ---: |
| Tài khoản demo (91 ngày, dữ liệu mô phỏng) | 7 ngày | 56 | 2,011 → 1,934 (−3,8%) | 7,519 → 8,074 (+7,4%) |
| UCI | 7 ngày | 937 | 5,919 → 5,582 (−5,7%) | 26,534 → 24,847 (−6,4%) |
| OPSD hộ 2 | 7 ngày | 598 | 1,757 → 1,655 (−5,8%) | 7,220 → 6,658 (−7,8%) |
| OPSD hộ 5 | 7 ngày | 1.009 | 1,733 → 1,689 (−2,6%) | 8,061 → 7,596 (−5,8%) |

Kỳ 30 ngày không có model. Trên cả bốn nguồn, `mean7` tốt hơn hoặc ngang `median7` và `weekday28` (UCI: `weekday28` tệ hơn 27,9% MAE/ngày), nên baseline tuần vẫn là lựa chọn đúng cho kỳ 30 ngày.

Kết luận: Ridge giảm MAE/ngày 2,6–5,8% trên dữ liệu công tơ công khai, tức là có cải thiện nhưng chưa đạt ngưỡng 10% đặt ra cho một mô hình v2. Trên tài khoản demo, Ridge tốt hơn theo ngày nhưng tệ hơn theo tổng kỳ nên không qua điều kiện bật model của app — đúng hành vi fallback mong muốn. UCI và OPSD từng được dùng khi chấm bản v1 nên không phải tập giữ riêng hoàn toàn; tài khoản demo chưa từng dùng để huấn luyện nhưng là dữ liệu mô phỏng. Muốn vượt ngưỡng 10%, bước tiếp theo là thêm đặc trưng thời tiết và lịch lễ Việt Nam.

Mã huấn luyện dùng bốn tệp trong `backend/training/data/forecast`. Tải `2019_data_60min.hdf5` và `2020_data_60min.hdf5` từ WPuQ rồi đặt tên `wpuq-2019.hdf5` và `wpuq-2020.hdf5`. Lưu tệp ZIP của UCI thành `uci-household.zip` và bản 60 phút của OPSD thành `opsd-households.csv`. Cài các gói huấn luyện theo hướng dẫn ở mục nhận diện, sau đó chạy lệnh dưới đây từ thư mục `backend`.

```powershell
.\.venv\Scripts\python.exe training\train_forecast.py training\data\forecast training\work\forecast-v1
```

Công cụ kiểm tra riêng trung bình tuần cho một ngày nhận CSV của một hộ với cột `day,kwh`, ngày ISO và kWh không âm.

```powershell
Set-Location 'D:\EcoWatt_AI\backend'
.\.venv\Scripts\python.exe evaluate_forecast.py 'D:\du-lieu\dien-nang.csv'
```

Kết quả của công cụ gồm số ngày có thể chấm, MAE và RMSE. OCR vẫn cần tập tem thiết bị có công suất được xác nhận để báo cáo độ chính xác.

## Đánh giá nhận diện thiết bị

Tập v1 gồm 250 ảnh công khai đã rà nhãn và lọc ảnh gần trùng. Mỗi ảnh có nguồn, tác giả, giấy phép và tập được gán trong [danh sách ảnh](appliance-dataset-v1.csv). Ảnh được đổi kích thước và lưu JPEG trong thư mục huấn luyện cục bộ. Ảnh của cùng tác giả nằm trong cùng một tập. 148 ảnh dùng để huấn luyện lớp phân loại, 52 ảnh dùng để chọn ngưỡng gợi ý và 50 ảnh dùng để so sánh hai bản trên dữ liệu giữ riêng. [Open Images V7](https://storage.googleapis.com/openimages/web/download_v7.html) · [Ảnh quạt điện trên Wikimedia Commons](https://commons.wikimedia.org/wiki/Category:Electric_fans)

| Kết quả trên 50 ảnh kiểm thử | ImageNet hiện có | EcoWatt v1 |
| --- | ---: | ---: |
| Gợi ý đúng trên 41 ảnh thiết bị | 27 | 36 |
| Gợi ý sai | 0 | 0 |
| Từ chối đúng trên 9 ảnh ngoài nhóm | 9 | 9 |
| Tỷ lệ nhận đúng trung bình theo lớp, gồm nhóm khác | 72,9% | 91,0% |

Ảnh kiểm thử đến từ các nguồn công khai và chưa có tập độc lập chụp bằng điện thoại của người dùng. Tập ngoài nhóm chỉ gồm 9 ảnh, nên cần kiểm tra thêm các thiết bị ngoài danh mục trước khi suy rộng kết quả. Xem [báo cáo chi tiết](appliance-model-evaluation.json) để biết số ảnh theo lớp và các trường hợp mô hình bỏ qua.

Mã thu thập và huấn luyện nằm trong `backend/training`. Có thể huấn luyện lại từ bộ ảnh đã rà trong máy này. Các gói huấn luyện được cài vào thư mục riêng.

```powershell
Set-Location 'D:\EcoWatt_AI\backend'
.\.venv\Scripts\python.exe -m pip install --target training\.packages -r training\requirements.txt
$env:PYTHONPATH = (Resolve-Path 'training\.packages').Path
.\.venv\Scripts\python.exe training\train_appliances.py training\data\curated-v1 training\work\appliances-v1
```
