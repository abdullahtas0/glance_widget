import 'package:flutter_test/flutter_test.dart';
import 'package:glance_widget/glance_widget.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('GlanceBackground.configureUpdate', () {
    for (final template in GlanceTemplate.values.where(
      (t) => !GlanceBackground.supportedTemplates.contains(t),
    )) {
      test('rejects ${template.name}, naming what is supported', () async {
        await expectLater(
          GlanceBackground.configureUpdate(
            widgetId: 'w',
            template: template,
            apiUrl: 'https://example.com',
            title: 'T',
            valuePath: r'$.v',
          ),
          throwsA(
            isA<ArgumentError>().having(
              (e) => e.message,
              'message',
              allOf(contains('simple'), contains('progress'), contains('list')),
            ),
          ),
        );
      });
    }

    test('supports simple, progress and list', () {
      expect(GlanceBackground.supportedTemplates, [
        GlanceTemplate.simple,
        GlanceTemplate.progress,
        GlanceTemplate.list,
      ]);
    });
  });
}
