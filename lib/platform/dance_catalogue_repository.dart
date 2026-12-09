import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

import '../domain/dance_catalogue.dart';
import '../domain/dance_training.dart';
import 'dance_video_source.dart';

const hospitalDanceCatalogueAsset = 'assets/video/hospital_catalogue.json';
final hospitalDanceCatalogueUri = Uri.parse(
  '$danceMediaOrigin/v2/resources-v2.json',
);

typedef DanceCatalogueResponse = ({String? json, String? etag});

/// A single public teaching catalogue shared by the catalogue and replay screens.
class DanceCatalogueRepository extends ChangeNotifier {
  DanceCatalogueRepository({
    Future<DanceCatalogueResponse> Function(String?)? fetch,
    Future<File?> Function()? snapshotFile,
    Future<String> Function()? bundled,
    Future<void> Function(DanceCatalogue)? register,
  }) : _fetch = fetch ?? _get,
       _snapshotFile = snapshotFile ?? _defaultFile,
       _bundled =
           bundled ??
           (() => rootBundle.loadString(hospitalDanceCatalogueAsset)),
       _register = register ?? registerDanceCatalogue;

  static final shared = DanceCatalogueRepository();
  static const _timeout = Duration(seconds: 8);
  final Future<DanceCatalogueResponse> Function(String?) _fetch;
  final Future<File?> Function() _snapshotFile;
  final Future<String> Function() _bundled;
  final Future<void> Function(DanceCatalogue) _register;

  DanceCatalogue? catalogue;
  bool refreshFailed = false;
  DateTime? _lastCheck;
  String? _etag;
  File? _file;
  bool _initialized = false;
  Future<void>? _pending;

  bool get refreshing => _pending != null;

  DanceCourse? findCourse(String? id) {
    if (id == null) return null;
    return catalogue?.courses.where((course) => course.id == id).firstOrNull ??
        danceCourses.where((course) => course.id == id).firstOrNull;
  }

  Future<void> refresh({bool force = false}) {
    final pending = _pending;
    if (pending != null) return pending;
    final checked = _lastCheck;
    if (!force &&
        checked != null &&
        DateTime.now().difference(checked) < const Duration(minutes: 5)) {
      return Future.value();
    }
    return _pending = Future<void>.microtask(_refresh).whenComplete(() {
      _pending = null;
      notifyListeners();
    });
  }

  Future<void> _refresh() async {
    notifyListeners();
    try {
      if (!_initialized) {
        _initialized = true;
        await _restore();
      }
      var response = await _fetch(catalogue == null ? null : _etag);
      if (response.json == null && (catalogue == null || _etag == null)) {
        response = await _fetch(null);
        if (response.json == null) {
          throw const FormatException('Unexpected catalogue response');
        }
      }
      final json = response.json;
      if (json != null) {
        final next = DanceCatalogue.parse(json);
        await _register(next);
        final file = _file;
        if (file != null) {
          await file.parent.create(recursive: true);
          final temporary = File('${file.path}.tmp');
          await temporary.writeAsString(
            jsonEncode({'etag': response.etag, 'json': json}),
            flush: true,
          );
          await temporary.rename(file.path);
        }
        catalogue = next;
        _etag = response.etag;
      }
      refreshFailed = false;
      _lastCheck = DateTime.now();
    } catch (_) {
      refreshFailed = true;
    }
  }

  Future<void> _restore() async {
    try {
      _file = await _snapshotFile();
      final file = _file;
      if (file != null &&
          await file.exists() &&
          await file.length() <= danceCatalogueMaxBytes * 2) {
        final snapshot =
            jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        final next = DanceCatalogue.parse(snapshot['json'] as String);
        final etag = snapshot['etag'] as String?;
        await _register(next);
        catalogue = next;
        _etag = etag;
      }
    } catch (_) {
      // A corrupt local snapshot never prevents a fresh download.
    }
    if (catalogue == null) {
      try {
        final next = DanceCatalogue.parse(await _bundled());
        await _register(next);
        catalogue = next;
      } catch (_) {
        // The online catalogue may still be usable.
      }
    }
    notifyListeners();
  }

  static Future<File> _defaultFile() async =>
      File('${await getDatabasesPath()}/public-dance-catalogue.json');

  static Future<DanceCatalogueResponse> _get(String? etag) async {
    final client = HttpClient()..connectionTimeout = _timeout;
    try {
      return await (() async {
        final request = await client.getUrl(hospitalDanceCatalogueUri);
        request.followRedirects = false;
        request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
        if (etag != null) {
          request.headers.set(HttpHeaders.ifNoneMatchHeader, etag);
        }
        final response = await request.close();
        if (response.statusCode == HttpStatus.notModified) {
          return (json: null, etag: etag);
        }
        if (response.statusCode != HttpStatus.ok) {
          throw HttpException('Dance catalogue HTTP ${response.statusCode}');
        }
        final bytes = <int>[];
        await for (final chunk in response) {
          if (bytes.length + chunk.length > danceCatalogueMaxBytes) {
            throw const FormatException('Oversized dance catalogue response');
          }
          bytes.addAll(chunk);
        }
        return (
          json: utf8.decode(bytes),
          etag: response.headers.value(HttpHeaders.etagHeader),
        );
      })().timeout(_timeout);
    } finally {
      client.close(force: true);
    }
  }
}
