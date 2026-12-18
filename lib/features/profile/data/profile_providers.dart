import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/profile_controller.dart';

/// What Home and Profile & Settings show. main.dart gives the real one;
/// tests give one with a pretend server.
final profileControllerProvider = Provider<ProfileController>(
  (ref) =>
      throw UnimplementedError('Set profileControllerProvider in main.dart'),
);
