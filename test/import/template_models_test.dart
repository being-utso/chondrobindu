import 'package:chondrobindu/import/models/template_models.dart';
import 'package:chondrobindu/models/routine_slot_model.dart';
import 'package:chondrobindu/models/syllabus_node.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SharedTemplate sanitization and JSON codec', () {
    test('sanitizeSyllabusNodes strips completion state and personal metadata', () {
      final nodes = [
        SyllabusNode(
          id: 'EEE101.ch1',
          title: 'DC Circuits',
          isCompleted: true,
          children: [
            SyllabusNode(
              id: 'EEE101.ch1.t1',
              title: 'Ohm Law and KVL',
              isCompleted: true,
            ),
          ],
        ),
      ];

      final sanitized = SharedTemplate.sanitizeSyllabusNodes(nodes);
      expect(sanitized.length, 1);
      expect(sanitized.first['title'], 'DC Circuits');
      expect(sanitized.first.containsKey('isCompleted'), isFalse);

      final template = SharedTemplate(
        code: 'ABCD-234',
        kind: TemplateKind.syllabus,
        title: 'EEE 101 Syllabus',
        courseCode: 'EEE 101',
        rev: 1,
        payload: sanitized,
      );

      final jsonStr = template.toJsonString();
      final decoded = SharedTemplate.decodeJsonString(jsonStr);
      expect(decoded.code, 'ABCD-234');
      expect(decoded.kind, TemplateKind.syllabus);
      expect(decoded.courseCode, 'EEE 101');
      final restored = decoded.toSyllabusNodes();
      expect(restored.length, 1);
      expect(restored.first.title, 'DC Circuits');
      expect(restored.first.children.first.title, 'Ohm Law and KVL');
      expect(restored.first.children.first.isCompleted, isFalse);
    });

    test('sanitizeRoutineSlots round-trips via JSON', () {
      const slots = [
        RoutineSlot(
          id: 'slot-1',
          courseId: 'eee101',
          courseCode: 'EEE 101',
          courseTitle: 'Electrical Circuits',
          dayOfWeek: 7,
          startTime: '09:00',
          endTime: '09:50',
          room: 'ECE 401',
          teacherBadge: 'Dr. X',
        ),
      ];

      final sanitized = SharedTemplate.sanitizeRoutineSlots(slots);
      final template = SharedTemplate(
        code: 'ROUT-999',
        kind: TemplateKind.routine,
        title: 'L1T1 Section A Routine',
        rev: 2,
        payload: sanitized,
      );

      final decoded = SharedTemplate.decodeJsonString(template.toJsonString());
      expect(decoded.kind, TemplateKind.routine);
      expect(decoded.rev, 2);
      final restored = decoded.toRoutineSlots();
      expect(restored.length, 1);
      expect(restored.first.dayOfWeek, 7);
      expect(restored.first.startTime, '09:00');
      expect(restored.first.courseCode, 'EEE 101');
      expect(restored.first.room, 'ECE 401');
    });

    test('decodeJsonString throws on invalid JSON or oversized payload', () {
      expect(
        () => SharedTemplate.decodeJsonString('{bad json'),
        throwsFormatException,
      );

      final oversized = 'x' * 300000;
      expect(
        () => SharedTemplate.decodeJsonString(oversized),
        throwsFormatException,
      );
    });
  });
}
