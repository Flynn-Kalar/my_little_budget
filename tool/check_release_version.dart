import 'dart:convert';
import 'dart:io';

import 'package:pub_semver/pub_semver.dart';

// The installer and release tag omit build metadata, so a build-only bump
// cannot make an existing version eligible for publication.
Version _version(String tag) {
  final parsed = Version.parse(tag.trim().replaceFirst(RegExp(r'^[vV]'), ''));
  return Version.parse(parsed.toString().split('+').first);
}

void checkReleaseVersion(String candidate, Iterable<String> publishedTags) {
  final next = _version(candidate);
  Version? latest;
  for (final tag in publishedTags) {
    final version = _version(tag);
    if (latest == null || version > latest) latest = version;
  }
  if (latest != null && next <= latest) {
    throw StateError('Release $next must be newer than published $latest.');
  }
}

Future<void> main(List<String> args) async {
  final input = await stdin.transform(utf8.decoder).join();
  final tags = (jsonDecode(input) as List).cast<String>();
  try {
    checkReleaseVersion(args.single, tags);
  } on StateError catch (error) {
    stderr.writeln(error.message);
    exitCode = 1;
  } on FormatException catch (error) {
    stderr.writeln('Invalid release version: ${error.message}');
    exitCode = 1;
  }
}
