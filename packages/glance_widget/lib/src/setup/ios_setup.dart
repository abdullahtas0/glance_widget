import 'dart:io';

import 'package:glance_widget/src/setup/pbxproj.dart';

/// The name of the widget extension target and its folder under `ios/`.
const String glanceExtensionName = 'GlanceWidgets';

/// The lowest iOS the plugin and the templates run on.
const String glanceMinimumIos = '17.0';

/// One thing [IosSetup] did, or would do in a dry run.
class SetupStep {
  /// Creates a step that touched [path].
  const SetupStep(this.path, this.description);

  /// The file changed, relative to the project root.
  final String path;

  /// What changed in it.
  final String description;

  @override
  String toString() => '$path: $description';
}

/// Thrown when the project cannot be set up as it stands.
class SetupException implements Exception {
  /// Creates the exception.
  const SetupException(this.message);

  /// What is wrong, for the person running the command.
  final String message;

  @override
  String toString() => message;
}

/// Adds the WidgetKit extension and App Group wiring a Flutter iOS app needs.
///
/// Every step checks before it writes, so running this again on a project it
/// has already set up changes nothing. Files a developer has edited are not
/// overwritten: a template that already exists with different contents is
/// reported and left alone.
class IosSetup {
  /// Sets up the Flutter project at [root], copying templates from
  /// [templates] (the `templates/ios` folder of this package).
  IosSetup({
    required this.root,
    required this.templates,
    this.appGroup,
    this.dryRun = false,
  });

  /// The Flutter project root.
  final Directory root;

  /// The folder holding `GlanceWidgets/` templates.
  final Directory templates;

  /// The App Group to use. Defaults to the one already configured, or
  /// `group.<Runner bundle id>`.
  final String? appGroup;

  /// When true nothing is written; the steps say what would be.
  final bool dryRun;

  final List<SetupStep> _steps = [];

  /// Kept files that differ from the shipped template.
  final List<String> keptTemplates = [];

  String get _ios => '${root.path}/ios';

  /// Runs the setup and returns what it changed.
  List<SetupStep> run() {
    final pbxFile = File('$_ios/Runner.xcodeproj/project.pbxproj');
    if (!pbxFile.existsSync()) {
      throw SetupException(
        'No ios/Runner.xcodeproj in ${root.absolute.path}. Run this from a '
        'Flutter project root, or pass the path to one.',
      );
    }
    final templateDir = Directory('${templates.path}/$glanceExtensionName');
    if (!templateDir.existsSync()) {
      throw SetupException('Templates not found at ${templateDir.path}');
    }

    final pbx = PbxProject(pbxFile.readAsStringSync());
    final runner = pbx.targetNamed('Runner');
    if (runner == null) {
      throw const SetupException('The Xcode project has no Runner target.');
    }
    final bundleId = _runnerBundleId(pbx, runner);
    final group = appGroup ?? _existingGroup() ?? 'group.$bundleId';
    if (!RegExp(r'^group\.[A-Za-z0-9.\-]+$').hasMatch(group)) {
      throw SetupException('"$group" is not a valid App Group identifier.');
    }

    final swiftFiles = _copyTemplates(templateDir, group);
    _writeExtensionPlist(templateDir, group);
    _writeEntitlements(
      'ios/$glanceExtensionName/$glanceExtensionName.entitlements',
      group,
    );
    _writeEntitlements('ios/Runner/Runner.entitlements', group);
    _updateRunnerPlist(group);
    _updatePodfile();

    final before = pbx.text;
    _editProject(pbx, runner, bundleId, swiftFiles);
    if (pbx.text != before) {
      _write(pbxFile, pbx.text);
      _steps.add(
        const SetupStep(
          'ios/Runner.xcodeproj/project.pbxproj',
          'wired the $glanceExtensionName extension target into the project',
        ),
      );
    }
    return List.unmodifiable(_steps);
  }

  // Files.

  List<String> _copyTemplates(Directory templateDir, String group) {
    final names = <String>[];
    final sources =
        templateDir
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.swift'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    for (final source in sources) {
      final name = source.uri.pathSegments.last;
      names.add(name);
      final target = File('$_ios/$glanceExtensionName/$name');
      final contents = source.readAsStringSync();
      if (!target.existsSync()) {
        _write(target, contents);
        _steps.add(
          SetupStep('ios/$glanceExtensionName/$name', 'copied template'),
        );
      } else if (target.readAsStringSync() != contents) {
        keptTemplates.add('ios/$glanceExtensionName/$name');
      }
    }
    return names;
  }

  void _writeExtensionPlist(Directory templateDir, String group) {
    final target = File('$_ios/$glanceExtensionName/Info.plist');
    if (target.existsSync()) return;
    final template = File(
      '${templateDir.path}/Info.plist',
    ).readAsStringSync().replaceAll('group.com.example.glancewidget', group);
    _write(target, template);
    _steps.add(
      SetupStep('ios/$glanceExtensionName/Info.plist', 'created ($group)'),
    );
  }

  void _writeEntitlements(String relative, String group) {
    final file = File('${root.path}/$relative');
    if (!file.existsSync()) {
      _write(file, _entitlements(group));
      _steps.add(SetupStep(relative, 'created with App Group $group'));
      return;
    }
    final text = file.readAsStringSync();
    if (text.contains('<string>$group</string>')) return;
    final String updated;
    final key = RegExp(
      r'<key>com\.apple\.security\.application-groups</key>\s*<array>',
    ).firstMatch(text);
    if (key != null) {
      updated = text.replaceRange(
        key.end,
        key.end,
        '\n\t\t<string>$group</string>',
      );
    } else {
      final end = text.lastIndexOf('</dict>');
      if (end < 0) throw SetupException('$relative is not a property list');
      updated = text.replaceRange(
        end,
        end,
        '\t<key>com.apple.security.application-groups</key>\n'
        '\t<array>\n\t\t<string>$group</string>\n\t</array>\n',
      );
    }
    _write(file, updated);
    _steps.add(SetupStep(relative, 'added App Group $group'));
  }

  void _updateRunnerPlist(String group) {
    final file = File('$_ios/Runner/Info.plist');
    if (!file.existsSync()) {
      throw const SetupException('ios/Runner/Info.plist is missing.');
    }
    var text = file.readAsStringSync();
    final added = <String>[];
    if (!text.contains('<key>GlanceWidgetAppGroup</key>')) {
      text = _addToPlist(
        text,
        '\t<key>GlanceWidgetAppGroup</key>\n\t<string>$group</string>\n',
      );
      added.add('GlanceWidgetAppGroup');
    }
    if (!text.contains('<key>NSSupportsLiveActivities</key>')) {
      text = _addToPlist(
        text,
        '\t<key>NSSupportsLiveActivities</key>\n\t<true/>\n',
      );
      added.add('NSSupportsLiveActivities');
    }
    if (added.isEmpty) return;
    _write(file, text);
    _steps.add(SetupStep('ios/Runner/Info.plist', 'added ${added.join(', ')}'));
  }

  String _addToPlist(String text, String entry) {
    final end = text.lastIndexOf('</dict>');
    if (end < 0) {
      throw const SetupException('ios/Runner/Info.plist is not a plist.');
    }
    return text.replaceRange(end, end, entry);
  }

  void _updatePodfile() {
    final file = File('$_ios/Podfile');
    if (!file.existsSync()) return;
    final text = file.readAsStringSync();
    final platform = RegExp(
      r"^(#\s*)?platform :ios, '([0-9.]+)'",
      multiLine: true,
    ).firstMatch(text);
    if (platform == null) return;
    final commented = platform.group(1) != null;
    if (!commented && !_isBelow(platform.group(2)!, glanceMinimumIos)) return;
    _write(
      file,
      text.replaceRange(
        platform.start,
        platform.end,
        "platform :ios, '$glanceMinimumIos'",
      ),
    );
    _steps.add(
      const SetupStep('ios/Podfile', 'platform :ios, $glanceMinimumIos'),
    );
  }

  String _entitlements(String group) =>
      '<?xml version="1.0" encoding="UTF-8"?>\n'
      '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" '
      '"http://www.apple.com/DTDs/PropertyList-1.0.dtd">\n'
      '<plist version="1.0">\n'
      '<dict>\n'
      '\t<key>com.apple.security.application-groups</key>\n'
      '\t<array>\n'
      '\t\t<string>$group</string>\n'
      '\t</array>\n'
      '</dict>\n'
      '</plist>\n';

  String? _existingGroup() {
    final plist = File('$_ios/Runner/Info.plist');
    if (!plist.existsSync()) return null;
    return RegExp(
      r'<key>GlanceWidgetAppGroup</key>\s*<string>\s*([^<\s]+)\s*</string>',
    ).firstMatch(plist.readAsStringSync())?.group(1);
  }

  void _write(File file, String contents) {
    if (dryRun) return;
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(contents);
  }

  // The Xcode project.

  String _runnerBundleId(PbxProject pbx, String runner) {
    for (final config in pbx.configurationsOf(runner)) {
      final settings = pbx.object(config)?['buildSettings'] as Map?;
      final id = settings?['PRODUCT_BUNDLE_IDENTIFIER'] as String?;
      if (id != null && !id.contains(r'$')) return id;
    }
    throw const SetupException(
      'Could not read the Runner bundle identifier; pass --app-group.',
    );
  }

  void _editProject(
    PbxProject pbx,
    String runner,
    String bundleId,
    List<String> swiftFiles,
  ) {
    var extension = pbx.targetNamed(glanceExtensionName);
    if (extension == null) {
      _addExtensionTarget(pbx, runner, bundleId, swiftFiles);
      pbx.reparse();
      extension = pbx.targetNamed(glanceExtensionName)!;
    } else {
      _addMissingSources(pbx, extension, swiftFiles);
    }
    _wireRunner(pbx, runner);
    pbx.reparse();
    _raiseDeploymentTargets(pbx, [
      ...pbx.configurationsOf(pbx.rootObjectId),
      ...pbx.configurationsOf(runner),
      ...pbx.configurationsOf(extension),
    ]);
  }

  void _addExtensionTarget(
    PbxProject pbx,
    String runner,
    String bundleId,
    List<String> swiftFiles,
  ) {
    const name = glanceExtensionName;
    final targetId = pbx.newId();
    final productId = pbx.newId();
    final groupId = pbx.newId();
    final sourcesId = pbx.newId();
    final frameworksId = pbx.newId();
    final resourcesId = pbx.newId();
    final listId = pbx.newId();
    final proxyId = pbx.newId();
    final dependencyId = pbx.newId();
    final embedFileId = pbx.newId();

    // File references and their build files.
    final children = <String>[];
    final sourceFiles = <String>[];
    for (final file in swiftFiles) {
      final ref = pbx.newId();
      final build = pbx.newId();
      pbx
        ..addObject(
          'PBXFileReference',
          ref,
          '{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; '
              'path = ${pbxString(file)}; sourceTree = "<group>"; }',
          comment: file,
        )
        ..addObject(
          'PBXBuildFile',
          build,
          '{isa = PBXBuildFile; fileRef = $ref /* $file */; }',
          comment: '$file in Sources',
        );
      children.add('$ref /* $file */');
      sourceFiles.add('$build /* $file in Sources */');
    }
    for (final (file, type) in [
      ('Info.plist', 'text.plist.xml'),
      ('$name.entitlements', 'text.plist.entitlements'),
    ]) {
      final ref = pbx.newId();
      pbx.addObject(
        'PBXFileReference',
        ref,
        '{isa = PBXFileReference; lastKnownFileType = $type; '
            'path = ${pbxString(file)}; sourceTree = "<group>"; }',
        comment: file,
      );
      children.add('$ref /* $file */');
    }
    pbx
      ..addObject(
        'PBXFileReference',
        productId,
        '{isa = PBXFileReference; explicitFileType = "wrapper.app-extension"; '
            'includeInIndex = 0; path = $name.appex; '
            'sourceTree = BUILT_PRODUCTS_DIR; }',
        comment: '$name.appex',
      )
      ..addObject(
        'PBXBuildFile',
        embedFileId,
        '{isa = PBXBuildFile; fileRef = $productId /* $name.appex */; '
            'settings = {ATTRIBUTES = (RemoveHeadersOnCopy, ); }; }',
        comment: '$name.appex in Embed Foundation Extensions',
      )
      ..addObject(
        'PBXGroup',
        groupId,
        '{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n'
            '${children.map((c) => '\t\t\t\t$c,\n').join()}'
            '\t\t\t);\n\t\t\tpath = $name;\n\t\t\tsourceTree = "<group>";\n\t\t}',
        comment: name,
      )
      ..addObject(
        'PBXSourcesBuildPhase',
        sourcesId,
        _phase('PBXSourcesBuildPhase', sourceFiles),
        comment: 'Sources',
      )
      ..addObject(
        'PBXFrameworksBuildPhase',
        frameworksId,
        _phase('PBXFrameworksBuildPhase', const []),
        comment: 'Frameworks',
      )
      ..addObject(
        'PBXResourcesBuildPhase',
        resourcesId,
        _phase('PBXResourcesBuildPhase', const []),
        comment: 'Resources',
      )
      ..addObject(
        'PBXContainerItemProxy',
        proxyId,
        '{\n\t\t\tisa = PBXContainerItemProxy;\n'
            '\t\t\tcontainerPortal = ${pbx.rootObjectId} /* Project object */;\n'
            '\t\t\tproxyType = 1;\n'
            '\t\t\tremoteGlobalIDString = $targetId;\n'
            '\t\t\tremoteInfo = $name;\n\t\t}',
        comment: 'PBXContainerItemProxy',
      )
      ..addObject(
        'PBXTargetDependency',
        dependencyId,
        '{\n\t\t\tisa = PBXTargetDependency;\n'
            '\t\t\ttarget = $targetId /* $name */;\n'
            '\t\t\ttargetProxy = $proxyId /* PBXContainerItemProxy */;\n\t\t}',
        comment: 'PBXTargetDependency',
      );

    // Build configurations, one per Runner configuration name.
    final generated = pbx.fileReferenceEndingWith('Generated.xcconfig');
    final runnerConfigs = pbx.configurationsOf(runner);
    final configs = <String>[];
    for (final runnerConfig in runnerConfigs) {
      final configName = pbx.object(runnerConfig)!['name']! as String;
      final runnerSettings =
          pbx.object(runnerConfig)!['buildSettings'] as Map? ?? const {};
      final id = pbx.newId();
      configs.add('$id /* $configName */');
      final debug = configName == 'Debug';
      final settings = <String, String>{
        'CLANG_ENABLE_MODULES': 'YES',
        'CODE_SIGN_ENTITLEMENTS': '$name/$name.entitlements',
        if (runnerSettings['CODE_SIGN_STYLE'] != null)
          'CODE_SIGN_STYLE': pbxString(
            runnerSettings['CODE_SIGN_STYLE'] as String,
          ),
        'CURRENT_PROJECT_VERSION': pbxString(r'$(FLUTTER_BUILD_NUMBER)'),
        if (runnerSettings['DEVELOPMENT_TEAM'] != null)
          'DEVELOPMENT_TEAM': pbxString(
            runnerSettings['DEVELOPMENT_TEAM'] as String,
          ),
        'GENERATE_INFOPLIST_FILE': 'NO',
        'INFOPLIST_FILE': '$name/Info.plist',
        'IPHONEOS_DEPLOYMENT_TARGET': glanceMinimumIos,
        'LD_RUNPATH_SEARCH_PATHS':
            '(\n\t\t\t\t\t"\$(inherited)",\n'
            '\t\t\t\t\t"@executable_path/Frameworks",\n'
            '\t\t\t\t\t"@executable_path/../../Frameworks",\n\t\t\t\t)',
        'MARKETING_VERSION': pbxString(r'$(FLUTTER_BUILD_NAME)'),
        'PRODUCT_BUNDLE_IDENTIFIER': pbxString('$bundleId.$name'),
        'PRODUCT_NAME': pbxString(r'$(TARGET_NAME)'),
        'SDKROOT': 'iphoneos',
        'SKIP_INSTALL': 'YES',
        if (debug)
          'SWIFT_ACTIVE_COMPILATION_CONDITIONS': pbxString(
            r'DEBUG $(inherited)',
          ),
        'SWIFT_OPTIMIZATION_LEVEL': pbxString(debug ? '-Onone' : '-O'),
        'SWIFT_VERSION': '5.0',
        'TARGETED_DEVICE_FAMILY': pbxString('1,2'),
        if (!debug) 'VALIDATE_PRODUCT': 'YES',
      };
      pbx.addObject(
        'XCBuildConfiguration',
        id,
        '{\n\t\t\tisa = XCBuildConfiguration;\n'
            '${generated == null ? '' : '\t\t\tbaseConfigurationReference = $generated /* Generated.xcconfig */;\n'}'
            '\t\t\tbuildSettings = {\n'
            '${settings.entries.map((e) => '\t\t\t\t${e.key} = ${e.value};\n').join()}'
            '\t\t\t};\n\t\t\tname = ${pbxString(configName)};\n\t\t}',
        comment: configName,
      );
    }
    const listName = 'Build configuration list for PBXNativeTarget "$name"';
    pbx
      ..addObject(
        'XCConfigurationList',
        listId,
        '{\n\t\t\tisa = XCConfigurationList;\n\t\t\tbuildConfigurations = (\n'
            '${configs.map((c) => '\t\t\t\t$c,\n').join()}'
            '\t\t\t);\n\t\t\tdefaultConfigurationIsVisible = 0;\n'
            '\t\t\tdefaultConfigurationName = Release;\n\t\t}',
        comment: listName,
      )
      ..addObject(
        'PBXNativeTarget',
        targetId,
        '{\n\t\t\tisa = PBXNativeTarget;\n'
            '\t\t\tbuildConfigurationList = $listId /* $listName */;\n'
            '\t\t\tbuildPhases = (\n'
            '\t\t\t\t$sourcesId /* Sources */,\n'
            '\t\t\t\t$frameworksId /* Frameworks */,\n'
            '\t\t\t\t$resourcesId /* Resources */,\n'
            '\t\t\t);\n\t\t\tbuildRules = (\n\t\t\t);\n'
            '\t\t\tdependencies = (\n\t\t\t);\n'
            '\t\t\tname = $name;\n\t\t\tproductName = $name;\n'
            '\t\t\tproductReference = $productId /* $name.appex */;\n'
            '\t\t\tproductType = "com.apple.product-type.app-extension";\n\t\t}',
        comment: name,
      )
      ..appendToArray(pbx.rootObjectId, 'targets', '$targetId /* $name */')
      ..appendToArray(
        pbx.project['mainGroup']! as String,
        'children',
        '$groupId /* $name */',
      )
      ..appendToArray(
        runner,
        'dependencies',
        '$dependencyId /* PBXTargetDependency */',
      );
    final products = pbx.project['productRefGroup'] as String?;
    if (products != null) {
      pbx.appendToArray(products, 'children', '$productId /* $name.appex */');
    }
    // Remembered for _wireRunner, which embeds the product.
    _embedFile = embedFileId;
  }

  String? _embedFile;

  /// Embeds the extension in the app and gives Runner its entitlements.
  void _wireRunner(PbxProject pbx, String runner) {
    final embed = _embedFile;
    if (embed != null) {
      final phaseId = pbx.newId();
      pbx.addObject(
        'PBXCopyFilesBuildPhase',
        phaseId,
        '{\n\t\t\tisa = PBXCopyFilesBuildPhase;\n'
            '\t\t\tbuildActionMask = 2147483647;\n\t\t\tdstPath = "";\n'
            '\t\t\tdstSubfolderSpec = 13;\n\t\t\tfiles = (\n'
            '\t\t\t\t$embed /* $glanceExtensionName.appex in Embed Foundation Extensions */,\n'
            '\t\t\t);\n\t\t\tname = "Embed Foundation Extensions";\n'
            '\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t}',
        comment: 'Embed Foundation Extensions',
      );
      // Before Flutter's "Thin Binary" script: embedding after it makes a
      // dependency cycle Xcode refuses to build.
      final thin = (pbx.object(runner)!['buildPhases']! as List)
          .cast<String>()
          .where((id) => pbx.object(id)?['name'] == 'Thin Binary')
          .firstOrNull;
      pbx.appendToArray(
        runner,
        'buildPhases',
        '$phaseId /* Embed Foundation Extensions */',
        before: thin,
      );
    }

    // Runner/Runner.entitlements: referenced from the Runner group and set as
    // CODE_SIGN_ENTITLEMENTS where nothing else is.
    pbx.reparse();
    if (pbx.fileReferenceEndingWith('Runner.entitlements') == null) {
      final runnerGroup = _groupWithPath(pbx, 'Runner');
      if (runnerGroup != null) {
        final ref = pbx.newId();
        pbx
          ..addObject(
            'PBXFileReference',
            ref,
            '{isa = PBXFileReference; lastKnownFileType = '
                'text.plist.entitlements; path = Runner.entitlements; '
                'sourceTree = "<group>"; }',
            comment: 'Runner.entitlements',
          )
          ..appendToArray(
            runnerGroup,
            'children',
            '$ref /* Runner.entitlements */',
          );
      }
    }
    pbx.reparse();
    for (final config in pbx.configurationsOf(runner)) {
      final settings = pbx.object(config)!['buildSettings'] as Map? ?? const {};
      if (settings['CODE_SIGN_ENTITLEMENTS'] == null) {
        pbx.setBuildSetting(
          config,
          'CODE_SIGN_ENTITLEMENTS',
          'Runner/Runner.entitlements',
        );
      }
    }
  }

  String? _groupWithPath(PbxProject pbx, String path) {
    for (final id in pbx.idsOf('PBXGroup')) {
      if (pbx.object(id)!['path'] == path) return id;
    }
    return null;
  }

  /// Adds template files the extension target does not compile yet -- new
  /// templates from a newer version of this package.
  void _addMissingSources(
    PbxProject pbx,
    String extension,
    List<String> swiftFiles,
  ) {
    final phases = (pbx.object(extension)!['buildPhases']! as List)
        .cast<String>();
    final sources = phases.firstWhere(
      (id) => pbx.object(id)?['isa'] == 'PBXSourcesBuildPhase',
      orElse: () => throw const SetupException(
        'The GlanceWidgets target has no Sources phase.',
      ),
    );
    final compiled = <String>{
      for (final build in (pbx.object(sources)!['files']! as List))
        if (pbx.object(pbx.object(build as String)?['fileRef'] as String? ?? '')
            case final ref?)
          (ref['path'] as String? ?? '').split('/').last,
    };
    final group = _groupWithPath(pbx, glanceExtensionName);
    for (final file in swiftFiles.where((f) => !compiled.contains(f))) {
      final ref = pbx.newId();
      final build = pbx.newId();
      pbx
        ..addObject(
          'PBXFileReference',
          ref,
          '{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; '
              'path = ${pbxString(file)}; sourceTree = "<group>"; }',
          comment: file,
        )
        ..addObject(
          'PBXBuildFile',
          build,
          '{isa = PBXBuildFile; fileRef = $ref /* $file */; }',
          comment: '$file in Sources',
        )
        ..appendToArray(sources, 'files', '$build /* $file in Sources */');
      if (group != null) {
        pbx.appendToArray(group, 'children', '$ref /* $file */');
      }
    }
  }

  void _raiseDeploymentTargets(PbxProject pbx, List<String> configs) {
    for (final config in configs) {
      final settings = pbx.object(config)?['buildSettings'] as Map?;
      final current = settings?['IPHONEOS_DEPLOYMENT_TARGET'] as String?;
      if (current != null && _isBelow(current, glanceMinimumIos)) {
        pbx.setBuildSetting(
          config,
          'IPHONEOS_DEPLOYMENT_TARGET',
          glanceMinimumIos,
        );
      }
    }
  }

  String _phase(String isa, List<String> files) =>
      '{\n\t\t\tisa = $isa;\n\t\t\tbuildActionMask = 2147483647;\n'
      '\t\t\tfiles = (\n${files.map((f) => '\t\t\t\t$f,\n').join()}\t\t\t);\n'
      '\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t}';
}

bool _isBelow(String version, String minimum) {
  List<int> parts(String v) =>
      v.split('.').map((p) => int.tryParse(p) ?? 0).toList();
  final a = parts(version);
  final b = parts(minimum);
  for (var i = 0; i < 3; i++) {
    final x = i < a.length ? a[i] : 0;
    final y = i < b.length ? b[i] : 0;
    if (x != y) return x < y;
  }
  return false;
}
