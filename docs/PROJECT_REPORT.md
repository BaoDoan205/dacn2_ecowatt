# BÁO CÁO DỰ ÁN ECOWATT AI

**Ứng dụng Android quản lý và dự báo điện năng hộ gia đình**

| Hạng mục | Nội dung |
|---|---|
| Tên đề tài | EcoWatt AI — Quản lý, dự báo và tối ưu điện năng hộ gia đình |
| Loại sản phẩm | Ứng dụng di động Android + máy chủ API + cơ sở dữ liệu quan hệ |
| Nền tảng | Android (Flutter), máy chủ Windows/Linux (FastAPI), PostgreSQL 17 |
| Phiên bản ứng dụng | `1.2.6+18` |
| Ngôn ngữ | Dart (Flutter), Python 3, SQL |
| Thời điểm tổng hợp | 25/11/2026 |

---

## Mục lục

1. [Tổng quan đề tài](#1-tổng-quan-đề-tài)
2. [Công nghệ sử dụng](#2-công-nghệ-sử-dụng)
3. [Kiến trúc hệ thống](#3-kiến-trúc-hệ-thống)
4. [Phân tích thiết kế chức năng](#4-phân-tích-thiết-kế-chức-năng)
5. [Thiết kế cơ sở dữ liệu](#5-thiết-kế-cơ-sở-dữ-liệu)
6. [Thiết kế API](#6-thiết-kế-api)
7. [Mô hình AI và thuật toán](#7-mô-hình-ai-và-thuật-toán)
8. [Bảo mật và an toàn dữ liệu](#8-bảo-mật-và-an-toàn-dữ-liệu)
9. [Kiểm thử và đánh giá](#9-kiểm-thử-và-đánh-giá)
10. [Triển khai và vận hành](#10-triển-khai-và-vận-hành)
11. [Hạn chế và hướng phát triển](#11-hạn-chế-và-hướng-phát-triển)
12. [Kết luận](#12-kết-luận)
13. [Phụ lục](#13-phụ-lục)

---

## 1. Tổng quan đề tài

### 1.1. Bối cảnh

Giá điện sinh hoạt tại Việt Nam tăng theo bậc thang và thay đổi theo quyết định của Bộ Công Thương. Phần lớn hộ gia đình chỉ biết tổng tiền trên hóa đơn cuối tháng, không biết thiết bị nào tiêu tốn nhiều điện, không ước lượng được chi phí những ngày tới và không có công cụ trả lời câu hỏi: *"Nếu giảm 30 phút dùng điều hòa mỗi ngày thì tiết kiệm bao nhiêu?"*

Các ứng dụng theo dõi điện năng hiện có thường yêu cầu gắn công tơ thông minh hoặc nhập chỉ số công tơ thủ công. EcoWatt AI chọn hướng tiếp cận khác: **ước tính từ công suất định mức của thiết bị và thời lượng sử dụng do người dùng ghi**, kết hợp nhận diện thiết bị qua ảnh, đọc nhãn công suất bằng OCR, dự báo điện năng và tối ưu kịch bản tiết kiệm.

### 1.2. Mục tiêu

| Mục tiêu | Cách đáp ứng |
|---|---|
| Biết điện năng và chi phí hôm nay | Ghi thời lượng theo ngày, tính `W × phút / 60.000` |
| Biết xu hướng tiêu thụ | Biểu đồ 7 ngày, lịch sử 7/30 ngày và theo tháng |
| Dự báo kỳ tới | Baseline trung bình tuần + mô hình hồi quy Ridge cho kỳ 7 ngày |
| Trả lời "tiết kiệm được bao nhiêu?" | So sánh kịch bản và tối ưu mục tiêu tiết kiệm |
| Giảm công nhập liệu | Nhận diện thiết bị qua ảnh, OCR nhãn công suất và hóa đơn |
| Quản lý tiền điện | Hạn mức ngân sách tháng, hóa đơn nhập tay, cảnh báo trong ứng dụng |
| Minh bạch cách tính | Hiển thị công thức, nguồn dữ liệu, phương pháp dự báo |

### 1.3. Phạm vi

**Trong phạm vi:**

- Ứng dụng Android tiếng Việt, một tài khoản cho một hộ gia đình.
- Nhập liệu thủ công thời lượng sử dụng theo ngày (có thể ghi bù ngày cũ).
- Ước tính điện năng từ công suất định mức; không đọc trực tiếp công tơ.
- Dự báo tổng điện năng cả hộ theo ngày cho kỳ 7 và 30 ngày.
- Máy tính tiền điện 5 bậc theo biểu giá hiện hành (trước VAT).
- Nhận diện 4 nhóm thiết bị: quạt, tivi, tủ lạnh, máy giặt.

**Ngoài phạm vi:**

- Đo đạc thời gian thực bằng phần cứng IoT.
- Thanh toán hóa đơn trực tuyến.
- Ứng dụng iOS.
- Dự báo theo giờ hoặc theo từng thiết bị.

### 1.4. Đóng góp chính

1. **Mô hình dữ liệu nhật ký theo ngày** cho phép tách "ngày không ghi" khỏi "ngày dùng 0 kWh" — điều kiện bắt buộc để dự báo không bị sai lệch.
2. **Kết hợp baseline và mô hình học máy có điều kiện bật** (gate), kèm fallback tự động khi dữ liệu chưa đủ.
3. **Hai mô hình AI thực sự chạy trong sản phẩm**: MobileNetV2 (ONNX) nhận diện thiết bị và ML Kit OCR đọc nhãn/hóa đơn.
4. **Tối ưu tiết kiệm bằng thuật toán tham lam với hàng đợi ưu tiên**, đảm bảo số phút giảm là tối thiểu để đạt mục tiêu kWh.
5. **Đánh giá có kiểm chứng**: backtest trượt ngày, so sánh với baseline, báo cáo cả trường hợp mô hình không thắng.

---

## 2. Công nghệ sử dụng

### 2.1. Tổng hợp

| Thành phần | Công nghệ | Phiên bản | Vai trò |
|---|---|---|---|
| Ứng dụng di động | Flutter / Dart | SDK `^3.12.1` | Giao diện Android, một mã nguồn |
| Gọi API | Dio | 5.11.1 | HTTP client, timeout, interceptor header |
| Lưu token | flutter_secure_storage | 11.2.0 | Lưu JWT trong kho mã hóa của hệ điều hành |
| Biểu đồ | fl_chart | 1.3.0 | Biểu đồ cột 7 ngày, biểu đồ đường dự báo |
| Chọn ảnh | image_picker | 1.2.4 | Chụp ảnh hoặc chọn từ thư viện |
| OCR trên thiết bị | Google ML Kit Text Recognition | 0.17.1 | Đọc chữ trên nhãn thiết bị và hóa đơn |
| Máy chủ API | FastAPI | 0.148.0 | REST API, validation, tài liệu OpenAPI |
| ASGI server | Uvicorn | 0.54.0 | Chạy ứng dụng FastAPI |
| ORM | SQLAlchemy | 2.0.55 | Ánh xạ bảng, truy vấn có tham số |
| Driver CSDL | psycopg | 3.3.6 | Kết nối PostgreSQL |
| Migration | Alembic | 1.20.0 | Quản lý phiên bản lược đồ |
| Băm mật khẩu | pwdlib[argon2] | 0.3.1 | Argon2id |
| Token | PyJWT | 2.15.1 | JWT HS256 |
| Suy luận ONNX | onnxruntime | 1.23.2 | Chạy MobileNetV2 trên CPU |
| Xử lý ảnh | Pillow | 12.3.0 | Chuẩn hóa ảnh đầu vào |
| Số học | numpy | 2.2.6 | Tensor, softmax |
| Cơ sở dữ liệu | PostgreSQL | 17 | Lưu trữ quan hệ |
| Kiểm thử backend | pytest + httpx | 9.1.1 / 0.28.1 | Test API và thuật toán |
| Kiểm thử mobile | flutter_test | — | Widget test, unit test |

### 2.2. Lý do lựa chọn

- **Flutter** cho phép một mã nguồn Dart, hỗ trợ tốt tiếng Việt, biểu đồ và plugin ML Kit.
- **FastAPI** sinh OpenAPI tự động, validation bằng Pydantic chặt chẽ, phù hợp bài toán nhiều ràng buộc số học.
- **PostgreSQL** có kiểu `NUMERIC` chính xác cho tiền và kWh, ràng buộc `CHECK`, giao dịch ACID.
- **ONNX Runtime** chạy mô hình trên CPU, không cần GPU, phù hợp máy chủ nhỏ.
- **ML Kit** xử lý OCR ngay trên điện thoại, giảm chi phí và tránh gửi ảnh nhạy cảm lên máy chủ.

---

## 3. Kiến trúc hệ thống

### 3.1. Sơ đồ tổng thể

```mermaid
flowchart LR
    subgraph Mobile["Ứng dụng Android (Flutter)"]
        UI["Màn hình Material 3"]
        CLIENT["Api: Dio + Secure Storage"]
        MLKIT["ML Kit OCR"]
        CHART["fl_chart"]
    end

    subgraph Server["Máy chủ FastAPI (cổng 8012)"]
        AUTH["Xác thực JWT + phiên"]
        ENERGY["Nghiệp vụ điện năng"]
        BILL["Hóa đơn, ngân sách, thông báo"]
        AI["AI: ONNX + trích xuất chữ"]
    end

    DB[("PostgreSQL 17")]
    ASSETS["ml_assets: ONNX + hệ số JSON"]

    UI --> CLIENT
    UI --> MLKIT
    UI --> CHART
    CLIENT -->|"JSON qua HTTP"| AUTH
    AUTH --> ENERGY
    AUTH --> BILL
    AUTH --> AI
    ENERGY --> DB
    BILL --> DB
    AI --> ASSETS
    MLKIT -->|"văn bản OCR"| CLIENT
```

### 3.2. Kiến trúc backend

Backend là một ứng dụng FastAPI dạng **modular monolith**, chia theo miền nghiệp vụ:

| Tầng | Thành phần | Trách nhiệm |
|---|---|---|
| Khởi tạo | `main.py` | Tạo app, cấu hình CSDL, đăng ký router |
| Xác thực | `main.py` | Đăng ký, đăng nhập, JWT, phiên, đổi mật khẩu |
| Thiết bị | `main.py` | CRUD thiết bị, kiểm tra quyền sở hữu |
| Điện năng | `energy.py` | Nhật ký, tổng hợp, dự báo, ngân sách, gợi ý |
| Tối ưu | `savings_plan.py` | Thuật toán phân bổ số phút giảm |
| Mô hình | `forecast_model.py` | Suy luận Ridge, baseline, đặc trưng |
| Biểu giá | `tariffs.py` | Tính tiền 5 bậc |
| Hóa đơn | `bills.py` | CRUD hóa đơn, trạng thái thanh toán |
| Thông báo | `notifications.py` | Sinh cảnh báo, đánh dấu đã đọc |
| AI | `ai.py`, `bill_ocr.py` | Nhận diện ảnh, tách trường hóa đơn, gợi ý nhãn |
| Dữ liệu | `models.py` | Ánh xạ ORM, ràng buộc |
| Lịch sử lược đồ | `migrations/` | 7 phiên bản Alembic |

Mỗi router nhận ba dependency: `session` (mở/đóng DB), `authenticated` (xác thực JWT) và `owned` (kiểm tra chủ sở hữu thiết bị). Cách này giữ quy tắc phân quyền ở một chỗ.

### 3.3. Kiến trúc mobile

```mermaid
flowchart TD
    MAIN["main.dart: khôi phục phiên"] --> AUTH["AuthScreen: đăng nhập / đăng ký"]
    MAIN --> ONBOARD["OnboardingScreen"]
    MAIN --> HOUSE["Household: khung 5 tab"]
    HOUSE --> HOME["Trang chủ: tổng hợp hôm nay"]
    HOUSE --> DEV["Thiết bị: danh sách, form, nhật ký"]
    HOUSE --> SCAN["Quét AI: ảnh + OCR nhãn"]
    HOUSE --> FORE["Dự báo: 7/30 ngày"]
    HOUSE --> SAVE["Tiết kiệm: kịch bản, mục tiêu, gợi ý"]
    HOUSE --> PROFILE["Hồ sơ: tài khoản, ngân sách, hóa đơn, đơn giá"]
```

Các màn hình phụ được mở bằng `Navigator.push`: lịch sử điện năng, biểu giá 5 bậc, ngân sách, hóa đơn, thông báo, đổi mật khẩu, đơn giá.

`Api` là lớp duy nhất giao tiếp HTTP, tự gắn `Authorization: Bearer` và xử lý lỗi thống nhất qua `errorMessage()`.

### 3.4. Luồng xác thực

```mermaid
sequenceDiagram
    participant U as Người dùng
    participant A as Ứng dụng Flutter
    participant S as FastAPI
    participant D as PostgreSQL

    U->>A: Nhập email và mật khẩu
    A->>S: POST /auth/login
    S->>D: SELECT accounts WHERE email
    S->>S: Xác minh Argon2 (dummy hash nếu không tồn tại)
    S->>D: INSERT login_sessions (hết hạn sau 12 giờ)
    S-->>A: access_token + hồ sơ
    A->>A: Lưu token vào Secure Storage
    A->>S: GET /auth/me kèm Bearer token
    S->>D: Kiểm tra phiên còn tồn tại
    S-->>A: Hồ sơ tài khoản
```

Điểm quan trọng: JWT hợp lệ **chưa đủ**; phiên tương ứng với claim `sid` phải còn trong `login_sessions`. Nhờ vậy đổi mật khẩu hoặc đăng xuất thu hồi token ngay lập tức.

---

## 4. Phân tích thiết kế chức năng

### 4.1. Tác nhân

| Tác nhân | Quyền hạn |
|---|---|
| Người dùng hộ gia đình | Toàn quyền với dữ liệu của tài khoản mình |
| Máy chủ AI | Không có tác nhân riêng; chạy trong tiến trình backend |
| Quản trị viên | Không có giao diện; thao tác trực tiếp CSDL/migration |

### 4.2. Danh sách chức năng

| STT | Nhóm chức năng | Mô tả |
|---|---|---|
| 1 | Đăng ký / đăng nhập | Email + mật khẩu, chọn vùng điện lực, ghi nhớ phiên |
| 2 | Quản lý thiết bị | Thêm, sửa, lưu trữ; công suất, phòng, danh mục, inverter, khung giờ |
| 3 | Nhật ký sử dụng | Ghi số phút theo ngày, ghi bù ngày cũ, xem 30 bản ghi gần nhất |
| 4 | Trang chủ | kWh hôm nay, chi phí, so sánh hôm qua, biểu đồ 7 ngày, top thiết bị |
| 5 | Lịch sử | 7 ngày, 30 ngày, tháng hiện tại; tổng, trung bình, chi phí |
| 6 | Dự báo | Kỳ 7/30 ngày, tổng kWh, chi phí, biểu đồ, phân bổ theo nhóm |
| 7 | Tiết kiệm — kịch bản | So sánh giữ nguyên và hai mức giảm phút |
| 8 | Tiết kiệm — mục tiêu | Tìm tổng số phút giảm tối thiểu để đạt mục tiêu kWh |
| 9 | Gợi ý tiết kiệm | Thiết bị dùng nhiều, đề xuất giảm tối đa 30 phút/ngày |
| 10 | Ngân sách tháng | Hạn mức tiền, chi phí lũy kế, trạng thái 80%/100% |
| 11 | Tính tiền 5 bậc | Nhập kWh, tính từng bậc trước VAT |
| 12 | Hóa đơn | Nhập tay hoặc OCR, hạn trả, trạng thái, thanh toán |
| 13 | Thông báo | Cảnh báo hóa đơn đến hạn/quá hạn, ngân sách; bật/tắt; đã đọc |
| 14 | Nhận diện thiết bị | Chụp ảnh, gợi ý danh mục kèm điểm tin cậy |
| 15 | OCR nhãn công suất | Đọc W/kW, chọn giá trị, điền vào form |
| 16 | Hồ sơ | Sửa tên, vùng, đổi mật khẩu, đăng xuất |

### 4.3. Quy tắc nghiệp vụ cốt lõi

1. **Điện năng một bản ghi**: `kWh = W × phút / 60.000`, làm tròn 6 chữ số thập phân.
2. **Một bản ghi mỗi thiết bị mỗi ngày**: khóa chính `(device_id, day)`; ghi lại cùng ngày chỉ cập nhật số phút.
3. **Giữ công suất lịch sử**: lần ghi đầu lưu `watts` tại thời điểm đó; sửa công suất thiết bị sau này không làm thay đổi kWh quá khứ.
4. **Múi giờ Việt Nam**: mọi mốc "hôm nay" dùng UTC+7.
5. **Ngày không ghi khác ngày 0 kWh**: chuỗi lịch sử trả `null` cho ngày thiếu; người dùng có thể chủ động ghi 0 phút.
6. **Lưu trữ thay vì xóa**: xóa thiết bị đặt `archived = true`, giữ nhật ký cũ.
7. **Đơn giá phẳng**: `rate_vnd` là đơn giá tham khảo người dùng nhập, dùng cho trang chủ, ngân sách, dự báo và tiết kiệm. Máy tính 5 bậc độc lập, không ghi đè.
8. **Dự báo có điều kiện**: chỉ dùng Ridge khi đủ 21/28 ngày và 5/7 ngày gần nhất; ngược lại dùng trung bình tuần (tối thiểu 3 ngày).
9. **Ngân sách**: cảnh báo "sắp chạm" từ 80%, "đã chạm" từ 100%.
10. **Hóa đơn**: kỳ là ngày đầu tháng, mỗi kỳ một hóa đơn, hạn trả không trước ngày đầu kỳ; "sắp đến hạn" trong 7 ngày.
11. **Biểu giá 5 bậc**: tính lũy tiến, trả tiền trước VAT, hiệu lực từ 01/11/2026.
12. **Tiết kiệm**: dùng lịch sử khi có ≥3 ngày trong 7 ngày trước; nếu thiếu, dùng công suất × thời lượng dự kiến.

### 4.4. Luồng ghi nhật ký và cập nhật trang chủ

```mermaid
sequenceDiagram
    participant U as Người dùng
    participant A as Ứng dụng
    participant S as FastAPI
    participant D as PostgreSQL

    U->>A: Chọn thiết bị, ngày, số phút
    A->>S: PUT /devices/{id}/usage/{day}
    S->>S: Kiểm tra chủ sở hữu và ngày ≤ hôm nay (UTC+7)
    S->>D: UPSERT usage_logs, giữ watts lần đầu
    S-->>A: Bản ghi kèm kWh
    A->>S: GET /energy/summary
    S->>D: Đọc 7 ngày gần nhất
    S-->>A: kWh, chi phí, biểu đồ, top thiết bị
```

### 4.5. Luồng dự báo

```mermaid
sequenceDiagram
    participant A as Ứng dụng
    participant S as FastAPI
    participant M as forecast_model.py
    participant D as PostgreSQL

    A->>S: GET /forecasts?days=7
    S->>D: Đọc usage_logs 28 ngày trước hôm nay
    S->>S: Tính trung bình 7 ngày (baseline)
    alt Đủ 21/28 ngày và 5/7 ngày
        S->>M: model_inputs + project
        M-->>S: 12 đặc trưng, 7 giá trị ngày
        S->>S: Phối hợp 50% Ridge + 50% baseline
    else Thiếu dữ liệu
        S->>S: Dùng baseline cho cả kỳ
    end
    S-->>A: method, chuỗi ngày, tổng kWh, chi phí, nhóm
```

### 4.6. Luồng nhận diện thiết bị

```mermaid
sequenceDiagram
    participant U as Người dùng
    participant A as Ứng dụng
    participant S as FastAPI
    participant O as ONNX Runtime

    U->>A: Chụp hoặc chọn ảnh
    A->>A: Nén tối đa 2400×2400
    A->>S: POST /ai/recognize-appliance (bytes)
    S->>S: Kiểm tra ≤5 MB, ≤16 MP, chuẩn hóa 224×224
    S->>O: MobileNetV2 (5 lớp)
    O-->>S: Xác suất từng lớp
    S-->>A: Danh mục + điểm, hoặc null nếu không chắc
```

---

## 5. Thiết kế cơ sở dữ liệu

### 5.1. Sơ đồ quan hệ

```mermaid
erDiagram
    ACCOUNTS ||--o{ LOGIN_SESSIONS : "có phiên"
    ACCOUNTS ||--o{ DEVICES : "sở hữu"
    ACCOUNTS ||--o{ ELECTRICITY_BILLS : "nhập"
    ACCOUNTS ||--o{ ALERT_READS : "đánh dấu đọc"
    DEVICES ||--o{ USAGE_LOGS : "ghi nhật ký"
    DEVICES ||--o{ RECOMMENDATION_ACTIONS : "trạng thái gợi ý"

    ACCOUNTS {
        string id PK
        string email UK
        string name
        string password_hash
        numeric rate_vnd
        int monthly_budget_vnd
        string region
        boolean bill_alerts
        boolean budget_alerts
    }
    LOGIN_SESSIONS {
        string id PK
        string account_id FK
        datetime expires_at
    }
    DEVICES {
        string id PK
        string account_id FK
        string name
        string category
        string room
        numeric watts
        int minutes
        boolean inverter
        boolean archived
        string power_source
        string preferred_period
    }
    USAGE_LOGS {
        string device_id PK,FK
        date day PK
        int minutes
        numeric watts
    }
    RECOMMENDATION_ACTIONS {
        string device_id PK,FK
        string rule PK
        boolean applied
    }
    ELECTRICITY_BILLS {
        string id PK
        string account_id FK
        date period
        date due_on
        numeric kwh
        int amount_vnd
        boolean paid
    }
    ALERT_READS {
        string account_id PK,FK
        string alert_id PK
    }
```

### 5.2. Mô tả bảng

#### `accounts` — tài khoản hộ gia đình

| Cột | Kiểu | Ràng buộc | Ghi chú |
|---|---|---|---|
| `id` | varchar(36) | PK | UUID |
| `email` | varchar(254) | NOT NULL, UNIQUE | Lưu chữ thường |
| `name` | varchar(80) | NOT NULL | Tên hiển thị |
| `password_hash` | text | NOT NULL | Argon2id |
| `rate_vnd` | numeric(9,2) | NULL, `0 ≤ x ≤ 1.000.000` | Đơn giá tham khảo |
| `monthly_budget_vnd` | integer | NULL, `1 ≤ x ≤ 1e9` | Hạn mức tháng |
| `region` | varchar(7) | NULL, `north/central/south` | Vùng điện lực |
| `bill_alerts` | boolean | NOT NULL, default true | Bật cảnh báo hóa đơn |
| `budget_alerts` | boolean | NOT NULL, default true | Bật cảnh báo ngân sách |

#### `login_sessions` — phiên đăng nhập

| Cột | Kiểu | Ràng buộc |
|---|---|---|
| `id` | varchar(36) | PK |
| `account_id` | varchar(36) | FK → `accounts.id`, có chỉ mục |
| `expires_at` | timestamptz | NOT NULL |

Phiên tồn tại song song với JWT để có thể thu hồi ngay.

#### `devices` — thiết bị

| Cột | Kiểu | Ràng buộc | Ghi chú |
|---|---|---|---|
| `id` | varchar(36) | PK | UUID |
| `account_id` | varchar(36) | FK, có chỉ mục | Chủ sở hữu |
| `name` | varchar(80) | NOT NULL | Tên thiết bị |
| `category` | varchar(24) | NOT NULL | 8 giá trị, kiểm tra ở API |
| `room` | varchar(60) | NOT NULL | Phòng |
| `watts` | numeric(9,2) | `0 < x ≤ 100.000` | Công suất định mức |
| `minutes` | integer | NULL, `0–1440` | Thời lượng dự kiến/ngày |
| `inverter` | boolean | NOT NULL | Thông tin tham khảo |
| `archived` | boolean | NOT NULL, default false | Lưu trữ mềm |
| `power_source` | varchar(16) | `manual/ocr_confirmed` | Nguồn công suất |
| `preferred_period` | varchar(16) | NULL, `overnight/evening/daytime` | Khung giờ thường dùng |

Danh mục hợp lệ: `ac`, `fridge`, `fan`, `tv`, `heater`, `washer`, `cooker`, `other`.

#### `usage_logs` — nhật ký theo ngày

| Cột | Kiểu | Ràng buộc |
|---|---|---|
| `device_id` | varchar(36) | PK, FK → `devices.id` |
| `day` | date | PK, có chỉ mục riêng |
| `minutes` | integer | `0–1440` |
| `watts` | numeric(9,2) | `0 < x ≤ 100.000` |

Khóa chính kép đảm bảo mỗi thiết bị tối đa một bản ghi/ngày. Chỉ mục `ix_usage_logs_day` phục vụ truy vấn theo khoảng ngày — truy vấn phổ biến nhất của hệ thống.

#### `recommendation_actions` — trạng thái gợi ý

| Cột | Kiểu | Ràng buộc |
|---|---|---|
| `device_id` | varchar(36) | PK, FK |
| `rule` | varchar(32) | PK |
| `applied` | boolean | NOT NULL |

#### `electricity_bills` — hóa đơn nhập tay

| Cột | Kiểu | Ràng buộc |
|---|---|---|
| `id` | varchar(36) | PK |
| `account_id` | varchar(36) | FK |
| `period` | date | NOT NULL, ngày đầu tháng |
| `due_on` | date | NOT NULL, `≥ period` |
| `kwh` | numeric(10,2) | `≥ 0` |
| `amount_vnd` | integer | `≥ 0` |
| `paid` | boolean | NOT NULL, default false |

Ràng buộc `UNIQUE(account_id, period)` chặn nhập trùng kỳ.

#### `alert_reads` — đánh dấu cảnh báo đã đọc

| Cột | Kiểu | Ràng buộc |
|---|---|---|
| `account_id` | varchar(36) | PK, FK |
| `alert_id` | varchar(100) | PK |

`alert_id` được sinh tất định từ loại cảnh báo, đối tượng và mốc thời gian, nên khi mức cảnh báo thay đổi (ví dụ ngân sách từ 80% lên 100%) sẽ xuất hiện mục mới.

### 5.3. Lịch sử migration

| Phiên bản | Nội dung |
|---|---|
| `0001_core` | `accounts`, `login_sessions`, `devices` |
| `0002_usage_history` | `usage_logs`, `devices.archived`, `accounts.rate_vnd` |
| `0003_ocr_recommendations` | `devices.power_source`, `recommendation_actions` |
| `0004_electricity_bills` | `electricity_bills` |
| `0005_device_preferred_period` | `devices.preferred_period` |
| `0006_monthly_budget` | `accounts.monthly_budget_vnd` |
| `0007_account_alerts` | `accounts.region`, `bill_alerts`, `budget_alerts`, `alert_reads` |

### 5.4. Quy ước thiết kế dữ liệu

- Khóa chính dùng UUID chuỗi 36 ký tự, sinh ở tầng ứng dụng.
- Tiền và kWh dùng `NUMERIC`, không dùng số thực, tránh sai số làm tròn.
- Xóa mềm cho thiết bị để bảo toàn lịch sử và dự báo.
- Mọi ràng buộc miền giá trị đặt ở cả Pydantic (thông báo lỗi thân thiện) và `CHECK` (bảo vệ tầng cuối).
- Không dùng khóa ngoại `ON DELETE CASCADE`; dữ liệu lịch sử được giữ lại.

---

## 6. Thiết kế API

Tiền tố chung: `/api/v1`. Xác thực bằng `Authorization: Bearer <JWT>`. Tổng cộng **36 thao tác nghiệp vụ** và 1 endpoint kiểm tra sức khỏe.

### 6.1. Xác thực và hồ sơ

| Phương thức | Đường dẫn | Chức năng |
|---|---|---|
| POST | `/auth/register` | Đăng ký, trả hồ sơ (201) |
| POST | `/auth/login` | Đăng nhập, trả JWT + hồ sơ |
| GET | `/auth/me` | Đọc hồ sơ hiện tại |
| PATCH | `/auth/me` | Sửa tên, vùng điện lực |
| POST | `/auth/change-password` | Đổi mật khẩu, thu hồi mọi phiên (204) |
| POST | `/auth/logout` | Thu hồi phiên hiện tại (204) |

### 6.2. Thiết bị và nhật ký

| Phương thức | Đường dẫn | Chức năng |
|---|---|---|
| GET | `/devices` | Danh sách thiết bị đang dùng |
| POST | `/devices` | Thêm thiết bị |
| PUT | `/devices/{id}` | Sửa thiết bị |
| DELETE | `/devices/{id}` | Lưu trữ thiết bị |
| GET | `/devices/{id}/usage` | 30 bản ghi gần nhất |
| PUT | `/devices/{id}/usage/{day}` | Ghi/cập nhật số phút |

### 6.3. Điện năng, dự báo, cài đặt

| Phương thức | Đường dẫn | Chức năng |
|---|---|---|
| GET | `/energy/summary` | Tổng hợp hôm nay + 7 ngày + top thiết bị |
| GET | `/energy/history?period=` | `7d`, `30d`, `month` |
| GET | `/forecasts?days=` | Dự báo 7 hoặc 30 ngày |
| GET/PUT | `/settings/rate` | Đọc/ghi đơn giá tham khảo |
| GET/PUT | `/settings/budget` | Đọc/ghi hạn mức tháng |
| POST | `/energy/tariff-estimate` | Tính tiền 5 bậc |
| POST | `/energy/savings-scenarios` | So sánh 3 kịch bản |
| POST | `/energy/savings-goal` | Tối ưu mục tiêu tiết kiệm |
| GET | `/recommendations` | Gợi ý thiết bị nên giảm giờ |
| PUT | `/recommendations/{id}/status` | Đánh dấu đã áp dụng |

### 6.4. Hóa đơn, thông báo, AI

| Phương thức | Đường dẫn | Chức năng |
|---|---|---|
| GET/POST | `/bills` | Danh sách / thêm hóa đơn |
| GET/PUT/DELETE | `/bills/{id}` | Đọc, sửa, xóa |
| PATCH | `/bills/{id}/payment` | Đánh dấu đã thanh toán |
| GET | `/notifications` | Hộp thư cảnh báo + tùy chọn |
| PUT | `/notifications/preferences` | Bật/tắt nhóm cảnh báo |
| PATCH | `/notifications/{id}/read` | Đánh dấu đã đọc |
| POST | `/ai/parse-bill` | Tách trường từ văn bản OCR hóa đơn |
| POST | `/ai/suggest-appliance-from-label` | Gợi ý danh mục từ nhãn |
| POST | `/ai/recognize-appliance` | Nhận diện thiết bị từ ảnh |

### 6.5. Quy ước phản hồi lỗi

| Mã | Ý nghĩa |
|---|---|
| 401 | Thiếu token, token hết hạn hoặc phiên đã bị thu hồi |
| 404 | Không tìm thấy hoặc không thuộc sở hữu (không tiết lộ tồn tại) |
| 409 | Email đã đăng ký, kỳ hóa đơn đã tồn tại |
| 422 | Dữ liệu không hợp lệ (thông báo chung, không lộ chi tiết) |
| 503 | Máy chủ đang bận suy luận ảnh |

---

## 7. Mô hình AI và thuật toán

### 7.1. Nhận diện thiết bị qua ảnh

| Thành phần | Chi tiết |
|---|---|
| Kiến trúc | MobileNetV2-12 (ONNX), fine-tune 5 lớp |
| Lớp | `fan`, `fridge`, `tv`, `washer`, `other` |
| Kích thước đầu vào | 224×224, chuẩn hóa ImageNet |
| Tệp | `ecowatt-appliances.onnx` (8,8 MB), cấu hình `appliance-model.json` |
| Ngưỡng | Điểm ≥ 0,60 và hơn nhóm nhì ≥ 0,20 |
| Tài nguyên | CPU, khóa suy luận tuần tự (một ảnh mỗi lần) |

**Dữ liệu huấn luyện:** 250 ảnh công khai đã rà nhãn, chia 148 huấn luyện / 52 chọn ngưỡng / 50 kiểm thử; ảnh cùng tác giả nằm cùng tập.

| Kết quả trên 50 ảnh kiểm thử | ImageNet gốc | EcoWatt v1 |
|---|---:|---:|
| Gợi ý đúng / 41 ảnh thiết bị | 27 | **36** |
| Gợi ý sai | 0 | **0** |
| Từ chối đúng / 9 ảnh ngoài nhóm | 9 | **9** |
| Độ chính xác cân bằng | 72,9% | **91,0%** |

### 7.2. OCR nhãn và hóa đơn

- **Trên thiết bị:** ML Kit Text Recognition đọc ảnh, trả văn bản.
- **Nhãn công suất:** biểu thức chính quy nhận `W`/`kW`, loại giá trị có dấu phân cách nghìn, bỏ đơn vị điện áp/dòng điện/tần số/điện năng; người dùng chọn giá trị trước khi lưu.
- **Hóa đơn:** backend tách kỳ, hạn trả, kWh, tổng tiền theo nhãn tiếng Việt; trường mơ hồ trả `null`; người dùng luôn xem và sửa trước khi lưu.
- **Gợi ý danh mục từ nhãn:** tập từ khóa tiếng Việt/Anh (`label_keywords_v1`), không phải mô hình học.

### 7.3. Dự báo điện năng

#### Baseline `recorded_day_mean_v1`

Trung bình kWh/ngày của tối đa 7 ngày có bản ghi trước hôm nay; cần ≥3 ngày. Kỳ 30 ngày luôn dùng baseline.

#### Mô hình `household_ridge_v1`

| Thành phần | Giá trị |
|---|---|
| Thuật toán | Ridge Regression |
| Nhìn lại | 28 ngày |
| Số đặc trưng | 12 |
| Kỳ dự báo | 7 ngày |
| Phối hợp | 50% Ridge + 50% trung bình tuần |
| Điều kiện bật | ≥21/28 ngày, ≥5/7 ngày gần nhất, tổng tuần > 0 |
| Suy luận | Python thuần, đọc hệ số từ JSON |

**12 đặc trưng:** trung bình 3 ngày, tỷ lệ trung bình tuần, trung bình 14 ngày, median tỷ lệ, độ biến động, giá trị gần nhất, tỷ lệ theo thứ, hai biến cuối tuần, tiến độ kỳ dự báo và hai biến tương tác với tiến độ.

**Huấn luyện:** 15 hộ WPuQ năm 2019; 5 hộ nửa đầu 2020 để chọn alpha và tỷ lệ blend; 5 hộ nửa cuối 2020 để kiểm thử; UCI và 2 hộ OPSD làm kiểm thử ngoài.

| Kỳ | Tập | Số lượt | MAE tổng kỳ trước → sau | RMSE trước → sau |
|---|---|---:|---:|---:|
| 7 ngày | WPuQ | 848 | 7,13 → 6,37 kWh | 10,96 → 9,47 kWh |
| 7 ngày | UCI | 937 | 26,53 → 24,85 kWh | 39,74 → 35,95 kWh |
| 7 ngày | OPSD | 1.607 | 7,75 → 7,25 kWh | 10,59 → 9,81 kWh |
| 30 ngày | UCI | 75 | 167,09 → 200,72 kWh | 202,90 → 235,62 kWh |

Kỳ 30 ngày bị tắt vì sai số tăng trên UCI. Đây là ví dụ của nguyên tắc: **chỉ bật mô hình khi thắng baseline trên tập giữ riêng**.

#### Backtest bổ sung (rolling origin)

| Nguồn | Kỳ | Cửa sổ | MAE/ngày mean7 → ridge | MAE/kỳ mean7 → ridge |
|---|---|---:|---:|---:|
| Tài khoản demo (dữ liệu mô phỏng) | 7 ngày | 56 | 2,011 → 1,934 (−3,8%) | 7,519 → 8,074 (+7,4%) |
| UCI | 7 ngày | 937 | 5,919 → 5,582 (−5,7%) | 26,534 → 24,847 (−6,4%) |
| OPSD hộ 2 | 7 ngày | 598 | 1,757 → 1,655 (−5,8%) | 7,220 → 6,658 (−7,8%) |
| OPSD hộ 5 | 7 ngày | 1.009 | 1,733 → 1,689 (−2,6%) | 8,061 → 7,596 (−5,8%) |

Kết luận: mô hình cải thiện 2,6–5,8% MAE/ngày trên dữ liệu công khai nhưng chưa đạt ngưỡng 10%; trên tài khoản demo, mô hình tốt hơn theo ngày nhưng kém hơn theo tổng kỳ nên bị fallback. Đây là hành vi đúng của cơ chế gate.

### 7.4. Tối ưu tiết kiệm

**Kịch bản:** với mỗi mức giảm phút, điện năng mới = trung bình `W × max(phút - giảm, 0)`, nhân kỳ 7/30 ngày; phần tiết kiệm là chênh lệch so với mức giữ nguyên.

**Mục tiêu:** mỗi thiết bị có hàm tiết kiệm biên giảm dần theo số phút. Thuật toán dùng **min-heap** chọn bước "giảm 1 phút" có lợi ích biên lớn nhất, lặp đến khi đạt mục tiêu. Vì lợi ích biên không tăng, chiến lược tham lam cho tổng số phút tối thiểu. Kết quả được kiểm chứng bằng so sánh vét cạn trong `test_savings_plan.py`.

Mức tiết kiệm của mỗi thiết bị bị chặn trên bởi tỷ trọng của nó trong tổng dự báo, tránh trường hợp giảm quá mức hợp lý.

### 7.5. Tính tiền điện 5 bậc

Biểu giá sinh hoạt theo Quyết định 2892/QĐ-BCT, hiệu lực 01/11/2026, **trước VAT**:

| Bậc | kWh lũy kế | Đơn giá (đ/kWh) |
|---|---|---:|
| 1 | 0–100 | 1.901 |
| 2 | 101–200 | 2.289 |
| 3 | 201–400 | 2.894 |
| 4 | 401–700 | 3.456 |
| 5 | 701+ | 3.844 |

Ví dụ 250 kWh: `100×1.901 + 100×2.289 + 50×2.894 = 563.700 đ` (chưa VAT).

---

## 8. Bảo mật và an toàn dữ liệu

| Lớp | Biện pháp |
|---|---|
| Mật khẩu | Argon2id qua `pwdlib`, không lưu mật khẩu gốc |
| Token | JWT HS256, hạn 12 giờ, audience cố định, claim `sub` + `sid` |
| Thu hồi phiên | Bảng `login_sessions`; đổi mật khẩu xóa toàn bộ phiên |
| Chống dò email | Băm dummy khi email không tồn tại để cân bằng thời gian phản hồi |
| Phân quyền | Mọi truy vấn theo ID đều lọc `account_id`; trả 404 thay vì 403 |
| Ghi đồng thời | `SELECT ... FOR UPDATE` khi sửa thiết bị, đổi mật khẩu |
| SQL injection | SQLAlchemy tham số hóa, không nối chuỗi SQL |
| Ảnh tải lên | Giới hạn 5 MB, 16 megapixel, chỉ JPEG/PNG/WebP, xử lý trong bộ nhớ |
| Suy luận | Khóa tuần tự, trả 503 khi bận, tránh quá tải CPU |
| Truyền tải | Release chỉ cho phép cleartext tới `127.0.0.1`, `localhost`, `10.0.2.2`; debug dùng cấu hình riêng |
| Token trên máy | `flutter_secure_storage` (Keystore/EncryptedSharedPreferences) |
| Đăng xuất ngoại tuyến | Xóa phiên cục bộ khi mất mạng, không chặn người dùng |

**Chưa có:** giới hạn tần suất đăng nhập (rate limiting), xác thực hai yếu tố, mã hóa cột nhạy cảm, nhật ký kiểm toán.

---

## 9. Kiểm thử và đánh giá

### 9.1. Backend

```powershell
cd D:\EcoWatt_AI\backend
.\.venv\Scripts\python.exe -m pytest -q
```

**5 test hiện có:**

| Tệp | Nội dung |
|---|---|
| `test_api.py` | Luồng tài khoản, thiết bị, nhật ký, phân quyền, migration dữ liệu cũ |
| `test_forecast.py` | Baseline chỉ dùng ngày trước đó; đặc trưng bỏ qua hôm nay/tương lai/ngày thiếu |
| `test_savings_plan.py` | Thuật toán tham lam khớp kết quả vét cạn |

### 9.2. Ứng dụng di động

```powershell
cd D:\EcoWatt_AI\mobile
flutter analyze
flutter test
```

Kết quả hiện tại: **33 test đạt, 2 test bỏ qua**, `flutter analyze` không có cảnh báo. 15 tệp test bao phủ đăng nhập, đăng ký, thiết bị, nhật ký, trang chủ, dự báo, tiết kiệm, ngân sách, hóa đơn, thông báo, quét ảnh và đăng xuất ngoại tuyến.

### 9.3. Đánh giá mô hình

- Nhận diện thiết bị: 50 ảnh giữ riêng, 36/41 gợi ý đúng, 0 gợi ý sai, 9/9 từ chối đúng.
- Dự báo: backtest trượt ngày trên 4 nguồn, có báo cáo JSON (`training/backtest-report.json`).
- OCR: chưa có tập nhãn công suất được xác nhận độc lập — là hạn chế được nêu rõ.

### 9.4. Cách đánh giá dự báo

```powershell
.\.venv\Scripts\python.exe training\backtest.py `
  --email user1@gmail.com `
  --uci training\data\forecast\uci-household.zip `
  --opsd training\data\forecast\opsd-households.csv `
  --json training\backtest-report.json
```

---

## 10. Triển khai và vận hành

### 10.1. Yêu cầu

- PostgreSQL 17, database `ecowatt_rebuild`, tài khoản `ecowatt_app`.
- Python 3.12+, Flutter SDK tương ứng Dart `^3.12.1`.
- Android SDK, thiết bị Android 6.0+.

### 10.2. Khởi động backend

```powershell
cd D:\EcoWatt_AI\backend
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe -m alembic upgrade head
.\.venv\Scripts\python.exe -m uvicorn main:create_app --factory --host 127.0.0.1 --port 8012 --no-access-log
```

Biến môi trường trong `.env`: `DATABASE_URL`, `JWT_SECRET` (tối thiểu 32 byte).

### 10.3. Kết nối điện thoại

```powershell
adb reverse tcp:8012 tcp:8012
cd D:\EcoWatt_AI\mobile
flutter run
```

Ứng dụng mặc định gọi `http://127.0.0.1:8012/api/v1/`; có thể ghi đè bằng `--dart-define=API_BASE_URL=...`.

### 10.4. Đóng gói

```powershell
flutter build apk --debug
flutter build apk --release
```

Bản release đã vượt qua R8 nhờ `proguard-rules.pro` giữ các lớp ML Kit, nhưng **chưa cấu hình keystore** nên APK release hiện chưa được ký — cần bổ sung trước khi phát hành chính thức.

### 10.5. Cấu trúc thư mục

```text
EcoWatt_AI/
├── backend/
│   ├── main.py                 # App factory, xác thực, thiết bị
│   ├── models.py               # ORM
│   ├── energy.py               # Điện năng, dự báo, ngân sách, gợi ý
│   ├── savings_plan.py         # Tối ưu tiết kiệm
│   ├── forecast_model.py       # Suy luận Ridge + baseline
│   ├── tariffs.py              # Biểu giá 5 bậc
│   ├── bills.py                # Hóa đơn
│   ├── notifications.py        # Cảnh báo
│   ├── ai.py / bill_ocr.py     # AI và OCR
│   ├── migrations/versions/    # 0001 → 0007
│   ├── ml_assets/              # ONNX + hệ số + giấy phép
│   ├── training/               # Huấn luyện, backtest, seed demo
│   └── test_*.py               # 5 test
├── mobile/
│   ├── lib/                    # 22 tệp Dart
│   ├── test/                   # 15 tệp test
│   └── android/                # Manifest, NSC, ProGuard
├── docs/                       # Tài liệu, báo cáo đánh giá
├── dist/                       # APK debug
└── README.md
```

---

## 11. Hạn chế và hướng phát triển

### 11.1. Hạn chế hiện tại

| Nhóm | Hạn chế |
|---|---|
| Dữ liệu | Điện năng là ước tính từ công suất định mức × thời lượng, không phải số đo công tơ |
| Nhập liệu | Người dùng phải ghi thời lượng mỗi ngày; bỏ ngày nào thì tổng ngày đó thiếu |
| Dự báo | Mô hình huấn luyện trên dữ liệu châu Âu, chưa có dữ liệu Việt Nam; chưa dùng thời tiết, ngày lễ |
| Dự báo | Mô hình chỉ có kỳ 7 ngày; kỳ 30 ngày luôn là trung bình tuần |
| Gate | Điều kiện bật mô hình dựa trên độ phủ dữ liệu, chưa kiểm tra độ chính xác theo từng hộ |
| OCR | Độ chính xác phụ thuộc ảnh và bố cục hóa đơn; chưa có tập kiểm thử nhãn công suất |
| Nhận diện | Chỉ 4 nhóm thiết bị; ảnh kiểm thử từ nguồn công khai, chưa phải ảnh chụp thực tế |
| Giá điện | Đơn giá tham khảo là một số phẳng, chưa áp dụng bậc thang vào chi phí hằng ngày |
| Hạ tầng | Một máy chủ, chưa có rate limiting, chưa có push notification, APK release chưa ký |
| Nền tảng | Chỉ Android; chưa có iOS, web |

### 11.2. Hướng phát triển

1. **Bổ sung đặc trưng thời tiết và lịch lễ Việt Nam** (Open-Meteo, ngày lễ, Tết) để cải thiện dự báo mùa nóng.
2. **Gate theo từng hộ**: walk-forward trên 4–8 tuần gần nhất, chỉ bật mô hình khi thắng baseline trên chính dữ liệu hộ đó.
3. **Mô hình dạng bảng** (LightGBM/XGBoost) khi có đủ 50–100 hộ và 3–6 tháng dữ liệu.
4. **Precompute dự báo ban đêm** vào bảng `forecast_runs` để giảm độ trễ.
5. **Hiển thị dải tin cậy P10–P90** và giải thích yếu tố đóng góp.
6. **Đồng bộ công tơ thông minh** hoặc nhập chỉ số công tơ để hiệu chỉnh mô hình.
7. **Push notification**, nhắc nhập nhật ký, báo cáo tuần qua email.
8. **Ký APK release**, cấu hình CI/CD, sao lưu CSDL định kỳ.
9. **Áp dụng biểu giá bậc thang** vào chi phí hằng ngày thay vì đơn giá phẳng.

---

## 12. Kết luận

EcoWatt AI là một hệ thống hoàn chỉnh gồm ứng dụng Android, API và cơ sở dữ liệu, giải quyết bài toán thực tế: giúp hộ gia đình hiểu và chủ động giảm tiêu thụ điện mà không cần phần cứng đo đạc.

Điểm mạnh của đề tài:

- **Thiết kế dữ liệu đúng**: tách ngày thiếu khỏi ngày 0 kWh, giữ công suất lịch sử, lưu trữ mềm.
- **AI có kiểm chứng**: nhận diện thiết bị đạt 91% độ chính xác cân bằng; dự báo có baseline, gate và báo cáo cả trường hợp không thắng.
- **Minh bạch**: mọi con số đều có công thức và nguồn dữ liệu; người dùng sửa được trước khi lưu.
- **Kỹ thuật phần mềm đầy đủ**: migration, kiểm thử tự động, phân quyền theo chủ sở hữu, xử lý lỗi thống nhất.

Hạn chế lớn nhất là dữ liệu: mô hình dự báo chưa được huấn luyện trên dữ liệu Việt Nam và chưa có biến thời tiết. Đây cũng là hướng phát triển rõ ràng và khả thi nhất sau khi bảo vệ.

---

## 13. Phụ lục

### 13.1. Bảng thuật ngữ

| Thuật ngữ | Giải thích |
|---|---|
| Baseline | Phương pháp đơn giản làm mốc so sánh (trung bình 7 ngày) |
| Gate | Điều kiện bắt buộc trước khi bật mô hình |
| Rolling origin | Backtest trượt ngày phát dự báo, chỉ dùng dữ liệu quá khứ |
| MAE | Sai số tuyệt đối trung bình |
| RMSE | Căn bậc hai sai số bình phương trung bình |
| wMAPE | Tổng sai số tuyệt đối chia tổng giá trị thực |
| ONNX | Định dạng mô hình học máy độc lập framework |
| JWT | Token JSON có chữ ký, dùng xác thực không trạng thái |
| NSC | Network Security Config của Android |

### 13.2. Lệnh thường dùng

```powershell
# Backend
cd D:\EcoWatt_AI\backend
.\.venv\Scripts\python.exe -m alembic upgrade head
.\.venv\Scripts\python.exe -m uvicorn main:create_app --factory --port 8012
.\.venv\Scripts\python.exe -m pytest -q

# Mobile
cd D:\EcoWatt_AI\mobile
flutter analyze
flutter test
flutter build apk --release

# Backtest dự báo
cd D:\EcoWatt_AI\backend
.\.venv\Scripts\python.exe training\backtest.py --email user1@gmail.com
```

### 13.3. Tài liệu tham khảo trong dự án

| Tài liệu | Nội dung |
|---|---|
| `README.md` | Hướng dẫn cài đặt và sử dụng |
| `docs/ENERGY_AND_AI.md` | Hợp đồng API, công thức, đánh giá mô hình |
| `docs/forecast-model-evaluation.json` | Kết quả huấn luyện và hệ số mô hình |
| `docs/appliance-model-evaluation.json` | Kết quả nhận diện thiết bị |
| `backend/training/backtest-report.json` | Báo cáo backtest so baseline |
| `docs/TASK_TRACKER.md` | Tiến độ theo từng màn hình |
| `docs/UI_REVIEW.md` | Bộ ảnh duyệt giao diện |
