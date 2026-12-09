import 'dart:convert';

import '../../models/routine_slot_model.dart';
import '../../models/syllabus_node.dart';

enum TemplateKind { syllabus, routine }

/// Zero-PII shareable template for Syllabi and Class Routines.
class SharedTemplate {
  final String code;
  final TemplateKind kind;
  final String title;
  final String courseCode;
  final int rev;
  final List<Map<String, dynamic>> payload;
  final String? ownerUid;

  const SharedTemplate({
    required this.code,
    required this.kind,
    required this.title,
    this.courseCode = '',
    this.rev = 1,
    required this.payload,
    this.ownerUid,
  });

  /// Converts a syllabus [SyllabusNode] list into a clean, PII-free template payload.
  static List<Map<String, dynamic>> sanitizeSyllabusNodes(List<SyllabusNode> nodes) {
    Map<String, dynamic> stripNode(SyllabusNode n) => {
          'id': n.id,
          'title': n.title,
          'isLeaf': n.isLeaf,
          'children': n.children.map(stripNode).toList(),
        };
    return nodes.map(stripNode).toList();
  }

  /// Reconstructs [SyllabusNode]s from a template payload (all unchecked by default).
  List<SyllabusNode> toSyllabusNodes() {
    SyllabusNode rebuild(Map<String, dynamic> m) {
      final rawChildren = (m['children'] as List?) ?? const [];
      return SyllabusNode(
        id: m['id']?.toString(),
        title: (m['title'] ?? 'Topic').toString(),
        isLeaf: m['isLeaf'] as bool? ?? rawChildren.isEmpty,
        isCompleted: false,
        children: rawChildren
            .whereType<Map>()
            .map((c) => rebuild(Map<String, dynamic>.from(c)))
            .toList(),
      );
    }

    return payload.map(rebuild).toList();
  }

  /// Converts [RoutineSlot] list into a clean, PII-free routine template payload.
  static List<Map<String, dynamic>> sanitizeRoutineSlots(List<RoutineSlot> slots) {
    return slots
        .map((s) => {
              'id': s.id,
              'dayOfWeek': s.dayOfWeek,
              'startTime': s.startTime,
              'endTime': s.endTime,
              'courseCode': s.courseCode,
              'courseTitle': s.courseTitle,
              'room': s.room,
              'slotType': s.slotType.name,
            })
        .toList();
  }

  /// Reconstructs [RoutineSlot]s from a template payload.
  List<RoutineSlot> toRoutineSlots() {
    return payload
        .map((m) => RoutineSlot.fromMap({
              ...m,
              'courseId': '',
            }))
        .toList();
  }

  Map<String, dynamic> toJsonMap({bool includeOwner = false}) {
    return {
      'schemaV': 1,
      'code': code,
      'kind': kind.name,
      'title': title,
      'courseCode': courseCode,
      'rev': rev,
      'payload': payload,
      if (includeOwner && ownerUid != null) 'ownerUid': ownerUid,
    };
  }

  String toJsonString() => const JsonEncoder.withIndent('  ').convert(toJsonMap());

  factory SharedTemplate.fromJsonMap(Map<String, dynamic> map, {String? docId}) {
    final rawKind = (map['kind'] ?? 'syllabus').toString().toLowerCase();
    final kind = rawKind == 'routine' ? TemplateKind.routine : TemplateKind.syllabus;
    final rawPayload = (map['payload'] as List?) ?? const [];
    return SharedTemplate(
      code: docId ?? (map['code'] ?? '').toString(),
      kind: kind,
      title: (map['title'] ?? 'Template').toString(),
      courseCode: (map['courseCode'] ?? '').toString(),
      rev: (map['rev'] as num?)?.toInt() ?? 1,
      payload: rawPayload
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(),
      ownerUid: map['ownerUid']?.toString(),
    );
  }

  static SharedTemplate decodeJsonString(String jsonStr) {
    if (jsonStr.length > 250000) {
      throw const FormatException('Template JSON file exceeds 250 KB limit.');
    }
    final decoded = jsonDecode(jsonStr);
    if (decoded is! Map) {
      throw const FormatException('Invalid template JSON format.');
    }
    return SharedTemplate.fromJsonMap(Map<String, dynamic>.from(decoded));
  }
}
