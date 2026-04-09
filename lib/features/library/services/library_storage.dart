import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../models/library_models.dart';

class LibraryStorage {
  static const _stateFileName = 'library_state.json';
  static const _demoAssetPath = 'assets/demo/demo_playlist.m3u';

  Future<AppLibraryState> readState() async {
    final file = await _stateFile();
    if (!await file.exists()) {
      return AppLibraryState.initial();
    }
    final raw = await file.readAsString();
    return AppLibraryState.decode(raw);
  }

  Future<void> writeState(AppLibraryState state) async {
    final file = await _stateFile();
    await file.create(recursive: true);
    await file.writeAsString(state.encode());
  }

  Future<String> readSourceContent(PlaylistSource source) async {
    final file = await _sourceFile(source.id);
    return file.readAsString();
  }

  Future<void> writeSourceContent(String sourceId, String content) async {
    final file = await _sourceFile(sourceId);
    await file.create(recursive: true);
    await file.writeAsString(content);
  }

  Future<void> deleteSourceContent(String sourceId) async {
    final file = await _sourceFile(sourceId);
    if (await file.exists()) {
      await file.delete();
    }
  }

  Future<String> loadDemoPlaylist() {
    return rootBundle.loadString(_demoAssetPath);
  }

  Future<String> readLocalPlaylistFile(
    String? originalPath,
    String fallbackName,
  ) async {
    if (originalPath == null || originalPath.isEmpty) {
      throw StateError(
        'The original file path for $fallbackName is no longer available.',
      );
    }
    return File(originalPath).readAsString();
  }

  Future<String> documentsPath() async {
    final directory = await _baseDirectory();
    return directory.path;
  }

  Future<Directory> _baseDirectory() async {
    final directory = await getApplicationDocumentsDirectory();
    return Directory(path.join(directory.path, 'playable'));
  }

  Future<File> _stateFile() async {
    final directory = await _baseDirectory();
    return File(path.join(directory.path, _stateFileName));
  }

  Future<File> _sourceFile(String sourceId) async {
    final directory = await _baseDirectory();
    return File(path.join(directory.path, 'sources', '$sourceId.m3u'));
  }
}
