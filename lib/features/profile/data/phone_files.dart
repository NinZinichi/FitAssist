import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// Deletes the app's temporary files on this phone: copies of picked photos
/// and shared PDF reports. Used when the account is deleted. The app makes
/// new ones when it needs them.
Future<void> clearTemporaryFiles() async {
  final folder = await getTemporaryDirectory();
  await for (final item in folder.list()) {
    try {
      await item.delete(recursive: true);
    } on FileSystemException {
      // In use or already gone: go on with the rest.
    }
  }
}

/// Lets tests use a pretend cleaner.
final clearTemporaryFilesProvider = Provider<Future<void> Function()>(
  (ref) => clearTemporaryFiles,
);
