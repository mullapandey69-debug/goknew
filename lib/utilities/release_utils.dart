/// Extracts the dotted numeric version from a release tag such as `v10.7.0`
/// or `1.1`. Returns null when the tag has no version number.
String? versionFromReleaseTag(String? tag) {
  return RegExp(r'\d+(?:\.\d+)*').firstMatch(tag ?? '')?.group(0);
}

/// The CPU family of a `uname -m` value: `arm64`, `arm`, `x86_64` or `x86`.
String? cpuFamily(String unameMachine) {
  final machine = unameMachine.trim().toLowerCase();
  if (machine == 'aarch64' || machine == 'arm64') return 'arm64';
  if (machine.startsWith('arm')) return 'arm';
  if (machine == 'x86_64' || machine == 'amd64') return 'x86_64';
  if (machine == 'i386' || machine == 'i686' || machine == 'x86') return 'x86';
  return null;
}

String? _assetFamily(String assetName) {
  final name = assetName.toLowerCase();
  if (name.contains('arm64') ||
      name.contains('v8a') ||
      name.contains('aarch64')) {
    return 'arm64';
  }
  if (name.contains('armeabi') ||
      name.contains('v7a') ||
      name.contains('armv7')) {
    return 'arm';
  }
  if (name.contains('x86_64') || name.contains('x64')) return 'x86_64';
  if (name.contains('x86')) return 'x86';
  return null;
}

/// Picks the APK to download from a GitHub release's `assets`.
///
/// An APK built for [cpuArchitecture] (a `uname -m` value) wins, then an APK
/// that is not tied to one CPU, then the first APK. Assets that are not an
/// `.apk` with an https download URL are ignored. Returns null if none fit.
Map<String, dynamic>? selectApkAsset(
  Iterable<dynamic> assets, {
  required String cpuArchitecture,
}) {
  final apks = <Map<String, dynamic>>[];
  for (final asset in assets) {
    if (asset is! Map) continue;
    final name = asset['name']?.toString().toLowerCase() ?? '';
    final url = asset['browser_download_url']?.toString() ?? '';
    if (name.endsWith('.apk') && url.startsWith('https://')) {
      apks.add(Map<String, dynamic>.from(asset));
    }
  }
  if (apks.isEmpty) return null;

  final family = cpuFamily(cpuArchitecture);
  for (final apk in apks) {
    if (family != null && _assetFamily(apk['name'].toString()) == family) {
      return apk;
    }
  }
  for (final apk in apks) {
    if (_assetFamily(apk['name'].toString()) == null) return apk;
  }
  return apks.first;
}

/// Whether [latestVersion] is newer than [appVersion] (dotted numbers).
bool isLatestVersionHigher(String appVersion, String latestVersion) {
  final parsedAppVersion = appVersion.split('.');
  final parsedAppLatestVersion = latestVersion.split('.');
  final length = parsedAppVersion.length > parsedAppLatestVersion.length
      ? parsedAppVersion.length
      : parsedAppLatestVersion.length;
  for (var i = 0; i < length; i++) {
    final value1 = i < parsedAppVersion.length
        ? int.tryParse(parsedAppVersion[i]) ?? 0
        : 0;
    final value2 = i < parsedAppLatestVersion.length
        ? int.tryParse(parsedAppLatestVersion[i]) ?? 0
        : 0;
    if (value2 > value1) {
      return true;
    } else if (value2 < value1) {
      return false;
    }
  }

  return false;
}
