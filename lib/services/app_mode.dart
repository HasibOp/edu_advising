import 'package:flutter/foundation.dart';

import 'api_service.dart';
import 'catalog.dart';

/// Chooses the backend the app talks to: the online one (Firebase) by default,
/// or the offline demo (dummy data in memory) as a backup when there is no
/// internet. The switch is hidden: long-press the EDU logo on the login screen.
class AppMode extends ChangeNotifier {
  AppMode({required ApiService online, ApiService Function()? offline})
      : _online = online,
        _offlineFactory = offline;

  final ApiService _online;
  final ApiService Function()? _offlineFactory;
  ApiService? _offline;
  bool _isOffline = false;

  bool get isOffline => _isOffline;

  /// False in tests that pass a single service: then there is nothing to switch to.
  bool get canSwitch => _offlineFactory != null;

  ApiService get api => _isOffline ? (_offline ??= _offlineFactory!()) : _online;

  void toggle() {
    if (!canSwitch) return;
    _isOffline = !_isOffline;
    // The offline demo always uses the reference data bundled in the app.
    if (_isOffline) Catalog.instance.useBundled();
    notifyListeners();
  }
}
