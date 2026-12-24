import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sarfti/src/update.dart';

String hash(String c) => c * 64;

Map<String, Object?> manifestJson({
  bool withPatch = true,
  int patchFrom = 1001,
  int minSupported = 0,
}) => {
  'version': '1.1.0',
  'minSupportedVersionCode': minSupported,
  'releaseNotes': {'ar': 'جديد', 'en': 'New'},
  'abis': {
    'arm64-v8a': {
      'versionCode': 2002,
      'fullApk': {
        'url': 'https://example.com/sarfti-v1.1.0-arm64-v8a.apk',
        'size': 10000000,
        'sha256': hash('a'),
      },
      if (withPatch) ...{
        'patch': {
          'url': 'https://example.com/sarfti-v1.1.0-arm64-v8a.patch',
          'size': 500000,
          'sha256': hash('b'),
        },
        'patchFromVersionCode': patchFrom,
      },
    },
    'armeabi-v7a': {
      'versionCode': 2002,
      'fullApk': {
        'url': 'https://example.com/sarfti-v1.1.0-armeabi-v7a.apk',
        'size': 9000000,
        'sha256': hash('c'),
      },
    },
  },
};

void main() {
  group('update manifest parsing', () {
    test('parses per-abi artifacts and notes', () {
      final m = UpdateManifest.parse(jsonEncode(manifestJson()));
      expect(m.version, '1.1.0');
      expect(m.notesAr, 'جديد');
      expect(m.abis['arm64-v8a']!.patch!.sizeBytes, 500000);
      expect(m.abis['armeabi-v7a']!.patch, isNull);
    });

    test('rejects non-https urls and bad hashes', () {
      final bad = manifestJson();
      ((bad['abis'] as Map)['arm64-v8a'] as Map)['fullApk'] = {
        'url': 'http://example.com/x.apk',
        'size': 10,
        'sha256': hash('a'),
      };
      expect(
        () => UpdateManifest.parse(jsonEncode(bad)),
        throwsFormatException,
      );
      final badHash = manifestJson();
      (((badHash['abis'] as Map)['arm64-v8a'] as Map)['fullApk']
              as Map)['sha256'] =
          'xyz';
      expect(
        () => UpdateManifest.parse(jsonEncode(badHash)),
        throwsFormatException,
      );
    });
  });

  group('patch selection / fallback', () {
    UpdateManifest m({
      bool withPatch = true,
      int patchFrom = 1001,
      int minSupported = 0,
    }) => UpdateManifest.parse(
      jsonEncode(
        manifestJson(
          withPatch: withPatch,
          patchFrom: patchFrom,
          minSupported: minSupported,
        ),
      ),
    );

    test('exact versionCode + ABI match chooses the patch', () {
      final plan = planUpdate(
        m(),
        installedVersionCode: 1001,
        deviceAbis: ['arm64-v8a', 'armeabi-v7a'],
      );
      expect(plan.kind, UpdatePlanKind.patch);
      expect(plan.abiUpdate!.abi, 'arm64-v8a');
    });

    test('version mismatch falls back to full APK', () {
      final plan = planUpdate(
        m(patchFrom: 999),
        installedVersionCode: 1001,
        deviceAbis: ['arm64-v8a'],
      );
      expect(plan.kind, UpdatePlanKind.full);
      expect(plan.reason, 'patch-version-mismatch');
    });

    test('missing patch falls back to full APK', () {
      final plan = planUpdate(
        m(withPatch: false),
        installedVersionCode: 1001,
        deviceAbis: ['arm64-v8a'],
      );
      expect(plan.kind, UpdatePlanKind.full);
      expect(plan.reason, 'no-patch');
    });

    test('below min supported forces full APK', () {
      final plan = planUpdate(
        m(minSupported: 1500),
        installedVersionCode: 1001,
        deviceAbis: ['arm64-v8a'],
      );
      expect(plan.kind, UpdatePlanKind.full);
      expect(plan.reason, 'below-min-supported');
    });

    test('same or newer installed version is up to date', () {
      final plan = planUpdate(
        m(),
        installedVersionCode: 2002,
        deviceAbis: ['arm64-v8a'],
      );
      expect(plan.kind, UpdatePlanKind.upToDate);
    });

    test('device ABI preference order picks first manifest match', () {
      final plan = planUpdate(
        m(),
        installedVersionCode: 1001,
        deviceAbis: ['armeabi-v7a', 'arm64-v8a'],
      );
      expect(plan.abiUpdate!.abi, 'armeabi-v7a');
      expect(plan.kind, UpdatePlanKind.full); // no patch for this ABI
    });

    test('unknown ABI never selects a patch', () {
      final plan = planUpdate(
        m(),
        installedVersionCode: 1001,
        deviceAbis: ['riscv64'],
      );
      expect(plan.kind, UpdatePlanKind.full);
      expect(plan.abiUpdate, isNull);
    });
  });
}
