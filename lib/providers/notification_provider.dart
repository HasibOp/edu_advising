import 'package:flutter/widgets.dart';

import '../models/app_user.dart';
import '../models/portal.dart';
import '../services/api_service.dart';
import 'live_subscriptions.dart';

/// Notices and the user's notifications, both live (B8): the bell badge and
/// the "NEW" notice badge change without a refresh.
class NotificationProvider extends ChangeNotifier {
  NotificationProvider(this._api);

  final ApiService _api;
  final LiveSubscriptions _live = LiveSubscriptions();
  int _generation = 0;

  AppUser? _user;
  List<AppNotification> _notifications = [];
  List<Notice> _notices = [];
  Set<String> _readNotices = {};

  List<AppNotification> get notifications => _notifications;
  List<Notice> get notices => _notices;
  bool isNoticeRead(String id) => _readNotices.contains(id);

  int get unreadNotices => _notices.where((n) => !_readNotices.contains(n.id)).length;
  int get unreadNotifications => _notifications.where((n) => !n.read).length;
  int get unreadCount => unreadNotices + unreadNotifications;

  Future<void> load(AppUser user) async {
    final generation = ++_generation;
    _live.cancel();
    _user = user;
    try {
      await Future.wait([
        _live.listen(_api.watchNotifications(user.id), (list) {
          _notifications = list;
          notifyListeners();
        }),
        _live.listen(_api.watchNotices(), (list) {
          _notices = list;
          notifyListeners();
        }),
        _loadReadMarks(user),
      ]);
    } on ApiException {
      // The badges stay empty; the next refresh tries again.
      if (generation == _generation) _live.cancel();
    }
  }

  Future<void> _loadReadMarks(AppUser user) async {
    final read = await _api.fetchReadNoticeIds(user.id);
    if (_user?.id != user.id) return;
    // Keep marks made on this phone while the read was on its way.
    _readNotices = {...read, ..._readNotices};
    notifyListeners();
  }

  /// While the streams are live only the read marks are read again.
  Future<void> refresh() async {
    final user = _user;
    if (user == null) return;
    if (!_live.isActive) return load(user);
    try {
      await _loadReadMarks(user);
    } on ApiException {
      return;
    }
  }

  Future<void> markNoticeRead(String noticeId) async {
    final user = _user;
    if (user == null || _readNotices.contains(noticeId)) return;
    _readNotices = {..._readNotices, noticeId};
    notifyListeners();
    await _api.markNoticeRead(user.id, noticeId);
  }

  Future<void> markNotificationsRead() async {
    final user = _user;
    if (user == null || unreadNotifications == 0) return;
    _notifications = [for (final n in _notifications) n.markRead()];
    notifyListeners();
    await _api.markNotificationsRead(user.id);
  }

  void clear() {
    _generation++;
    _live.cancel();
    _user = null;
    _notifications = [];
    _notices = [];
    _readNotices = {};
    notifyListeners();
  }

  @override
  void dispose() {
    _live.cancel();
    super.dispose();
  }
}
