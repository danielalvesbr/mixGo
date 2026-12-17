import 'package:flutter/material.dart';

import '../repositories/song_repository.dart';
import 'assistant_screen.dart';
import 'controller_full_screen.dart';
import 'library_screen.dart';

class LibraryFullScreen extends StatelessWidget {
  const LibraryFullScreen({super.key, this.deckAlvo, this.repository});

  static const routeName = '/library-full';

  final String? deckAlvo;
  final SongRepository? repository;

  @override
  Widget build(BuildContext context) => LibraryScreen(
    deckAlvo: deckAlvo,
    repository: repository,
    isFull: true,
    onController: () =>
        Navigator.pushReplacementNamed(context, ControllerFullScreen.routeName),
    onAssistant: () =>
        Navigator.pushReplacementNamed(context, AssistantScreen.routeName),
  );
}
