import 'dart:convert';

import 'dance_training.dart';

const danceMediaOrigin = 'https://ccqspace.site/pd-rehab/assets/dance';
const danceCatalogueMaxBytes = 64 * 1024;

final _token = RegExp(r'^[a-z0-9][a-z0-9_-]{0,63}$');
final _mp4 = RegExp(r'^[a-z0-9][a-z0-9_-]{0,95}\.mp4$');
final _posterPath = RegExp(
  r'^https://ccqspace\.site/pd-rehab/assets/dance/[a-z0-9][a-z0-9_-]{0,63}/[a-z0-9][a-z0-9_-]{0,95}\.(jpg|jpeg|png|webp)$',
);
final _sha = RegExp(r'^[a-f0-9]{64}$');

DanceVideoResource parseDanceVideoResource(Map<String, dynamic> item) {
  final course = item['courseId'];
  final part = item['partId'];
  final version = item['resourceVersion'];
  final name = item['fileName'];
  final url = item['url'];
  final size = item['bytes'];
  final sha = item['sha256'];
  if (course is! String ||
      !_token.hasMatch(course) ||
      part is! String ||
      !_token.hasMatch(part) ||
      version is! String ||
      !_token.hasMatch(version) ||
      name is! String ||
      !_mp4.hasMatch(name) ||
      url != '$danceMediaOrigin/$version/$name' ||
      size is! int ||
      size <= 0 ||
      size > 1024 * 1024 * 1024 ||
      sha is! String ||
      !_sha.hasMatch(sha) ||
      item['mimeType'] != 'video/mp4') {
    throw const FormatException('Invalid dance resource identity');
  }
  return DanceVideoResource(
    courseId: course,
    partId: part,
    version: version,
    uri: Uri.parse(url as String),
    bytes: size,
    sha256: sha,
  );
}

class DanceCatalogue {
  DanceCatalogue._(this.json, this.version, this.courses);

  final String json, version;
  final List<DanceCourse> courses;

  factory DanceCatalogue.parse(String json) {
    if (utf8.encode(json).length > danceCatalogueMaxBytes) {
      throw const FormatException('Oversized dance catalogue');
    }
    final root = jsonDecode(json);
    if (root is! Map<String, dynamic> ||
        root['schemaVersion'] is! int ||
        root['schemaVersion'] != 1 ||
        root['access'] != 'public-read-only') {
      throw const FormatException('Unknown dance catalogue schema');
    }
    final version = root['resourceVersion'];
    final items = root['items'];
    final entries = root['courses'];
    if (version is! String ||
        !_token.hasMatch(version) ||
        items is! List ||
        items.isEmpty ||
        entries is! List ||
        entries.isEmpty) {
      throw const FormatException('Missing dance catalogue entries');
    }
    final resources = <String, DanceVideoResource>{};
    for (final item in items) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Invalid dance resource');
      }
      final resource = parseDanceVideoResource(item);
      final length = item['durationSeconds'];
      if (resources.containsKey(resource.partId) ||
          length is! num ||
          !length.isFinite ||
          length <= 0 ||
          item['videoCodec'] != 'h264') {
        throw const FormatException('Invalid or duplicate dance video');
      }
      resources[resource.partId] = resource;
    }

    final courses = <DanceCourse>[];
    final ids = <String>{};
    for (final entry in entries) {
      if (entry is! Map<String, dynamic>) {
        throw const FormatException('Invalid dance course');
      }
      final id = entry['courseId'];
      final zh = entry['titleZh'];
      final en = entry['titleEn'];
      final language = entry['language'];
      final poster = entry['posterUrl'];
      final parts = entry['partIds'];
      if (id is! String ||
          !_token.hasMatch(id) ||
          !ids.add(id) ||
          zh is! String ||
          zh.trim().isEmpty ||
          en is! String ||
          en.trim().isEmpty ||
          language is! String ||
          !_token.hasMatch(language) ||
          (poster != null &&
              (poster is! String || !_posterPath.hasMatch(poster))) ||
          parts is! List ||
          parts.isEmpty) {
        throw const FormatException('Invalid or duplicate dance course');
      }
      final courseParts = <DancePart>[];
      for (final part in parts) {
        final resource = resources.remove(part);
        if (resource == null || resource.courseId != id) {
          throw const FormatException('Invalid dance course part');
        }
        courseParts.add(
          DancePart(
            resource.partId,
            parts.length == 1 ? zh : '第 ${courseParts.length + 1} 部分',
            '',
            titleEn: parts.length == 1 ? en : 'Part ${courseParts.length + 1}',
            resource: resource,
          ),
        );
      }
      courses.add(
        DanceCourse(
          id: id,
          title: zh,
          titleEn: en,
          language: language,
          posterUrl: poster as String?,
          parts: List.unmodifiable(courseParts),
          credits: '医院提供的康复教学视频',
          creditsEn: 'Hospital-provided rehabilitation video',
        ),
      );
    }
    if (resources.isNotEmpty) {
      throw const FormatException('Unreferenced dance resource');
    }
    return DanceCatalogue._(json, version, List.unmodifiable(courses));
  }
}
