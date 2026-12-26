import 'dart:io';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:airdrop_connect/main.dart';
import 'package:airdrop_connect/link.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() async {
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
    if (Platform.isWindows) {
      for (final font in [
        'Ahem',
        'Roboto',
        'Segoe UI',
        'sans-serif',
        'CupertinoSystemText',
        'CupertinoSystemDisplay',
      ]) {
        final loader = FontLoader(font);
        for (final name in ['segoeui', 'segoeuib']) {
          loader.addFont(
            Future.value(
              ByteData.sublistView(
                File('C:/Windows/Fonts/$name.ttf').readAsBytesSync(),
              ),
            ),
          );
        }
        await loader.load();
      }
    }
  });

  testWidgets(
    'iPhone pickers add files, folders, photos and videos to one queue',
    (tester) async {
      final home = Directory.systemTemp.createTempSync('air-ios');
      addTearDown(() => home.deleteSync(recursive: true));
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final service = LinkService(home, 'Полученные', 'iPhone')
        ..ips = ['192.168.10.112']
        ..id = 'a' * 64;
      final calls = <String>[];
      final bridge = tester.binding.defaultBinaryMessenger;
      bridge.setMockMethodCallHandler(native, (call) async {
        calls.add(call.method);
        return switch (call.method) {
          'files' => ['Смета.pdf', 'Архив.zip'],
          'folder' => ['Проект'],
          'photos' => ['Закат.heic', 'Парк.jpg'],
          'videos' =>
            calls.where((m) => m == 'videos').length == 1
                ? ['Море.mov']
                : <String>[],
          'destination' => ['Входящие'],
          _ => throw StateError(call.method),
        };
      });
      addTearDown(() => bridge.setMockMethodCallHandler(native, null));
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: AirApp(service: service),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(String title) async {
        await tester.tap(find.text(title).first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await tap('Отправить');
      await tap('Файлы');
      expect(find.text('Очередь (2)'), findsOneWidget);
      if (const bool.fromEnvironment('PREVIEW')) {
        await tester.runAsync(() async {
          final image =
              await (key.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          File('build/iphone.png')
              .writeAsBytesSync(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
      await tap('Папка');
      expect(find.text('Очередь (3)'), findsOneWidget);
      await tap('Фото');
      expect(find.text('Очередь (5)'), findsOneWidget);
      await tap('Видео');
      await tap('Видео');
      expect(find.text('Очередь (6)'), findsOneWidget);
      expect(calls, ['files', 'folder', 'photos', 'videos', 'videos']);
      expect(service.jobs, isEmpty);
      tester.view.physicalSize = const Size(320, 568);
      await tester.pumpAndSettle();
      await tap('Очистить');
      expect(find.text('Очередь (0)'), findsOneWidget);
      tester.view.physicalSize = const Size(375, 667);
      await tester.pumpAndSettle();
      await tap('Настройки');
      await tester.ensureVisible(find.text('Выбрать папку'));
      await tester.pumpAndSettle();
      await tap('Выбрать папку');
      expect(service.folder, 'Входящие');
      expect(calls.last, 'destination');
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets('Desktop and phone, queue, history and appearance', (
    tester,
  ) async {
    final folder = Directory.systemTemp.createTempSync('air-ui');
    addTearDown(() => folder.deleteSync(recursive: true));
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final net = LinkService(folder, 'C:/Downloads/AirDrop Connect', 'PC')
      ..ips = ['192.168.10.112']
      ..id = 'a' * 64;
    final key = GlobalKey();
    Future<void> size(int width, int height) async {
      tester.view.physicalSize = Size(width.toDouble(), height.toDouble());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    Future<void> capture(String name) async {
      if (!const bool.fromEnvironment('PREVIEW')) return;
      await tester.runAsync(() async {
        final image =
            await (key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        File('build/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
        image.dispose();
      });
    }

    Future<void> tap(String text) async {
      await tester.tap(find.text(text).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    tester.view.physicalSize = const Size(1200, 790);
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: AirApp(service: net),
      ),
    );
    await tester.pumpAndSettle();
    await capture('desktop');
    await size(960, 640);
    await capture('small');
    await size(390, 830);
    await capture('phone');
    await size(320, 640);
    await tap('Отправить');
    expect(find.text('Текст'), findsOneWidget);
    await tap('Текст');
    await tester.enterText(find.byType(TextField), 'Сообщение');
    await tap('Добавить');
    expect(find.text('Очередь (1)'), findsOneWidget);
    await tap('Очистить');
    await tap('Получить');
    final peer = Peer('192.168.10.101', 'Android', 'c' * 64);
    net.peers[peer.id] = peer;
    net.jobs.add(
      Job('Trip_Photos.zip', 1200000, peer, false, 'Trip_Photos.zip')
        ..busy = true
        ..done = 820000,
    );
    for (final file in ['Видео.mp4', 'Договор.pdf', 'Документы.zip']) {
      net.history.add({
        'name': file,
        'path': file,
        'date': DateTime.now().toIso8601String(),
        'peer': peer.name,
        'sending': false,
        'size': 978432,
        'sum': 'abc',
      });
    }
    net.update();
    await size(390, 820);
    await capture('mobile-active');
    await size(1280, 680);
    await capture('desktop-active');
    await size(960, 635);
    await tap('Настройки');
    await tap('Неоновое свечение');
    await tap('Миниатюры фото');
    await tester.tap(find.byTooltip('Фиолетовый'));
    await tester.pumpAndSettle();
    await tap('Тёмная тема');
    final settings = jsonDecode(net.config.readAsStringSync());
    expect(settings['accent'], 'purple');
    expect(settings['glow'], false);
    expect(settings['dark'], false);
    expect(settings['previews'], false);
    await size(375, 810);
    await capture('settings');
    await tap('Файлы');
    expect(find.text('Видео.mp4'), findsOneWidget);
    await tap('Передачи');
    expect(find.text('Trip_Photos.zip'), findsOneWidget);
    await tap('Главная');
    await size(320, 640);
  });
}
