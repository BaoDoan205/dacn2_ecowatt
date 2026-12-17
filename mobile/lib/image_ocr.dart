import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

Future<String> readImageText(String path) async {
  final recognizer = TextRecognizer();
  try {
    final result = await recognizer.processImage(InputImage.fromFilePath(path));
    return result.text;
  } finally {
    await recognizer.close();
  }
}
