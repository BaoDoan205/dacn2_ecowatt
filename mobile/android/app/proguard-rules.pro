# google_mlkit_text_recognition tham chiếu tới các bộ nhận diện chữ
# Trung/Devanagari/Nhật/Hàn nằm trong artifact riêng. App chỉ dùng bộ Latinh
# nên các lớp này không bao giờ được nạp; bỏ qua cảnh báo thiếu lớp của R8.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
