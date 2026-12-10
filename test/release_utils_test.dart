import 'package:flutter_test/flutter_test.dart';
import 'package:musify/constants/sponsor.dart';
import 'package:musify/utilities/release_utils.dart';

Map<String, String> _asset(String name, [String? url]) => {
  'name': name,
  'browser_download_url':
      url ?? 'https://github.com/o/r/releases/download/v1/$name',
};

void main() {
  group('versionFromReleaseTag', () {
    test('reads the number from common tag styles', () {
      expect(versionFromReleaseTag('v10.7.0'), '10.7.0');
      expect(versionFromReleaseTag('V1.1'), '1.1');
      expect(versionFromReleaseTag('2.0.1'), '2.0.1');
      expect(versionFromReleaseTag('Release 3.4.5-beta'), '3.4.5');
    });

    test('returns null when there is no number', () {
      expect(versionFromReleaseTag(null), isNull);
      expect(versionFromReleaseTag(''), isNull);
      expect(versionFromReleaseTag('nightly'), isNull);
    });
  });

  group('isLatestVersionHigher', () {
    test('detects newer versions', () {
      expect(isLatestVersionHigher('10.6.0', '10.7.0'), isTrue);
      expect(isLatestVersionHigher('10.6.0', '11'), isTrue);
      expect(isLatestVersionHigher('1.1', '1.1.1'), isTrue);
    });

    test('ignores the same or older versions', () {
      expect(isLatestVersionHigher('10.6.0', '10.6.0'), isFalse);
      expect(isLatestVersionHigher('10.6.0', '10.6'), isFalse);
      expect(isLatestVersionHigher('10.6.0', '1.1'), isFalse);
    });

    test('does not throw on malformed versions', () {
      expect(isLatestVersionHigher('10.6.0', '10.x.1'), isFalse);
    });
  });

  group('cpuFamily', () {
    test('maps uname values', () {
      expect(cpuFamily('aarch64\n'), 'arm64');
      expect(cpuFamily('armv8l'), 'arm');
      expect(cpuFamily('armv7l'), 'arm');
      expect(cpuFamily('x86_64'), 'x86_64');
      expect(cpuFamily('i686'), 'x86');
      expect(cpuFamily('riscv64'), isNull);
    });
  });

  group('selectApkAsset', () {
    test('uses the only APK, whatever its name', () {
      final asset = selectApkAsset([
        _asset('bytesmusicv1.apk'),
      ], cpuArchitecture: 'aarch64');
      expect(asset?['name'], 'bytesmusicv1.apk');
    });

    test('prefers the APK built for the device CPU', () {
      final assets = [
        _asset('BytesMusic-universal.apk'),
        _asset('BytesMusic-armeabi-v7a.apk'),
        _asset('BytesMusic-arm64-v8a.apk'),
      ];
      expect(
        selectApkAsset(assets, cpuArchitecture: 'aarch64')?['name'],
        'BytesMusic-arm64-v8a.apk',
      );
      expect(
        selectApkAsset(assets, cpuArchitecture: 'armv7l')?['name'],
        'BytesMusic-armeabi-v7a.apk',
      );
    });

    test('falls back to an APK that is not tied to one CPU', () {
      final assets = [
        _asset('BytesMusic-armeabi-v7a.apk'),
        _asset('BytesMusic.apk'),
      ];
      expect(
        selectApkAsset(assets, cpuArchitecture: 'aarch64')?['name'],
        'BytesMusic.apk',
      );
    });

    test('ignores files that are not downloadable APKs', () {
      final assets = [
        _asset('notes.zip'),
        _asset('BytesMusic.apk.sha256'),
        _asset('BytesMusic.apk', 'http://insecure.example/BytesMusic.apk'),
        'not a map',
      ];
      expect(selectApkAsset(assets, cpuArchitecture: 'aarch64'), isNull);
      expect(selectApkAsset(const [], cpuArchitecture: 'aarch64'), isNull);
    });
  });

  test('sponsor link is a UPI payment link for the founder', () {
    final uri = Uri.parse(sponsorUpiUrl);
    expect(uri.scheme, 'upi');
    expect(uri.host, 'pay');
    expect(uri.queryParameters['pa'], '9902063676@ibl');
    expect(uri.queryParameters['pn'], 'SHIVEK UPADHYAY');
    expect(uri.queryParameters['cu'], 'INR');
  });
}
