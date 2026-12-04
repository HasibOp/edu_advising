/// A student's application for special consideration (Plan §10.10
/// `clearanceRequests`): a Not cleared student explains their case, the
/// Administrator approves (the student becomes "Special consideration") or rejects.
enum SpecialStatus {
  pending('Pending'),
  approved('Approved'),
  rejected('Rejected'),
  withdrawn('Withdrawn');

  const SpecialStatus(this.label);
  final String label;
}

class SpecialRequest {
  const SpecialRequest({
    required this.id,
    required this.studentId,
    required this.studentName,
    required this.comment,
    required this.status,
    required this.createdAt,
    this.decidedBy,
    this.adminComment,
    this.decidedAt,
  });

  final String id;
  final String studentId;
  final String studentName;
  final String comment;
  final SpecialStatus status;
  final DateTime createdAt;
  final String? decidedBy;
  final String? adminComment;
  final DateTime? decidedAt;

  bool get isPending => status == SpecialStatus.pending;

  SpecialRequest copyWith({
    SpecialStatus? status,
    String? decidedBy,
    String? adminComment,
    DateTime? decidedAt,
  }) =>
      SpecialRequest(
        id: id,
        studentId: studentId,
        studentName: studentName,
        comment: comment,
        status: status ?? this.status,
        createdAt: createdAt,
        decidedBy: decidedBy ?? this.decidedBy,
        adminComment: adminComment ?? this.adminComment,
        decidedAt: decidedAt ?? this.decidedAt,
      );

  factory SpecialRequest.fromJson(Map<String, dynamic> json) => SpecialRequest(
        id: json['id'] as String,
        studentId: json['studentId'] as String,
        studentName: json['studentName'] as String,
        comment: json['comment'] as String,
        status: SpecialStatus.values.byName(json['status'] as String),
        createdAt: DateTime.parse(json['createdAt'] as String),
        decidedBy: json['decidedBy'] as String?,
        adminComment: json['adminComment'] as String?,
        decidedAt: json['decidedAt'] == null ? null : DateTime.parse(json['decidedAt'] as String),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'studentId': studentId,
        'studentName': studentName,
        'comment': comment,
        'status': status.name,
        'createdAt': createdAt.toIso8601String(),
        'decidedBy': decidedBy,
        'adminComment': adminComment,
        'decidedAt': decidedAt?.toIso8601String(),
      };

  /// Pending first, then newest first.
  static int compare(SpecialRequest a, SpecialRequest b) {
    if (a.isPending != b.isPending) return a.isPending ? -1 : 1;
    return b.createdAt.compareTo(a.createdAt);
  }
}
