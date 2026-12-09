import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:video_player/video_player.dart';

import 'package:piano_practice/domain/dance_training.dart';
import 'package:piano_practice/platform/dance_catalogue_repository.dart';
import 'package:piano_practice/platform/dance_video_source.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('hospital videos open, play and seek through Android cache', (
    tester,
  ) async {
    final catalogue = DanceCatalogueRepository(snapshotFile: () async => null);
    addTearDown(catalogue.dispose);
    await catalogue.refresh();
    expect(catalogue.refreshFailed, isFalse);
    final courses = catalogue.catalogue!.courses;
    expect(courses, hasLength(8));
    for (final course in courses) {
      final source = await resolveDanceVideoSource(course.parts.single);
      final controller = source.createController(
        VideoPlayerOptions(mixWithOthers: false),
      );
      try {
        await controller.initialize().timeout(const Duration(seconds: 30));
        expect(controller.value.size.isEmpty, isFalse, reason: course.id);
        await controller.play();
        Duration position = Duration.zero;
        for (var attempt = 0; attempt < 25; attempt++) {
          await Future<void>.delayed(const Duration(milliseconds: 200));
          position = (await controller.position)!;
          if (position > const Duration(milliseconds: 200)) break;
        }
        expect(position.inMilliseconds, greaterThan(200), reason: course.id);
        await controller.pause();
        final middle = controller.value.duration ~/ 2;
        await controller.seekTo(middle);
        expect(
          (await controller.position)!.inMilliseconds,
          closeTo(middle.inMilliseconds, 2000),
          reason: course.id,
        );
        expect(controller.value.hasError, isFalse, reason: course.id);
        // ignore: avoid_print
        print('${course.id}: played and sought to ${middle.inSeconds}s');
      } finally {
        await controller.dispose();
      }
    }

    final legacy = await resolveDanceVideoSource(
      chineseDanceCourse.parts.first,
    );
    final controller = legacy.createController(VideoPlayerOptions());
    try {
      await controller.initialize().timeout(const Duration(seconds: 30));
      expect(controller.value.isInitialized, isTrue);
    } finally {
      await controller.dispose();
    }
  }, timeout: const Timeout(Duration(minutes: 7)));
}
