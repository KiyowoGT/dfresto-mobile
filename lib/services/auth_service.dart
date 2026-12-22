import 'package:flutter/foundation.dart';
import '../models/models.dart';
import 'local_db_service.dart';

class AuthService extends ChangeNotifier {
  static final AuthService instance = AuthService._();
  AuthService._();

  AppUser? _currentUser;
  AppUser? get currentUser => _currentUser;

  bool get isLoggedIn => _currentUser != null;
  bool get isOwner => _currentUser?.role.toLowerCase() == 'owner';

  /// True if logged in as default owner with default credentials that must be changed
  bool get mustChangeDefaultCredentials {
    if (_currentUser == null) return false;
    return _currentUser!.mustChangeCredentials;
  }

  void login(AppUser user) {
    _currentUser = user;
    notifyListeners();
  }

  void logout() {
    _currentUser = null;
    notifyListeners();
  }

  void refreshCurrentUser() {
    if (_currentUser == null) return;
    final refreshed = LocalDbService.instance.users
        .where((u) => u.id == _currentUser!.id)
        .firstOrNull;
    if (refreshed != null) {
      _currentUser = refreshed;
      notifyListeners();
    }
  }

  Future<void> changeDefaultOwnerCredentials({
    required String newUsername,
    required String newPassword,
  }) async {
    if (_currentUser == null) return;
    await LocalDbService.instance.updateOwnCredentialsAndUnlock(
      id: _currentUser!.id,
      newUsername: newUsername,
      newPassword: newPassword,
    );
    refreshCurrentUser();
  }
}
