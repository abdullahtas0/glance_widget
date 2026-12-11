import 'dart:ui';

import 'package:glance_widget_platform_interface/src/types/glance_exception.dart';
import 'package:glance_widget_platform_interface/src/types/map_reader.dart';

/// Base class for all widget data models.
/// Sealed — cannot be extended outside this library.
sealed class WidgetData {
  /// Creates widget data that optionally opens [deepLinkUri] when tapped.
  const WidgetData({this.deepLinkUri});

  /// Optional URI opened by the host app when the widget is tapped.
  final String? deepLinkUri;

  /// The template type this data corresponds to.
  GlanceTemplate get template;

  /// Serializes this data for platform channel communication.
  Map<String, dynamic> toMap();

  /// Rebuilds the data of a [template] from a map that [toMap] produced.
  ///
  /// The plugin stores what it sent and reads it back through here, so the
  /// mapping between wire fields and Dart classes exists in one place rather
  /// than being written a second time in Kotlin and a third time in Swift.
  ///
  /// Throws [GlanceWidgetFormatException] if a field is missing or has the
  /// wrong type.
  static WidgetData fromMap(
    GlanceTemplate template,
    Map<Object?, Object?> map,
  ) {
    final reader = MapReader(map, template.name);
    return switch (template) {
      GlanceTemplate.simple => SimpleWidgetData.fromReader(reader),
      GlanceTemplate.progress => ProgressWidgetData.fromReader(reader),
      GlanceTemplate.list => ListWidgetData.fromReader(reader),
      GlanceTemplate.image => ImageWidgetData.fromReader(reader),
      GlanceTemplate.chart => ChartWidgetData.fromReader(reader),
      GlanceTemplate.calendar => CalendarWidgetData.fromReader(reader),
      GlanceTemplate.gauge => GaugeWidgetData.fromReader(reader),
    };
  }

  /// Checks the invariants that must hold before this data crosses to the
  /// native side, throwing [GlanceWidgetValidationException] when one does not.
  ///
  /// The constructors also assert most of these, which turns a mistake in a
  /// `const` literal into a compile error -- the earliest and cheapest place to
  /// catch it. Asserts are stripped from release builds and cannot examine a
  /// list's length at all without silently making the constructor non-const, so
  /// they are not enough on their own. This runs on every build, for data
  /// assembled at runtime from a server response just as much as for a literal.
  void validate() {}

  /// Throws unless [value] is a non-empty string.
  static void checkNotEmpty(String value, String field) {
    if (value.isEmpty) {
      throw GlanceWidgetValidationException(
        '$field cannot be empty',
        field: field,
        invalidValue: value,
      );
    }
  }

  /// Throws unless [value] holds at least one element.
  static void checkNotEmptyList(List<Object?> value, String field) {
    if (value.isEmpty) {
      throw GlanceWidgetValidationException(
        '$field cannot be empty',
        field: field,
        invalidValue: value,
      );
    }
  }
}

/// Widget template types.
enum GlanceTemplate {
  /// Simple widget with title, value, and optional subtitle.
  simple,

  /// Progress widget with circular or linear progress indicator.
  progress,

  /// List widget with scrollable items.
  list,

  /// Image widget with title, image, and optional subtitle.
  image,

  /// Chart/graph widget with data points visualization.
  chart,

  /// Calendar/event widget with date and event list.
  calendar,

  /// Gauge/metric widget with radial or dashboard display.
  gauge,
}

/// Data model for Simple Widget template.
class SimpleWidgetData extends WidgetData {
  /// Creates a SimpleWidgetData with required title and value.
  ///
  /// Throws [AssertionError] if:
  /// - [title] is empty
  /// - [value] is empty
  const SimpleWidgetData({
    required this.title,
    required this.value,
    this.subtitle,
    this.subtitleColor,
    this.iconName,
    this.iconBase64,
    this.actions,
    super.deepLinkUri,
  }) : assert(title.length > 0, 'title cannot be empty'),
       assert(value.length > 0, 'value cannot be empty');

  /// Rebuilds this data from a map [toMap] produced.
  factory SimpleWidgetData.fromReader(MapReader reader) => SimpleWidgetData(
    title: reader.requireString('title'),
    value: reader.requireString('value'),
    subtitle: reader.optionalString('subtitle'),
    subtitleColor: reader.color('subtitleColor'),
    iconName: reader.optionalString('iconName'),
    iconBase64: reader.optionalString('iconBase64'),
    actions: GlanceButton._read(reader),
    deepLinkUri: reader.optionalString('deepLinkUri'),
  );

  /// The main title of the widget.
  final String title;

  /// The primary value to display (large text).
  final String value;

  /// Optional subtitle text (smaller, below value).
  final String? subtitle;

  /// Optional color for the subtitle text.
  final Color? subtitleColor;

  /// Optional icon name (predefined icons like 'bitcoin', 'ethereum', etc.)
  final String? iconName;

  /// Optional custom icon as base64 encoded image.
  final String? iconBase64;

  /// Buttons shown under the value, at most [GlanceButton.maxPerWidget].
  final List<GlanceButton>? actions;

  @override
  void validate() {
    WidgetData.checkNotEmpty(title, 'title');
    WidgetData.checkNotEmpty(value, 'value');
    GlanceButton.validateAll(actions);
  }

  @override
  GlanceTemplate get template => GlanceTemplate.simple;

  @override
  Map<String, dynamic> toMap() => {
    'title': title,
    'value': value,
    'subtitle': subtitle,
    'subtitleColor': subtitleColor?.toARGB32(),
    'iconName': iconName,
    'iconBase64': iconBase64,
    if (actions != null) 'actions': actions!.map((a) => a.toMap()).toList(),
    'deepLinkUri': deepLinkUri,
  };
}

/// A button on a widget that runs the app's interactivity callback.
///
/// Pressing it does not open the app. On Android the callback registered with
/// `GlanceWidget.registerInteractivityCallback` runs at once in the
/// background; on iOS 17+ the press is queued by an App Intent and the
/// callback runs when the app next starts. The action it receives carries
/// [id] as `GlanceWidgetAction.actionId`.
class GlanceButton {
  /// Creates a button identified by [id] and showing [label].
  const GlanceButton({required this.id, required this.label, this.iconName})
    : assert(id.length > 0, 'id cannot be empty');

  /// Rebuilds a button from a map [toMap] produced.
  factory GlanceButton.fromReader(MapReader reader) => GlanceButton(
    id: reader.requireString('id'),
    label: reader.requireString('label'),
    iconName: reader.optionalString('iconName'),
  );

  /// The most buttons one widget shows; there is no room for more.
  static const int maxPerWidget = 3;

  /// What the callback receives as `actionId`.
  final String id;

  /// The text on the button.
  final String label;

  /// An optional SF Symbol name (iOS) shown before the label.
  final String? iconName;

  /// Serialises this button for the platform channel.
  Map<String, dynamic> toMap() => {
    'id': id,
    'label': label,
    if (iconName != null) 'iconName': iconName,
  };

  /// Throws unless every button has an id, the ids are unique, and there are
  /// no more than [maxPerWidget].
  static void validateAll(List<GlanceButton>? actions) {
    if (actions == null) return;
    if (actions.length > maxPerWidget) {
      throw GlanceWidgetValidationException(
        'a widget shows at most $maxPerWidget buttons',
        field: 'actions',
        invalidValue: actions.length,
      );
    }
    final seen = <String>{};
    for (final action in actions) {
      WidgetData.checkNotEmpty(action.id, 'actions.id');
      if (!seen.add(action.id)) {
        throw GlanceWidgetValidationException(
          'button id "${action.id}" is used twice',
          field: 'actions.id',
          invalidValue: action.id,
        );
      }
    }
  }

  static List<GlanceButton>? _read(MapReader reader) {
    if (reader['actions'] == null) return null;
    return reader.readers('actions').map(GlanceButton.fromReader).toList();
  }
}

/// Progress type enum for Progress Widget.
enum ProgressType {
  /// Circular progress indicator.
  circular,

  /// Linear/horizontal progress bar.
  linear,
}

/// Data model for Progress Widget template.
class ProgressWidgetData extends WidgetData {
  /// Creates a ProgressWidgetData with required title and progress.
  ///
  /// Throws [AssertionError] if:
  /// - [title] is empty
  /// - [progress] is not between 0.0 and 1.0
  const ProgressWidgetData({
    required this.title,
    required this.progress,
    this.subtitle,
    this.progressType = ProgressType.circular,
    this.progressColor,
    this.trackColor,
    this.actions,
    super.deepLinkUri,
  }) : assert(title.length > 0, 'title cannot be empty'),
       assert(
         progress >= 0.0 && progress <= 1.0,
         'progress must be between 0.0 and 1.0',
       );

  /// Rebuilds this data from a map [toMap] produced.
  factory ProgressWidgetData.fromReader(MapReader reader) => ProgressWidgetData(
    title: reader.requireString('title'),
    progress: reader.requireDouble('progress'),
    subtitle: reader.optionalString('subtitle'),
    progressType: reader.enumByName('progressType', ProgressType.values),
    progressColor: reader.color('progressColor'),
    trackColor: reader.color('trackColor'),
    actions: GlanceButton._read(reader),
    deepLinkUri: reader.optionalString('deepLinkUri'),
  );

  /// The title of the widget.
  final String title;

  /// Progress value between 0.0 and 1.0.
  final double progress;

  /// Optional subtitle text.
  final String? subtitle;

  /// The type of progress indicator.
  final ProgressType progressType;

  /// Optional color for the progress indicator.
  final Color? progressColor;

  /// Optional background color for the progress track.
  final Color? trackColor;

  /// Buttons shown under the progress, at most [GlanceButton.maxPerWidget].
  final List<GlanceButton>? actions;

  @override
  void validate() {
    WidgetData.checkNotEmpty(title, 'title');
    if (progress < 0.0 || progress > 1.0 || progress.isNaN) {
      throw GlanceWidgetValidationException(
        'progress must be between 0.0 and 1.0',
        field: 'progress',
        invalidValue: progress,
      );
    }
    GlanceButton.validateAll(actions);
  }

  @override
  GlanceTemplate get template => GlanceTemplate.progress;

  @override
  Map<String, dynamic> toMap() => {
    'title': title,
    'progress': progress,
    'subtitle': subtitle,
    'progressType': progressType.name,
    'progressColor': progressColor?.toARGB32(),
    'trackColor': trackColor?.toARGB32(),
    if (actions != null) 'actions': actions!.map((a) => a.toMap()).toList(),
    'deepLinkUri': deepLinkUri,
  };
}

/// Data model for a single list item.
class GlanceListItem {
  /// Creates a single row of a list widget.
  const GlanceListItem({
    required this.text,
    this.checked = false,
    this.secondaryText,
    this.iconName,
  });

  /// Rebuilds one row from a map [toMap] produced.
  factory GlanceListItem.fromReader(MapReader reader) => GlanceListItem(
    text: reader.requireString('text'),
    checked: reader.boolOr('checked', false),
    secondaryText: reader.optionalString('secondaryText'),
    iconName: reader.optionalString('iconName'),
  );

  /// The text content of the item.
  final String text;

  /// Whether the item is checked (for checkbox lists).
  final bool checked;

  /// Optional secondary text.
  final String? secondaryText;

  /// Optional icon name.
  final String? iconName;

  /// Serialises this row for transport over a platform channel.
  Map<String, dynamic> toMap() => {
    'text': text,
    'checked': checked,
    'secondaryText': secondaryText,
    'iconName': iconName,
  };
}

/// Data model for List Widget template.
class ListWidgetData extends WidgetData {
  /// Creates a ListWidgetData with required title and items.
  ///
  /// Throws [AssertionError] if:
  /// - [title] is empty
  /// - [maxItems] is not between 1 and 20
  const ListWidgetData({
    required this.title,
    required this.items,
    this.showCheckboxes = false,
    this.maxItems = 5,
    super.deepLinkUri,
  }) : assert(title.length > 0, 'title cannot be empty'),
       assert(
         maxItems >= 1 && maxItems <= 20,
         'maxItems must be between 1 and 20',
       );

  /// Rebuilds this data from a map [toMap] produced.
  factory ListWidgetData.fromReader(MapReader reader) => ListWidgetData(
    title: reader.requireString('title'),
    items: reader.readers('items').map(GlanceListItem.fromReader).toList(),
    showCheckboxes: reader.boolOr('showCheckboxes', false),
    maxItems: reader.intOr('maxItems', 5),
    deepLinkUri: reader.optionalString('deepLinkUri'),
  );

  /// The title of the widget.
  final String title;

  /// List of items to display.
  final List<GlanceListItem> items;

  /// Whether to show checkboxes for items.
  final bool showCheckboxes;

  /// Maximum number of items to display (default: 5).
  final int maxItems;

  @override
  void validate() {
    WidgetData.checkNotEmpty(title, 'title');
    if (maxItems < 1 || maxItems > 20) {
      throw GlanceWidgetValidationException(
        'maxItems must be between 1 and 20',
        field: 'maxItems',
        invalidValue: maxItems,
      );
    }
  }

  @override
  GlanceTemplate get template => GlanceTemplate.list;

  @override
  Map<String, dynamic> toMap() => {
    'title': title,
    'items': items.map((e) => e.toMap()).toList(),
    'showCheckboxes': showCheckboxes,
    'maxItems': maxItems,
    'deepLinkUri': deepLinkUri,
  };
}

/// Image fit mode for Image Widget.
enum ImageFit {
  /// Scale the image to cover the entire widget area, cropping if needed.
  cover,

  /// Scale the image to fit within the widget area, maintaining aspect ratio.
  contain,

  /// Stretch the image to fill the widget area exactly.
  fill,
}

/// Data model for Image Widget template.
class ImageWidgetData extends WidgetData {
  /// Creates an ImageWidgetData with required title.
  ///
  /// At least one of [imageUrl] or [imageBase64] should be provided.
  ///
  /// Throws [AssertionError] if [title] is empty.
  const ImageWidgetData({
    required this.title,
    this.imageUrl,
    this.imageBase64,
    this.subtitle,
    this.fit = ImageFit.cover,
    super.deepLinkUri,
  }) : assert(title.length > 0, 'title cannot be empty');

  /// Rebuilds this data from a map [toMap] produced.
  factory ImageWidgetData.fromReader(MapReader reader) => ImageWidgetData(
    title: reader.requireString('title'),
    imageUrl: reader.optionalString('imageUrl'),
    imageBase64: reader.optionalString('imageBase64'),
    subtitle: reader.optionalString('subtitle'),
    fit: reader.enumByName('fit', ImageFit.values),
    deepLinkUri: reader.optionalString('deepLinkUri'),
  );

  /// The title of the widget.
  final String title;

  /// Optional URL to load the image from.
  final String? imageUrl;

  /// Optional base64 encoded image data.
  final String? imageBase64;

  /// Optional subtitle text.
  final String? subtitle;

  /// How the image should be fitted in the widget.
  final ImageFit fit;

  @override
  void validate() {
    WidgetData.checkNotEmpty(title, 'title');
    // Documented as "at least one of imageUrl or imageBase64", but nothing
    // enforced it, so a widget with neither was accepted and drew a blank box.
    if ((imageUrl == null || imageUrl!.isEmpty) &&
        (imageBase64 == null || imageBase64!.isEmpty)) {
      throw const GlanceWidgetValidationException(
        'ImageWidgetData needs either imageUrl or imageBase64',
        field: 'imageUrl',
      );
    }
  }

  @override
  GlanceTemplate get template => GlanceTemplate.image;

  @override
  Map<String, dynamic> toMap() => {
    'title': title,
    'imageUrl': imageUrl,
    'imageBase64': imageBase64,
    'subtitle': subtitle,
    'fit': fit.name,
    'deepLinkUri': deepLinkUri,
  };
}

/// Chart type for Chart Widget.
enum ChartType {
  /// Line chart connecting data points.
  line,

  /// Bar chart with vertical bars.
  bar,

  /// Sparkline (minimal line chart without axes).
  sparkline,
}

/// Data model for Chart Widget template.
class ChartWidgetData extends WidgetData {
  /// Creates a ChartWidgetData with required title and data points.
  ///
  /// Throws [AssertionError] in debug builds if [title] is empty. An empty
  /// [dataPoints] is rejected by [validate] when the data is dispatched: a
  /// `List.length` check in a `const` constructor would silently make this
  /// class non-const.
  const ChartWidgetData({
    required this.title,
    required this.dataPoints,
    this.chartType = ChartType.line,
    this.color,
    this.subtitle,
    super.deepLinkUri,
  }) : assert(title.length > 0, 'title cannot be empty');

  /// Rebuilds this data from a map [toMap] produced.
  factory ChartWidgetData.fromReader(MapReader reader) => ChartWidgetData(
    title: reader.requireString('title'),
    dataPoints: reader.doubles('dataPoints'),
    chartType: reader.enumByName('chartType', ChartType.values),
    color: reader.color('color'),
    subtitle: reader.optionalString('subtitle'),
    deepLinkUri: reader.optionalString('deepLinkUri'),
  );

  /// The title of the widget.
  final String title;

  /// Data points to visualize.
  final List<double> dataPoints;

  /// The type of chart to display.
  final ChartType chartType;

  /// Optional color for the chart.
  final Color? color;

  /// Optional subtitle text.
  final String? subtitle;

  @override
  void validate() {
    WidgetData.checkNotEmpty(title, 'title');
    WidgetData.checkNotEmptyList(dataPoints, 'dataPoints');
  }

  @override
  GlanceTemplate get template => GlanceTemplate.chart;

  @override
  Map<String, dynamic> toMap() => {
    'title': title,
    'dataPoints': dataPoints,
    'chartType': chartType.name,
    'color': color?.toARGB32(),
    'subtitle': subtitle,
    'deepLinkUri': deepLinkUri,
  };
}

/// Data model for a single calendar event.
class CalendarEvent {
  /// Creates a single entry of a calendar widget.
  const CalendarEvent({
    required this.time,
    required this.title,
    this.color,
    this.isAllDay = false,
  });

  /// Rebuilds one event from a map [toMap] produced.
  factory CalendarEvent.fromReader(MapReader reader) => CalendarEvent(
    time: reader.requireString('time'),
    title: reader.requireString('title'),
    color: reader.color('color'),
    isAllDay: reader.boolOr('isAllDay', false),
  );

  /// Time string (e.g. "09:00" or "All Day").
  final String time;

  /// Event title.
  final String title;

  /// Optional color for the event indicator.
  final Color? color;

  /// Whether this is an all-day event.
  final bool isAllDay;

  /// Serialises this event for transport over a platform channel.
  Map<String, dynamic> toMap() => {
    'time': time,
    'title': title,
    'color': color?.toARGB32(),
    'isAllDay': isAllDay,
  };
}

/// Data model for Calendar Widget template.
class CalendarWidgetData extends WidgetData {
  /// Creates a CalendarWidgetData with required title, date, and events.
  ///
  /// Throws [AssertionError] if:
  /// - [title] is empty
  /// - [maxEvents] is not between 1 and 10
  const CalendarWidgetData({
    required this.title,
    required this.date,
    required this.events,
    this.maxEvents = 5,
    super.deepLinkUri,
  }) : assert(title.length > 0, 'title cannot be empty'),
       assert(
         maxEvents >= 1 && maxEvents <= 10,
         'maxEvents must be between 1 and 10',
       );

  /// Rebuilds this data from a map [toMap] produced.
  factory CalendarWidgetData.fromReader(MapReader reader) => CalendarWidgetData(
    title: reader.requireString('title'),
    date: reader.dateTime('date'),
    events: reader.readers('events').map(CalendarEvent.fromReader).toList(),
    maxEvents: reader.intOr('maxEvents', 5),
    deepLinkUri: reader.optionalString('deepLinkUri'),
  );

  /// The title of the widget (e.g. "Today's Events").
  final String title;

  /// The date to display.
  final DateTime date;

  /// List of events for the date.
  final List<CalendarEvent> events;

  /// Maximum number of events to show (default: 5).
  final int maxEvents;

  @override
  void validate() {
    WidgetData.checkNotEmpty(title, 'title');
    if (maxEvents < 1 || maxEvents > 10) {
      throw GlanceWidgetValidationException(
        'maxEvents must be between 1 and 10',
        field: 'maxEvents',
        invalidValue: maxEvents,
      );
    }
  }

  @override
  GlanceTemplate get template => GlanceTemplate.calendar;

  @override
  Map<String, dynamic> toMap() => {
    'title': title,
    'date': date.toIso8601String(),
    'events': events.map((e) => e.toMap()).toList(),
    'maxEvents': maxEvents,
    'deepLinkUri': deepLinkUri,
  };
}

/// Gauge display type.
enum GaugeType {
  /// Radial/circular gauge.
  radial,

  /// Dashboard-style metric cards.
  dashboard,
}

/// Data model for a single gauge metric.
class GaugeMetric {
  /// Creates a GaugeMetric with required label, value, and maxValue.
  ///
  /// Throws [AssertionError] if [maxValue] is <= 0.
  const GaugeMetric({
    required this.label,
    required this.value,
    required this.maxValue,
    this.color,
    this.unit,
  }) : assert(maxValue > 0, 'maxValue must be greater than 0');

  /// Rebuilds one metric from a map [toMap] produced.
  factory GaugeMetric.fromReader(MapReader reader) => GaugeMetric(
    label: reader.requireString('label'),
    value: reader.requireDouble('value'),
    maxValue: reader.requireDouble('maxValue'),
    color: reader.color('color'),
    unit: reader.optionalString('unit'),
  );

  /// Label for the metric.
  final String label;

  /// Current value.
  final double value;

  /// Maximum value for the gauge.
  final double maxValue;

  /// Optional color for the metric.
  final Color? color;

  /// Optional unit string (e.g. "%", "km/h").
  final String? unit;

  /// Serialises this metric for transport over a platform channel.
  Map<String, dynamic> toMap() => {
    'label': label,
    'value': value,
    'maxValue': maxValue,
    'color': color?.toARGB32(),
    'unit': unit,
  };
}

/// Data model for Gauge Widget template.
class GaugeWidgetData extends WidgetData {
  /// Creates a GaugeWidgetData with required title and metrics.
  ///
  /// Throws [AssertionError] in debug builds if [title] is empty. An empty
  /// [metrics] is rejected by [validate] when the data is dispatched: a
  /// `List.length` check in a `const` constructor would silently make this
  /// class non-const.
  const GaugeWidgetData({
    required this.title,
    required this.metrics,
    this.gaugeType = GaugeType.radial,
    super.deepLinkUri,
  }) : assert(title.length > 0, 'title cannot be empty');

  /// Rebuilds this data from a map [toMap] produced.
  factory GaugeWidgetData.fromReader(MapReader reader) => GaugeWidgetData(
    title: reader.requireString('title'),
    metrics: reader.readers('metrics').map(GaugeMetric.fromReader).toList(),
    gaugeType: reader.enumByName('gaugeType', GaugeType.values),
    deepLinkUri: reader.optionalString('deepLinkUri'),
  );

  /// The title of the widget.
  final String title;

  /// Metrics to display.
  final List<GaugeMetric> metrics;

  /// The type of gauge display.
  final GaugeType gaugeType;

  @override
  void validate() {
    WidgetData.checkNotEmpty(title, 'title');
    WidgetData.checkNotEmptyList(metrics, 'metrics');
    for (final metric in metrics) {
      if (metric.maxValue <= 0) {
        throw GlanceWidgetValidationException(
          'maxValue must be greater than 0',
          field: 'metrics.maxValue',
          invalidValue: metric.maxValue,
        );
      }
    }
  }

  @override
  GlanceTemplate get template => GlanceTemplate.gauge;

  @override
  Map<String, dynamic> toMap() => {
    'title': title,
    'metrics': metrics.map((e) => e.toMap()).toList(),
    'gaugeType': gaugeType.name,
    'deepLinkUri': deepLinkUri,
  };
}
