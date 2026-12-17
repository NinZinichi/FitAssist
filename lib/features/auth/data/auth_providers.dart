import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/auth_repository.dart';
import '../domain/pin_lock.dart';

/// The sign-in helper for all screens. main.dart gives the real one;
/// tests give a pretend one.
final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => throw UnimplementedError('Set authRepositoryProvider in main.dart'),
);

/// The PIN for this phone. main.dart gives the real one; tests a pretend one.
final pinLockProvider = Provider<PinLock>(
  (ref) => throw UnimplementedError('Set pinLockProvider in main.dart'),
);
