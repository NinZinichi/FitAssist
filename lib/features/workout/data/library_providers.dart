import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/exercise_library.dart';
import 'workout_providers.dart';

/// Every exercise; loaded when the library opens, forgotten when it closes.
/// No tries by itself: the page has a Try Again button.
final exerciseLibraryProvider = FutureProvider.autoDispose<ExerciseLibrary>(
  (ref) async => ExerciseLibrary(
    await ref.watch(workoutControllerProvider).repo.libraryExercises(),
  ),
  retry: (_, _) => null,
);

/// The rows' small pictures, each loaded once while the library is open.
class LibraryPictures {
  LibraryPictures(this._load);
  final Future<Uint8List> Function(String path) _load;
  final _known = <String, Uint8List>{};

  Uint8List? known(String path) => _known[path];

  Future<Uint8List> get(String path) async =>
      _known[path] ??= await _load(path);
}

final libraryPicturesProvider = Provider.autoDispose<LibraryPictures>(
  (ref) => LibraryPictures(ref.watch(workoutControllerProvider).repo.picture),
);
