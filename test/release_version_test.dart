import 'package:flutter_test/flutter_test.dart';

import '../tool/check_release_version.dart';

void main() {
  test('first release and numeric prerelease increments are allowed', () {
    checkReleaseVersion('1.0.0-rc.1', []);
    checkReleaseVersion('1.0.0-rc.10', ['v1.0.0-rc.9', '1.0.0-rc.2']);
    checkReleaseVersion('1.0.0', ['v1.0.0-rc.21']);
  });

  test('highest public release wins regardless of order or build', () {
    for (final version in ['1.0.0-rc.9', '1.0.0-rc.10+99']) {
      expect(
        () => checkReleaseVersion(version, [
          'v1.0.0-rc.2',
          'v1.0.0-rc.10+1',
          'v1.0.0-rc.8',
        ]),
        throwsStateError,
      );
    }
  });

  test('stable releases outrank prereleases and unknown tags fail closed', () {
    expect(
      () => checkReleaseVersion('1.0.0-rc.22', ['v1.0.0']),
      throwsStateError,
    );
    expect(
      () => checkReleaseVersion('1.0.0', ['unknown']),
      throwsFormatException,
    );
  });
}
