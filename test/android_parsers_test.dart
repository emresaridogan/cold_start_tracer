import 'package:cold_start_tracer/src/cli/android_adb.dart';
import 'package:cold_start_tracer/src/cli/android_project.dart';
import 'package:cold_start_tracer/src/export/cold_start_benchmark_report.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ADB parsers', () {
    test(
      'parseAdbDevicesOutput extracts ready, offline, and unauthorized devices',
      () {
        const output = '''
* daemon not running; starting now at tcp:5037
* daemon started successfully
List of devices attached
emulator-5554          device product:sdk_gphone64_arm64 model:sdk_gphone64_arm64 device:emu64a transport_id:1
3A191FDH2004YZ         device usb:1-1 product:shiba model:Pixel_8 device:shiba transport_id:2
R5CR123456X            unauthorized transport_id:3
''';
        final devices = parseAdbDevicesOutput(output);
        expect(devices, hasLength(3));
        expect(devices[0].serial, 'emulator-5554');
        expect(devices[0].isReady, isTrue);
        expect(devices[1].model, 'Pixel 8');
        expect(devices[2].isReady, isFalse);
      },
    );

    test(
      'parseAdbGetpropOutput and buildEnvironmentFromProps detect emulator vs device',
      () {
        const pixelProps = '''
[ro.product.manufacturer]: [Google]
[ro.product.model]: [Pixel 8]
[ro.build.version.release]: [15]
[ro.build.version.sdk]: [35]
[ro.product.cpu.abi]: [arm64-v8a]
[ro.kernel.qemu]: [0]
''';
        final env = buildEnvironmentFromProps(
          serial: '3A191FDH2004YZ',
          props: parseAdbGetpropOutput(pixelProps),
          buildMode: ColdStartBuildMode.release,
          packageName: 'com.example.app',
        );
        expect(env.deviceDisplayName, 'Google Pixel 8');
        expect(env.apiLevel, 35);
        expect(env.isEmulator, isFalse);

        final emuEnv = buildEnvironmentFromProps(
          serial: 'emulator-5554',
          props: const {
            'ro.kernel.qemu': '1',
            'ro.product.model': 'sdk_gphone',
          },
          buildMode: ColdStartBuildMode.debug,
        );
        expect(emuEnv.isEmulator, isTrue);
      },
    );

    test('parseAmStartOutput handles success and errors', () {
      const okOut = '''
Starting: Intent { cmp=com.example.app/.MainActivity }
Status: ok
LaunchState: COLD
Activity: com.example.app/.MainActivity
TotalTime: 612
WaitTime: 629
Complete
''';
      final ok = parseAmStartOutput(okOut);
      expect(ok.isOk, isTrue);
      expect(ok.launchState, 'COLD');
      expect(ok.totalTimeMs, 612);
      expect(ok.waitTimeMs, 629);

      const errOut = '''
Starting: Intent { cmp=com.example.app/.Missing }
Error type 3
Error: Activity class {com.example.app/com.example.app.Missing} does not exist.
''';
      final err = parseAmStartOutput(errOut);
      expect(err.isOk, isFalse);
      expect(err.error, contains('does not exist'));
    });

    test('parseDisplayedLine parses milliseconds and seconds+milliseconds', () {
      expect(
        parseDisplayedLine(
          'I/ActivityTaskManager: Displayed com.example.app/.MainActivity: +612ms',
          packageName: 'com.example.app',
        ),
        612,
      );
      expect(
        parseDisplayedLine(
          'I/ActivityTaskManager: Displayed com.example.app/.MainActivity for user 0: +1s234ms',
          packageName: 'com.example.app',
        ),
        1234,
      );
      expect(
        parseDisplayedLine(
          'I/ActivityTaskManager: Displayed com.other.app/.MainActivity: +400ms',
          packageName: 'com.example.app',
        ),
        isNull,
      );
    });

    test('parseFullyDrawnLine parses Android Fully drawn OS TTFD lines', () {
      expect(
        parseFullyDrawnLine(
          'I/ActivityTaskManager: Fully drawn com.example.app/.MainActivity: +845ms',
          packageName: 'com.example.app',
        ),
        845,
      );
      expect(
        parseFullyDrawnLine(
          'I/ActivityTaskManager: Fully drawn com.example.app/.MainActivity for user 0: +1s420ms',
          packageName: 'com.example.app',
        ),
        1420,
      );
      expect(
        parseFullyDrawnLine(
          'I/ActivityTaskManager: Fully drawn com.other.app/.MainActivity: +900ms',
          packageName: 'com.example.app',
        ),
        isNull,
      );
    });

    test('parseResolvedActivityOutput extracts component line', () {
      const output = '''
priority=0 preferredOrder=0 match=0x108000 specificIndex=-1 isDefault=true
com.example.app/.MainActivity
''';
      expect(
        parseResolvedActivityOutput(output),
        'com.example.app/.MainActivity',
      );
    });
  });

  group('Android project parsers', () {
    test('parseFlutterBuildApkPath extracts APK path', () {
      const out =
          'Running Gradle task \'assembleRelease\'...\n'
          '✓ Built build/app/outputs/flutter-apk/app-release.apk (18.4MB)';
      expect(
        parseFlutterBuildApkPath(out),
        'build/app/outputs/flutter-apk/app-release.apk',
      );
    });

    test('parseAapt2Badging extracts package and launchable activity', () {
      const badging = '''
package: name='com.example.shop.staging' versionCode='42' versionName='2.1.0'
sdkVersion:'24'
launchable-activity: name='com.example.shop.MainActivity'  label='Shop' icon=''
''';
      final id = parseAapt2Badging(badging);
      expect(id.packageName, 'com.example.shop.staging');
      expect(id.activityName, 'com.example.shop.MainActivity');
      expect(
        id.componentName,
        'com.example.shop.staging/com.example.shop.MainActivity',
      );
    });

    test('parseGradleApplicationId handles Groovy, Kotlin DSL and flavors', () {
      const kts = '''
android {
    defaultConfig {
        applicationId = "com.example.app"
    }
    productFlavors {
        create("staging") {
            applicationIdSuffix = ".staging"
        }
        create("prod") {
            applicationId = "com.example.prod"
        }
    }
}
''';
      expect(parseGradleApplicationId(kts), 'com.example.app');
      expect(
        parseGradleApplicationId(kts, flavor: 'staging'),
        'com.example.app.staging',
      );
      expect(parseGradleApplicationId(kts, flavor: 'prod'), 'com.example.prod');
    });

    test('parseManifestLauncherActivity finds MAIN + LAUNCHER activity', () {
      const xml = '''
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
  <application>
    <activity android:name=".HelperActivity" />
    <activity android:name=".MainActivity" android:exported="true">
      <intent-filter>
        <action android:name="android.intent.action.MAIN"/>
        <category android:name="android.intent.category.LAUNCHER"/>
      </intent-filter>
    </activity>
  </application>
</manifest>
''';
      expect(parseManifestLauncherActivity(xml), '.MainActivity');
    });
  });
}
