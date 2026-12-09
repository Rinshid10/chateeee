import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lestsschatee/core/supabase/supabase_providers.dart';
import 'package:lestsschatee/core/theme/app_theme.dart';
import 'package:lestsschatee/features/app_lock/application/app_lock_controller.dart';
import 'package:lestsschatee/features/app_lock/data/pin_store.dart';
import 'package:lestsschatee/features/app_lock/presentation/app_lock_gate.dart';
import 'package:lestsschatee/features/app_lock/presentation/mpin_setup_screen.dart';

class _FakeStore implements PinStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String userId) async => values[userId];

  @override
  Future<void> write(String userId, String value) async =>
      values[userId] = value;

  @override
  Future<void> delete(String userId) async => values.remove(userId);
}

Future<void> _type(WidgetTester tester, String pin) async {
  for (final digit in pin.split('')) {
    await tester.tap(find.text(digit));
    await tester.pump();
  }
  // The pad waits a moment after the last digit.
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => AppTheme.useSystemFont = true);

  test('the MPIN is stored as a salted hash, not as typed', () {
    final stored = hashPin('1234');
    expect(stored.contains('1234'), isFalse);
    expect(hashPin('1234'), isNot(stored), reason: 'salt differs each time');
    expect(verifyPin('1234', stored), isTrue);
    expect(verifyPin('1235', stored), isFalse);
    expect(verifyPin('1234', 'garbage'), isFalse);
  });

  for (final size in const [Size(320, 568), Size(430, 932)]) {
    testWidgets('locks on start and unlocks with the MPIN ($size)', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final store = _FakeStore()..values['me'] = hashPin('2580');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserIdProvider.overrideWithValue('me'),
            pinStoreProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            builder: (context, child) => AppLockGate(child: child!),
            home: const Scaffold(body: Text('Secret chats')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Enter your MPIN'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _type(tester, '1111');
      expect(find.textContaining("isn't right"), findsOneWidget);
      expect(find.text('Enter your MPIN'), findsOneWidget);

      await _type(tester, '2580');
      expect(find.text('Enter your MPIN'), findsNothing);
      expect(find.text('Secret chats'), findsOneWidget);
    });
  }

  testWidgets('five wrong tries start a cooldown', (tester) async {
    final store = _FakeStore()..values['me'] = hashPin('2580');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserIdProvider.overrideWithValue('me'),
          pinStoreProvider.overrideWithValue(store),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => AppLockGate(child: child!),
          home: const Scaffold(body: Text('Secret chats')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (var i = 0; i < 5; i++) {
      await _type(tester, '0000');
    }
    expect(find.textContaining('Too many tries'), findsOneWidget);

    // Even the right MPIN is refused during the cooldown.
    await _type(tester, '2580');
    expect(find.text('Enter your MPIN'), findsOneWidget);
  });

  testWidgets('no lock screen when no MPIN is set', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserIdProvider.overrideWithValue('me'),
          pinStoreProvider.overrideWithValue(_FakeStore()),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => AppLockGate(child: child!),
          home: const Scaffold(body: Text('Secret chats')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Enter your MPIN'), findsNothing);
  });

  testWidgets('creating an MPIN asks twice and saves it', (tester) async {
    final store = _FakeStore();
    final container = ProviderContainer(
      overrides: [
        currentUserIdProvider.overrideWithValue('me'),
        pinStoreProvider.overrideWithValue(store),
      ],
    );
    addTearDown(container.dispose);
    container.listen(appLockProvider, (_, _) {});

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showMpinFlow(context, MpinFlow.create),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Create MPIN'), findsOneWidget);
    await _type(tester, '1234');
    expect(find.text('Confirm MPIN'), findsOneWidget);

    await _type(tester, '9999');
    expect(find.textContaining("didn't match"), findsOneWidget);
    expect(store.values, isEmpty);

    await _type(tester, '1234');
    await _type(tester, '1234');
    expect(find.byType(MpinSetupScreen), findsNothing);
    expect(verifyPin('1234', store.values['me']!), isTrue);
    expect(container.read(appLockProvider).hasPin, isTrue);
    expect(container.read(appLockProvider).locked, isFalse);
  });
}
