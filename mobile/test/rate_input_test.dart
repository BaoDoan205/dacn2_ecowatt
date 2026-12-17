import 'package:ecowatt_ai/rate_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('normalizeVndInput', () {
    test('hiểu dấu chấm là phân cách nghìn', () {
      expect(normalizeVndInput('3.000'), '3000');
      expect(normalizeVndInput('2.500'), '2500');
      expect(normalizeVndInput('1.250.000'), '1250000');
    });

    test('hiểu dấu phẩy là phân cách thập phân', () {
      expect(normalizeVndInput('3,5'), '3.5');
      expect(normalizeVndInput('0,05'), '0.05');
      expect(normalizeVndInput('3,50'), '3.50');
    });

    test('hỗ trợ cả hai kiểu phân cách', () {
      expect(normalizeVndInput('3.000,5'), '3000.5');
      expect(normalizeVndInput('3,000.5'), '3000.5');
      expect(normalizeVndInput('1.234.567,89'), '1234567.89');
      expect(normalizeVndInput('1,234,567'), '1234567');
    });

    test('giữ nguyên số nguyên và bỏ khoảng trắng', () {
      expect(normalizeVndInput('2500'), '2500');
      expect(normalizeVndInput(' 3 000 '), '3000');
      expect(normalizeVndInput('1 250 000'), '1250000');
    });

    test('từ chối chuỗi không hợp lệ', () {
      expect(normalizeVndInput(''), isNull);
      expect(normalizeVndInput('   '), isNull);
      expect(normalizeVndInput('abc'), isNull);
      expect(normalizeVndInput('1.2.3'), isNull);
      expect(normalizeVndInput('3.'), isNull);
      expect(normalizeVndInput('3,000.00.5'), isNull);
      expect(normalizeVndInput('3.000 đ'), isNull);
    });
  });
}
