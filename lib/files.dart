part of 'main.dart';

extension FileCards on _AirAppState {
  Widget emptyState(IconData icon, String message, {VoidCallback? onTap}) =>
      Center(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 32, color: ui.muted),
                const SizedBox(height: 8),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: ui.muted, fontSize: 14),
                ),
              ],
            ),
          ),
        ),
      );

  Widget fileIcon(String path, {bool message = false, bool available = true}) {
    if (net.previews && available && picture(path))
      return photo(path, size: 39);
    final (icon, color) = message
        ? (Icons.short_text_rounded, const Color(0xff0284a1))
        : switch (p.extension(path).toLowerCase()) {
            '.pdf' => (Icons.picture_as_pdf_outlined, const Color(0xffeb4038)),
            '.mp4' ||
            '.mkv' ||
            '.avi' ||
            '.mov' ||
            '.m4v' ||
            '.webm' => (Icons.play_arrow_rounded, const Color(0xff566ac1)),
            '.zip' ||
            '.7z' ||
            '.tar' ||
            '.rar' => (Icons.folder_zip_rounded, const Color(0xffe7a228)),
            '.mp3' ||
            '.flac' ||
            '.wav' => (Icons.music_note_rounded, const Color(0xff8c5acb)),
            '' => (Icons.folder_outlined, const Color(0xff31759b)),
            _ => (
              picture(path) ? Icons.image_outlined : Icons.description_outlined,
              const Color(0xff367dbe),
            ),
          };
    return Container(
      width: 40,
      height: 36,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(color, Colors.white, .2)!,
            Color.lerp(color, Colors.black, .19)!,
          ],
        ),
      ),
      child: Icon(icon, color: Colors.white, size: 22),
    );
  }

  Widget historyRow(Json h, {bool full = false}) {
    final sent = h['sending'] as bool;
    final date = DateTime.parse(h['date']).toLocal();
    final age = DateTime.now().difference(date);
    final stamp = full
        ? date.toString().substring(0, 16)
        : age.inMinutes < 1
        ? 'Сейчас'
        : age.inHours < 1
        ? '${age.inMinutes} мин назад'
        : age.inDays < 1
        ? '${age.inHours} ч назад'
        : '${date.day}.${date.month}.${date.year}';
    return InkWell(
      onTap: () => openItem(h['path'], h['text']),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 7),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: ui.line.withValues(alpha: .66)),
          ),
        ),
        child: Row(
          children: [
            fileIcon(h['path'], message: h['text'] != null),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  label(
                    h['text'] ?? h['name'],
                    size: 14,
                    bold: true,
                    lines: full ? 2 : 1,
                  ),
                  const SizedBox(height: 3),
                  label(
                    '${bytes(h['size'])}  •  ${sent ? 'Кому' : 'От'} ${h['peer']}',
                    color: ui.muted,
                    size: 12,
                  ),
                  if (full) label(stamp, color: ui.muted, size: 12),
                ],
              ),
            ),
            const SizedBox(width: 4),
            if (full && h['text'] == null)
              IconButton(
                tooltip: 'Сведения',
                icon: const Icon(Icons.info_outline),
                onPressed: () => details(h),
              )
            else if (!full)
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle_rounded, size: 14, color: ui.ok),
                      const SizedBox(width: 4),
                      label(
                        sent ? 'Отправлено' : 'Получено',
                        color: ui.ok,
                        size: 12,
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  label(stamp, color: ui.muted, size: 12),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Future<void> details(Json h) => showDialog<void>(
    context: screen,
    builder: (ctx) => AlertDialog(
      title: Text(h['sending'] ? 'Отправлено' : 'Получено'),
      content: SelectableText(h['path'] + '\n\nSHA-256\n' + h['sum']),
      actions: [
        if (android && !h['sending'])
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final paths = await choose(true);
              if (paths.isEmpty) return;
              try {
                final file = File(p.join(paths.first, p.basename(h['path'])));
                await file.create(exclusive: true);
                await File(h['path']).copy(file.path);
                toast('Копия сохранена');
              } catch (_) {
                toast('Проверьте доступ и отсутствие файла с таким именем');
              }
            },
            child: const Text('Сохранить копию'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Закрыть'),
        ),
      ],
    ),
  );

  Widget recent({bool mobile = false}) {
    final list = net.history.isEmpty
        ? emptyState(Icons.history_rounded, 'Здесь появятся последние передачи')
        : Column(
            children: [for (final h in net.history.take(3)) historyRow(h)],
          );
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 2, 13, 10),
      decoration: ui.panel(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: label(
                  mobile ? 'Последние файлы' : 'Недавние передачи',
                  size: 16,
                  bold: true,
                ),
              ),
              TextButton(
                onPressed: () => navigate(2),
                child: label('Все →', size: 13, bold: true, color: ui.primary),
              ),
            ],
          ),
          if (mobile)
            list
          else
            Expanded(
              child: net.history.isEmpty
                  ? list
                  : SingleChildScrollView(child: list),
            ),
        ],
      ),
    );
  }

  Widget progress(Job j) {
    final ratio = j.size == 0 ? 0.0 : (j.done / j.size).clamp(0.0, 1.0);
    return InkWell(
      onTap: () => navigate(1),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            fileIcon(j.path, message: j.message != null, available: j.sending),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  label(j.message ?? j.name, bold: true),
                  Row(
                    children: [
                      Expanded(
                        child: label(
                          '${bytes(j.done)} / ${bytes(j.size)}',
                          color: ui.muted,
                          size: 12,
                        ),
                      ),
                      label('${(100 * ratio).round()}%', size: 12),
                    ],
                  ),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(
                    value: j.state.contains('SHA') ? null : ratio,
                    borderRadius: BorderRadius.circular(8),
                    minHeight: 7,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            IconButton.filledTonal(
              style: IconButton.styleFrom(backgroundColor: ui.chip),
              tooltip: 'Пауза',
              onPressed: () {
                j.stop();
                refresh();
              },
              icon: Icon(Icons.pause_rounded, size: 19, color: ui.ink),
            ),
          ],
        ),
      ),
    );
  }

  Widget activity() {
    final job = net.jobs
        .where((j) => j.busy || j.state == 'В очереди')
        .firstOrNull;
    return Container(
      decoration: ui.panel(bright: true),
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 8),
      child: Column(
        children: [
          Row(
            children: [
              Icon(
                job?.sending == true
                    ? Icons.arrow_circle_up_rounded
                    : Icons.arrow_circle_down_rounded,
                color: ui.primary,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: label(
                  job != null
                      ? '${job.sending ? "Отправка на" : "Получение от"} ${job.peer.name}'
                      : net.ips.isEmpty
                      ? 'Ожидание сети'
                      : 'Готово к приёму',
                  bold: true,
                ),
              ),
            ],
          ),
          if (job != null)
            progress(job)
          else
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.folder_outlined, color: ui.muted),
              title: label('Папка для полученных файлов', size: 13),
              subtitle: label(folderLabel, color: ui.muted, size: 12),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => navigate(3),
            ),
        ],
      ),
    );
  }

  Widget pendingRow(String? path) {
    final message = path == null;
    return InkWell(
      onTap: message ? compose : () => openItem(path, null),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: ui.line)),
        ),
        child: Row(
          children: [
            fileIcon(path ?? '', message: message),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  label(message ? draft : p.basename(path), bold: true),
                  label(
                    message ? 'Текст сообщения' : 'В очереди',
                    size: 12,
                    color: ui.muted,
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: () {
                if (message) {
                  draft = '';
                } else {
                  selection.remove(path);
                  unawaited(clearStaged([path]));
                }
                refresh();
              },
              tooltip: 'Убрать из очереди',
              icon: const Icon(Icons.close_rounded, size: 18),
            ),
          ],
        ),
      ),
    );
  }

  Widget queue({bool mobile = false}) {
    final pending = <String?>[if (draft.isNotEmpty) null, ...selection];
    final active = net.jobs
        .where((j) => j.busy || j.state == 'В очереди')
        .toList();
    final total = pending.length + active.length;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
      decoration: ui.panel(),
      child: Column(
        children: [
          SizedBox(
            height: 37,
            child: Row(
              children: [
                Expanded(
                  child: label('Очередь ($total)', size: 16, bold: true),
                ),
                if (!mobile)
                  chip('Добавить', Icons.add_rounded, () => pick(false)),
                const SizedBox(width: 7),
                if (hasFiles)
                  chip('Очистить', Icons.delete_outline_rounded, () {
                    unawaited(clearStaged(selection.toList()));
                    selection.clear();
                    draft = '';
                    refresh();
                  }),
              ],
            ),
          ),
          if (mobile) fileActions(),
          const SizedBox(height: 5),
          Expanded(
            child: importing
                ? const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        LinearProgressIndicator(),
                        SizedBox(height: 8),
                        Text('Подготовка файлов…'),
                      ],
                    ),
                  )
                : total == 0
                ? emptyState(
                    Icons.add_to_photos_outlined,
                    'Добавьте файлы для отправки',
                    onTap: () => pick(false),
                  )
                : ListView.builder(
                    itemCount: total,
                    itemBuilder: (_, i) => i < pending.length
                        ? pendingRow(pending[i])
                        : progress(active[i - pending.length]),
                  ),
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              if (!mobile) ...[
                label('Кому', bold: true),
                const SizedBox(width: 10),
              ],
              Flexible(
                child: InkWell(
                  onTap: choosePeer,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    height: 42,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: ui.chip,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: ui.line),
                    ),
                    child: Row(
                      children: [
                        if (!mobile) ...[
                          Icon(
                            Icons.devices_rounded,
                            size: 18,
                            color: ui.muted,
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: label(
                            target?.name ??
                                (mobile ? 'Получатель' : 'Выбрать устройство'),
                            size: 13,
                          ),
                        ),
                        const Icon(Icons.expand_more_rounded, size: 18),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(13),
                  gradient: LinearGradient(
                    colors: [
                      ui.neon,
                      Color.lerp(ui.neon, const Color(0xff038efe), .35)!,
                    ],
                  ),
                  boxShadow: ui.glow
                      ? [
                          BoxShadow(
                            color: ui.neon.withValues(alpha: .25),
                            blurRadius: 14,
                          ),
                        ]
                      : null,
                ),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    foregroundColor: const Color(0xff021520),
                    padding: EdgeInsets.symmetric(horizontal: mobile ? 11 : 20),
                    minimumSize: const Size(0, 42),
                  ),
                  onPressed: connecting || importing
                      ? null
                      : !hasFiles
                      ? () => pick(false)
                      : target == null
                      ? choosePeer
                      : dispatch,
                  icon: Transform.rotate(
                    angle: -.65,
                    child: const Icon(Icons.send_rounded, size: 18),
                  ),
                  label: const Text('Отправить'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
