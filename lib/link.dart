import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:basic_utils/basic_utils.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

typedef Json = Map<String, dynamic>;
String hash(List<int> b) => sha256.convert(b).toString();
String key() {
  final rng = Random.secure();
  return hash(List.generate(32, (_) => rng.nextInt(256)));
}

String code(String id) => id.substring(0, 12).toUpperCase();
const port = 47832;
final valid = RegExp(r'^[a-f0-9]{64}$');
String safe(String path) {
  final parts = path.split('/');
  for (final s in parts) {
    if (s.isEmpty ||
        s.trim() != s ||
        s.endsWith('.') ||
        RegExp(r'[\x00-\x1f<>:"\\|?*\u202a-\u202e\u2066-\u2069]').hasMatch(s) ||
        RegExp(
          r'^(con|prn|aux|nul|com\d|lpt\d)(\.|$)',
          caseSensitive: false,
        ).hasMatch(s) ||
        s.startsWith('.air-')) {
      throw const FormatException('Недопустимое имя файла');
    }
  }
  return p.joinAll(parts);
}

Future<String> digest(String path) => Isolate.run(
  () async => (await sha256.bind(File(path).openRead()).first).toString(),
);

class Peer {
  String ip, name, id;
  int service;
  DateTime seen = DateTime.now();
  Peer(this.ip, this.name, this.id, [this.service = port]);
  bool get phone => name == 'Android' || name.startsWith('iPhone');
}

class Job {
  String? message;
  bool directory = false;
  final String name;
  final bool sending;
  final int size;
  final Peer peer;
  String path, id = '', state = 'В очереди', sum = '';
  int done = 0, last = 0;
  bool busy = false, paused = false;
  double speed = 0;
  final watch = Stopwatch();
  Job(this.name, this.size, this.peer, this.sending, this.path);
  void progress(int n) {
    done = n;
    if (!watch.isRunning) {
      watch.start();
      last = n;
      speed = 0;
    }
    if (watch.elapsedMilliseconds >= 400) {
      speed = (done - last) * 1000 / watch.elapsedMilliseconds;
      last = done;
      watch.reset();
    }
  }

  void stop() {
    paused = true;
    state = 'Приостановлено';
    client?.close(force: true);
  }

  HttpClient? client;
}

Json identity() {
  final pair = CryptoUtils.generateRSAKeyPair(keySize: 2048);
  final priv = pair.privateKey as RSAPrivateKey;
  final pub = pair.publicKey as RSAPublicKey;
  final csr = X509Utils.generateRsaCsrPem({'CN': 'AirDrop Connect'}, priv, pub);
  return {
    'pem': X509Utils.generateSelfSignedCertificate(priv, csr, 3650),
    'private': CryptoUtils.encodeRSAPrivateKeyToPem(priv),
  };
}

class LinkService {
  final Directory home;
  String folder, name;
  final int service;
  LinkService(this.home, this.folder, this.name, [this.service = port]);
  Future<List<Peer>> Function()? discoverNearby;
  late String id;
  late HttpServer server;
  RawDatagramSocket? udp;
  Timer? timer;
  List<String> ips = [];
  final peers = <String, Peer>{};
  final jobs = <Job>[];
  final history = <dynamic>[];
  final trust = <String, dynamic>{};
  final occupied = <String>{};
  bool dark = true, asking = false;
  String accent = 'cyan';
  bool glow = true, previews = true;
  void Function() update = () {};
  void Function(String) alert = (_) {};
  Future<bool> Function(String, String) ask = (_, _) async => false;
  File get config => File(p.join(home.path, 'config.json'));
  void save() {
    final temp = File(config.path + '.tmp');
    temp.writeAsStringSync(
      jsonEncode({
        'folder': folder,
        'dark': dark,
        'accent': accent,
        'glow': glow,
        'previews': previews,
        'trust': trust,
        'history': history,
      }),
      flush: true,
    );
    temp.renameSync(config.path);
    update();
  }

  Future<void> start({bool discover = true, bool ios = false}) async {
    await home.create(recursive: true);
    if (config.existsSync()) {
      final data = jsonDecode(config.readAsStringSync());
      // iOS can move the app container between launches. The bridge resolves
      // the active folder from a bookmark and the current Documents location.
      if (!ios) folder = data['folder'];
      dark = data['dark'];
      accent = data['accent'] ?? 'cyan';
      glow = data['glow'] ?? true;
      previews = data['previews'] ?? true;
      trust.addAll(data['trust']);
      history.addAll(data['history']);
      if (ios && data['folder'] != folder) {
        final String old = data['folder'];
        if (p.basename(old) == p.basename(folder)) {
          for (final entry in history) {
            if (!entry['sending'] && p.isWithin(old, entry['path'])) {
              entry['path'] = p.join(
                folder,
                p.relative(entry['path'], from: old),
              );
            }
          }
        }
      }
    }
    final file = File(p.join(home.path, 'identity.json'));
    if (!file.existsSync()) {
      await file.writeAsString(
        jsonEncode(await Isolate.run(identity)),
        flush: true,
      );
    }
    final cert = jsonDecode(file.readAsStringSync());
    final String pem = cert['pem'];
    id = hash(
      base64Decode(
        pem
            .split('\n')
            .where((s) => !s.startsWith('-'))
            .join()
            .replaceAll(RegExp(r'\s'), ''),
      ),
    );
    final ctx = SecurityContext();
    if (ios) {
      final password = key();
      final String privateKey = cert['private'];
      final bundle = await Isolate.run(
        () => Pkcs12Utils.generatePkcs12(
          privateKey,
          [pem],
          password: password,
          certPbe: 'PBE-SHA1-3DES',
        ),
      );
      ctx
        ..useCertificateChainBytes(bundle, password: password)
        ..usePrivateKeyBytes(bundle, password: password);
    } else {
      ctx
        ..useCertificateChainBytes(utf8.encode(pem))
        ..usePrivateKeyBytes(utf8.encode(cert['private']));
    }
    server = await HttpServer.bindSecure(InternetAddress.anyIPv4, service, ctx);
    server.listen(handle, onError: (_) {});
    if (!discover) return;
    if (!ios) {
      try {
        final socket = udp = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          port,
        );
        socket.broadcastEnabled = true;
        socket.listen((event) {
          if (event != RawSocketEvent.read) return;
          final d = socket.receive();
          if (d == null) return;
          try {
            final m = jsonDecode(utf8.decode(d.data));
            if (m['air'] == 1 &&
                valid.hasMatch(m['id']) &&
                m['id'] != id &&
                m['name'].length <= 80) {
              peers[m['id']] = Peer(d.address.address, m['name'], m['id']);
              update();
            }
          } catch (_) {}
        }, onError: (_) {});
      } catch (_) {
        alert('Поиск недоступен. Подключитесь по IP.');
      }
    }
    await announce();
    timer = Timer.periodic(const Duration(seconds: 4), (_) => announce());
  }

  Future<void> announce() async {
    try {
      ips = (await NetworkInterface.list(type: InternetAddressType.IPv4))
          .expand((i) => i.addresses)
          .map((a) => a.address)
          .toList();
      peers.removeWhere(
        (_, v) => DateTime.now().difference(v.seen).inSeconds > 18,
      );
      if (discoverNearby != null) {
        for (final peer in await discoverNearby!()) {
          if (peer.id != id &&
              valid.hasMatch(peer.id) &&
              InternetAddress.tryParse(peer.ip)?.type ==
                  InternetAddressType.IPv4) {
            peers[peer.id] = peer;
          }
        }
      }
      update();
      if (udp == null) return;
      final bytes = utf8.encode(jsonEncode({'air': 1, 'name': name, 'id': id}));
      for (final ip in {
        '255.255.255.255',
        ...ips.map((a) => a.substring(0, a.lastIndexOf('.')) + '.255'),
      }) {
        try {
          udp?.send(bytes, InternetAddress(ip), port);
        } catch (_) {}
      }
    } catch (_) {}
  }

  Future<void> close() async {
    timer?.cancel();
    udp?.close();
    await server.close(force: true);
  }

  HttpClient client(Peer peer, {bool probe = false}) =>
      HttpClient(context: SecurityContext(withTrustedRoots: false))
        ..findProxy = ((_) => 'DIRECT')
        ..connectionTimeout = const Duration(seconds: 7)
        ..badCertificateCallback = (cert, host, prt) =>
            probe || hash(cert.der) == peer.id;
  Future<Json> post(
    Peer peer,
    HttpClient c,
    String route,
    Json data, {
    Stream<List<int>>? stream,
    int length = 0,
  }) async {
    final req = await c.postUrl(
      Uri(scheme: 'https', host: peer.ip, port: peer.service, path: route),
    );
    req.followRedirects = false;
    req.headers.set(
      'x-air',
      base64Url.encode(
        utf8.encode(
          jsonEncode({...data, 'id': id, 'token': trust[peer.id]?['token']}),
        ),
      ),
    );
    req.contentLength = length;
    if (stream != null)
      await req.addStream(stream).timeout(const Duration(minutes: 3));
    final res = route == '/finish'
        ? await req.close()
        : await req.close().timeout(const Duration(minutes: 2));
    final result = jsonDecode(
      await utf8.decoder.bind(res).join().timeout(const Duration(seconds: 20)),
    ) as Json;
    if (result['error'] != null) throw Exception(result['error']);
    if (route == '/hello') result['id'] = hash(res.certificate!.der);
    return result;
  }

  Future<Peer> connect(String ip, {String? pin, int number = port}) async {
    if (InternetAddress.tryParse(ip)?.type != InternetAddressType.IPv4)
      throw const FormatException('Введите IPv4');
    final peer = Peer(ip, '', '', number);
    final c = client(peer, probe: true);
    try {
      final result = await post(peer, c, '/hello', {});
      peer.id = result['id'];
      peer.name = result['name'];
      if (peer.id == id || pin != null && pin != peer.id)
        throw Exception('Проверьте адрес и отпечаток');
    } finally {
      c.close(force: true);
    }
    final secure = client(peer);
    try {
      if (trust.containsKey(peer.id)) {
        final result = await post(peer, secure, '/check', {});
        if (result['ok'] == true) return peer;
      }
      if (!await ask(
        'Подключить ' + peer.name + '?',
        'Сверьте код на главном экране второго устройства\n' +
            code(peer.id) +
            '\n\nВаш код для сверки\n' +
            code(id),
      ))
        throw Exception('Подключение отменено');
      final result = await post(peer, secure, '/pair', {'name': name});
      trust[peer.id] = {'name': peer.name, 'token': result['token']};
      save();
      return peer;
    } finally {
      secure.close(force: true);
    }
  }

  void finish(Job j) {
    j.state = 'Готово';
    j.done = j.size;
    history.insert(0, {
      'date': DateTime.now().toIso8601String(),
      'name': j.name,
      'size': j.size,
      'peer': j.peer.name,
      'sending': j.sending,
      'path': j.path,
      'sum': j.sum,
      if (j.message != null) 'text': j.message,
    });
    save();
    alert((j.sending ? 'Отправлено' : 'Получено') + ' • ' + j.name);
  }

  Future<void> handle(HttpRequest r) async {
    final out = r.response;
    void reply(Json m) {
      out.write(jsonEncode(m));
    }

    try {
      final m = jsonDecode(
        utf8.decode(base64Url.decode(r.headers.value('x-air')!)),
      );
      final String uid = m['id'];
      if (!valid.hasMatch(uid) || uid == id) throw Exception();
      final authorized =
          trust[uid] != null && trust[uid]['token'] == m['token'];
      switch (r.uri.path) {
        case '/hello':
          reply({'name': name});
        case '/check':
          reply({'ok': authorized});
        case '/pair':
          if (asking || m['name'].length > 80) throw Exception();
          asking = true;
          try {
            alert('Запрос на подключение');
            if (!await ask(
              'Доверять ' + m['name'] + '?',
              r.connectionInfo!.remoteAddress.address +
                  '\nСверьте код отправителя\n' +
                  code(uid) +
                  '\n\nРазрешить приём файлов от этого устройства?',
            ).timeout(const Duration(seconds: 100), onTimeout: () => false))
              throw Exception('Запрос отклонён');
            trust[uid] = {'name': m['name'], 'token': key()};
            peers[uid] = Peer(
              r.connectionInfo!.remoteAddress.address,
              m['name'],
              uid,
            );
            save();
            reply({'token': trust[uid]['token']});
          } finally {
            asking = false;
          }
        default:
          if (!authorized) throw Exception();
          final peer = Peer(
            r.connectionInfo!.remoteAddress.address,
            trust[uid]['name'],
            uid,
          );
          reply(await receive(r, m, peer));
      }
    } catch (e) {
      try {
        reply({
          'error': e is FileSystemException
              ? 'Проверьте место и доступ к папке'
              : e is FormatException
              ? 'Недопустимое имя или данные'
              : 'Передача прервана или не разрешена',
        });
      } catch (_) {}
    }
    try {
      await out.close();
    } catch (_) {}
  }

  final incoming = <String, Job>{};
  Future<Json> receive(HttpRequest r, Json m, Peer peer) async {
    if (r.uri.path == '/text') {
      if (r.contentLength < 1 || r.contentLength > 4194304)
        throw const FormatException();
      final text = await utf8.decoder
          .bind(r.timeout(const Duration(seconds: 30)))
          .join();
      final sum = hash(utf8.encode(text));
      if (sum != m['sum']) throw const FormatException();
      final j = Job('Сообщение', r.contentLength, peer, false, '')
        ..message = text
        ..sum = sum;
      jobs.insert(0, j);
      finish(j);
      return {'ok': true};
    }
    if (r.uri.path == '/folder') {
      final dir = Directory(folder);
      await dir.create(recursive: true);
      var parent = dir;
      for (final segment in p.split(safe(m['name']))) {
        parent = Directory(p.join(parent.path, segment));
        if (await FileSystemEntity.isLink(parent.path))
          throw const FormatException();
        await parent.create();
        if (!p.isWithin(
          await dir.resolveSymbolicLinks(),
          await parent.resolveSymbolicLinks(),
        ))
          throw const FormatException();
      }
      return {'ok': true};
    }
    final String name = m['name'], sum = m['sum'];
    final int size = m['size'];
    final rel = safe(name);
    if (!valid.hasMatch(sum) || size < 0) throw const FormatException();
    final tag = hash(utf8.encode(peer.id + sum + name));
    if (!occupied.add(tag)) throw Exception();
    final j = incoming.putIfAbsent(
      tag,
      () => Job(name, size, peer, false, p.join(folder, rel))
        ..sum = sum
        ..id = tag,
    );
    try {
      if (!jobs.contains(j)) jobs.insert(0, j);
      final dir = Directory(folder);
      await dir.create(recursive: true);
      var parent = dir;
      for (final segment in p.split(rel)..removeLast()) {
        parent = Directory(p.join(parent.path, segment));
        if (await FileSystemEntity.isLink(parent.path))
          throw const FormatException();
        await parent.create();
        if (!p.isWithin(
          await dir.resolveSymbolicLinks(),
          await parent.resolveSymbolicLinks(),
        ))
          throw const FormatException();
      }
      final part = File(p.join(folder, '.air-$tag.part'));
      if (await FileSystemEntity.isLink(part.path))
        throw const FormatException();
      if (!await part.exists()) await part.create(exclusive: true);
      final offset = await part.length();
      if (r.uri.path == '/cancel') {
        await part.delete();
        incoming.remove(tag);
        jobs.remove(j);
        return {'ok': true};
      }
      j.path = p.join(folder, rel);
      j.progress(offset);
      switch (r.uri.path) {
        case '/offset':
          j.paused = false;
          j.state = 'Ожидание';
          return {'offset': offset};
        case '/chunk':
          if (j.paused ||
              m['offset'] != offset ||
              r.contentLength <= 0 ||
              offset + r.contentLength > size)
            throw Exception();
          j.state = 'Приём';
          update();
          j.busy = true;
          final file = await part.open(mode: FileMode.append);
          try {
            await for (final bytes in r.timeout(const Duration(seconds: 30))) {
              if (j.paused) throw Exception();
              await file.writeFrom(bytes);
              j.progress(j.done + bytes.length);
            }
          } finally {
            await file.close();
          }
          return {'offset': await part.length()};
        case '/finish':
          if (offset != size || j.paused) throw Exception();
          j.state = 'Проверка SHA-256';
          j.busy = true;
          update();
          if (await digest(part.path) != sum) {
            await part.delete();
            throw Exception();
          }
          if (j.paused) throw Exception();
          final target = j.path;
          int i = 0;
          while (FileSystemEntity.typeSync(j.path, followLinks: false) !=
              FileSystemEntityType.notFound) {
            j.path =
                p.withoutExtension(target) +
                ' (' +
                (++i).toString() +
                ')' +
                p.extension(target);
          }
          part.renameSync(j.path);
          incoming.remove(tag);
          finish(j);
          return {'ok': true};
        default:
          throw Exception();
      }
    } catch (_) {
      j.state = 'Приостановлено';
      rethrow;
    } finally {
      occupied.remove(tag);
      j.busy = false;
      update();
    }
  }

  Future<void> send(Job j) async {
    if (j.busy) return;
    j.busy = true;
    j.paused = false;
    j.watch.stop();
    j.watch.reset();
    final c = j.client = client(j.peer);
    try {
      if (j.message != null) {
        final bytes = utf8.encode(j.message!);
        j.sum = hash(bytes);
        await post(
          j.peer,
          c,
          '/text',
          {'sum': j.sum},
          stream: Stream.value(bytes),
          length: bytes.length,
        );
        finish(j);
        return;
      }
      if (j.directory) {
        await post(j.peer, c, '/folder', {'name': j.name});
        j.state = 'Готово';
        return;
      }
      j.state = 'Вычисление SHA-256';
      update();
      j.sum = await digest(j.path);
      final m = {'name': j.name, 'sum': j.sum, 'size': j.size};
      if (j.paused) return;
      int offset = (await post(j.peer, c, '/offset', m))['offset'];
      if (offset < 0 || offset > j.size) throw Exception();
      j.progress(offset);
      j.state = 'Отправка';
      update();
      while (offset < j.size) {
        if (j.paused) return;
        final end = min(j.size, 8388608 + offset);
        final response = await post(
          j.peer,
          c,
          '/chunk',
          {...m, 'offset': offset},
          length: end - offset,
          stream: File(j.path).openRead(offset, end).map((b) {
            j.progress(j.done + b.length);
            return b;
          }),
        );
        if (response['offset'] != end) throw Exception();
        offset = end;
      }
      if (j.paused) return;
      j.state = 'Проверка SHA-256';
      update();
      await post(j.peer, c, '/finish', m);
      finish(j);
    } catch (e) {
      if (!j.paused) {
        j.state = 'Ошибка • повторить';
        alert(
          'Не удалось передать ' +
              j.name +
              '. Проверьте соединение и доступ к файлам.',
        );
      }
    } finally {
      c.close(force: true);
      j.busy = false;
      update();
    }
  }

  Future<void> cancel(Job j) async {
    j.stop();
    jobs.remove(j);
    update();
    if (j.sum.isEmpty) return;
    if (!j.sending) {
      while (occupied.contains(j.id)) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      if (incoming.remove(j.id) != null) {
        final part = File(p.join(folder, '.air-${j.id}.part'));
        if (await part.exists()) await part.delete();
      }
      return;
    }
    final c = client(j.peer);
    try {
      await post(j.peer, c, '/cancel', {
        'name': j.name,
        'size': j.size,
        'sum': j.sum,
      });
    } catch (_) {
      alert('Передача отменена. На получателе может остаться часть файла.');
    } finally {
      c.close(force: true);
    }
  }
}
