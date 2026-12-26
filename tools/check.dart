import 'dart:io';
import 'dart:convert';

import 'package:airdrop_connect/link.dart';

void check(bool ok, String message) {
  if (!ok) throw StateError(message);
  print('OK $message');
}

Future<void> main() async {
  final dir = await Directory.systemTemp.createTemp('air-test');
  LinkService make(String label, int number) =>
      LinkService(
          Directory(dir.path + '/$label'),
          dir.path + '/$label/files',
          label,
          number,
        )
        ..ask = ((_, _) async => true)
        ..alert = print;
  final a = make('Windows', 49831), b = make('iPhone', 49832);
  await a.start(discover: false);
  await b.start(discover: false, ios: true);
  try {
    final peer = await a.connect('127.0.0.1', number: b.service);
    final back = await b.connect('127.0.0.1', number: a.service);
    check(peer.id == b.id && back.id == a.id, 'TLS pairing');
    await a.send(
      Job('Проект/Пустая папка', 0, peer, true, '')..directory = true,
    );
    check(
      await Directory('${b.folder}/Проект/Пустая папка').exists(),
      'empty folder',
    );
    final file = File(dir.path + '/source.bin');
    final sink = file.openWrite();
    final bytes = List.generate(65536, (i) => i % 251);
    for (int i = 0; i < 320; i++) {
      sink.add(bytes);
      if (i % 32 == 0) await sink.flush();
    }
    await sink.close();
    final j = Job(
      'папка/Видео 1.mp4',
      await file.length(),
      peer,
      true,
      file.path,
    );
    var once = true;
    b.update = () {
      if (once && b.jobs.isNotEmpty && b.jobs.first.done >= 8388608) {
        once = false;
        j.stop();
      }
    };
    await a.send(j);
    check(j.paused && b.jobs.first.done < j.size, 'pause');
    await a.send(j);
    check(
      j.state == 'Готово' && await digest(b.jobs.first.path) == j.sum,
      'resume and SHA256',
    );
    final empty = await File(dir.path + '/empty').create();
    await Future.wait([
      b.send(Job('file.apk', j.size, back, true, file.path)),
      b.send(Job('ноль.exe', 0, back, true, empty.path)),
    ]);
    check(
      a.history.length == 3 && b.history.length == 3,
      'reverse concurrent and zero bytes',
    );
    await a.send(j);
    check(b.jobs.first.path.endsWith('(1).mp4'), 'preserve duplicates');
    const text = 'Привет, Windows!\nСледующая строка 💙';
    await a.send(
      Job('Сообщение', utf8.encode(text).length, peer, true, '')
        ..message = text,
    );
    check(
      b.history.first['text'] == text &&
          a.history.first['sum'] == b.history.first['sum'],
      'UTF-8 message',
    );
    final png = File('logo.png');
    await b.send(
      Job('Фото/Иконка.png', await png.length(), back, true, png.path),
    );
    check(await digest(a.jobs.first.path) == await digest(png.path), 'photo');
    for (final path in ['../bad', 'C:/bad', 'a\\..\\b', '/abs', 'aux.txt']) {
      try {
        safe(path);
        throw StateError(path);
      } on FormatException {
        print('OK $path');
      }
    }
  } finally {
    await a.close();
    await b.close();
    await dir.delete(recursive: true);
  }
}
