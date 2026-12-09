import '../ui/qin_dialog.dart';
import 'capture_widgets.dart';
import '../ui/qin_press.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../app/app_controller.dart';
import '../app/page_title.dart';
import '../app/piano_app.dart' show PracticeCard;
import '../data/training_schedule_repository.dart';
import '../domain/contracts.dart';
import '../domain/dance_catalogue.dart' show danceMediaOrigin;
import '../domain/dance_training.dart';
import '../domain/practice_catalog.dart';
import '../ui/qin_components.dart';
import '../ui/qin_music_art.dart';
import '../ui/qin_theme.dart';
import 'dance_player_page.dart';
export 'dance_player_page.dart' show DancePlayerPage;

TrainingScheduleRepository scheduleStore(AppController c) =>
    TrainingScheduleRepository(
      c.repository.db,
      c.repository.profile['profile_id'] as String,
      onPlanChanged: c.cloudSync.trigger,
    );

class DancePage extends StatefulWidget {
  const DancePage({super.key, required this.c, this.history = false});
  final AppController c;
  final bool history;
  @override
  State<DancePage> createState() => _DancePageState();
}

class _DancePageState extends State<DancePage> with WidgetsBindingObserver {
  AppController get c => widget.c;
  bool openingCourse = false;

  Future<void> chooseCourse(DanceCourse course) async {
    if (openingCourse) return;
    setState(() => openingCourse = true);
    try {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => DancePreparationPage(c: c, course: course),
        ),
      );
    } finally {
      if (mounted) setState(() => openingCourse = false);
    }
  }

  late Future<List<Json>> records = scheduleStore(c).dances();

  @override
  void initState() {
    super.initState();
    if (!widget.history) {
      WidgetsBinding.instance.addObserver(this);
      unawaited(c.danceCatalogue.refresh());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        ModalRoute.of(context)?.isCurrent == true) {
      unawaited(c.danceCatalogue.refresh());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: Navigator.canPop(context) ? const QinBackButton() : null,
      title: PageTitle(
        widget.history
            ? c.text('舞蹈记录', 'Dance history')
            : PracticeGroup.rehabilitation.title(c.chinese),
      ),
      actions: [
        if (!widget.history)
          QinIconButton(
            tooltip: c.text('刷新课程', 'Refresh courses'),
            icon: const Icon(Icons.refresh),
            onPressed: () => c.danceCatalogue.refresh(force: true),
          ),
      ],
    ),
    body: widget.history
        ? FutureBuilder<List<Json>>(
            future: records,
            builder: (context, s) {
              if (s.hasError) {
                return Center(
                  child: Text(
                    c.text(
                      '记录暂不可用，请返回重试',
                      'Records unavailable. Please retry.',
                    ),
                  ),
                );
              }
              if (!s.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              return QinPageList(
                children: [
                  if (s.data!.isEmpty)
                    Text(c.text('还没有舞蹈记录', 'No dance sessions yet')),
                  for (final r in s.data!)
                    QinPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  (r[c.chinese ? 'title_zh' : 'title_en'] ??
                                          r['title'] ??
                                          danceTitle)
                                      as String,
                                ),
                              ),
                              QinIconButton(
                                tooltip: c.text('删除记录', 'Delete record'),
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () async {
                                  final confirm = await showDialog<bool>(
                                    context: context,
                                    builder: (context) => QinDialog(
                                      title: Text(
                                        c.text(
                                          '删除这条舞蹈记录？',
                                          'Delete this dance record?',
                                        ),
                                      ),
                                      content: Text(
                                        c.text(
                                          '相关计划进度将重新计算。',
                                          'Linked plan progress will be recalculated.',
                                        ),
                                      ),
                                      actions: [
                                        QinTextButton(
                                          onPressed: () =>
                                              Navigator.pop(context, false),
                                          child: Text(c.text('取消', 'Cancel')),
                                        ),
                                        QinFilledButton(
                                          onPressed: () =>
                                              Navigator.pop(context, true),
                                          child: Text(c.text('删除', 'Delete')),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirm != true) return;
                                  try {
                                    await scheduleStore(c)
                                        .deleteDance(r['session_id'] as String);
                                    await c.refreshHistory();
                                    if (mounted) {
                                      setState(
                                        () =>
                                            records = scheduleStore(c).dances(),
                                      );
                                    }
                                  } catch (_) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            c.text(
                                              '删除失败，请重试',
                                              'Unable to delete. Please retry.',
                                            ),
                                          ),
                                        ),
                                      );
                                    }
                                  }
                                },
                              ),
                            ],
                          ),
                          Text(
                            DateTime.fromMillisecondsSinceEpoch(
                              r['started_utc_ms'] as int,
                            ).toLocal().toString().substring(0, 16),
                          ),
                          Text(
                            c.text(
                              '播放 ${(r['active_ms'] / 60000).toStringAsFixed(1)} 分钟 · ${r['confirmed'] == true ? '已确认跟练' : '播放记录'}',
                              'Playback ${(r['active_ms'] / 60000).toStringAsFixed(1)} min · ${r['confirmed'] == true ? 'Practice confirmed' : 'Playback record'}',
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          )
        : ListenableBuilder(
            listenable: c.danceCatalogue,
            builder: (context, _) {
              final repository = c.danceCatalogue;
              final courses = repository.catalogue?.courses;
              if (courses == null && repository.refreshing) {
                return const Center(child: CircularProgressIndicator());
              }
              return QinPageList(
                children: [
                  if (courses == null)
                    Text(
                      c.text(
                        '联网后获取康复课程。',
                        'Connect to get rehabilitation courses.',
                      ),
                    ),
                  if (repository.refreshFailed) ...[
                    if (courses != null)
                      QinStatus(
                        text: c.text(
                          '课程刷新失败，正在显示上次可用的目录。',
                          'Could not refresh courses. Showing the last available catalogue.',
                        ),
                      ),
                    QinOutlinedButton(
                      onPressed: repository.refreshing
                          ? null
                          : () => repository.refresh(force: true),
                      child: Text(c.text('重试', 'Retry')),
                    ),
                    const SizedBox(height: 12),
                  ],
                  for (final course in courses ?? const <DanceCourse>[]) ...[
                    PracticeCard(
                      key: ValueKey('dance-course-${course.id}'),
                      icon: Icons.ondemand_video_outlined,
                      artwork: _danceCourseArtwork(course),
                      posterUrl: course.posterUrl,
                      posterCrop: _dancePosterCrops[course.posterUrl],
                      verticalPadding: 10,
                      title: course.localizedTitle(c.chinese),
                      subtitle: _danceCourseLanguage(c, course),
                      onTap: openingCourse ? null : () => chooseCourse(course),
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
              );
            },
          ),
  );
}

// Crop the known artwork to the demonstration frame, excluding title panels.
const _hospitalPosterDirectory = '$danceMediaOrigin/hospital-20261207';
const _dancePosterCrops = <String, QinPosterCrop>{
  '$_hospitalPosterDirectory/hospital-06-action.jpg': (
    imageSize: Size(640, 746),
    bounds: Rect.fromLTRB(0, 74, 640, 552),
  ),
  '$_hospitalPosterDirectory/hospital-07-action.jpg': (
    imageSize: Size(640, 1138),
    bounds: Rect.fromLTRB(0, 390, 640, 748),
  ),
  '$_hospitalPosterDirectory/hospital-08-action.jpg': (
    imageSize: Size(640, 1138),
    bounds: Rect.fromLTRB(0, 390, 640, 748),
  ),
};

String _danceCourseArtwork(DanceCourse course) =>
    qinDanceCourseImage(course.id) ?? '36-practice-dance.png';

String _danceCourseLanguage(AppController c, DanceCourse course) =>
    switch (course.language) {
      'zh' => c.text('中文', 'Chinese'),
      'en' => c.text('英文', 'English'),
      _ => course.language,
    };

/// Capture consent belongs to the selected practice, after browsing the catalog.
class DancePreparationPage extends StatefulWidget {
  const DancePreparationPage({
    super.key,
    required this.c,
    required this.course,
  });
  final AppController c;
  final DanceCourse course;
  @override
  State<DancePreparationPage> createState() => _DancePreparationPageState();
}

class _DancePreparationPageState extends State<DancePreparationPage> {
  final captureKey = GlobalKey<CapturePreparationState>();
  bool starting = false;
  AppController get c => widget.c;

  Future<void> start() async {
    if (starting || captureKey.currentState?.busy == true) return;
    setState(() => starting = true);
    try {
      await c.stopAllPlayback();
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => DancePlayerPage(
            c: c,
            course: widget.course,
            capture: captureKey.currentState?.claim(),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => starting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: const QinBackButton(),
      title: PageTitle(widget.course.localizedTitle(c.chinese)),
    ),
    body: QinActionPage(
      actions: [
        QinFilledButton.icon(
          key: const ValueKey('start-dance'),
          onPressed: starting ? null : start,
          icon: const Icon(Icons.play_arrow),
          label: Text(c.text('开始练习', 'Start practice')),
        ),
      ],
      children: [
        if (!context.qin.highContrast)
          QinPreparationArtwork(
            artworkKey: const ValueKey('dance-preparation-artwork'),
            asset: _danceCourseArtwork(widget.course),
            posterUrl: widget.course.posterUrl,
            alignment: Alignment.topCenter,
          ),
        CapturePreparation(key: captureKey, c: c),
        const SizedBox(height: 16),
        QinStatus(
          text: c.text(
            '请留出活动空间，按自己舒服的幅度练习。随时可以暂停，身体不适时停止。',
            'Keep space to move and practice at a comfortable pace. Pause anytime; stop if you feel discomfort.',
          ),
        ),
      ],
    ),
  );
}
