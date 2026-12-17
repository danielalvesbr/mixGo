import 'dart:typed_data';

Future<String?> saveImportedAudioFile({
  required String baseDirectory,
  required String contentHash,
  required String extension,
  required Uint8List bytes,
}) async => null;

Future<bool> importedAudioFileExists(String audioPath) async => false;

Future<Uint8List> readImportedAudioFile(String audioPath) {
  throw UnsupportedError(
    'Leitura direta de caminho local indisponível na Web.',
  );
}

Future<void> deleteImportedAudioFile({
  required String baseDirectory,
  required String audioPath,
}) {
  throw UnsupportedError('Exclusão de caminho local indisponível na Web.');
}
