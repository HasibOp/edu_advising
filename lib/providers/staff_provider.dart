import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import '../models/course.dart';
import '../models/extra_request.dart';
import '../services/api_service.dart';
import '../services/catalog.dart';
import 'live_subscriptions.dart';

class StaffProvider extends ChangeNotifier {
  StaffProvider(this._api);

  final ApiService _api;
  final LiveSubscriptions _live = LiveSubscriptions();
  int _generation = 0;

  AppUser? _user;
  List<CourseSection> _sections = [];
  List<ExtraRequest> _requests = [];
  bool _isLoading = false;
  String? _error;

  AppUser? get user => _user;
  List<CourseSection> get allSections => _sections;
  List<ExtraRequest> get requests => _requests;
  bool get isLoading => _isLoading;
  String? get error => _error;

  int get pendingCount => _requests.where((r) => r.isPending).length;

  static bool owns(AppUser user, CourseSection s) {
    if (user.isDean) return true;
    final short = user.shortName;
    if (short == null) return false;
    return s.parts.any((p) => Catalog.instance.teaches(short, s.courseCode, p.sectionNo));
  }

  List<CourseSection> get mySections {
    final short = _user?.shortName;
    if (short == null) return const [];
    return _sections
        .where((s) => s.parts.any((p) => Catalog.instance.teaches(short, s.courseCode, p.sectionNo)))
        .toList();
  }

  /// Starts listening to all sections and to this user's requests (B8);
  /// completes when both first values are in.
  Future<void> load(AppUser user) async {
    final generation = ++_generation;
    _live.cancel();
    _user = user;
    _isLoading = _sections.isEmpty;
    _error = null;
    notifyListeners();
    try {
      await Future.wait([
        _live.listen(_api.watchSections(), (list) {
          _sections = list;
          notifyListeners();
        }),
        _live.listen(_api.watchRequestsFor(user), (list) {
          _requests = list;
          notifyListeners();
        }),
      ]);
    } on ApiException catch (e) {
      if (generation == _generation) _error = e.message;
    } finally {
      if (generation == _generation) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  /// While the streams are live the data is already current; after an error
  /// this starts them again.
  Future<void> refresh() async {
    final user = _user;
    if (user == null) return;
    if (_live.isActive && _error == null && !_isLoading) return;
    await load(user);
  }

  /// The decision shows at once; the streams then bring the seat changes.
  Future<ExtraRequest> decide(String requestId, bool approve, String comment) async {
    final result = await _api.decideExtraRequest(_user!, requestId, approve, comment);
    _requests = [for (final r in _requests) r.id == result.id ? result : r];
    notifyListeners();
    return result;
  }

  Future<CourseSection> changeSeats(String sectionId, int capacity, {int? partNo}) async {
    final result = await _api.changeSeats(_user!, sectionId, capacity, partNo: partNo);
    _sections = [for (final s in _sections) s.id == result.id ? result : s];
    notifyListeners();
    return result;
  }

  void clear() {
    _generation++;
    _live.cancel();
    _isLoading = false;
    _user = null;
    _sections = [];
    _requests = [];
    _error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _live.cancel();
    super.dispose();
  }
}
