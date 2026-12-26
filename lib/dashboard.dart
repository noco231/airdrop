part of 'main.dart';

const _titles = ['Устройства', 'Передачи', 'История', 'Настройки'];
const _icons = [
  Icons.devices_rounded,
  Icons.swap_vert_rounded,
  Icons.access_time_rounded,
  Icons.settings_outlined,
];

extension Dashboard on _AirAppState {
  int get activeCount =>
      net.jobs.where((j) => j.busy || j.state == 'В очереди').length;
  List<Peer> get peers =>
      {if (target != null) target!.id: target!, ...net.peers}.values.toList();

  Widget label(
    String text, {
    double size = 14,
    Color? color,
    bool bold = false,
    int lines = 1,
  }) => Text(
    text,
    maxLines: lines,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      fontSize: size,
      fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
      color: color ?? ui.ink,
      letterSpacing: -.15,
    ),
  );

  Widget brand({bool small = false}) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ui.art(Motif.plane, small ? 34 : 39, small ? 34 : 39),
        const SizedBox(width: 10),
        Text(
          'AirDrop Connect',
          style: TextStyle(
            fontSize: small ? 20 : 21,
            fontWeight: FontWeight.w700,
            letterSpacing: -.7,
            color: ui.ink,
          ),
        ),
      ],
    ),
  );

  Widget navIcon(int i, bool selected, {bool mobile = false}) => Badge(
    isLabelVisible: i == 1 && activeCount > 0 && mobile,
    backgroundColor: ui.neon,
    textColor: Colors.black,
    label: Text('$activeCount'),
    child: Icon(
      mobile && i == 0
          ? Icons.home_rounded
          : mobile && i == 2
          ? Icons.folder_outlined
          : _icons[i],
      size: 24,
      color: selected ? ui.primary : ui.muted,
      shadows: selected && ui.glow
          ? [Shadow(color: ui.primary.withValues(alpha: .5), blurRadius: 13)]
          : null,
    ),
  );

  Widget sidebar(double width) => Container(
    width: width,
    decoration: BoxDecoration(
      color: ui.rail,
      border: Border(right: BorderSide(color: ui.line.withValues(alpha: .5))),
    ),
    child: LayoutBuilder(
      builder: (_, box) => ListView(
        padding: EdgeInsets.zero,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(21, 32, 18, 40),
            child: brand(),
          ),
          for (int i = 0; i < 4; i++)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 5),
              child: Material(
                color: tab == i
                    ? Color.alphaBlend(
                        ui.primary.withValues(alpha: ui.dark ? 0.13 : .09),
                        ui.surface,
                      )
                    : Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                  side: BorderSide(
                    color: tab == i
                        ? ui.primary.withValues(alpha: .17)
                        : Colors.transparent,
                  ),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(15),
                  onTap: () => navigate(i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 14,
                      horizontal: 16,
                    ),
                    child: Row(
                      children: [
                        navIcon(i, tab == i),
                        const SizedBox(width: 16),
                        Expanded(
                          child: label(_titles[i], size: 16, bold: tab == i),
                        ),
                        if (i == 1 && activeCount > 0)
                          Badge(
                            backgroundColor: ui.neon,
                            textColor: Colors.black,
                            label: Text('$activeCount'),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (box.maxHeight > 570)
            SizedBox(
              height: box.maxHeight - 345,
              child: Stack(
                alignment: Alignment.bottomCenter,
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: math.min(350, box.maxHeight - 345),
                    child: ui.art(Motif.sidebar),
                  ),
                  Positioned(
                    bottom: math.min(125, (box.maxHeight - 345) * .355),
                    child: Column(
                      children: [
                        ui.art(Motif.devices, 137, 66),
                        const SizedBox(height: 19),
                        Text(
                          'Обмен файлами\nмежду устройствами',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: ui.muted,
                            fontSize: 15,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );

  Widget bottomBar() => ColoredBox(
    color: ui.rail,
    child: SafeArea(
      top: false,
      child: Row(
        children: [
          for (int i = 0; i < 4; i++)
            Expanded(
              child: InkWell(
                onTap: () => navigate(i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 11,
                    horizontal: 2,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      navIcon(i, tab == i, mobile: true),
                      const SizedBox(height: 4),
                      label(
                        i == 0
                            ? 'Главная'
                            : i == 2
                            ? 'Файлы'
                            : _titles[i],
                        size: 12,
                        bold: tab == i,
                        color: tab == i ? ui.primary : ui.muted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );

  Widget desktop(BuildContext ctx) => Row(
    children: [
      sidebar((MediaQuery.sizeOf(ctx).width * .195).clamp(190, 246)),
      Expanded(
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (_, box) {
                  final short = box.maxHeight < 690;
                  final rowHeight = ((box.maxHeight - (short ? 119 : 150)) / 2)
                      .clamp(234.0, 380.0);
                  return SingleChildScrollView(
                    key: ValueKey(tab),
                    padding: EdgeInsets.symmetric(
                      horizontal: box.maxWidth < 850 ? 16 : 26,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1330),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                8,
                                short ? 11 : 25,
                                8,
                                short ? 11 : 25,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        label(
                                          tab == 0
                                              ? 'Отправка файлов'
                                              : _titles[tab],
                                          size: short ? 28 : 33,
                                          bold: true,
                                        ),
                                        if (tab == 0)
                                          label(
                                            'Обмен между устройствами в одной сети',
                                            size: 16,
                                            color: ui.muted,
                                          ),
                                      ],
                                    ),
                                  ),
                                  network(),
                                ],
                              ),
                            ),
                            if (tab == 0) ...[
                              SizedBox(
                                height: rowHeight,
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Expanded(
                                      flex: 55,
                                      child: dropZone(rowHeight),
                                    ),
                                    const SizedBox(width: 15),
                                    Expanded(
                                      flex: 45,
                                      child: nearby(rowHeight),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 16),
                              SizedBox(
                                height: rowHeight,
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Expanded(flex: 61, child: queue()),
                                    const SizedBox(width: 14),
                                    Expanded(flex: 39, child: recent()),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 16),
                            ] else
                              otherPage(),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            footer(),
          ],
        ),
      ),
    ],
  );

  Widget network() => Container(
    width: 238,
    decoration: ui.panel(radius: 16),
    child: ListTile(
      dense: true,
      horizontalTitleGap: 12,
      leading: Icon(
        net.ips.isEmpty ? Icons.wifi_off_rounded : Icons.wifi_rounded,
        color: net.ips.isEmpty ? ui.muted : ui.ok,
        size: 28,
      ),
      title: label(net.ips.isEmpty ? 'Нет сети' : 'Локальная сеть', bold: true),
      subtitle: label(
        net.ips.firstOrNull ?? 'Ожидание сети',
        size: 13,
        color: ui.muted,
      ),
      trailing: const Icon(Icons.expand_more_rounded, size: 19),
      onTap: deviceInfo,
    ),
  );

  Widget statusDot(bool online) => Container(
    width: 10,
    height: 10,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: online ? ui.ok : ui.muted,
    ),
  );

  Widget footer() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 25, vertical: 15),
    decoration: BoxDecoration(
      color: ui.rail,
      border: Border(top: BorderSide(color: ui.line)),
    ),
    child: Row(
      children: [
        statusDot(target != null),
        const SizedBox(width: 8),
        Expanded(
          child: label(
            target == null ? 'Нет подключения' : target!.name,
            size: 13,
          ),
        ),
        const Icon(Icons.verified_user_outlined, size: 18),
        const SizedBox(width: 8),
        label('Шифрование TLS', size: 13),
        const Spacer(),
        const Icon(Icons.verified_outlined, size: 19),
        const SizedBox(width: 5),
        label('SHA-256', size: 13),
        const Spacer(),
        const Icon(Icons.cloud_done_outlined, size: 19),
        const SizedBox(width: 8),
        label('Активных передач: $activeCount', size: 13),
      ],
    ),
  );

  Future<void> deviceInfo() => showDialog<void>(
    context: screen,
    builder: (ctx) => AlertDialog(
      title: Text(net.name),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(
              net.ips.isEmpty ? 'Ожидание сети' : net.ips.join('\n'),
            ),
            const SizedBox(height: 12),
            SelectableText('Код устройства  ${code(net.id)}'),
            const SizedBox(height: 16),
            button('Мой QR-код', Icons.qr_code_rounded, () {
              Navigator.pop(ctx);
              qr();
            }),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Закрыть'),
        ),
      ],
    ),
  );

  Widget nearby(double height) => Container(
    padding: const EdgeInsets.fromLTRB(14, 5, 14, 12),
    decoration: ui.panel(),
    child: Column(
      children: [
        Row(
          children: [
            Expanded(child: label('Устройства рядом', size: 17, bold: true)),
            IconButton(
              onPressed: manual,
              tooltip: 'По IP',
              icon: const Icon(Icons.add_link_rounded, size: 21),
            ),
            IconButton(
              onPressed: net.announce,
              tooltip: 'Обновить',
              icon: const Icon(Icons.refresh_rounded, size: 21),
            ),
          ],
        ),
        if (connecting) const LinearProgressIndicator(),
        Expanded(
          child: peers.isEmpty
              ? ListView(children: [peerCard(null)])
              : ListView.separated(
                  itemCount: peers.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, index) => peerCard(peers[index]),
                ),
        ),
        const SizedBox(height: 10),
        InkWell(
          onTap: qr,
          child: Container(
            height: height < 270 ? 87 : 118,
            decoration: ui.panel(radius: 15, bright: true),
            padding: const EdgeInsets.all(9),
            child: Row(
              children: [
                if (net.ips.isNotEmpty)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: QrImageView(
                      data: 'airconnect:${net.ips.first}:${net.id}',
                      size: height < 270 ? 66 : 94,
                      backgroundColor: Colors.white,
                      padding: const EdgeInsets.all(5),
                    ),
                  )
                else
                  Icon(Icons.qr_code_rounded, size: 60, color: ui.muted),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      label('Быстрое подключение', size: 15, bold: true),
                      if (height >= 270)
                        label(
                          'Сканируйте QR-код с телефона',
                          size: 13,
                          color: ui.muted,
                          lines: 2,
                        ),
                      const SizedBox(height: 6),
                      chip('Открыть QR-код', Icons.qr_code_rounded, qr),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Widget peerCard(Peer? peer, {bool mobile = false}) {
    final selected = peer != null && peer.id == target?.id;
    final phone = peer?.phone ?? !mobile;
    return InkWell(
      onTap: mobile || peer == null
          ? choosePeer
          : () => connect(peer.ip, peer.id),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: mobile ? 14 : 11,
          vertical: mobile ? 9 : 6,
        ),
        constraints: BoxConstraints(minHeight: mobile ? 92 : 72),
        decoration: ui.panel(
          radius: 17,
          selected: selected && !mobile,
          bright: true,
        ),
        child: Row(
          children: [
            SizedBox(
              width: mobile ? 82 : 58,
              child: Center(
                child: phone
                    ? ui.art(Motif.phone, 28, 54)
                    : ui.art(Motif.laptop, mobile ? 74 : 55, mobile ? 48 : 36),
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  label(
                    peer?.name ??
                        (connecting ? 'Подключение…' : 'Поиск устройств'),
                    size: 15,
                    bold: true,
                  ),
                  if (peer != null) label(peer.ip, color: ui.muted, size: 13),
                  if (peer == null)
                    label(
                      'Откройте приложение на другом устройстве',
                      size: 13,
                      color: ui.muted,
                      lines: 2,
                    ),
                  if (selected)
                    Row(
                      children: [
                        statusDot(true),
                        const SizedBox(width: 6),
                        Flexible(
                          child: label('Подключено', size: 13, color: ui.ok),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            Icon(
              !mobile && selected
                  ? Icons.check_circle
                  : Icons.chevron_right_rounded,
              color: selected ? ui.primary : ui.muted,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> choosePeer() async {
    final peer = await showModalBottomSheet<Peer>(
      context: screen,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: StatefulBuilder(
          builder: (ctx, redraw) => ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            children: [
              Row(
                children: [
                  Expanded(
                    child: label('Устройства рядом', size: 19, bold: true),
                  ),
                  IconButton(
                    onPressed: () async {
                      await net.announce();
                      await Future<void>.delayed(
                        const Duration(milliseconds: 700),
                      );
                      if (ctx.mounted) redraw(() {});
                    },
                    tooltip: 'Обновить',
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
              if (peers.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'Откройте AirDrop Connect на втором устройстве в той же сети Wi-Fi.',
                  ),
                ),
              for (final peer in peers)
                ListTile(
                  leading: Icon(
                    peer.phone
                        ? Icons.smartphone_rounded
                        : Icons.computer_rounded,
                  ),
                  title: Text(peer.name),
                  subtitle: Text(peer.ip),
                  trailing: Icon(
                    target?.id == peer.id
                        ? Icons.check_circle
                        : Icons.chevron_right_rounded,
                  ),
                  onTap: () => Navigator.pop(ctx, peer),
                ),
              if (ios)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    'Для Windows или Android отсканируйте QR-код второго устройства или введите его IP-адрес.',
                  ),
                ),
              Wrap(
                spacing: 8,
                children: [
                  button('По IP', Icons.add_link_rounded, () {
                    Navigator.pop(ctx);
                    manual();
                  }),
                  if (handheld)
                    button('Сканировать', Icons.qr_code_scanner_rounded, () {
                      Navigator.pop(ctx);
                      scan();
                    }),
                  button('Мой QR-код', Icons.qr_code, () {
                    Navigator.pop(ctx);
                    qr();
                  }),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (peer != null) await connect(peer.ip, peer.id);
  }

  Widget chip(String text, IconData icon, VoidCallback action) =>
      TextButton.icon(
        style: TextButton.styleFrom(
          backgroundColor: ui.chip,
          foregroundColor: ui.ink,
          minimumSize: const Size(0, 30),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        ),
        onPressed: action,
        icon: Icon(icon, size: 16),
        label: label(text, size: 13),
      );

  Widget dropZone(double height) => Container(
    decoration: ui.panel(selected: hover, bright: true),
    padding: const EdgeInsets.all(16),
    child: CustomPaint(
      painter: DashedBorder(ui.primary.withValues(alpha: hover ? 1 : .64)),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(child: ui.art(Motif.waves)),
          Positioned.fill(
            child: InkWell(
              onTap: () => pick(false),
              borderRadius: BorderRadius.circular(15),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ui.art(
                    Motif.upload,
                    height < 270 ? 64 : 78,
                    height < 270 ? 54 : 66,
                  ),
                  const SizedBox(height: 12),
                  label('Перетащите файлы сюда', size: 20, bold: true),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      label('или нажмите, чтобы ', color: ui.muted, size: 16),
                      label('выбрать', color: ui.primary, size: 16, bold: true),
                    ],
                  ),
                  const SizedBox(height: 44),
                ],
              ),
            ),
          ),
          Positioned(
            left: 6,
            right: 6,
            bottom: height < 270 ? 6 : 15,
            child: fileActions(),
          ),
        ],
      ),
    ),
  );

  Widget fileActions() => ios
      ? iphoneActions()
      : FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final item in <(IconData, String, VoidCallback)>[
                (Icons.insert_drive_file_outlined, 'Файлы', () => pick(false)),
                (Icons.photo_outlined, 'Фото', photos),
                (Icons.folder_outlined, 'Папка', () => pick(true)),
                (Icons.chat_bubble_outline_rounded, 'Текст', compose),
              ])
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: ui.muted,
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                  ),
                  onPressed: item.$3,
                  icon: Icon(item.$1, size: 16),
                  label: Text(item.$2, style: const TextStyle(fontSize: 13)),
                ),
            ],
          ),
        );

  Widget iphoneActions() {
    final choices = <(String, IconData, Color, VoidCallback)>[
      (
        'Файлы',
        Icons.description_rounded,
        const Color(0xff47adff),
        () => pick(false),
      ),
      (
        'Папка',
        Icons.folder_rounded,
        const Color(0xffffb441),
        () => pick(true),
      ),
      ('Фото', Icons.photo_rounded, const Color(0xff26c99c), photos),
      (
        'Видео',
        Icons.videocam_rounded,
        const Color(0xffff6389),
        () => importItems('videos'),
      ),
      ('Текст', Icons.chat_rounded, const Color(0xffa388ff), compose),
    ];
    return Row(
      children: [
        for (final (title, icon, color, action) in choices)
          Expanded(
            child: Semantics(
              button: true,
              child: InkWell(
                onTap: importing ? null : action,
                borderRadius: BorderRadius.circular(14),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: .15),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          icon,
                          size: 24,
                          color: ui.dark
                              ? color
                              : Color.lerp(color, Colors.black, .3),
                        ),
                      ),
                      const SizedBox(height: 5),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: label(title, size: 12, bold: true),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget modeButton(bool send) => Expanded(
    child: InkWell(
      borderRadius: BorderRadius.circular(19),
      onTap: () {
        if (!send && !sending) {
          deviceInfo();
          return;
        }
        showSend(send);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: ui.panel(selected: sending == send, bright: true),
        child: Column(
          children: [
            Icon(
              send ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
              size: 35,
              color: sending == send ? ui.primary : ui.ink,
            ),
            const SizedBox(height: 5),
            label(send ? 'Отправить' : 'Получить', size: 18, bold: true),
            label(
              send ? 'Выбрать файлы' : 'Принять файлы',
              color: ui.muted,
              size: 13,
            ),
          ],
        ),
      ),
    ),
  );

  Widget mobile() => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 630),
      child: ListView(
        key: ValueKey(tab),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
        children: [
          Row(
            children: [
              Expanded(child: brand(small: true)),
              IconButton.filledTonal(
                style: IconButton.styleFrom(backgroundColor: ui.chip),
                onPressed: deviceInfo,
                tooltip: 'Моё устройство',
                icon: Icon(Icons.qr_code_rounded, color: ui.ink),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (tab != 0) ...[
            heading(_titles[tab]),
            otherPage(),
          ] else ...[
            peerCard(target ?? peers.firstOrNull, mobile: true),
            if (connecting) const LinearProgressIndicator(),
            const SizedBox(height: 13),
            Row(
              children: [
                modeButton(false),
                const SizedBox(width: 12),
                modeButton(true),
              ],
            ),
            const SizedBox(height: 13),
            if (sending) ...[
              SizedBox(height: ios ? 322 : 300, child: queue(mobile: true)),
            ] else
              activity(),
            const SizedBox(height: 11),
            recent(mobile: true),
            const SizedBox(height: 11),
            Container(
              decoration: ui.panel(radius: 16, bright: true),
              child: ListTile(
                dense: true,
                onTap: choosePeer,
                leading: Icon(
                  Icons.qr_code_scanner_rounded,
                  color: ui.primary,
                  size: 30,
                ),
                title: label('Подключить устройство', bold: true),
                subtitle: label(
                  handheld
                      ? 'Сканировать QR-код или ввести IP'
                      : 'Показать QR-код или ввести IP',
                  color: ui.muted,
                  size: 12,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
