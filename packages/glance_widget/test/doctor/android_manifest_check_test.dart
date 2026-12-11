import 'package:flutter_test/flutter_test.dart';
import 'package:glance_widget/src/doctor/android_manifest_check.dart';
import 'package:glance_widget/src/doctor/doctor_finding.dart';

/// Since 2.1 the plugin declares its receivers itself. An app that still
/// declares them merges with the plugin's copy; what can still go wrong is the
/// app's copy overriding it badly, and that fails silently: the widget never
/// appears in the picker.
///
/// The checks scan text rather than parse XML, so they are written to say
/// "could not tell" rather than invent a problem. A diagnostic that cries wolf
/// is worse than no diagnostic.
void main() {
  const goodReceiver = '''
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
  <application>
    <receiver
        android:name="dev.glance.widget.android.templates.SimpleWidgetReceiver"
        android:exported="true">
      <intent-filter>
        <action android:name="android.appwidget.action.APPWIDGET_UPDATE" />
      </intent-filter>
      <meta-data
          android:name="android.appwidget.provider"
          android:resource="@xml/simple_widget_info" />
    </receiver>
  </application>
</manifest>
''';

  bool isProblem(DoctorFinding f) => f.severity != DoctorSeverity.info;

  group('a 2.0-style manifest that declares its own receivers', () {
    test('is reported as information, with no problems', () {
      final findings = checkAndroidManifest(
        manifest: goodReceiver,
        widgetInfoResources: {'simple_widget_info'},
      );

      expect(findings.where(isProblem), isEmpty);
      expect(findings.single.title, contains('still declares'));
    });

    test('survives single quotes and reordered attributes', () {
      final findings = checkAndroidManifest(
        manifest: goodReceiver
            .replaceAll('"', "'")
            .replaceAll(
              "android:name='dev.glance.widget.android.templates.SimpleWidgetReceiver'\n        android:exported='true'",
              "android:exported='true'\n        android:name='dev.glance.widget.android.templates.SimpleWidgetReceiver'",
            ),
        widgetInfoResources: {'simple_widget_info'},
      );

      expect(findings.where(isProblem), isEmpty);
    });

    test('may leave out exported, the filter and the meta-data: the plugin '
        'supplies them', () {
      final findings = checkAndroidManifest(
        manifest: goodReceiver
            .replaceAll('\n        android:exported="true"', '')
            .replaceAll(
              '<action android:name="android.appwidget.action.APPWIDGET_UPDATE" />',
              '',
            )
            .replaceAll(RegExp(r'<meta-data[\s\S]*?/>'), ''),
        widgetInfoResources: <String>{},
      );

      expect(findings.where(isProblem), isEmpty);
    });

    test('may point at a widget info file only the plugin has', () {
      final findings = checkAndroidManifest(
        manifest: goodReceiver,
        widgetInfoResources: <String>{},
      );

      expect(findings.where(isProblem), isEmpty);
    });
  });

  test('flags exported set to false: the app overrides the plugin', () {
    // Installs, but the launcher cannot see the receiver, so the widget never
    // reaches the picker.
    final findings = checkAndroidManifest(
      manifest: goodReceiver.replaceAll(
        'android:exported="true"',
        'android:exported="false"',
      ),
      widgetInfoResources: {'simple_widget_info'},
    );

    final problem = findings.where(isProblem).single;
    expect(problem.severity, DoctorSeverity.error);
    expect(problem.title, contains('exported'));
  });

  test('flags a receiver pointing at an xml file that exists nowhere', () {
    final findings = checkAndroidManifest(
      manifest: goodReceiver.replaceAll(
        '@xml/simple_widget_info',
        '@xml/my_widget_info',
      ),
      widgetInfoResources: <String>{},
    );

    final problem = findings.where(isProblem).single;
    expect(problem.severity, DoctorSeverity.error);
    expect(problem.title, contains('my_widget_info'));
  });

  test('mentions an unused widget info file, but only as a warning', () {
    // Harmless, and usually means a receiver was deleted and the xml was not.
    final findings = checkAndroidManifest(
      manifest: goodReceiver,
      widgetInfoResources: {'simple_widget_info', 'old_thing_info'},
    );

    final problem = findings.where(isProblem).single;
    expect(problem.severity, DoctorSeverity.warning);
    expect(problem.title, contains('old_thing_info'));
  });

  test('a file named like a plugin one is an override, not unused', () {
    final findings = checkAndroidManifest(
      manifest: goodReceiver,
      widgetInfoResources: {'simple_widget_info', 'list_widget_info'},
    );

    expect(findings.where(isProblem), isEmpty);
  });

  test('no receiver at all is the 2.1 setup: information, not an error', () {
    final findings = checkAndroidManifest(
      manifest: '<manifest><application></application></manifest>',
      widgetInfoResources: <String>{},
    );

    expect(findings.single.severity, DoctorSeverity.info);
    expect(findings.single.title, contains('glance_widget_android'));
  });

  test('ignores receivers that have nothing to do with this plugin', () {
    final findings = checkAndroidManifest(
      manifest:
          '''
<manifest>
  <application>
    <receiver android:name="com.example.SomeOtherReceiver" android:exported="false" />
    $goodReceiver
  </application>
</manifest>
''',
      widgetInfoResources: {'simple_widget_info'},
    );

    expect(findings.where(isProblem), isEmpty);
  });

  test('a commented-out receiver does not count as declared', () {
    final findings = checkAndroidManifest(
      manifest:
          '<manifest><application><!--$goodReceiver--></application></manifest>',
      widgetInfoResources: <String>{},
    );

    expect(findings.single.title, contains('glance_widget_android'));
  });
}
