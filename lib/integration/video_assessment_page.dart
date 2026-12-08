import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import '../domain/contracts.dart';
import 'remote_api.dart';

/// Clinical video assessment is separate from touch practice and video viewing.
class VideoAssessmentPage extends StatefulWidget {
  const VideoAssessmentPage({
    super.key,
    required this.api,
    required this.patientId,
    required this.profileId,
    required this.deviceId,
    required this.chinese,
  });
  final RemoteApi api;
  final String patientId, profileId, deviceId;
  final bool chinese;
  @override
  State<VideoAssessmentPage> createState() => _VideoAssessmentPageState();
}

class _VideoAssessmentPageState extends State<VideoAssessmentPage>
    with WidgetsBindingObserver {
  String module = 'FINGER_TAPPING',
      hand = 'LEFT',
      exercise = 'BALLET_PORT_DE_BRAS',
      mode = 'SEATED';
  String? path, requestId, error, loadError;
  Map<String, dynamic>? job;
  List<Map<String, dynamic>> history = [];
  bool busy = false, visible = true, refreshing = false;
  int epoch = 0;
  Timer? timer;
  VideoPlayerController? preview;
  String text(String zh, String en) => widget.chinese ? zh : en;
  bool get active => {'PENDING', 'RUNNING'}.contains(job?['status']);
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    visible = state == AppLifecycleState.resumed;
    if (visible) {
      unawaited(refresh());
    } else {
      timer?.cancel();
    }
  }

  void schedule() {
    timer?.cancel();
    if (active && visible && mounted) {
      timer = Timer(const Duration(seconds: 3), () => unawaited(refresh()));
    }
  }

  Future<void> refresh() async {
    if (busy || refreshing || !mounted || !visible) return;
    refreshing = true;
    final ticket = epoch;
    try {
      final result = await widget.api.request(
        'GET',
        '/integration/v1/video-assessments',
        query: {'patient_id': widget.patientId},
      );
      if (!mounted || ticket != epoch) return;
      setState(() {
        history = (result['items'] as List? ?? [])
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList();
        if (job != null) {
          for (final item in history) {
            if (item['id'] == job!['id']) job = item;
          }
        }
        loadError = null;
      });
    } catch (e) {
      if (mounted && ticket == epoch) {
        setState(
          () => loadError = e is RemoteApiException
              ? e.message
              : text(
                  '无法读取评估任务，请重试。',
                  'Could not load assessments. Please retry.',
                ),
        );
      }
    } finally {
      refreshing = false;
    }
    schedule();
  }

  Future<void> choose(ImageSource source) async {
    if (busy || active) return;
    final ticket = ++epoch;
    setState(() => busy = true);
    try {
      final file = await ImagePicker().pickVideo(
        source: source,
        maxDuration: Duration(seconds: module == 'FINGER_TAPPING' ? 20 : 40),
        preferredCameraDevice: CameraDevice.rear,
      );
      if (file == null || !mounted || ticket != epoch) return;
      final old = preview;
      preview = null;
      await old?.dispose();
      if (!mounted || ticket != epoch) return;
      setState(() {
        path = file.path;
        requestId = uuid();
        job = null;
        error = null;
      });
      final controller = VideoPlayerController.file(File(file.path));
      preview = controller;
      try {
        await controller.initialize();
        if (mounted && ticket == epoch) setState(() {});
      } catch (_) {
        if (mounted && ticket == epoch) {
          setState(
            () => error = text(
              '无法预览此文件，请确认视频能正常播放。',
              'Cannot preview this file. Check that it is playable.',
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error = text(
            '无法打开相机或文件，请检查权限。',
            'Could not open camera or file. Check permissions.',
          ),
        );
      }
    } finally {
      if (mounted && ticket == epoch) setState(() => busy = false);
    }
  }

  Future<void> upload() async {
    if (path == null || busy || active) return;
    if (job?['status'] == 'FAILED') requestId = uuid();
    setState(() => busy = true);
    try {
      final result = await widget.api.faceJob(
        path!,
        patientId: widget.patientId,
        profileId: widget.profileId,
        deviceId: widget.deviceId,
        assessmentModule: module,
        requestId: requestId ??= uuid(),
        hand: module == 'FINGER_TAPPING' ? hand : null,
        exerciseType: module == 'POSE' ? exercise : null,
        executionMode: mode,
      );
      if (!mounted) return;
      setState(() {
        job = result;
        error = null;
      });
      await preview?.pause();
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is RemoteApiException
              ? e.message
              : text('提交失败，请重试。', 'Upload failed. Please retry.'),
        );
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
        unawaited(refresh());
      }
    }
  }

  Future<void> cancel() async {
    if (job?['status'] != 'PENDING' || busy) return;
    setState(() => busy = true);
    try {
      final result = await widget.api.request(
        'POST',
        '/integration/v1/video-assessments/${job!['id']}/cancel',
      );
      if (mounted) {
        setState(() {
          job = result;
          if (result['status'] == 'CANCELLED') requestId = uuid();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is RemoteApiException
              ? e.message
              : text('取消失败，请刷新。', 'Cancellation failed. Please refresh.'),
        );
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
        unawaited(refresh());
      }
    }
  }

  void changed(VoidCallback action) {
    setState(() {
      action();
      requestId = uuid();
      job = null;
    });
  }

  String status(Object? value) =>
      {
        'PENDING': text('等待分析', 'Queued'),
        'RUNNING': text('正在分析', 'Analyzing'),
        'SUCCESS': text('分析完成', 'Completed'),
        'FAILED': text('未通过或分析失败', 'Rejected or failed'),
        'CANCELLED': text('已取消', 'Cancelled'),
      }[value] ??
      '$value';
  static const names = {
    'tapping_frequency': ['敲击频率（Hz）', 'Tapping frequency (Hz)'],
    'avg_amplitude': ['平均动作幅度', 'Mean amplitude'],
    'avg_speed': ['平均动作速度', 'Mean speed'],
    'avg_cycle_duration': ['平均周期时长（秒）', 'Mean cycle duration (s)'],
    'amplitude_cv': ['幅度变异系数', 'Amplitude CV'],
    'speed_cv': ['速度变异系数', 'Speed CV'],
    'cycle_cv': ['周期变异系数', 'Cycle CV'],
    'amplitude_slope': ['幅度变化斜率', 'Amplitude slope'],
    'speed_slope': ['速度变化斜率', 'Speed slope'],
    'cycle_slope': ['周期变化斜率', 'Cycle slope'],
    'interruptions': ['中断次数', 'Interruptions'],
    'valid_frame_ratio': ['有效帧比例', 'Valid frame ratio'],
    'valid_pose_frame_ratio': ['有效姿态帧比例', 'Valid pose frame ratio'],
    'avg_landmark_confidence': ['平均检测置信度', 'Mean detection confidence'],
    'repetition_count': ['动作重复次数', 'Repetitions'],
    'hold_time_sec': ['保持时长（秒）', 'Hold duration (s)'],
    'movement_speed': ['动作速度', 'Movement speed'],
    'hand': ['手别', 'Hand'],
    'algorithm_version': ['算法版本', 'Algorithm version'],
    'analyzer_version': ['分析器版本', 'Analyzer version'],
  };
  Widget results() {
    final result = job?['result'];
    if (result is! Map) return const SizedBox.shrink();
    final metrics = result['metrics'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          text('分析结果', 'Analysis result'),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        if (result['accepted'] != true)
          Text(
            text(
              '录制未通过质量检查，请按提示重新录制。',
              'Recording quality did not pass. Please adjust the recording and try again.',
            ),
            style: const TextStyle(fontSize: 18),
          ),
        if ((result['gate_failures'] as List? ?? []).contains(
          'APP_BODY_OUT_OF_FRAME',
        ))
          Text(
            text(
              '请将动作需要的肩、手臂、躯干或双腿完整拍入画面。',
              'Keep the shoulders, arms, trunk or legs required by the exercise fully in frame.',
            ),
            style: const TextStyle(fontSize: 18),
          ),
        if (metrics is Map && result['accepted'] == true)
          ...metrics.entries
              .where((e) => e.value != null && names.containsKey(e.key))
              .map(
                (e) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Text(
                    '${names[e.key]![widget.chinese ? 0 : 1]}：${e.value is num ? (e.value as num).toStringAsPrecision(5) : e.value}',
                    style: const TextStyle(fontSize: 19),
                  ),
                ),
              ),
        if (result['message'] != null)
          Text('${result['message']}', style: const TextStyle(fontSize: 18)),
        ExpansionTile(
          title: Text(text('质量与详细数据', 'Quality and details')),
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: SelectableText(
                const JsonEncoder.withIndent('  ').convert(result),
                style: const TextStyle(fontSize: 16),
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  void dispose() {
    epoch++;
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    preview?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = preview;
    return Scaffold(
      appBar: AppBar(title: Text(text('视频评估', 'Video assessments'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            DropdownButtonFormField<String>(
              initialValue: module,
              decoration: InputDecoration(
                labelText: text('评估项目', 'Assessment'),
              ),
              items: [
                DropdownMenuItem(
                  value: 'FINGER_TAPPING',
                  child: Text(text('手指敲击评估', 'Finger tapping')),
                ),
                DropdownMenuItem(
                  value: 'POSE',
                  child: Text(text('动作姿态评估', 'Pose assessment')),
                ),
              ],
              onChanged: busy || active
                  ? null
                  : (v) => changed(() => module = v!),
            ),
            const SizedBox(height: 16),
            if (module == 'FINGER_TAPPING') ...[
              DropdownButtonFormField<String>(
                initialValue: hand,
                decoration: InputDecoration(
                  labelText: text('视频中的手别', 'Hand in the video'),
                ),
                items: [
                  DropdownMenuItem(
                    value: 'LEFT',
                    child: Text(text('左手', 'Left')),
                  ),
                  DropdownMenuItem(
                    value: 'RIGHT',
                    child: Text(text('右手', 'Right')),
                  ),
                ],
                onChanged: busy || active
                    ? null
                    : (v) => changed(() => hand = v!),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  text(
                    '录制10至20秒，保持指定手完整入镜，连续完成拇指与食指开合。',
                    'Record 10–20 seconds with the selected hand fully visible, repeatedly opening and closing the thumb and index finger.',
                  ),
                ),
              ),
            ] else ...[
              Text(
                text(
                  '请由医护确认动作和完成方式，完整拍到相关身体部位。',
                  'Ask healthcare staff to confirm the exercise and mode. Keep the required body parts fully visible.',
                ),
              ),
              DropdownButtonFormField<String>(
                initialValue: exercise,
                decoration: InputDecoration(labelText: text('动作', 'Exercise')),
                items: [
                  DropdownMenuItem(
                    value: 'BALLET_PORT_DE_BRAS',
                    child: Text(text('芭蕾手臂组合', 'Port de bras')),
                  ),
                  DropdownMenuItem(
                    value: 'BALLET_FIRST_POSITION',
                    child: Text(text('第一位姿态保持', 'First position')),
                  ),
                  DropdownMenuItem(
                    value: 'BALLET_TENDU',
                    child: Text(text('伸腿点地', 'Tendu')),
                  ),
                  DropdownMenuItem(
                    value: 'BALLET_DEMI_PLIE',
                    child: Text(text('扶椅浅屈膝', 'Demi-plié')),
                  ),
                  DropdownMenuItem(
                    value: 'BALLET_WEIGHT_SHIFT',
                    child: Text(text('节奏性重心转移', 'Weight shift')),
                  ),
                ],
                onChanged: busy || active
                    ? null
                    : (v) => changed(() {
                        exercise = v!;
                        if (exercise == 'BALLET_DEMI_PLIE') {
                          mode = 'STANDING_SUPPORTED';
                        }
                      }),
              ),
              DropdownButtonFormField<String>(
                key: ValueKey('$exercise-$mode'),
                initialValue: mode,
                decoration: InputDecoration(
                  labelText: text('完成方式', 'Execution mode'),
                ),
                items: [
                  if (exercise != 'BALLET_DEMI_PLIE')
                    DropdownMenuItem(
                      value: 'SEATED',
                      child: Text(text('坐姿', 'Seated')),
                    ),
                  DropdownMenuItem(
                    value: 'STANDING_SUPPORTED',
                    child: Text(text('扶稳站姿', 'Supported standing')),
                  ),
                ],
                onChanged: busy || active
                    ? null
                    : (v) => changed(() => mode = v!),
              ),
            ],
            if (controller != null && controller.value.isInitialized) ...[
              AspectRatio(
                aspectRatio: controller.value.aspectRatio,
                child: VideoPlayer(controller),
              ),
              TextButton.icon(
                onPressed: () => setState(
                  () => controller.value.isPlaying
                      ? controller.pause()
                      : controller.play(),
                ),
                icon: Icon(
                  controller.value.isPlaying ? Icons.pause : Icons.play_arrow,
                ),
                label: Text(text('预览视频', 'Preview video')),
              ),
            ],
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: busy || active
                      ? null
                      : () => choose(ImageSource.camera),
                  icon: const Icon(Icons.videocam_outlined),
                  label: Text(text('录制视频', 'Record video')),
                ),
                OutlinedButton.icon(
                  onPressed: busy || active
                      ? null
                      : () => choose(ImageSource.gallery),
                  icon: const Icon(Icons.video_library_outlined),
                  label: Text(text('选择视频', 'Choose video')),
                ),
              ],
            ),
            if (path != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(
                  text(
                    '视频已选择，可预览或重新选择。',
                    'Video selected. Preview it or choose another.',
                  ),
                ),
              ),
            FilledButton(
              onPressed:
                  busy || active || path == null || job?['status'] == 'SUCCESS'
                  ? null
                  : upload,
              child: Text(text('上传并分析', 'Upload and analyze')),
            ),
            if (busy) const LinearProgressIndicator(),
            if (error != null || loadError != null)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  error ?? loadError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (job != null) ...[
              Text(
                status(job!['status']),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (job!['status'] == 'PENDING')
                OutlinedButton(
                  onPressed: busy ? null : cancel,
                  child: Text(text('取消等待任务', 'Cancel queued task')),
                ),
              if (job!['error_code'] != null) Text('${job!['error_code']}'),
              results(),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    text('评估历史', 'Assessment history'),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  onPressed: busy ? null : refresh,
                  icon: const Icon(Icons.refresh),
                  tooltip: text('刷新', 'Refresh'),
                ),
              ],
            ),
            ...history.map(
              (item) => ListTile(
                title: Text(
                  '${item['module'] == 'POSE' ? text('动作姿态', 'Pose') : text('手指敲击', 'Finger tapping')} · ${status(item['status'])}',
                ),
                subtitle: Text('${item['created_at']}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: busy
                    ? null
                    : () {
                        setState(() => job = item);
                        schedule();
                      },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
