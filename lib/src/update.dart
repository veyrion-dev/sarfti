library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// Manual, user-initiated delta updates (ApkDiffPatch).
///
/// The app is offline by default: nothing here runs until the user taps
/// "check for updates" in Settings. The update manifest is a JSON file
/// published as a GitHub Release asset; it lists, per ABI, the full APK
/// and (when available) a small patch from the previous release APK of
/// the same ABI. A patch is only used when it matches the installed
/// versionCode and ABI exactly, its SHA-256 verifies, and the
/// reconstructed APK's SHA-256, package name, versionCode and signing
/// certificate all match what the manifest and the installed app say.
/// Every failure falls back to downloading the full APK, which is
/// verified the same way before the system installer is offered.
/// Nothing is ever installed silently.

/// Manifest URL embedded at release time. It is empty until the GitHub
/// repository exists; the Settings UI then reports updates as not
/// configured instead of guessing a URL.
const String kUpdateManifestUrl = String.fromEnvironment(
  'SARFTI_UPDATE_MANIFEST_URL',
);

class UpdateArtifact {
  const UpdateArtifact({
    required this.url,
    required this.sizeBytes,
    required this.sha256,
  });

  final String url;
  final int sizeBytes;
  final String sha256;

  factory UpdateArtifact.fromJson(Map<String, dynamic> j) {
    final url = j['url'] as String? ?? '';
    final size = (j['size'] as num?)?.toInt() ?? 0;
    final hash = (j['sha256'] as String? ?? '').toLowerCase();
    if (!url.startsWith('https://') ||
        size <= 0 ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(hash)) {
      throw const FormatException('invalid update artifact');
    }
    return UpdateArtifact(url: url, sizeBytes: size, sha256: hash);
  }
}

class AbiUpdate {
  const AbiUpdate({
    required this.abi,
    required this.versionCode,
    required this.fullApk,
    this.patch,
    this.patchFromVersionCode,
  });

  final String abi;
  final int versionCode;
  final UpdateArtifact fullApk;

  /// Delta patch from [patchFromVersionCode] (same ABI) to this release.
  final UpdateArtifact? patch;
  final int? patchFromVersionCode;
}

class UpdateManifest {
  const UpdateManifest({
    required this.version,
    required this.minSupportedVersionCode,
    required this.notesAr,
    required this.notesEn,
    required this.abis,
  });

  final String version;

  /// Installs older than this must take the full APK (no patch path).
  final int minSupportedVersionCode;
  final String notesAr;
  final String notesEn;
  final Map<String, AbiUpdate> abis;

  factory UpdateManifest.fromJson(Map<String, dynamic> j) {
    final version = j['version'] as String? ?? '';
    final rawAbis = j['abis'];
    if (version.isEmpty || rawAbis is! Map) {
      throw const FormatException('invalid update manifest');
    }
    final abis = <String, AbiUpdate>{};
    rawAbis.forEach((key, value) {
      if (value is! Map) throw const FormatException('invalid abi entry');
      final entry = value.cast<String, dynamic>();
      final versionCode = (entry['versionCode'] as num?)?.toInt() ?? 0;
      if (versionCode <= 0 || entry['fullApk'] is! Map) {
        throw const FormatException('invalid abi entry');
      }
      final patchJson = entry['patch'];
      abis['$key'] = AbiUpdate(
        abi: '$key',
        versionCode: versionCode,
        fullApk: UpdateArtifact.fromJson(
          (entry['fullApk'] as Map).cast<String, dynamic>(),
        ),
        patch: patchJson is Map
            ? UpdateArtifact.fromJson(patchJson.cast<String, dynamic>())
            : null,
        patchFromVersionCode: (entry['patchFromVersionCode'] as num?)?.toInt(),
      );
    });
    if (abis.isEmpty) throw const FormatException('manifest has no abis');
    final notes = j['releaseNotes'];
    return UpdateManifest(
      version: version,
      minSupportedVersionCode:
          (j['minSupportedVersionCode'] as num?)?.toInt() ?? 0,
      notesAr: notes is Map ? '${notes['ar'] ?? ''}' : '',
      notesEn: notes is Map ? '${notes['en'] ?? ''}' : '',
      abis: abis,
    );
  }

  static UpdateManifest parse(String text) =>
      UpdateManifest.fromJson(jsonDecode(text) as Map<String, dynamic>);
}

enum UpdatePlanKind { upToDate, patch, full }

class UpdatePlan {
  const UpdatePlan(this.kind, {this.abiUpdate, this.reason = ''});
  final UpdatePlanKind kind;
  final AbiUpdate? abiUpdate;

  /// Machine-readable reason a patch was not chosen (for messages/tests).
  final String reason;
}

/// Chooses patch vs full APK. [deviceAbis] is the device's supported ABI
/// list in preference order; the first ABI present in the manifest wins.
/// A patch requires an exact installed-versionCode and ABI match.
UpdatePlan planUpdate(
  UpdateManifest manifest, {
  required int installedVersionCode,
  required List<String> deviceAbis,
}) {
  AbiUpdate? chosen;
  for (final abi in deviceAbis) {
    chosen = manifest.abis[abi];
    if (chosen != null) break;
  }
  if (chosen == null) {
    return const UpdatePlan(UpdatePlanKind.full, reason: 'no-matching-abi');
  }
  if (chosen.versionCode <= installedVersionCode) {
    return UpdatePlan(
      UpdatePlanKind.upToDate,
      abiUpdate: chosen,
      reason: 'not-newer',
    );
  }
  if (installedVersionCode < manifest.minSupportedVersionCode) {
    return UpdatePlan(
      UpdatePlanKind.full,
      abiUpdate: chosen,
      reason: 'below-min-supported',
    );
  }
  if (chosen.patch == null || chosen.patchFromVersionCode == null) {
    return UpdatePlan(
      UpdatePlanKind.full,
      abiUpdate: chosen,
      reason: 'no-patch',
    );
  }
  if (chosen.patchFromVersionCode != installedVersionCode) {
    return UpdatePlan(
      UpdatePlanKind.full,
      abiUpdate: chosen,
      reason: 'patch-version-mismatch',
    );
  }
  return UpdatePlan(UpdatePlanKind.patch, abiUpdate: chosen);
}

class InstalledInfo {
  const InstalledInfo({
    required this.packageName,
    required this.versionCode,
    required this.abis,
    required this.sourceDir,
    required this.certSha256,
  });

  final String packageName;
  final int versionCode;
  final List<String> abis;
  final String sourceDir;
  final String certSha256;
}

/// Platform side (MainActivity): installed-app info, native ApkPatch,
/// APK archive verification and the system installer intent.
class UpdatePlatform {
  static const _channel = MethodChannel('dev.ahmed.sarfti/update');

  static Future<InstalledInfo> installedInfo() async {
    final r = await _channel.invokeMapMethod<String, Object?>('installedInfo');
    if (r == null) throw StateError('installedInfo unavailable');
    return InstalledInfo(
      packageName: r['packageName'] as String? ?? '',
      versionCode: (r['versionCode'] as num?)?.toInt() ?? 0,
      abis: (r['abis'] as List?)?.map((e) => '$e').toList() ?? const [],
      sourceDir: r['sourceDir'] as String? ?? '',
      certSha256: (r['certSha256'] as String? ?? '').toLowerCase(),
    );
  }

  /// Applies an ApkDiffPatch patch natively. Returns 0 on success.
  /// Throws [PlatformException] when the native patch library is not
  /// bundled in this build; callers fall back to the full APK.
  static Future<int> patchApk({
    required String oldApkPath,
    required String patchPath,
    required String outPath,
  }) async {
    final code = await _channel.invokeMethod<int>('patchApk', {
      'oldApkPath': oldApkPath,
      'patchPath': patchPath,
      'outPath': outPath,
    });
    return code ?? -1;
  }

  /// Reads package name, versionCode and signing-cert SHA-256 of an APK
  /// file without installing it.
  static Future<InstalledInfo> inspectApk(String path) async {
    final r = await _channel.invokeMapMethod<String, Object?>('inspectApk', {
      'path': path,
    });
    if (r == null) throw StateError('inspectApk unavailable');
    return InstalledInfo(
      packageName: r['packageName'] as String? ?? '',
      versionCode: (r['versionCode'] as num?)?.toInt() ?? 0,
      abis: const [],
      sourceDir: path,
      certSha256: (r['certSha256'] as String? ?? '').toLowerCase(),
    );
  }

  static Future<bool> canInstall() async =>
      await _channel.invokeMethod<bool>('canInstall') ?? false;

  static Future<void> openInstallSettings() =>
      _channel.invokeMethod<void>('openInstallSettings');

  /// Hands a verified APK to the system installer (user confirms there).
  static Future<void> installApk(String path) =>
      _channel.invokeMethod<void>('installApk', {'path': path});

  static Future<int> freeBytes() async =>
      await _channel.invokeMethod<int>('freeBytes') ?? 0;
}

class UpdateFailure implements Exception {
  const UpdateFailure(this.code);
  final String code;
  @override
  String toString() => 'UpdateFailure($code)';
}

Future<String> _sha256OfFile(File file) async {
  final digest = await sha256.bind(file.openRead()).first;
  return digest.toString();
}

/// Downloads [artifact] to [file] and verifies size + SHA-256.
/// Throws [UpdateFailure] on any mismatch; partial files are removed.
Future<File> downloadVerified(
  UpdateArtifact artifact,
  File file, {
  void Function(int received, int total)? onProgress,
}) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 20)
    ..userAgent = 'Sarfti-Updater';
  try {
    final request = await client.getUrl(Uri.parse(artifact.url));
    final response = await request.close();
    if (response.statusCode != 200) {
      throw UpdateFailure('http-${response.statusCode}');
    }
    var received = 0;
    final sink = file.openWrite();
    try {
      await for (final chunk in response) {
        received += chunk.length;
        if (received > artifact.sizeBytes) {
          throw const UpdateFailure('size-mismatch');
        }
        sink.add(chunk);
        onProgress?.call(received, artifact.sizeBytes);
      }
    } finally {
      await sink.close();
    }
    if (received != artifact.sizeBytes) {
      throw const UpdateFailure('size-mismatch');
    }
    if (await _sha256OfFile(file) != artifact.sha256) {
      throw const UpdateFailure('hash-mismatch');
    }
    return file;
  } catch (_) {
    if (await file.exists()) await file.delete();
    rethrow;
  } finally {
    client.close(force: true);
  }
}

Future<UpdateManifest> fetchManifest(String url) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 20)
    ..userAgent = 'Sarfti-Updater';
  try {
    final request = await client.getUrl(Uri.parse(url));
    final response = await request.close();
    if (response.statusCode != 200) {
      throw UpdateFailure('http-${response.statusCode}');
    }
    final text = await response.transform(utf8.decoder).join();
    if (text.length > 1024 * 1024) {
      throw const UpdateFailure('manifest-too-large');
    }
    return UpdateManifest.parse(text);
  } on FormatException {
    throw const UpdateFailure('bad-manifest');
  } finally {
    client.close(force: true);
  }
}

/// Verifies a candidate APK file against the manifest entry and the
/// installed app: SHA-256, package name, versionCode, signing cert.
Future<void> verifyCandidateApk(
  File file,
  AbiUpdate entry,
  InstalledInfo installed,
) async {
  if (await _sha256OfFile(file) != entry.fullApk.sha256) {
    throw const UpdateFailure('hash-mismatch');
  }
  final info = await UpdatePlatform.inspectApk(file.path);
  if (info.packageName != installed.packageName) {
    throw const UpdateFailure('package-mismatch');
  }
  if (info.versionCode != entry.versionCode) {
    throw const UpdateFailure('version-mismatch');
  }
  if (info.certSha256.isEmpty || info.certSha256 != installed.certSha256) {
    throw const UpdateFailure('signature-mismatch');
  }
}

/// Runs the download/reconstruct/verify pipeline for [plan] and returns
/// the verified APK file ready for the system installer. A patch plan
/// that fails at any step transparently retries as a full download;
/// [onFallback] is notified with the failure code so the UI can explain.
Future<File> prepareUpdateApk(
  UpdatePlan plan,
  InstalledInfo installed, {
  void Function(int received, int total)? onProgress,
  void Function(String code)? onFallback,
}) async {
  final entry = plan.abiUpdate;
  if (entry == null || plan.kind == UpdatePlanKind.upToDate) {
    throw const UpdateFailure('nothing-to-install');
  }
  final dir = Directory(
    '${(await getApplicationSupportDirectory()).path}/updates',
  );
  await dir.create(recursive: true);
  final outFile = File('${dir.path}/sarfti-${entry.abi}.apk');

  final free = await UpdatePlatform.freeBytes();
  if (free > 0 && free < entry.fullApk.sizeBytes * 2) {
    throw const UpdateFailure('low-storage');
  }

  if (plan.kind == UpdatePlanKind.patch && entry.patch != null) {
    try {
      final patchFile = File('${dir.path}/sarfti-${entry.abi}.patch');
      await downloadVerified(entry.patch!, patchFile, onProgress: onProgress);
      final code = await UpdatePlatform.patchApk(
        oldApkPath: installed.sourceDir,
        patchPath: patchFile.path,
        outPath: outFile.path,
      );
      if (code != 0) throw UpdateFailure('patch-failed-$code');
      await verifyCandidateApk(outFile, entry, installed);
      return outFile;
    } on UpdateFailure catch (e) {
      onFallback?.call(e.code);
    } on PlatformException catch (e) {
      onFallback?.call(e.code);
    } on SocketException {
      onFallback?.call('network');
    }
    if (await outFile.exists()) await outFile.delete();
  }

  await downloadVerified(entry.fullApk, outFile, onProgress: onProgress);
  await verifyCandidateApk(outFile, entry, installed);
  return outFile;
}
