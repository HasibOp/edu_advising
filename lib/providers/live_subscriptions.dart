import 'dart:async';

/// The live-update subscriptions of one provider (B8). They are cancelled
/// together on logout, before a reload, and when the provider is disposed.
class LiveSubscriptions {
  final Map<Object, StreamSubscription<Object?>> _subs = {};
  final Set<Completer<void>> _waiting = {};
  var _next = 0;

  /// True while at least one stream is being listened to.
  bool get isActive => _subs.isNotEmpty;

  /// Listens to [stream] and passes every value to [onData]. The returned
  /// future completes after the first value, or fails with the error that
  /// came instead; later errors go to [onError] (the last data stays).
  /// Listening again with the same [key] replaces that subscription.
  Future<void> listen<T>(
    Stream<T> stream,
    void Function(T value) onData, {
    Object? key,
    void Function(Object error)? onError,
  }) {
    final id = key ?? _next++;
    _subs.remove(id)?.cancel();
    final first = Completer<void>();
    _waiting.add(first);
    _subs[id] = stream.listen(
      (value) {
        onData(value);
        if (_waiting.remove(first)) first.complete();
      },
      onError: (Object error) {
        if (_waiting.remove(first)) {
          first.completeError(error);
        } else {
          onError?.call(error);
        }
      },
    );
    return first.future;
  }

  /// Stops every stream. A load still waiting for a first value stops waiting.
  void cancel() {
    for (final s in _subs.values) {
      s.cancel();
    }
    _subs.clear();
    for (final c in _waiting) {
      c.complete();
    }
    _waiting.clear();
  }
}
