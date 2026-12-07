import 'dart:io';
import 'dart:isolate';

import 'package:glance_widget/src/setup/ios_setup.dart';

/// Adds the iOS widget extension to a Flutter project.
///
/// Run from a project root:
///
/// ```sh
/// dart run glance_widget:setup [--dry-run] [--app-group group.com.acme.app] [path]
/// ```
///
/// Creates the `GlanceWidgets` WidgetKit extension target in
/// `ios/Runner.xcodeproj`, copies the widget templates into `ios/GlanceWidgets`,
/// writes the App Group entitlement for both targets, and sets the deployment
/// target and Info.plist keys the plugin needs. Running it again changes
/// nothing; templates you have edited are never overwritten.
///
/// Android needs no setup: the plugin declares its widget receivers itself.
Future<void> main(List<String> arguments) async {
  var dryRun = false;
  String? appGroup;
  String? path;
  for (var i = 0; i < arguments.length; i++) {
    final argument = arguments[i];
    switch (argument) {
      case '--dry-run':
        dryRun = true;
      case '--app-group':
        if (i + 1 >= arguments.length) _usage('--app-group needs a value');
        appGroup = arguments[++i];
      case '-h' || '--help':
        _usage(null);
      default:
        if (argument.startsWith('-')) _usage('Unknown option $argument');
        path = argument;
    }
  }

  final root = Directory(path ?? '.');
  final templates = await _templates();
  final setup = IosSetup(
    root: root,
    templates: templates,
    appGroup: appGroup,
    dryRun: dryRun,
  );

  final List<SetupStep> steps;
  try {
    steps = setup.run();
  } on SetupException catch (e) {
    stderr.writeln(e.message);
    exit(1);
  }

  final verb = dryRun ? 'Would change' : 'Changed';
  if (steps.isEmpty) {
    stdout.writeln(
      'Nothing to do: the iOS widget extension is already set up.',
    );
  } else {
    stdout.writeln('$verb:');
    for (final step in steps) {
      stdout.writeln('  $step');
    }
  }
  for (final kept in setup.keptTemplates) {
    stdout.writeln(
      'Kept $kept: it differs from the template shipped with this version. '
      'Compare it with lib/templates/ios in the glance_widget package if '
      'you did not edit it yourself.',
    );
  }
  if (steps.isNotEmpty && !dryRun) {
    stdout
      ..writeln()
      ..writeln(
        'Next: open ios/Runner.xcworkspace, pick your team for the Runner and '
        'GlanceWidgets targets under Signing & Capabilities, and register the '
        'App Group in your Apple Developer account.',
      );
  }
}

Future<Directory> _templates() async {
  final library = await Isolate.resolvePackageUri(
    Uri.parse('package:glance_widget/glance_widget.dart'),
  );
  if (library == null) {
    stderr.writeln('Could not locate the glance_widget package.');
    exit(2);
  }
  return Directory.fromUri(library.resolve('templates/ios/'));
}

Never _usage(String? error) {
  if (error != null) stderr.writeln(error);
  stderr.writeln(
    'Usage: dart run glance_widget:setup [--dry-run] '
    '[--app-group group.<id>] [project path]',
  );
  exit(error == null ? 0 : 64);
}
