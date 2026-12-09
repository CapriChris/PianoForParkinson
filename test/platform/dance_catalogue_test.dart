import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:piano_practice/domain/dance_catalogue.dart';
import 'package:piano_practice/platform/dance_catalogue_repository.dart';

void main() {
  final source = File(hospitalDanceCatalogueAsset).readAsStringSync();
  Map<String, dynamic> fixture() => jsonDecode(source) as Map<String, dynamic>;
  Map<String, dynamic> firstItem(Map<String, dynamic> json) =>
      json['items'][0] as Map<String, dynamic>;
  Map<String, dynamic> firstCourse(Map<String, dynamic> json) =>
      json['courses'][0] as Map<String, dynamic>;

  test(
    'published courses retain order, language, media identity and titles',
    () {
      final catalogue = DanceCatalogue.parse(source);
      expect(catalogue.version, 'hospital-20261207');
      expect(catalogue.courses.map((c) => c.id), [
        for (var i = 1; i <= 8; i++) 'hospital-0$i',
      ]);
      expect(catalogue.courses.every((c) => c.language == 'zh'), isTrue);
      final first = catalogue.courses.first;
      expect(first.localizedTitle(false), 'Lesson 1: Facial exercises');
      expect(first.parts.single.resource!.courseId, first.id);
      expect(catalogue.courses.last.localizedTitle(true), '脑卒中患者康复训练技术');
    },
  );

  final invalid = <String, void Function(Map<String, dynamic>)>{
    'unknown schema': (j) => j['schemaVersion'] = 2,
    'duplicate media': (j) => j['items'].add(j['items'][0]),
    'duplicate course': (j) => j['courses'].add(j['courses'][0]),
    'missing part': (j) => j['items'].removeAt(0),
    'cross-course part': (j) => firstCourse(j)['partIds'] = ['hospital-02'],
    'invalid version': (j) => firstItem(j)['resourceVersion'] = '../v2',
    'bad size': (j) => firstItem(j)['bytes'] = 0,
    'bad SHA': (j) => firstItem(j)['sha256'] = 'bad',
    'encoded divider': (j) => firstItem(j)['url'] = 'https://ccqspace.site/pd-rehab/assets/dance/hospital-20261207%2fhospital-01.mp4',
    'external poster': (j) =>
        firstCourse(j)['posterUrl'] = 'https://example.com/a.jpg',
  };
  for (final entry in invalid.entries) {
    test('rejects ${entry.key}', () {
      final json = fixture();
      entry.value(json);
      expect(
        () => DanceCatalogue.parse(jsonEncode(json)),
        throwsFormatException,
      );
    });
  }

  test('200 registers and saves once, 304 and invalid replies keep the valid snapshot', () async {
    final directory = await Directory.systemTemp.createTemp('dance-catalogue-');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/catalogue.json');
    final etags = <String?>[];
    final pending = <DanceCatalogueResponse>[
      (json: source, etag: '"hospital"'),
      (json: null, etag: '"hospital"'),
      (json: '{invalid', etag: '"broken"'),
      (json: source, etag: '"native-failure"'),
    ];
    final registered = <String>[];
    var failRegistration = false;
    final repository = DanceCatalogueRepository(
      fetch: (etag) async {
        etags.add(etag);
        return pending.removeAt(0);
      },
      snapshotFile: () async => file,
      bundled: () async => '',
      register: (value) async {
        if (failRegistration) throw StateError('native rejected catalogue');
        registered.add(value.version);
      },
    );
    addTearDown(repository.dispose);
    final first = repository.refresh();
    expect(repository.refresh(force: true), same(first));
    await first;
    expect(repository.catalogue!.courses, hasLength(8));
    expect(registered, ['hospital-20261207']);
    final stored = await file.readAsString();
    final snapshot = jsonDecode(stored) as Map;
    expect(snapshot['etag'], '"hospital"');
    await repository.refresh(force: true);
    expect(repository.refreshFailed, isFalse);
    await repository.refresh(force: true);
    expect(repository.refreshFailed, isTrue);
    failRegistration = true;
    await repository.refresh(force: true);
    expect(repository.refreshFailed, isTrue);
    expect(repository.catalogue!.courses, hasLength(8));
    expect(etags, [null, '"hospital"', '"hospital"', '"hospital"']);
    expect(await file.readAsString(), stored);

    final reopened = DanceCatalogueRepository(
      fetch: (_) async => throw const SocketException('offline'),
      snapshotFile: () async => file,
      bundled: () async => '',
      register: (_) async {},
    );
    addTearDown(reopened.dispose);
    await reopened.refresh();
    expect(reopened.catalogue!.courses, hasLength(8));
    expect(reopened.refreshFailed, isTrue);
  });
}
