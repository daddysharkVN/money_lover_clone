import 'dart:io';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

class ReceiptOcrService {
  final ImagePicker _picker = ImagePicker();

  Future<({String? imagePath, double? detectedAmount})> scanReceipt() async {
    // Linux desktop's image_picker_linux has no cameraDelegate by default;
    // fall back to gallery file picker on desktop while keeping camera on iOS/Android.
    final source = (Platform.isIOS || Platform.isAndroid)
        ? ImageSource.camera
        : ImageSource.gallery;

    final XFile? photo = await _picker.pickImage(source: source);
    if (photo == null) return (imagePath: null, detectedAmount: null);

    if (!Platform.isIOS && !Platform.isAndroid) {
      return (imagePath: photo.path, detectedAmount: null);
    }

    final inputImage = InputImage.fromFilePath(photo.path);
    final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
    final RecognizedText recognizedText = await textRecognizer.processImage(inputImage);
    await textRecognizer.close();

    // Match numbers like 150,000 or 45.50
    final regex = RegExp(r'\b\d{1,3}(?:[.,]\d{3})*(?:[.,]\d{1,2})?\b');
    double? maxAmount;

    for (final block in recognizedText.blocks) {
      for (final match in regex.allMatches(block.text)) {
        final raw = match.group(0)!.replaceAll(',', '');
        final val = double.tryParse(raw);
        if (val != null && (maxAmount == null || val > maxAmount)) {
          maxAmount = val;
        }
      }
    }

    return (imagePath: photo.path, detectedAmount: maxAmount);
  }
}
