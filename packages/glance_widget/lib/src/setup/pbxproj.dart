import 'dart:math';

/// Reads and edits an Xcode `project.pbxproj` without Ruby or Xcode.
///
/// The file is an old-style (OpenStep) property list. It is parsed once for
/// reading, so lookups do not depend on formatting, but every edit is made to
/// the text itself: new objects are inserted into their section and new
/// entries into their arrays, and everything else is left byte for byte as it
/// was. A rewrite from a parsed model would reformat the whole file and bury
/// the actual change in a diff nobody can review.
class PbxProject {
  /// Parses [text].
  PbxProject(this.text) {
    final root = _PlistParser(text).parse();
    if (root is! Map<String, Object?> || root['objects'] is! Map) {
      throw const FormatException('Not an Xcode project file');
    }
    _root = root;
  }

  /// The file as it stands after every edit so far.
  String text;

  late Map<String, Object?> _root;

  /// Every object, by id, as last parsed.
  Map<String, Object?> get objects => _root['objects']! as Map<String, Object?>;

  /// The project object's id.
  String get rootObjectId => _root['rootObject']! as String;

  /// The project object.
  Map<String, Object?> get project => object(rootObjectId)!;

  /// The object [id], or null.
  Map<String, Object?>? object(String id) =>
      objects[id] as Map<String, Object?>?;

  /// The ids of the objects whose `isa` is [isa].
  Iterable<String> idsOf(String isa) => objects.entries
      .where((e) => (e.value as Map?)?['isa'] == isa)
      .map((e) => e.key);

  /// The native target called [name], or null.
  String? targetNamed(String name) {
    for (final id in (project['targets'] as List? ?? const [])) {
      if (object(id as String)?['name'] == name) return id;
    }
    return null;
  }

  /// The build configuration ids of target (or project) [ownerId].
  List<String> configurationsOf(String ownerId) {
    final listId = object(ownerId)?['buildConfigurationList'] as String?;
    final list = listId == null ? null : object(listId);
    return [
      for (final id in (list?['buildConfigurations'] as List? ?? const []))
        id as String,
    ];
  }

  /// The id of the file reference whose path ends with [suffix], or null.
  String? fileReferenceEndingWith(String suffix) {
    for (final id in idsOf('PBXFileReference')) {
      final path = object(id)!['path'] as String?;
      if (path != null && path.endsWith(suffix)) return id;
    }
    return null;
  }

  final Random _random = Random();

  /// A fresh 24-hex-digit id no object uses yet.
  String newId() {
    while (true) {
      final buffer = StringBuffer();
      for (var i = 0; i < 24; i++) {
        buffer.write(_random.nextInt(16).toRadixString(16).toUpperCase());
      }
      final id = buffer.toString();
      if (!objects.containsKey(id) && !text.contains(id)) return id;
    }
  }

  /// Re-reads [text] after edits so lookups see them.
  void reparse() {
    _root = _PlistParser(text).parse()! as Map<String, Object?>;
  }

  // Edits.

  /// Adds the object [id] with [body] (written out, without the id) to the
  /// section for [isa], creating the section when the file has none.
  void addObject(String isa, String id, String body, {String? comment}) {
    final label = comment == null ? id : '$id /* $comment */';
    final entry = '\t\t$label = $body;\n';
    final end = '/* End $isa section */';
    final at = text.indexOf(end);
    if (at >= 0) {
      text = text.replaceRange(at, at, entry);
      return;
    }
    // No such section yet. Sections are in `isa` order; put this one before
    // the first that sorts after it, or at the end of `objects`.
    final sections = RegExp(r'/\* Begin (\w+) section \*/').allMatches(text);
    final section = '/* Begin $isa section */\n$entry$end\n\n';
    for (final match in sections) {
      if (match.group(1)!.compareTo(isa) > 0) {
        text = text.replaceRange(match.start, match.start, section);
        return;
      }
    }
    final objectsEnd = _objectsEnd();
    text = text.replaceRange(objectsEnd, objectsEnd, '\n$section');
  }

  int _objectsEnd() {
    final match = RegExp(r'\n\t\};\n\trootObject').firstMatch(text);
    if (match == null) throw const FormatException('No end of objects found');
    return match.start + 1;
  }

  /// Appends [item] (with its comment, as Xcode writes it) to the array [key]
  /// of object [id], before [before] when given and present.
  void appendToArray(String id, String key, String item, {String? before}) {
    final range = _objectRange(id);
    final body = text.substring(range.start, range.end);
    final open = RegExp(
      '\n(\\t+)${RegExp.escape(key)} = \\(\n',
    ).firstMatch(body);
    if (open == null) {
      throw FormatException('Object $id has no array "$key"');
    }
    final indent = '${open.group(1)!}\t';
    final arrayStart = range.start + open.end;
    final close = text.indexOf('\n${open.group(1)!});', arrayStart - 1);
    var insertAt = close + 1;
    if (before != null) {
      final beforeAt = text.indexOf(before, arrayStart);
      if (beforeAt >= 0 && beforeAt < close) {
        insertAt = text.lastIndexOf('\n', beforeAt) + 1;
      }
    }
    text = text.replaceRange(insertAt, insertAt, '$indent$item,\n');
  }

  /// Sets build setting [key] to [value] in configuration [id], replacing a
  /// value already there. [value] is written as given, so quote it if needed.
  void setBuildSetting(String id, String key, String value) {
    final range = _objectRange(id);
    final body = text.substring(range.start, range.end);
    final settings = RegExp(r'\n(\t+)buildSettings = \{\n').firstMatch(body);
    if (settings == null) {
      throw FormatException('Object $id has no buildSettings');
    }
    final indent = '${settings.group(1)!}\t';
    final existing = RegExp(
      '\n${RegExp.escape(indent)}${RegExp.escape(key)} = [^\n]*;\n',
    ).firstMatch(body);
    if (existing != null) {
      text = text.replaceRange(
        range.start + existing.start,
        range.start + existing.end,
        '\n$indent$key = $value;\n',
      );
      return;
    }
    // Keep the keys sorted, as Xcode does.
    final settingsStart = range.start + settings.end;
    final settingsEnd =
        text.indexOf('\n${settings.group(1)!}};', settingsStart - 1) + 1;
    var insertAt = settingsEnd;
    for (final line in RegExp(
      '^${RegExp.escape(indent)}([A-Za-z_\\[\\]=*"0-9]+) = ',
      multiLine: true,
    ).allMatches(text.substring(settingsStart, settingsEnd))) {
      if (line.group(1)!.compareTo(key) > 0) {
        insertAt = settingsStart + line.start;
        break;
      }
    }
    text = text.replaceRange(insertAt, insertAt, '$indent$key = $value;\n');
  }

  /// Where object [id]'s `{ ... }` starts and ends in [text].
  ({int start, int end}) _objectRange(String id) {
    final start = RegExp(
      '\\n\\t\\t${RegExp.escape(id)}(?: /\\*[^*]*\\*/)? = \\{',
    ).firstMatch(text);
    if (start == null) throw FormatException('No object $id');
    var depth = 0;
    var inString = false;
    for (var i = start.end - 1; i < text.length; i++) {
      final c = text[i];
      if (inString) {
        if (c == r'\') {
          i++;
        } else if (c == '"') {
          inString = false;
        }
        continue;
      }
      if (c == '"') {
        inString = true;
      } else if (c == '{') {
        depth++;
      } else if (c == '}') {
        depth--;
        if (depth == 0) return (start: start.start, end: i + 1);
      }
    }
    throw FormatException('Object $id is not closed');
  }
}

/// Quotes [value] for a pbxproj when it is not a plain word.
String pbxString(String value) {
  if (RegExp(r'^[A-Za-z0-9_$/:.\-]+$').hasMatch(value) &&
      !value.contains('//')) {
    return value;
  }
  final escaped = value
      .replaceAll(r'\', r'\\')
      .replaceAll('"', r'\"')
      .replaceAll('\n', r'\n');
  return '"$escaped"';
}

/// A recursive-descent reader for old-style property lists.
class _PlistParser {
  _PlistParser(this.source);

  final String source;
  int _at = 0;

  Object? parse() {
    _skip();
    final value = _value();
    _skip();
    return value;
  }

  void _skip() {
    while (_at < source.length) {
      final c = source[_at];
      if (c == ' ' || c == '\t' || c == '\n' || c == '\r') {
        _at++;
      } else if (source.startsWith('/*', _at)) {
        final end = source.indexOf('*/', _at + 2);
        _at = end < 0 ? source.length : end + 2;
      } else if (source.startsWith('//', _at)) {
        final end = source.indexOf('\n', _at);
        _at = end < 0 ? source.length : end + 1;
      } else {
        return;
      }
    }
  }

  Object? _value() {
    _skip();
    if (_at >= source.length) throw const FormatException('Unexpected end');
    final c = source[_at];
    if (c == '{') return _dict();
    if (c == '(') return _array();
    if (c == '"') return _quoted();
    return _bare();
  }

  Map<String, Object?> _dict() {
    _at++; // {
    final map = <String, Object?>{};
    while (true) {
      _skip();
      if (source[_at] == '}') {
        _at++;
        return map;
      }
      final key = _value()! as String;
      _skip();
      _expect('=');
      map[key] = _value();
      _skip();
      _expect(';');
    }
  }

  List<Object?> _array() {
    _at++; // (
    final list = <Object?>[];
    while (true) {
      _skip();
      if (source[_at] == ')') {
        _at++;
        return list;
      }
      list.add(_value());
      _skip();
      if (source[_at] == ',') _at++;
    }
  }

  String _quoted() {
    _at++; // "
    final buffer = StringBuffer();
    while (_at < source.length) {
      final c = source[_at++];
      if (c == '"') return buffer.toString();
      if (c == r'\' && _at < source.length) {
        final next = source[_at++];
        buffer.write(switch (next) {
          'n' => '\n',
          't' => '\t',
          _ => next,
        });
      } else {
        buffer.write(c);
      }
    }
    throw const FormatException('Unterminated string');
  }

  String _bare() {
    final start = _at;
    while (_at < source.length &&
        RegExp(r'[A-Za-z0-9_$/:.\-+<>]').hasMatch(source[_at])) {
      _at++;
    }
    if (_at == start) {
      throw FormatException('Unexpected "${source[_at]}" at $_at');
    }
    return source.substring(start, _at);
  }

  void _expect(String char) {
    if (source[_at] != char) {
      throw FormatException('Expected "$char" at $_at, found "${source[_at]}"');
    }
    _at++;
  }
}
