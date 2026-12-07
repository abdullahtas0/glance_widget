import 'dart:convert';

import 'package:glance_widget_platform_interface/src/types/glance_exception.dart';

/// What a Live Activity shows while it is running.
///
/// ## Why this is one fixed shape and not a `Map`
///
/// A widget extension has to name a concrete `ActivityAttributes` type at
/// compile time, and ActivityKit matches a running activity to the
/// presentation that draws it by that type. The plugin can therefore offer
/// exactly one shape. A caller who needs a different one edits the copy of
/// `GlanceLiveActivityWidget.swift` in their own extension -- and then also
/// stops being able to use this class, which is the honest cost.
///
/// The match is by type **name** and by the shape of its state, not by module,
/// which is what lets the plugin own the type at all. That was measured rather
/// than assumed; see `findings-live-activity-module-boundary.md`.
class LiveActivityContent {
  /// Creates the content of a Live Activity.
  ///
  /// Throws [GlanceWidgetValidationException] from [validate] when [title] is
  /// empty, [progress] is outside 0.0-1.0, or the whole thing is too large for
  /// ActivityKit to carry.
  const LiveActivityContent({
    required this.title,
    required this.status,
    this.progress,
    this.stats = const {},
  });

  /// The headline. Its first character is what the Dynamic Island shows when
  /// it is collapsed, so a leading emoji is doing real work there.
  final String title;

  /// The one line that changes as the activity runs -- "12 min away".
  ///
  /// This is what the collapsed Dynamic Island shows on the trailing side, in
  /// very little room. Keep it short enough to survive that.
  final String status;

  /// Optional completion between 0.0 and 1.0. Omitted, no bar is drawn.
  final double? progress;

  /// Extra labelled values, drawn in insertion order.
  ///
  /// A `Map` literal in Dart keeps the order it was written in, and the
  /// platform channel carries these as an ordered list of pairs, so what is
  /// written first is drawn first. They appear only in the expanded
  /// presentations -- the Lock Screen and the expanded Dynamic Island.
  final Map<String, String> stats;

  /// ActivityKit's limit on a single activity's dynamic content.
  ///
  /// Apple documents 4KB. Exceeding it makes `request` or `update` throw on the
  /// native side, which reaches Dart as a platform error naming nothing
  /// useful, so the check happens here where the offending field is known.
  static const int maxEncodedBytes = 4096;

  /// Checks the invariants that must hold before this crosses to ActivityKit,
  /// throwing [GlanceWidgetValidationException] when one does not.
  void validate() {
    if (title.isEmpty) {
      throw const GlanceWidgetValidationException(
        'title cannot be empty',
        field: 'title',
        invalidValue: '',
      );
    }
    if (status.isEmpty) {
      throw const GlanceWidgetValidationException(
        'status cannot be empty',
        field: 'status',
        invalidValue: '',
      );
    }
    final progress = this.progress;
    if (progress != null &&
        (progress.isNaN || progress < 0.0 || progress > 1.0)) {
      throw GlanceWidgetValidationException(
        'progress must be between 0.0 and 1.0',
        field: 'progress',
        invalidValue: progress,
      );
    }
    for (final entry in stats.entries) {
      if (entry.key.isEmpty) {
        throw const GlanceWidgetValidationException(
          'a stat label cannot be empty',
          field: 'stats',
          invalidValue: '',
        );
      }
    }
    final bytes = utf8.encode(jsonEncode(toMap())).length;
    if (bytes > maxEncodedBytes) {
      throw GlanceWidgetValidationException(
        'content is $bytes bytes, over the $maxEncodedBytes ActivityKit allows',
        field: 'content',
        invalidValue: bytes,
      );
    }
  }

  /// Serializes this content for platform channel communication.
  Map<String, dynamic> toMap() => <String, dynamic>{
    'title': title,
    'status': status,
    if (progress != null) 'progress': progress,
    'stats': <Map<String, String>>[
      for (final entry in stats.entries)
        <String, String>{'label': entry.key, 'value': entry.value},
    ],
  };

  @override
  String toString() =>
      'LiveActivityContent(title: $title, status: $status, '
      'progress: $progress, stats: $stats)';
}

/// How a Live Activity leaves the screen when it ends.
enum LiveActivityDismissal {
  /// Disappears at once.
  immediate,

  /// Stays visible for up to four hours, the way a finished delivery does, so
  /// the final state can be read. The system may remove it sooner.
  ///
  /// This is ActivityKit's own default and the reason `endLiveActivity` is not
  /// the same thing as the activity vanishing.
  standard;

  /// The wire value the native side switches on.
  String get wireName => name;
}

/// How a Live Activity is presented beyond its content.
///
/// All optional. Passed to `startLiveActivity` and `updateLiveActivity`.
class LiveActivityOptions {
  /// Creates the options.
  const LiveActivityOptions({this.staleDate, this.relevanceScore, this.alert});

  /// When the content goes out of date. After it the system marks the
  /// activity stale (`LiveActivityState.stale`) and your extension can draw
  /// that; nothing is removed.
  final DateTime? staleDate;

  /// Which of several running activities iOS should prefer in the Dynamic
  /// Island; higher wins. Only the relative order between your own
  /// activities matters.
  final double? relevanceScore;

  /// Lights the screen and plays the alert sound for this update. Only used
  /// by `updateLiveActivity`; a start never alerts.
  final LiveActivityAlert? alert;

  /// Throws [GlanceWidgetValidationException] for a negative or non-finite
  /// [relevanceScore] or an alert with an empty title.
  void validate() {
    final score = relevanceScore;
    if (score != null && (!score.isFinite || score < 0)) {
      throw GlanceWidgetValidationException(
        'relevanceScore must be a finite number of 0 or more',
        field: 'relevanceScore',
        invalidValue: score,
      );
    }
    alert?.validate();
  }

  /// Serializes these options for the platform channel.
  Map<String, Object?> toMap() => <String, Object?>{
    if (staleDate != null) 'staleDate': staleDate!.millisecondsSinceEpoch,
    if (relevanceScore != null) 'relevanceScore': relevanceScore,
    if (alert != null) 'alert': alert!.toMap(),
  };
}

/// The alert an update shows: a banner on devices without a Dynamic Island,
/// the expanded island on those with one.
class LiveActivityAlert {
  /// Creates an alert.
  const LiveActivityAlert({required this.title, required this.body});

  /// The alert's title.
  final String title;

  /// The alert's text.
  final String body;

  /// Throws [GlanceWidgetValidationException] when [title] is empty.
  void validate() {
    if (title.isEmpty) {
      throw const GlanceWidgetValidationException(
        'alert title cannot be empty',
        field: 'alert.title',
        invalidValue: '',
      );
    }
  }

  /// Serializes this alert for the platform channel.
  Map<String, Object?> toMap() => <String, Object?>{
    'title': title,
    'body': body,
  };
}

/// What a [LiveActivityEvent] reports.
enum LiveActivityEventType {
  /// The push token for one activity, to send ActivityKit pushes to it.
  pushToken,

  /// The push-to-start token (iOS 17.2+), to start an activity by push.
  pushToStartToken,

  /// An activity changed state.
  state,
}

/// The lifecycle state of a Live Activity.
enum LiveActivityState {
  /// Running and visible.
  active,

  /// Ended; may still be on screen until it is dismissed.
  ended,

  /// Removed from the screen.
  dismissed,

  /// Past its stale date.
  stale,

  /// Requested but not yet shown (push-to-start).
  pending,

  /// A state this version does not know.
  unknown,
}

/// Something the system reported about the app's Live Activities.
///
/// Delivered by `GlanceWidget.liveActivityEvents`. Push tokens only arrive for
/// activities started with `pushUpdates: true`, and only on a real device
/// with the push notification entitlement.
class LiveActivityEvent {
  /// Creates an event.
  const LiveActivityEvent({
    required this.type,
    this.activityId,
    this.token,
    this.state,
  });

  /// Reads an event from the platform channel.
  factory LiveActivityEvent.fromMap(Map<Object?, Object?> map) {
    final type = LiveActivityEventType.values.firstWhere(
      (t) => t.name == map['type'],
      orElse: () => LiveActivityEventType.state,
    );
    final state = map['state'] as String?;
    return LiveActivityEvent(
      type: type,
      activityId: map['activityId'] as String?,
      token: map['token'] as String?,
      state: state == null
          ? null
          : LiveActivityState.values.firstWhere(
              (s) => s.name == state,
              orElse: () => LiveActivityState.unknown,
            ),
    );
  }

  /// What this reports.
  final LiveActivityEventType type;

  /// The caller's id of the activity; null for [LiveActivityEventType.pushToStartToken].
  final String? activityId;

  /// The token as lowercase hex, for the two token types.
  final String? token;

  /// The new state, for [LiveActivityEventType.state].
  final LiveActivityState? state;

  @override
  String toString() =>
      'LiveActivityEvent(${type.name}, activityId: $activityId, '
      'token: $token, state: ${state?.name})';
}
