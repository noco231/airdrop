import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:path/path.dart' as p;

import 'link.dart';
import 'artwork.dart';
import 'appearance.dart';

part 'dashboard.dart';
part 'files.dart';

const native = MethodChannel('air/native');
final android = Platform.isAndroid;
bool get ios => defaultTargetPlatform == TargetPlatform.iOS;
bool get handheld => android || ios;
const root = '/storage/emulated/0';
String bytes(num value) {
  double n = value.toDouble();
  for (final u in ['Б', 'КБ', 'МБ', 'ГБ', 'ТБ', 'ПБ']) {
    if (n < 1024)
      return n.toStringAsFixed(n >= 100 || u == 'Б' ? 0 : 1) + ' ' + u;
    n /= 1024;
  }
  return value.toString();
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AirApp());
}

class AirApp extends StatefulWidget {
  final LinkService? service;
  const AirApp({super.key, this.service});
  @override
  State<AirApp> createState() => _AirAppState();
}

class _AirAppState extends State<AirApp> {
  final nav = GlobalKey<NavigatorState>();
  final messenger = GlobalKey<ScaffoldMessengerState>();
  LinkService? link;
  LinkService get net => link!;
  Peer? target;
  int tab = 0;
  bool sending = false;
  Appearance get ui => Appearance(
    link?.dark ?? true,
    link?.accent ?? 'cyan',
    link?.glow ?? true,
  );
  bool get hasFiles => selection.isNotEmpty || draft.isNotEmpty;
  void navigate(int page) => setState(() => tab = page);
  void showSend(bool value) => setState(() => sending = value);
  String? error;
  bool connecting = false, hover = false;
  bool importing = false;
  String? inbox, staging;
  String get folderLabel => !ios
      ? net.folder
      : net.folder == inbox
      ? 'На iPhone › AirDrop Connect › Полученные'
      : p.basename(net.folder);
  final selection = <String>{};
  String draft = '';
  bool picture(String path) => const {
    '.jpg',
    '.jpeg',
    '.png',
    '.gif',
    '.webp',
    '.bmp',
    '.heic',
    '.heif',
    '.avif',
  }.contains(p.extension(path).toLowerCase());
  Widget photo(String path, {double size = 54}) => ClipRRect(
    borderRadius: BorderRadius.circular(14),
    child: Image.file(
      File(path),
      width: size,
      height: size,
      fit: BoxFit.cover,
      cacheWidth: (size * 2).round(),
      errorBuilder: (_, _, _) => const Icon(Icons.image_not_supported_outlined),
    ),
  );
  Future<void> photos() async {
    if (ios) return importItems('photos');
    try {
      if (android) {
        if (await native.invokeMethod<bool>('photos') != true)
          await pick(false);
      } else {
        selection.addAll(await native.invokeListMethod<String>('photos') ?? []);
        refresh();
      }
    } catch (_) {
      toast('Не удалось открыть галерею');
    }
  }

  Future<void> importItems(String method) async {
    if (importing) return;
    setState(() => importing = true);
    try {
      final paths = await native.invokeListMethod<String>(method);
      if (!mounted || paths == null || paths.isEmpty) return;
      selection.addAll(paths);
      sending = true;
      tab = 0;
    } on PlatformException catch (e) {
      toast(e.message ?? 'Не удалось добавить выбранные файлы');
    } finally {
      importing = false;
      refresh();
    }
  }

  Future<void> clearStaged(Iterable<String> paths) async {
    final root = staging;
    if (root == null) return;
    for (final path in paths) {
      final dir = p.dirname(path);
      if (p.dirname(dir) != root) continue;
      try {
        await Directory(dir).delete(recursive: true);
      } on FileSystemException {
        // iOS may have already reclaimed the cache.
      }
    }
  }

  Future<List<Peer>> discoverPhones(LinkService service) async {
    final devices = await native.invokeListMethod<dynamic>('discover', {
      'id': service.id,
      'port': service.service,
    });
    return [
      for (final device in devices ?? [])
        Peer(device['ip'], device['name'], device['id']),
    ];
  }

  Future<void> openItem(String path, String? message) async {
    if (message != null) {
      await showDialog<void>(
        context: screen,
        builder: (ctx) => AlertDialog(
          title: const Text('Сообщение'),
          content: SingleChildScrollView(child: SelectableText(message)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Закрыть'),
            ),
            FilledButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: message));
                Navigator.pop(ctx);
                toast('Скопировано');
              },
              icon: const Icon(Icons.copy_rounded),
              label: const Text('Копировать'),
            ),
          ],
        ),
      );
      return;
    }
    try {
      if (!await FileSystemEntity.isFile(path) &&
          !await FileSystemEntity.isDirectory(path)) {
        toast('Файл перемещён или удалён');
        return;
      }
      if (await native.invokeMethod<bool>('open', path) != true)
        toast(
          'Не удалось открыть файл. Проверьте доступ и наличие приложения для этого формата.',
        );
    } catch (_) {
      toast('Не удалось открыть файл');
    }
  }

  Future<void> compose() async {
    final controller = TextEditingController(text: draft);
    final result = await showDialog<String>(
      context: screen,
      builder: (ctx) => AlertDialog(
        title: const Text('Текст сообщения'),
        content: SizedBox(
          width: 470,
          child: TextField(
            controller: controller,
            autofocus: true,
            minLines: 4,
            maxLines: 10,
            decoration: const InputDecoration(
              hintText: 'Введите текст или вставьте из буфера обмена',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('Добавить'),
          ),
        ],
      ),
    );
    if (result == null) return;
    if (utf8.encode(result).length > 4194304) {
      toast('Для текста больше 4 МБ выберите файл');
      return;
    }
    draft = result.trim().isEmpty ? '' : result;
    refresh();
  }

  Timer? clock;
  BuildContext get screen => nav.currentState!.overlay!.context;
  void refresh() {
    if (mounted) setState(() {});
  }

  void toast(String msg) {
    messenger.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<bool> confirm(String title, String message) async =>
      await showDialog<bool>(
        context: screen,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: SelectableText(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Подтвердить'),
            ),
          ],
        ),
      ) ??
      false;
  @override
  void initState() {
    super.initState();
    if (widget.service != null) {
      link = widget.service!..update = refresh;
    } else {
      init();
    }
  }

  Future<void> init() async {
    try {
      final env = Platform.environment;
      final storage = ios
          ? await native.invokeMapMethod<String, String>('storage')
          : null;
      inbox = storage?['inbox'];
      staging = storage?['staging'];
      final home =
          storage?['home'] ??
          (android
              ? (await native.invokeMethod<String>('home'))!
              : p.join(env['LOCALAPPDATA']!, 'AirDropConnect'));
      final folder =
          storage?['folder'] ??
          (android
              ? p.join(home, 'Полученные')
              : p.join(env['USERPROFILE']!, 'Downloads', 'AirDrop Connect'));
      final service = LinkService(
        Directory(home),
        folder,
        ios
            ? 'iPhone'
            : android
            ? 'Android'
            : Platform.localHostname,
      );
      if (ios) service.discoverNearby = () => discoverPhones(service);
      service.update = refresh;
      service.ask = confirm;
      service.alert = (text) {
        toast(text);
        if (ios) return;
        native.invokeMethod('notify', text).catchError((_) {
          return null;
        });
      };
      await service.start(ios: ios);
      link = service;
      refresh();
      clock = Timer.periodic(const Duration(milliseconds: 350), (_) {
        if (net.jobs.any((j) => j.busy)) refresh();
      });
      if (android) {
        native.setMethodCallHandler((call) async {
          if (call.method == 'share') {
            selection.addAll(List<String>.from(call.arguments));
            tab = 0;
            sending = true;
            refresh();
          }
          if (call.method == 'error') toast(call.arguments);
        });
        selection.addAll(await native.invokeListMethod<String>('start') ?? []);
        sending = hasFiles;
        refresh();
      }
    } catch (e) {
      error =
          'Не удалось запустить обмен. Закройте второй экземпляр программы и проверьте доступ к сети.\n$e';
      refresh();
    }
  }

  @override
  void dispose() {
    clock?.cancel();
    if (widget.service == null) link?.close();
    super.dispose();
  }

  Future<void> connect(String ip, [String? pin]) async {
    if (connecting) return;
    connecting = true;
    refresh();
    try {
      target = await net.connect(ip.trim(), pin: pin);
      toast('Устройство подключено');
    } catch (e) {
      toast(
        'Проверьте адрес, доступ к сети и подтверждение на втором устройстве',
      );
    } finally {
      connecting = false;
      refresh();
    }
  }

  Future<void> manual() async {
    final field = TextEditingController();
    final value = await showDialog<String>(
      context: screen,
      builder: (ctx) => AlertDialog(
        title: const Text('Подключение по IP'),
        content: TextField(
          controller: field,
          autofocus: true,
          keyboardType: ios
              ? TextInputType.url
              : const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(hintText: '192.168.1.25'),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Назад'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, field.text),
            child: const Text('Подключить'),
          ),
        ],
      ),
    );
    if (value != null) await connect(value);
  }

  Future<void> scan() async {
    bool found = false;
    final value = await showDialog<String>(
      context: screen,
      builder: (ctx) => AlertDialog(
        title: const Text('Наведите камеру на QR-код'),
        content: SizedBox(
          width: 330,
          height: 330,
          child: MobileScanner(
            onDetect: (capture) {
              for (final item in capture.barcodes) {
                final v = item.rawValue ?? '';
                if (!found && v.startsWith('airconnect:')) {
                  found = true;
                  Navigator.pop(ctx, v);
                }
              }
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Назад'),
          ),
        ],
      ),
    );
    if (value == null) return;
    final parts = value.split(':');
    if (parts.length == 3) await connect(parts[1], parts[2]);
  }

  void qr() {
    if (net.ips.isEmpty) {
      toast('Включите Wi-Fi');
      return;
    }
    final ips = net.ips.toList();
    var ip = ips.first;
    showDialog<void>(
      context: screen,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, redraw) => AlertDialog(
          title: const Text('Мой QR-код'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              QrImageView(
                data: 'airconnect:' + ip + ':' + net.id,
                size: 220,
                backgroundColor: Colors.white,
              ),
              DropdownButton<String>(
                value: ip,
                items: [
                  for (final v in ips)
                    DropdownMenuItem(value: v, child: Text(v)),
                ],
                onChanged: (v) => redraw(() => ip = v!),
              ),
              const Text('Откройте сканер в AirDrop Connect на телефоне.'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Закрыть'),
            ),
          ],
        ),
      ),
    );
  }

  Future<List<String>> choose(bool folder) async {
    if (!android)
      return await native.invokeListMethod<String>(
            folder ? 'folder' : 'files',
          ) ??
          [];
    if (await native.invokeMethod<bool>('access') != true) {
      toast('Разрешите доступ к файлам и повторите выбор');
      return [];
    }
    if (!mounted) return [];
    return await Navigator.push<List<String>>(
          screen,
          MaterialPageRoute(builder: (_) => Explorer(folder)),
        ) ??
        [];
  }

  Future<void> pick(
    bool folder, {
    bool save = false,
    bool reset = false,
  }) async {
    if (ios && !save) return importItems(folder ? 'folder' : 'files');
    try {
      if (ios && net.incoming.isNotEmpty) {
        toast('Сначала завершите или отмените приём файлов');
        return;
      }
      if (ios && reset) {
        await native.invokeMethod<void>('resetFolder');
        net.folder = inbox!;
        net.save();
        return;
      }
      final paths = ios
          ? await native.invokeListMethod<String>('destination') ?? <String>[]
          : await choose(folder);
      if (paths.isEmpty) return;
      if (save) {
        net.folder = paths.first;
        net.save();
      } else {
        selection.addAll(paths);
        sending = true;
        refresh();
      }
    } on PlatformException catch (e) {
      toast(e.message ?? 'Не удалось выбрать место сохранения');
    } catch (_) {
      toast('Не удалось открыть папку');
    }
  }

  Future<void> dispatch() async {
    final peer = target;
    if (peer == null || (selection.isEmpty && draft.isEmpty)) return;
    final paths = selection.toList();
    selection.clear();
    sending = false;
    tab = 1;
    refresh();
    final batch = <Job>[];
    if (draft.isNotEmpty) {
      batch.add(
        Job('Сообщение', utf8.encode(draft).length, peer, true, '')
          ..message = draft,
      );
      draft = '';
    }
    Future<void> add(File f, String name) async {
      safe(name);
      batch.add(Job(name, await f.length(), peer, true, f.path));
    }

    for (final path in paths) {
      try {
        if (await FileSystemEntity.isDirectory(path)) {
          final folders = <String>{path};
          await for (final f in Directory(
            path,
          ).list(recursive: true, followLinks: false)) {
            folders.remove(p.dirname(f.path));
            if (f is Directory) folders.add(f.path);
            if (f is File)
              await add(
                f,
                p.relative(f.path, from: p.dirname(path)).replaceAll('\\', '/'),
              );
          }
          for (final dir in folders) {
            final name = p
                .relative(dir, from: p.dirname(path))
                .replaceAll('\\', '/');
            batch.add(Job(name, 0, peer, true, dir)..directory = true);
          }
        } else {
          await add(File(path), p.basename(path));
        }
      } catch (_) {
        toast('Не удалось добавить $path');
      }
    }
    if (batch.isEmpty) {
      toast('Нет доступных файлов');
      return;
    }
    net.jobs.insertAll(0, batch);
    refresh();
    int next = 0;
    Future<void> worker() async {
      while (next < batch.length) {
        final j = batch[next++];
        if (!j.paused) await net.send(j);
      }
    }

    await Future.wait([worker(), worker(), worker()]);
  }

  Widget glass(List<Widget> children) => Container(
    padding: const EdgeInsets.all(18),
    margin: const EdgeInsets.only(bottom: 14),
    decoration: ui.panel(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: children,
    ),
  );

  Widget heading(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        letterSpacing: -.5,
      ),
    ),
  );
  Widget button(String text, IconData icon, VoidCallback action) =>
      OutlinedButton.icon(
        onPressed: action,
        icon: Icon(icon, size: 18),
        label: Text(text),
      );
  Widget task(Job j) {
    final ratio = j.size == 0 ? 0.0 : (j.done / j.size).clamp(0.0, 1.0);
    final speed = j.busy && j.speed > 0
        ? '  •  ' +
              bytes(j.speed) +
              '/с  •  ' +
              ((j.size - j.done) / j.speed).ceil().toString() +
              ' с'
        : '';
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: j.state == 'Готово' ? () => openItem(j.path, j.message) : null,
      child: glass([
        if (j.message != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(
              j.message!,
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        if (net.previews &&
            picture(j.path) &&
            (j.sending || j.state == 'Готово'))
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: photo(j.path, size: 156),
            ),
          ),
        Row(
          children: [
            Icon(j.sending ? Icons.north_east : Icons.south_west),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                j.name,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            if (j.state != 'Готово') ...[
              if (j.busy || j.state == 'В очереди')
                IconButton(
                  tooltip: 'Пауза',
                  onPressed: () {
                    j.stop();
                    refresh();
                  },
                  icon: const Icon(Icons.pause),
                )
              else if (j.sending)
                IconButton(
                  tooltip: 'Возобновить',
                  onPressed: () => net.send(j),
                  icon: const Icon(Icons.play_arrow_rounded),
                ),
              IconButton(
                tooltip: 'Отменить',
                onPressed: () {
                  net.cancel(j);
                },
                icon: const Icon(Icons.close),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        LinearProgressIndicator(
          value: j.state == 'Готово'
              ? 1
              : j.state.contains('SHA')
              ? null
              : ratio,
          borderRadius: BorderRadius.circular(9),
          minHeight: 6,
        ),
        const SizedBox(height: 12),
        Text(j.state + '  ·  ' + j.peer.name),
        Text(bytes(j.done) + ' из ' + bytes(j.size) + speed),
        if (!j.sending && j.paused)
          const Text('Продолжите отправку на втором устройстве.'),
      ]),
    );
  }

  Widget settings() => Column(
    children: [
      interfaceSettings(),
      glass([
        heading('Хранение'),
        SelectableText(folderLabel),
        const SizedBox(height: 14),
        button(
          'Выбрать папку',
          Icons.folder_open_rounded,
          () => pick(true, save: true),
        ),
        if (ios && inbox != null && net.folder != inbox)
          TextButton(
            onPressed: () => pick(true, save: true, reset: true),
            child: const Text('Снова сохранять на iPhone'),
          ),
        if (ios)
          const Text(
            'Полученные файлы доступны в приложении «Файлы». Во время передачи оставьте AirDrop Connect открытым.',
          ),
        if (android)
          const Text(
            'Для общей папки «Загрузки» разрешите доступ к файлам. Внутреннее хранилище приложения очищается при удалении.',
          ),
      ]),
      glass([
        heading('Доверенные устройства'),
        const Text(
          'Эти устройства могут отправлять файлы без повторного подтверждения.',
        ),
        for (final entry in net.trust.entries)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(entry.value['name']),
            subtitle: Text(code(entry.key)),
            trailing: IconButton(
              tooltip: 'Забыть',
              onPressed: () {
                net.trust.remove(entry.key);
                if (target?.id == entry.key) target = null;
                net.save();
              },
              icon: const Icon(Icons.link_off_rounded),
            ),
          ),
      ]),
    ],
  );

  Widget interfaceSettings() => glass([
    heading('Интерфейс'),
    SwitchListTile(
      secondary: const Icon(Icons.dark_mode_outlined),
      contentPadding: EdgeInsets.zero,
      title: const Text('Тёмная тема'),
      value: net.dark,
      onChanged: (value) {
        net.dark = value;
        net.save();
      },
    ),
    const Divider(),
    const SizedBox(height: 8),
    const Text('Цвет акцента', style: TextStyle(fontSize: 16)),
    const SizedBox(height: 10),
    Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        for (final entry in accents.entries)
          Tooltip(
            message: entry.value.$1,
            child: Semantics(
              selected: net.accent == entry.key,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () {
                  net.accent = entry.key;
                  net.save();
                },
                child: Container(
                  width: 44,
                  height: 44,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      width: 2,
                      color: net.accent == entry.key
                          ? ui.primary
                          : Colors.transparent,
                    ),
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: net.dark ? entry.value.$2 : entry.value.$3,
                    ),
                    child: net.accent == entry.key
                        ? Icon(Icons.check_rounded, color: ui.base)
                        : null,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
    const SizedBox(height: 8),
    SwitchListTile(
      secondary: const Icon(Icons.auto_awesome_outlined),
      contentPadding: EdgeInsets.zero,
      title: const Text('Неоновое свечение'),
      value: net.glow,
      onChanged: (value) {
        net.glow = value;
        net.save();
      },
    ),
    SwitchListTile(
      secondary: const Icon(Icons.image_outlined),
      contentPadding: EdgeInsets.zero,
      title: const Text('Миниатюры фото'),
      value: net.previews,
      onChanged: (value) {
        net.previews = value;
        net.save();
      },
    ),
  ]);

  Widget otherPage() {
    if (tab == 3) return settings();
    if (tab == 1)
      return Column(
        children: [
          if (net.jobs.isEmpty)
            glass([
              heading('Передач пока нет'),
              const Text('Добавьте файлы на главном экране.'),
            ]),
          if (net.jobs.any((j) => j.state == 'Готово'))
            TextButton(
              onPressed: () {
                net.jobs.removeWhere((j) => j.state == 'Готово');
                refresh();
              },
              child: const Text('Скрыть завершённые'),
            ),
          for (final j in net.jobs) task(j),
        ],
      );
    return glass([
      if (net.history.isEmpty)
        emptyState(
          Icons.history_rounded,
          'Здесь появятся отправленные и полученные файлы.',
        ),
      for (final h in net.history) historyRow(h, full: true),
      if (net.history.isNotEmpty)
        TextButton(
          onPressed: () async {
            if (await confirm(
              'Очистить историю?',
              'Сами файлы останутся на месте.',
            )) {
              net.history.clear();
              net.save();
            }
          },
          child: const Text('Очистить историю'),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final palette = ui;
    return MaterialApp(
      navigatorKey: nav,
      scaffoldMessengerKey: messenger,
      debugShowCheckedModeBanner: false,
      title: 'AirDrop Connect',
      locale: const Locale('ru'),
      supportedLocales: const [Locale('ru')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: palette.theme(),
      home: Builder(
        builder: (ctx) {
          final wide = !handheld && MediaQuery.sizeOf(ctx).width >= 960;
          return DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(-.35, -1.2),
                radius: 1.15,
                colors: [
                  palette.dark
                      ? const Color(0xff14263b)
                      : const Color(0xffdaeeff),
                  palette.base,
                ],
              ),
            ),
            child: Scaffold(
              bottomNavigationBar: link != null && !wide ? bottomBar() : null,
              body: SafeArea(
                child: link == null
                    ? Center(
                        child: error == null
                            ? const CircularProgressIndicator()
                            : Text(error!),
                      )
                    : handheld || widget.service != null
                    ? (wide ? desktop(ctx) : mobile())
                    : DropTarget(
                        onEnter: (_) => setState(() => hover = true),
                        onLeave: () => setState(() => hover = false),
                        onDrop: (d) {
                          for (final item in d.items) {
                            final path = switch (item) {
                              DropFileItem() => item.localPath,
                              DropDirectoryItem() => item.localPath,
                              _ => null,
                            };
                            if (path != null) selection.add(path);
                          }
                          hover = false;
                          sending = true;
                          tab = 0;
                          refresh();
                        },
                        child: wide ? desktop(ctx) : mobile(),
                      ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class Explorer extends StatefulWidget {
  final bool folder;
  const Explorer(this.folder, {super.key});
  @override
  State<Explorer> createState() => _ExplorerState();
}

class _ExplorerState extends State<Explorer> {
  String path = root;
  final marked = <String>{};
  late Future<List<FileSystemEntity>> entries;
  @override
  void initState() {
    super.initState();
    load();
  }

  void load() {
    entries = Directory(path)
        .list(followLinks: false)
        .where(
          (e) =>
              !p.basename(e.path).startsWith('.') &&
              (!widget.folder || e is Directory),
        )
        .toList()
        .then(
          (items) => items
            ..sort(
              (a, b) => a is Directory && b is! Directory
                  ? -1
                  : b is Directory && a is! Directory
                  ? 1
                  : a.path.toLowerCase().compareTo(b.path.toLowerCase()),
            ),
        );
  }

  void go(String dest) {
    setState(() {
      path = dest;
      load();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Theme.of(context).colorScheme.surface,
    appBar: AppBar(
      title: Text(widget.folder ? 'Выберите папку' : 'Выберите файлы'),
    ),
    body: SafeArea(
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.drive_folder_upload_outlined),
            title: Text(path),
            onTap: path == root ? null : () => go(p.dirname(path)),
          ),
          Expanded(
            child: FutureBuilder<List<FileSystemEntity>>(
              future: entries,
              builder: (ctx, snap) {
                if (snap.hasError)
                  return const Center(child: Text('Нет доступа к этой папке'));
                if (!snap.hasData)
                  return const Center(child: CircularProgressIndicator());
                final list = snap.data!;
                return ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (ctx, i) {
                    final e = list[i];
                    return ListTile(
                      leading: Icon(
                        e is Directory
                            ? Icons.folder_rounded
                            : marked.contains(e.path)
                            ? Icons.check_circle
                            : Icons.insert_drive_file_outlined,
                      ),
                      title: Text(p.basename(e.path)),
                      onTap: () {
                        if (e is Directory) {
                          go(e.path);
                        } else {
                          setState(() {
                            if (!marked.add(e.path)) marked.remove(e.path);
                          });
                        }
                      },
                    );
                  },
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: FilledButton(
              onPressed: widget.folder || marked.isNotEmpty
                  ? () => Navigator.pop(
                      context,
                      widget.folder ? [path] : marked.toList(),
                    )
                  : null,
              child: Text(
                widget.folder
                    ? 'Выбрать эту папку'
                    : 'Добавить (' + marked.length.toString() + ')',
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
