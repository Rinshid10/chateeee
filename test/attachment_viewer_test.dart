import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lestsschatee/core/theme/app_theme.dart';
import 'package:lestsschatee/features/conversation/presentation/attachment_viewer.dart';

void main() {
  setUpAll(() => AppTheme.useSystemFont = true);

  testWidgets('photo viewer opens full screen with download and close', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showAttachmentViewer(
                context,
                path: 'c1/photo.jpg',
                imageUrl: 'https://example.invalid/photo.jpg',
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.byType(AttachmentViewer), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(find.byTooltip('Download'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(AttachmentViewer), findsNothing);
  });
}
