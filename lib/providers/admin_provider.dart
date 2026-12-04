import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import '../models/portal.dart';
import '../models/special_request.dart';
import '../models/student.dart';
import '../services/api_service.dart';
import '../services/catalog.dart';
import 'live_subscriptions.dart';

class AdminProvider extends ChangeNotifier {
  AdminProvider(this._api);

  final ApiService _api;
  final LiveSubscriptions _live = LiveSubscriptions();
  int _generation = 0;

  AppUser? _user;
  List<Student> _students = [];
  AdvisingWindows? _windows;
  List<Faculty> _faculty = [];
  List<SpecialRequest> _specials = [];
  bool _isLoading = false;
  String? _error;

  List<Student> get students => _students;
  AdvisingWindows? get windows => _windows;
  List<Faculty> get faculty => _faculty;
  List<SpecialRequest> get specialRequests => _specials;
  int get pendingSpecials => _specials.where((r) => r.isPending).length;
  bool get isLoading => _isLoading;
  String? get error => _error;

  int count(ClearanceStatus status) => _students.where((s) => s.clearanceStatus == status).length;

  /// Students and faculty are read; the windows and the special
  /// consideration applications are live (B8), so a new application shows
  /// up without a refresh.
  Future<void> load(AppUser user) async {
    final generation = ++_generation;
    _live.cancel();
    _user = user;
    _isLoading = _students.isEmpty;
    _error = null;
    notifyListeners();
    try {
      await Future.wait([
        _loadLists(),
        _live.listen(_api.watchWindows(), (w) {
          _windows = w;
          notifyListeners();
        }),
        _live.listen(_api.watchSpecialRequests(), (list) {
          _specials = list;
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

  Future<void> _loadLists() async {
    final results = await Future.wait([_api.fetchStudents(), _api.fetchFaculty()]);
    _students = results[0] as List<Student>;
    _faculty = results[1] as List<Faculty>;
  }

  /// While the streams are live only the student and faculty lists are read again.
  Future<void> refresh() async {
    final user = _user;
    if (user == null) return;
    if (!_live.isActive || _error != null || _isLoading) return load(user);
    try {
      await _loadLists();
      notifyListeners();
    } on ApiException catch (e) {
      _error = e.message;
      notifyListeners();
    }
  }

  Future<Student> setClearance(String studentId, ClearanceAction action) async {
    final updated = await _api.setClearance(_user!, studentId, action);
    _students = [for (final s in _students) s.id == studentId ? updated : s];
    notifyListeners();
    return updated;
  }

  Future<void> updateWindows(AdvisingWindows windows) async {
    _windows = await _api.updateWindows(_user!, windows);
    notifyListeners();
  }

  /// Approve or reject a special consideration application, then reload
  /// (the student's clearance may have changed).
  Future<void> decideSpecial(String requestId, bool approve, String comment) async {
    await _api.decideSpecialRequest(_user!, requestId, approve, comment);
    await refresh();
  }

  void clear() {
    _generation++;
    _live.cancel();
    _isLoading = false;
    _error = null;
    _user = null;
    _students = [];
    _windows = null;
    _faculty = [];
    _specials = [];
    notifyListeners();
  }

  @override
  void dispose() {
    _live.cancel();
    super.dispose();
  }
}
