import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piano_practice/integration/remote_api.dart';
import 'package:piano_practice/integration/video_assessment_page.dart';

class TestApi extends RemoteApi {
  TestApi({this.accepted = true}) : super('https://example.invalid/api');
  final bool accepted;
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Object? data,
    Map<String, String>? query,
  }) async => {
    'items': [
      {
        'id': 'test-job',
        'module': 'FINGER_TAPPING',
        'status': accepted ? 'SUCCESS' : 'FAILED',
        'created_at': '2026-12-09',
        'result': {
          'accepted': accepted,
          'gate_failures': accepted ? [] : ['APP_BODY_OUT_OF_FRAME'],
          'metrics': {'tapping_frequency': 2.5, 'valid_frame_ratio': 0.95},
        },
      },
    ],
  };
}

void main() {
  testWidgets(
    'rejected video displays capture guidance without presenting metrics as valid',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: VideoAssessmentPage(
            api: TestApi(accepted: false),
            patientId: 'patient',
            profileId: 'profile',
            deviceId: 'device',
            chinese: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final item = find.textContaining('手指敲击 · 未通过或分析失败');
      await tester.ensureVisible(item);
      await tester.tap(item);
      await tester.pumpAndSettle();
      expect(find.text('录制未通过质量检查，请按提示重新录制。'), findsOneWidget);
      expect(find.textContaining('2.5000'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  for (final chinese in [true, false]) {
    testWidgets(
      'video assessment entry and immediate own result chinese=$chinese',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            home: VideoAssessmentPage(
              api: TestApi(),
              patientId: 'patient',
              profileId: 'profile',
              deviceId: 'device',
              chinese: chinese,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(chinese ? '录制视频' : 'Record video'), findsOneWidget);
        expect(find.text(chinese ? '选择视频' : 'Choose video'), findsOneWidget);
        final item = find.textContaining(
          chinese ? '手指敲击 · 分析完成' : 'Finger tapping · Completed',
        );
        await tester.ensureVisible(item);
        await tester.tap(item);
        await tester.pumpAndSettle();
        expect(find.textContaining('2.5000'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
