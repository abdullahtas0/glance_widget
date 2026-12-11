import 'package:glance_widget/src/doctor/doctor_finding.dart';

/// Reads an `AndroidManifest.xml` and reports what will stop a widget working.
///
/// Since 2.1 the receivers live in the plugin's manifest, so an app with none
/// is set up correctly. An app that still declares them (the 2.0 setup) merges
/// with the plugin's declaration; what can still go wrong is the app's copy
/// overriding it badly -- `exported="false"`, or a provider file that exists
/// nowhere. Both fail quietly: the widget never reaches the picker.
///
/// This scans text rather than parsing XML, so the package does not have to
/// drag an XML parser into every app that depends on it. The trade is that it
/// can be defeated by unusual formatting -- so it is written to stay silent
/// when it cannot tell, never to guess. A diagnostic that cries wolf costs more
/// than no diagnostic.
///
/// [widgetInfoResources] is the set of file names, without the `.xml`, found in
/// `android/app/src/main/res/xml/`.
List<DoctorFinding> checkAndroidManifest({
  required String manifest,
  required Set<String> widgetInfoResources,
}) {
  final source = _withoutComments(manifest);
  final receivers = _findGlanceReceivers(source);

  if (receivers.isEmpty) {
    return const [
      DoctorFinding(
        severity: DoctorSeverity.info,
        title: 'Widget receivers come from glance_widget_android',
        detail:
            "Since 2.1 every template is declared in the plugin's own manifest "
            'and merged into the app, so AndroidManifest.xml needs no '
            'receivers. To hide a template from the picker, set its '
            'glance_enable_<template> bool to false in res/values.',
      ),
    ];
  }

  final findings = <DoctorFinding>[
    const DoctorFinding(
      severity: DoctorSeverity.info,
      title: 'AndroidManifest.xml still declares widget receivers',
      detail:
          'The plugin declares them itself since 2.1 and the two merge, so '
          'this works. The <receiver> entries can be removed; keep your own '
          "res/xml/..._widget_info.xml only to override the plugin's.",
    ),
  ];
  final referenced = <String>{};

  for (final receiver in receivers) {
    findings.addAll(_checkReceiver(receiver, widgetInfoResources));
    final resource = receiver.providerResource;
    if (resource != null) referenced.add(resource);
  }

  // A file named like one the plugin ships overrides the plugin's copy, so it
  // is in use even when no receiver here names it.
  for (final unused
      in widgetInfoResources
          .difference(referenced)
          .difference(pluginWidgetInfoResources)) {
    findings.add(
      DoctorFinding(
        severity: DoctorSeverity.warning,
        title: 'res/xml/$unused.xml is not referenced by any receiver',
        detail:
            'Harmless, but it usually means a receiver was removed and its '
            'widget info file was left behind. Delete the file, or add the '
            'receiver that was meant to use it.',
      ),
    );
  }

  return findings;
}

/// The widget info files glance_widget_android ships, without `.xml`.
///
/// An app's receiver may point at any of these without having its own copy.
const Set<String> pluginWidgetInfoResources = {
  'simple_widget_info',
  'progress_widget_info',
  'list_widget_info',
  'calendar_widget_info',
  'image_widget_info',
  'chart_widget_info',
  'gauge_widget_info',
};

/// What is still wrong with a receiver the app declares itself.
///
/// The plugin's declaration supplies `exported`, the update filter and the
/// provider meta-data, and the merger adds whatever the app's copy leaves out.
/// What it cannot fix is the app's copy saying something different.
List<DoctorFinding> _checkReceiver(
  _Receiver receiver,
  Set<String> widgetInfoResources,
) {
  final findings = <DoctorFinding>[];
  final name = receiver.simpleName;

  if (receiver.exported == false) {
    findings.add(
      DoctorFinding(
        severity: DoctorSeverity.error,
        title: '$name has android:exported="false"',
        detail:
            "The app's attribute wins over the plugin's, and the launcher "
            'cannot see a receiver it is not allowed to start, so the widget '
            'never reaches the picker. Set it to true or remove the receiver.',
      ),
    );
  }

  final resource = receiver.providerResource;
  if (resource != null &&
      !widgetInfoResources.contains(resource) &&
      !pluginWidgetInfoResources.contains(resource)) {
    findings.add(
      DoctorFinding(
        severity: DoctorSeverity.error,
        title: '$name points at @xml/$resource, which does not exist',
        detail:
            'Create android/app/src/main/res/xml/$resource.xml, or drop the '
            "meta-data to use the plugin's. The build may succeed and the "
            'widget will be missing from the picker.',
      ),
    );
  }

  return findings;
}

/// Removes `<!-- ... -->` so a commented-out receiver does not read as one that
/// is configured. Forgetting to uncomment one is a quiet way to lose a widget.
String _withoutComments(String xml) =>
    xml.replaceAll(RegExp(r'<!--[\s\S]*?-->'), '');

/// A self-closing `<receiver ... />` and a `<receiver> ... </receiver>` block
/// need different endings. Accepting `/>` as an ending for both stops at the
/// first `<action ... />` inside the block and cuts the body in half, which
/// made the meta-data look absent on a perfectly good manifest. The first
/// branch cannot cross a `>`, so it only ever matches the self-closing form.
final RegExp _receiverPattern = RegExp(
  r'<receiver\b(?:([^>]*?)/>|([\s\S]*?)</receiver>)',
  multiLine: true,
);

/// Matches the receivers this plugin ships. Someone else's receiver in the same
/// manifest is not ours to have an opinion about.
final RegExp _glanceReceiverName = RegExp(
  r'''android:name\s*=\s*["']((?:dev\.glance\.widget\.android\.templates\.)?(\w+WidgetReceiver))["']''',
);

List<_Receiver> _findGlanceReceivers(String source) {
  final receivers = <_Receiver>[];
  for (final match in _receiverPattern.allMatches(source)) {
    final body = match.group(1) ?? match.group(2)!;
    final nameMatch = _glanceReceiverName.firstMatch(body);
    if (nameMatch == null) continue;
    if (!nameMatch
        .group(1)!
        .startsWith('dev.glance.widget.android.templates.')) {
      continue;
    }
    receivers.add(_Receiver(simpleName: nameMatch.group(2)!, body: body));
  }
  return receivers;
}

class _Receiver {
  _Receiver({required this.simpleName, required this.body});

  final String simpleName;
  final String body;

  /// `null` when the attribute is absent, which is a different problem from it
  /// being present and false.
  bool? get exported {
    final match = RegExp(
      r'''android:exported\s*=\s*["'](true|false)["']''',
    ).firstMatch(body);
    if (match == null) return null;
    return match.group(1) == 'true';
  }

  String? get providerResource {
    if (!body.contains('android.appwidget.provider')) return null;
    return RegExp(
      r'''android:resource\s*=\s*["']@xml/(\w+)["']''',
    ).firstMatch(body)?.group(1);
  }
}
