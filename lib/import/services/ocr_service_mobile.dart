import 'dart:io';
import 'dart:typed_data';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

Future<String> recognizeTextFromImageBytes(Uint8List imageBytes) async {
  final tempDir = Directory.systemTemp;
  final tempFile = File(
    '${tempDir.path}/chondrobindu_ocr_${DateTime.now().microsecondsSinceEpoch}.jpg',
  );
  await tempFile.writeAsBytes(imageBytes, flush: true);

  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final inputImage = InputImage.fromFilePath(tempFile.path);
    final recognized = await recognizer.processImage(inputImage);
    return recognized.text.trim();
  } finally {
    await recognizer.close();
    try {
      if (await tempFile.exists()) {
        await tempFile.delete();
      }
    } catch (_) {}
  }
}
