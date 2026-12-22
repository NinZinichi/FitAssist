import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef AdminName = ({String first, String last});

/// The signed-in admin's own name. Email and password go through the shared
/// AuthRepository. Tests use a pretend version.
abstract class AdminProfileRepository {
  /// Both empty for an admin without a name.
  Future<AdminName> name();
  Future<void> saveName(AdminName name);
}

final adminProfileRepositoryProvider = Provider<AdminProfileRepository>(
  (ref) => throw UnimplementedError('Set adminProfileRepositoryProvider'),
);
