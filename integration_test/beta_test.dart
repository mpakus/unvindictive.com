import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:unvindictive/main.dart';
import 'package:unvindictive/history.dart';
import 'package:unvindictive/board.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Beta: demo, save, edit, export, reset, history', (t) async {
    final folder = await (await getTemporaryDirectory()).createTemp(
      'beta-check-',
    );
    addTearDown(() async {
      if (await folder.exists()) await folder.delete(recursive: true);
    });
    final store = LocalHistory(directory: folder);
    Future<void> select(Finder f) async {
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await t.pumpWidget(Unvindictive(store: store));
    await t.pumpAndSettle();
    await select(find.text('Try without a camera'));
    await select(find.byType(Board));
    await select(find.text('#1 · M'));
    await select(find.text('Move'));
    final rect = t.getRect(find.byType(Board));
    await t.tapAt(rect.centerRight - Offset(rect.width * .26, 0));
    await t.pumpAndSettle();
    await select(find.byType(Board));
    final sessions = await LocalHistory(directory: folder).load();
    expect(sessions.single.total, 16);
    await select(find.byTooltip('Share'));
    expect(find.text('Series images'), findsOneWidget);
    await select(find.text('#1  ·  6'));
    await select(find.byType(BackButton));
    await t.pumpAndSettle();
    await select(find.byTooltip('New series'));
    await select(find.text('Start over'));
    await select(find.text('Finish'));
    await select(find.byTooltip('History'));
    expect(find.textContaining('Demo'), findsOneWidget);
    await select(find.textContaining('Demo'));
    await t.pumpAndSettle();
    expect(find.text('Series images'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
