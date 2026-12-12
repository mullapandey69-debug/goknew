import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/theme/app_themes.dart';
import 'package:musify/widgets/glass/ambient_background.dart';
import 'package:musify/widgets/glass/glass_surface.dart';

Future<void> _render(
  WidgetTester tester,
  Brightness brightness,
  String name,
) async {
  final key = GlobalKey();
  tester.view.physicalSize = const Size(720, 1280);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);

  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF7C4DFF),
    brightness: brightness,
  );

  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: getAppTheme(scheme),
        home: AmbientBackground(
          child: Scaffold(
            extendBody: true,
            body: SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (var i = 0; i < 5; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Material(
                        color: scheme.surfaceContainerLow.withValues(
                          alpha: 0.5,
                        ),
                        borderRadius: BorderRadius.circular(16),
                        child: const SizedBox(height: 64),
                      ),
                    ),
                  GlassSurface(
                    borderRadius: BorderRadius.circular(20),
                    child: const SizedBox(height: 72),
                  ),
                ],
              ),
            ),
            bottomNavigationBar: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: GlassSurface(
                  borderRadius: BorderRadius.circular(34),
                  child: NavigationBar(
                    selectedIndex: 0,
                    destinations: const [
                      NavigationDestination(
                        icon: Icon(Icons.home),
                        label: 'a',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.search),
                        label: 'b',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.book),
                        label: 'c',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 500));

  expect(tester.takeException(), isNull);

  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory('build').createSync(recursive: true);
    File('build/glass_preview_$name.png').writeAsBytesSync(
      bytes!.buffer.asUint8List(),
    );
  });
}

void main() {
  setUpAll(() async {
    final dir = Directory.systemTemp.createTempSync('glass_hive');
    Hive.init(dir.path);
    await Hive.openBox('settings');
  });

  testWidgets('glass renders in dark theme', (tester) async {
    await _render(tester, Brightness.dark, 'dark');
  });

  testWidgets('glass renders in light theme', (tester) async {
    await _render(tester, Brightness.light, 'light');
  });
}
