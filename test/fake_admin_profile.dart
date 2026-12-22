import 'package:fitassist/admin/profile/admin_profile_repository.dart';
import 'package:fitassist/features/auth/domain/auth_repository.dart';

/// Pretend own profile of the signed-in admin: no server.
class FakeAdminProfile implements AdminProfileRepository {
  AdminName saved = (first: '', last: '');

  /// Set to make every call fail.
  AuthFailure? failure;
  int saves = 0;

  @override
  Future<AdminName> name() async {
    if (failure != null) throw failure!;
    return saved;
  }

  @override
  Future<void> saveName(AdminName name) async {
    if (failure != null) throw failure!;
    saves++;
    saved = name;
  }
}
