/// Practice, plans and history share group order and names.
enum PracticeGroup {
  introduction(null, '入门教学', 'Introductory lessons', '入门', 'Intro'),
  piano('piece', '弹奏训练', 'Piano training', '弹奏', 'Piano'),
  rehabilitation('dance', '康复视频', 'Rehabilitation videos', '康复', 'Rehab'),
  special('exercise', '特色练习', 'Special exercises', '特色', 'Special');

  const PracticeGroup(
    this.planKind,
    this._titleZh,
    this._titleEn,
    this._shortZh,
    this._shortEn,
  );

  /// Existing plan kind used for persistence, progress and synchronization.
  final String? planKind;
  final String _titleZh;
  final String _titleEn;
  final String _shortZh;
  final String _shortEn;

  String title(bool chinese) => chinese ? _titleZh : _titleEn;
  String shortTitle(bool chinese) => chinese ? _shortZh : _shortEn;

  static Iterable<PracticeGroup> get schedulable =>
      values.where((group) => group.planKind != null);

  static PracticeGroup forPlanKind(String kind) =>
      schedulable.where((group) => group.planKind == kind).firstOrNull ??
      special;

  static PracticeGroup forHistoryTask(Object? taskId) => switch (taskId) {
    'PIANO_PIECE' => piano,
    'DANCE' => rehabilitation,
    _ => special,
  };
}
