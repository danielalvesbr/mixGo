import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as path;

const audioStorageFolderName = 'mixgo_audio';

Future<String?> saveImportedAudioFile({
  required String baseDirectory,
  required String contentHash,
  required String extension,
  required Uint8List bytes,
}) async {
  final storageDir = Directory(
    path.join(baseDirectory, audioStorageFolderName),
  );
  if (!await storageDir.exists()) {
    await storageDir.create(recursive: true);
  }
  final normalizedExt = extension.startsWith('.')
      ? extension.toLowerCase()
      : '.$extension'.toLowerCase();
  final targetPath = path.join(storageDir.path, '$contentHash$normalizedExt');
  final targetFile = File(targetPath);
  if (!await targetFile.exists()) {
    final tempFile = File('$targetPath.tmp');
    await tempFile.writeAsBytes(bytes, flush: true);
    await tempFile.rename(targetPath);
  }
  return targetPath;
}

Future<bool> importedAudioFileExists(String audioPath) =>
    File(audioPath).exists();

Future<Uint8List> readImportedAudioFile(String audioPath) =>
    File(audioPath).readAsBytes();

Future<void> deleteImportedAudioFile({
  required String baseDirectory,
  required String audioPath,
}) async {
  final storageDirectory = path.normalize(
    path.join(baseDirectory, audioStorageFolderName),
  );
  final normalizedAudioPath = path.normalize(audioPath);
  if (!path.isAbsolute(normalizedAudioPath) ||
      !path.isWithin(storageDirectory, normalizedAudioPath)) {
    throw const FormatException(
      'O caminho do áudio não pertence ao armazenamento da biblioteca.',
    );
  }

  final audioFile = File(normalizedAudioPath);
  if (await audioFile.exists()) await audioFile.delete();
}
