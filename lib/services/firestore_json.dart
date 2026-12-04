import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/course.dart';

/// Converts between Firestore documents and the JSON the app's models read.
class FirestoreJson {
  FirestoreJson._();

  /// Firestore data as the plain JSON the models read: timestamps become ISO
  /// text, and the document ID is added as `id` when the data has none.
  static Map<String, dynamic> plain(Map<String, dynamic> data, [String? id]) {
    Object? convert(Object? v) => switch (v) {
          final Timestamp t => t.toDate().toIso8601String(),
          final Map m => {for (final e in m.entries) e.key as String: convert(e.value)},
          final List l => [for (final x in l) convert(x)],
          _ => v,
        };
    final out = {for (final e in data.entries) e.key: convert(e.value)};
    if (id != null) out.putIfAbsent('id', () => id);
    return out;
  }

  static Map<String, dynamic> doc(DocumentSnapshot<Map<String, dynamic>> d) =>
      plain(d.data() ?? const {}, d.id);

  /// A section document: `parts` is a map keyed by part number, `partOrder`
  /// keeps the order (for example PHY 102.1 before PHY 102.11).
  static CourseSection section(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data()!;
    final parts = Map<String, dynamic>.from(d['parts'] as Map);
    final order = [for (final n in d['partOrder'] as List) (n as num).toInt()];
    return CourseSection(
      id: doc.id,
      courseCode: d['courseCode'] as String,
      title: d['title'] as String,
      credits: (d['credits'] as num).toDouble(),
      semesterNo: (d['semesterNo'] as num).toInt(),
      groupNo: (d['groupNo'] as num).toInt(),
      parts: [
        for (final n in order)
          SectionPart(
            sectionNo: n,
            capacity: ((parts['$n'] as Map)['capacity'] as num).toInt(),
            enrolled: ((parts['$n'] as Map)['enrolled'] as num).toInt(),
          ),
      ],
    );
  }
}
