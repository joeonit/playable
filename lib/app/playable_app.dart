import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../features/library/library_controller.dart';
import '../features/library/presentation/home_screen.dart';
import '../features/library/services/library_storage.dart';
import 'playable_theme.dart';

class PlayableApp extends StatelessWidget {
  const PlayableApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => LibraryController(storage: LibraryStorage())..initialize(),
      child: MaterialApp(
        title: 'Playable',
        debugShowCheckedModeBanner: false,
        theme: PlayableTheme.light(),
        darkTheme: PlayableTheme.dark(),
        themeMode: ThemeMode.dark,
        home: const HomeScreen(),
      ),
    );
  }
}
