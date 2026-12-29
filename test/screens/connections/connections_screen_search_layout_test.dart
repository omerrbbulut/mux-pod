import 'package:flutter/material.dart';
import 'package:flutter_muxpod/l10n/app_localizations.dart';
import 'package:flutter_muxpod/providers/active_session_provider.dart';
import 'package:flutter_muxpod/providers/connection_provider.dart';
import 'package:flutter_muxpod/screens/connections/connection_search_field.dart';
import 'package:flutter_muxpod/screens/connections/connections_screen.dart';
import 'package:flutter_muxpod/services/keychain/secure_storage.dart';
import 'package:flutter_muxpod/theme/app_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Servers extends ConnectionsNotifier {
  @override
  ConnectionsState build() => const ConnectionsState();
}

class _ManyServers extends ConnectionsNotifier {
  @override
  ConnectionsState build() => ConnectionsState(
    connections: [
      for (var i = 1; i <= 30; i++)
        Connection(
          id: 'host-$i',
          name: 'Host $i',
          host: 'example.test',
          username: 'tester',
          createdAt: DateTime(2026),
        ),
    ],
  );
}

class _NoSessions extends ActiveSessionsNotifier {
  @override
  ActiveSessionsState build() => const ActiveSessionsState();
}

/// Pumps 30 connections on a screen of 360 x 800 with a status bar.
Future<void> _pumpLongList(WidgetTester tester, double statusBar) async {
  SharedPreferences.setMockInitialValues({});
  SecureStorageService.setTestValues({});
  addTearDown(() => SecureStorageService.setTestValues(null));
  tester.view.physicalSize = const Size(720, 1600);
  tester.view.devicePixelRatio = 2;
  tester.view.padding = FakeViewPadding(top: statusBar * 2);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        connectionsProvider.overrideWith(_ManyServers.new),
        activeSessionsProvider.overrideWith(_NoSessions.new),
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const ConnectionsScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Opens the search with a text that all connections match.
Future<void> _openSearch(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.search));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(SearchField), 'host');
  await tester.pumpAndSettle();
}

ScrollPosition _position(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable).first).position;

Future<void> _scrollFarDown(WidgetTester tester) async {
  await tester.drag(find.byType(CustomScrollView), const Offset(0, -1200));
  await tester.pumpAndSettle();
  expect(_position(tester).pixels, greaterThan(500));
}

Rect _titleRect(WidgetTester tester) =>
    tester.getRect(find.text('Connections'));

Rect _buttonRect(WidgetTester tester, IconData icon) =>
    tester.getRect(find.widgetWithIcon(IconButton, icon));

FlexibleSpaceBarSettings _header(WidgetTester tester) =>
    tester.widget(find.byType(FlexibleSpaceBarSettings));

/// The bar can fade out its title and its buttons. Their boxes do not show it.
void _expectToolbarVisible(WidgetTester tester) {
  expect(find.text('Connections'), findsOneWidget);
  expect(_header(tester).toolbarOpacity, 1.0);
}

void _expectTitleBesideButton(WidgetTester tester, IconData icon) {
  final button = _buttonRect(tester, icon);
  expect(_titleRect(tester).right, lessThanOrEqualTo(button.left));
}

/// The title and the buttons are above the field, below the status bar.
void _expectSearchRowApart(WidgetTester tester, double statusBar) {
  _expectToolbarVisible(tester);
  final title = _titleRect(tester);
  final field = tester.getRect(find.byType(SearchField));
  expect(title.top, greaterThanOrEqualTo(statusBar));
  expect(title.bottom, lessThanOrEqualTo(field.top));
  for (final icon in [Icons.search_off, Icons.sort, Icons.settings]) {
    final button = _buttonRect(tester, icon);
    expect(button.top, greaterThanOrEqualTo(statusBar));
    expect(button.overlaps(field), isFalse);
  }
  expect(field.left, greaterThan(0));
  expect(field.right, lessThan(360));
}

void main() {
  testWidgets('opening the search moves neither title nor buttons', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(720, 1600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [connectionsProvider.overrideWith(_Servers.new)],
        child: MaterialApp(
          theme: AppTheme.dark,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const ConnectionsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final title = find.text('Connections');
    final before = tester.getRect(title);

    await tester.tap(find.byIcon(Icons.search));
    await tester.pumpAndSettle();

    expect(tester.getRect(title), before);
    final field = tester.getRect(find.byType(SearchField));
    expect(field.top, greaterThanOrEqualTo(before.bottom));
    expect(field.left, greaterThanOrEqualTo(0));
    expect(field.right, lessThanOrEqualTo(360));
    expect(tester.takeException(), isNull);
  });

  group('with a status bar and a long list', () {
    const statusBar = 24.0;

    // The glyphs of the default test font are much wider than the real ones.
    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      GoogleFonts.spaceGrotesk(fontWeight: FontWeight.w700);
      await GoogleFonts.pendingFonts();
    });

    testWidgets(
      'the header with the search has no overlap while the list scrolls',
      (tester) async {
        await _pumpLongList(tester, statusBar);
        await _openSearch(tester);

        // The boxes of the title and of the first button are not compared
        // here. Near the top of the list the title is larger and its box
        // crosses the box of the button. The visible parts do not cross. A
        // closed search has the same geometry.
        final end = _header(tester).maxExtent + 40;
        for (var offset = 0.0; offset <= end; offset += 8) {
          _position(tester).jumpTo(offset);
          await tester.pump();
          _expectSearchRowApart(tester, statusBar);
        }

        // Far down, the title is small, so its box is compared too.
        await _scrollFarDown(tester);
        _expectSearchRowApart(tester, statusBar);
        _expectTitleBesideButton(tester, Icons.search_off);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('a search that opens in a scrolled list has no overlap', (
      tester,
    ) async {
      await _pumpLongList(tester, statusBar);
      await _scrollFarDown(tester);

      await tester.tap(find.byIcon(Icons.search));
      await tester.pumpAndSettle();
      final input = tester.widget<EditableText>(find.byType(EditableText));
      expect(input.focusNode.hasFocus, isTrue);
      _expectSearchRowApart(tester, statusBar);
      _expectTitleBesideButton(tester, Icons.search_off);

      await tester.enterText(find.byType(SearchField), 'host');
      await tester.pumpAndSettle();
      expect(_position(tester).pixels, greaterThan(500));
      _expectSearchRowApart(tester, statusBar);
      _expectTitleBesideButton(tester, Icons.search_off);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the search button closes the search in a scrolled list', (
      tester,
    ) async {
      await _pumpLongList(tester, 24);
      await _openSearch(tester);
      await _scrollFarDown(tester);

      await tester.tap(find.byIcon(Icons.search_off));
      await tester.pumpAndSettle();

      expect(find.byType(SearchField), findsNothing);
      expect(_position(tester).pixels, greaterThan(500));
      _expectToolbarVisible(tester);
      expect(_titleRect(tester).top, greaterThanOrEqualTo(24));
      for (final button in [Icons.search, Icons.sort, Icons.settings]) {
        expect(_buttonRect(tester, button).top, greaterThanOrEqualTo(24));
      }
      _expectTitleBesideButton(tester, Icons.search);
      expect(tester.takeException(), isNull);
    });
  });
}
