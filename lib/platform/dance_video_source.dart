import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../domain/dance_catalogue.dart';
import '../domain/dance_training.dart';

const _cache = MethodChannel('piano_training/dance_media_cache/v1');
const danceRemoteManifestAsset = 'assets/video/remote_manifest.json';

Future<void> registerDanceCatalogue(DanceCatalogue catalogue) async {
  if (!Platform.isAndroid) return;
  final accepted = await _cache.invokeMethod<bool>('registerCatalogue', {
    'json': catalogue.json,
  });
  if (accepted != true) throw StateError('Dance catalogue was not registered');
}

/// A resolved resource remains fixed while the player is open.
class DanceVideoSource {
  const DanceVideoSource._(this.resource, this.partId, this.needsNetworkNotice);
  final DanceVideoResource resource;
  // Legacy controllers continue using the bundled part ID.
  final String partId;
  final bool needsNetworkNotice;
  Uri get uri => resource.uri;
  bool get isRemote => true;

  VideoPlayerController createController(VideoPlayerOptions options) =>
      VideoPlayerController.networkUrl(
        uri,
        httpHeaders: {'X-PQ-Dance-Part': partId},
        videoPlayerOptions: options,
      );
}

Future<DanceVideoSource> resolveDanceVideoSource(DancePart part) async {
  final remote = part.resource;
  final resource = remote ?? await _legacyResource(part);
  final key = remote?.cacheKey;
  var notice = true;
  try {
    final status = await _cache.invokeMapMethod<String, dynamic>('status', {
      'partId': part.id,
      'resourceKey': ?key,
    });
    final complete =
        status?['complete'] == true &&
        status?['cachedBytes'] == resource.bytes &&
        status?['totalBytes'] == resource.bytes;
    notice = !complete && status?['metered'] != false;
  } on MissingPluginException {
    // Non-Android platforms can use the normal network controller.
  } on PlatformException {
    // Cache failures leave online playback available.
  }
  return DanceVideoSource._(resource, key ?? part.id, notice);
}

Future<DanceVideoResource> _legacyResource(DancePart part) async {
  final course = danceCourses
      .where(
        (course) => course.parts.any(
          (known) => known.id == part.id && known.asset == part.asset,
        ),
      )
      .singleOrNull;
  if (course == null) throw const FormatException('Unknown dance resource');
  final manifest = jsonDecode(
    await rootBundle.loadString(danceRemoteManifestAsset),
  ) as Map<String, dynamic>;
  if (manifest['schemaVersion'] != 1) {
    throw const FormatException('Invalid dance resource manifest');
  }
  final item = (manifest['items'] as List)
      .cast<Map<String, dynamic>>()
      .where((item) => item['partId'] == part.id)
      .singleOrNull;
  if (item == null ||
      item['courseId'] != course.id ||
      item['resourceVersion'] !=
          (course.id == chineseDanceCourse.id ? 'v1' : 'v2') ||
      part.asset != 'assets/video/${item['fileName']}') {
    throw const FormatException('Missing dance resource');
  }
  return parseDanceVideoResource(item);
}
