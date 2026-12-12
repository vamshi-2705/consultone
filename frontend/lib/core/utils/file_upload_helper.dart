import 'package:file_picker/file_picker.dart';

String inferMimeType(String fileName) {
  final lower = fileName.toLowerCase().trim();
  if (lower.endsWith('.pdf')) return 'application/pdf';
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.gif')) return 'image/gif';
  if (lower.endsWith('.txt')) return 'text/plain';
  if (lower.endsWith('.csv')) return 'text/csv';
  if (lower.endsWith('.doc')) return 'application/msword';
  if (lower.endsWith('.docx')) {
    return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
  }
  return 'application/octet-stream';
}

class PickedUploadFile {
  final List<int> bytes;
  final String fileName;
  final String mimeType;

  const PickedUploadFile({
    required this.bytes,
    required this.fileName,
    required this.mimeType,
  });
}

Future<PickedUploadFile?> pickUploadFile({
  required List<String> allowedExtensions,
}) async {
  final file = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: allowedExtensions,
  );
  if (file == null) return null;

  final bytes = await file.readAsBytes();
  if (bytes.isEmpty) {
    throw Exception('Selected file "${file.name}" is empty or unreadable.');
  }

  return PickedUploadFile(
    bytes: bytes,
    fileName: file.name,
    mimeType: inferMimeType(file.name),
  );
}
