part of '../main.dart';

class _LentaScreen extends StatefulWidget {
  const _LentaScreen(this.api, this.customer, {this.guest});
  final String? guest;
  final Customer? customer;
  final BulkaApiClient api;
  @override
  State<_LentaScreen> createState() => _LentaState();
}

class _LentaState extends State<_LentaScreen>
    with SingleTickerProviderStateMixin {
  static const riseDuration = Duration(milliseconds: 370);
  static const riseCurve = Cubic(.22, .75, .2, 1);
  final surface = GlobalKey();
  ui.Image? previous;
  late final rise =
      AnimationController(vsync: this, duration: riseDuration, value: 1)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed && previous != null) {
            final old = previous;
            setState(() => previous = null);
            old?.dispose();
          }
        });
  void startRise() {
    if (MediaQuery.disableAnimationsOf(context)) return;
    final boundary = surface.currentContext?.findRenderObject();
    previous?.dispose();
    previous = null;
    if (boundary is RenderRepaintBoundary &&
        boundary.hasSize &&
        boundary.layer != null) {
      try {
        previous = boundary.toImageSync(
          pixelRatio: MediaQuery.devicePixelRatioOf(context).clamp(1.0, 2.0),
        );
      } catch (_) {
        /* Some renderers only support the incoming transition. */
      }
    }
    rise.forward(from: 0);
  }

  Widget rising(double t, Widget child) => Transform.translate(
    key: const ValueKey('lenta-rise'),
    offset: Offset(0, 55 * (1 - t)),
    child: Opacity(opacity: t, child: child),
  );
  Route<Map> sectionRoute(Widget page) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : riseDuration;
    return PageRouteBuilder<Map>(
      transitionDuration: duration,
      reverseTransitionDuration: duration,
      pageBuilder: (_, a, b) => page,
      transitionsBuilder: (_, a, b, child) =>
          rising(riseCurve.transform(a.value), child),
    );
  }

  bool entering = true;

  static const root = '/api/customer/lenta/';
  static const gold = Color(0xffffca40);
  final posts = <Map<String, dynamic>>[];
  final likesById = <String, _PostLike>{};
  final busy = <String>{};
  bool mine = false, more = false, loading = false, failed = false;
  String balance = '', author = '';
  int generation = 0;
  final scroll = ScrollController(keepScrollOffset: false);
  // Owned by this Lenta route only. Never share posts between accounts.
  final tabs =
      <
        bool,
        ({
          List<Map<String, dynamic>> rows,
          bool more,
          String filter,
          double offset,
          DateTime fetched,
        })
      >{};
  DateTime? fetched;
  final sections = _SectionMemory();
  void invalidateTabs() {
    sections.reset();
    tabs.clear();
    fetched = null;
  }

  void blocksChanged() {
    invalidateTabs();
    if (mounted) load();
  }

  @override
  void initState() {
    super.initState();
    _blockChanges.addListener(blocksChanged);
    visiting = widget.guest;
    if (visiting != null) {
      mine = true;
      entering = false;
    }
    live = _LiveRefresh(
      widget.api,
      {'lenta.changed'},
      refreshLikes,
      fallbackInterval: null,
    );
    counterTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => refreshLikes(),
    );
    restoreBookmarks();
    load();
  }

  @override
  void dispose() {
    _blockChanges.removeListener(blocksChanged);
    rise.dispose();
    previous?.dispose();
    counterTimer.cancel();
    live.dispose();
    for (final like in likesById.values) {
      like.dispose();
    }
    scroll.dispose();
    super.dispose();
  }

  late final _LiveRefresh live;
  bool unread = false;
  late final Timer counterTimer;
  bool refreshingLikes = false;
  Future<void> refreshLikes() async {
    if (refreshingLikes ||
        loading ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed)
      return;
    final revisions = {
      for (final e in likesById.entries)
        if (e.value.watching) e.key: e.value.revision,
    };
    if (ModalRoute.of(context)?.isCurrent == false) return;
    final ticket = generation;
    refreshingLikes = true;
    try {
      final data = await widget.api._get(
        '${root}counts?ids=${revisions.keys.take(40).join(",")}&user=${visiting ?? ""}&profile=${mine && visiting == null ? 1 : 0}',
      );
      if (!mounted || ticket != generation || loading) return;
      final saved = sections.alerts;
      if (saved != null &&
          ((data.containsKey('latest') && saved.latest != data['latest']) ||
              (data['unread'] is bool && (saved.unread > 0) != data['unread'])))
        sections.dirty = true;
      final u = visiting == null ? identity : visitor;
      bool changed = false;
      if (data['unread'] is bool && data['unread'] != unread) {
        unread = data['unread'];
        changed = true;
      }
      for (final k in ['followers', 'following']) {
        if (data[k] != null && u[k] != data[k]) {
          u[k] = data[k];
          changed = true;
        }
      }
      if (data['profileLikes'] != null &&
          stats['likes'] != data['profileLikes']) {
        stats['likes'] = data['profileLikes'];
        changed = true;
      }
      if (data['net'] != null && stats['net'] != data['net']) {
        stats['net'] = data['net'];
        changed = true;
      }
      if (data['balance'] != null) {
        final next =
            '${formatGroupedNumber(double.parse(data["balance"].toString()))} Б';
        if (next != balance) {
          balance = next;
          changed = true;
        }
      }
      for (final item in data['items'] as List) {
        final post = posts.where((p) => p['id'] == item['id']).firstOrNull;
        if (post != null &&
            item['comments'] != null &&
            item['comments'] != post['comments']) {
          post['comments'] = item['comments'];
          changed = true;
        }
        final id = item['id'];
        final model = likesById[id];
        if (model != null && model.watching && model.revision == revisions[id])
          model.remote(item);
      }
      if (changed) setState(() {});
    } catch (_) {
      // Keep the last confirmed state while offline.
    } finally {
      refreshingLikes = false;
    }
  }

  Future<void> load({bool next = false}) async {
    final ticket = ++generation;
    final revisions = {
      for (final e in likesById.entries) e.key: e.value.revision,
    };
    setState(() {
      loading = true;
      failed = false;
    });
    try {
      final queue = next ? remaining : bookmarks.toList().reversed.toList();
      final keys = queue.take(20).toList();
      final filter = savedOnly ? "&saved=${keys.join(',')}" : "";
      final cursor = next && !savedOnly ? '&before=${posts.last['id']}' : '';
      final data = await widget.api._get(
        '${root}feed?mine=${mine && visiting == null && !savedOnly ? 1 : 0}&profile=${mine || !next ? 1 : 0}$filter$cursor${visiting == null ? '' : '&user=${Uri.encodeComponent(visiting!)}'}',
      );
      if (!mounted || ticket != generation) return;
      if (data.containsKey('identity') && data['identity'] == null && !setup) {
        setup = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) settings(true);
        });
      }
      identity = data['identity'] ?? identity;
      visitor = data['visitor'] ?? {};

      setState(() {
        if (!next) {
          posts.clear();
          fetched = DateTime.now();
        }
        for (final post
            in (data['posts'] as List).cast<Map<String, dynamic>>()) {
          final id = post['id'] as String;
          final like = likesById.putIfAbsent(id, () => _PostLike(post));
          if (!like.sending && like.revision == revisions[id]) like.sync(post);
          posts.add(post);
        }
        balance =
            '${formatGroupedNumber(double.parse(data['balance'].toString()))} Б';
        if (data['stats'] is Map) stats = data['stats'];
        if (savedOnly) {
          remaining = queue.skip(20).toList();
          more = remaining.isNotEmpty;
        } else
          more = data['more'] == true;
      });
    } catch (_) {
      if (mounted && ticket == generation) setState(() => failed = true);
    } finally {
      if (mounted && ticket == generation)
        setState(() {
          loading = false;
          entering = false;
        });
    }
  }

  bool savedOnly = false;
  Map stats = {};
  List<String> remaining = [];
  String get registrationName {
    final first = widget.customer?.name.trim() ?? '';
    final last = widget.customer?.lastName?.trim() ?? '';
    if (last.isEmpty ||
        first.toLowerCase().split(' ').contains(last.toLowerCase()))
      return first;
    return '$last $first'.trim();
  }

  Map identity = {}, visitor = {};
  String? visiting;
  bool setup = false, following = false;
  int panel = 0;
  Future<Map<String, dynamic>>? answers;
  Future<void> settings([bool first = false]) async {
    final result = await Navigator.push<Map>(
      context,
      MaterialPageRoute(
        builder: (_) => _SocialSettings(
          widget.api,
          {
            ...identity,
            'avatar':
                identity['avatar'] ??
                _customerAvatarByKey(widget.customer?.avatarKey)?.key,
          },
          first,
          registrationName,
        ),
      ),
    );
    if (!mounted) return;
    if (result == null) {
      if (first) Navigator.maybePop(context);
      return;
    }
    setState(() {
      identity = result;
      setup = false;
    });
    invalidateTabs();
    tab(!first);
  }

  Future<void> follow() async {
    final target = visiting;
    setState(() => following = true);
    try {
      final r = await widget.api._post('${root}follow', {
        'nick': target,
        'active': visitor['subscribed'] != true,
      });
      if (mounted && visiting == target)
        setState(() => visitor = r['identity'] ?? {});
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _st('Не удалось обновить подписку', 'Жазылу өзгермеді'),
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => following = false);
    }
  }

  Future<void> visitGuest(String nick) async {
    if (nick == identity['nick']) {
      Navigator.pop(context, {'nick': nick});
      return;
    }
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => _LentaScreen(widget.api, widget.customer, guest: nick),
      ),
    );
    if (mounted) await restoreBookmarks();
  }

  Future<void> connections(bool subscriptions) async {
    final nick = visiting ?? identity['nick'];
    if (nick == null) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            _Connections(widget.api, nick, subscriptions, (n) async {
              if (n == nick) {
                Navigator.pop(context);
                return;
              }
              await Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      _LentaScreen(widget.api, widget.customer, guest: n),
                ),
              );
            }),
      ),
    );
    if (mounted) await load();
  }

  Widget portrait() {
    final name = (visitor['display_name'] as String?)?.trim() ?? '';
    final subscribed = visitor['subscribed'] == true;
    Widget stat(String key, String label) => Expanded(
      child: InkWell(
        onTap: key == 'posts' ? null : () => connections(key == 'following'),
        child: Column(
          children: [
            Text(
              '${visitor[key] ?? 0}',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: _bulkaBrown,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, color: _bulkaBrown),
            ),
          ],
        ),
      ),
    );
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: EdgeInsets.fromLTRB(
            14,
            MediaQuery.paddingOf(context).top + 22,
            14,
            20,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: gold, width: 3),
                ),
                child: CustomerAvatar(avatarKey: visitor['avatar'], size: 100),
              ),
              if (name.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: _signedName(
                    visitor,
                    Text(
                      name,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: _bulkaBrown,
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 5),
              Text(
                '@$visiting',
                style: const TextStyle(fontSize: 14, color: _bulkaBrown),
              ),
              if (visitor.isNotEmpty) ...[
                const SizedBox(height: 15),
                if (subscribed)
                  Container(
                    decoration: const ShapeDecoration(
                      color: Color(0xffffefc9),
                      shape: StadiumBorder(),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                    child: Text(
                      _friends(visitor) ? _st('Друг', 'Дос') : _followTitle(visitor),
                      style: const TextStyle(color: _bulkaBrown, fontWeight: FontWeight.bold),
                    ),
                  )
                else
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: gold,
                      foregroundColor: _bulkaBrown,
                      minimumSize: const Size(180, 46),
                    ),
                    onPressed: following ? null : follow,
                    child: Text(
                      _followTitle(visitor),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                const SizedBox(height: 18),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    stat('posts', _st('Посты', 'Жазбалар')),
                    stat('followers', _st('Подписчики', 'Жазылушылар')),
                    stat('following', _st('Подписки', 'Жазылымдар')),
                  ],
                ),
              ],
            ],
          ),
        ),
        if (posts.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                _st('Публикации', 'Жазбалар'),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: _bulkaBrown,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget emptyPortrait() => Padding(
    padding: const EdgeInsets.fromLTRB(18, 46, 18, 24),
    child: Column(
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xffffedbb),
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Icon(
            Icons.chat_bubble_outline,
            size: 30,
            color: _bulkaBrown,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          _st('Пока нет публикаций', 'Әзірге жазбалар жоқ'),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: _bulkaBrown,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _st(
            'Здесь появятся посты @$visiting',
            'Мұнда @$visiting жазбалары шығады',
          ),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: Color(0xff866e60)),
        ),
      ],
    ),
  );
  Widget profileHeader() {
    final own = visiting == null;
    final u = own ? identity : visitor;
    final n = (own ? stats['posts'] : u['posts']) ?? 0;
    final title =
        (u['display_name'] as String?) ?? (own ? registrationName : '');
    final nick = '@${u['nick'] ?? visiting ?? "…"}';
    final total = stats.isEmpty
        ? '…'
        : '+${stats["net"] ?? ((stats["purchases"] ?? 0) + (stats["reactions"] ?? 0))} Б';
    const bold = TextStyle(fontWeight: FontWeight.bold, color: _bulkaBrown);
    Widget box(Widget child) => Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
      ),
      child: child,
    );
    Widget chip(String text, int id) => TextButton(
      style: TextButton.styleFrom(
        backgroundColor: panel == id ? gold : const Color(0xfffff9ee),
        foregroundColor: _bulkaBrown,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
      ),
      onPressed: () {
        if (id == 0) {
          tab(true);
          return;
        }
        setState(() {
          panel = id;
          if (id == 1) answers = widget.api._get('${root}replies');
        });
      },
      child: Text(text),
    );
    return Column(
      children: [
        Container(
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xffffe49d), gold]),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            children: [
              box(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CustomerAvatar(
                          avatarKey: u['avatar'] ?? widget.customer?.avatarKey,
                          size: 62,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (title.isNotEmpty)
                                _signedName(
                                  u,
                                  Text(
                                    title,
                                    style: bold.copyWith(fontSize: 17),
                                  ),
                                ),
                              Text(
                                nick,
                                style: bold.copyWith(
                                  fontSize: title.isEmpty ? 16 : 13,
                                  fontWeight: FontWeight.normal,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if ((u['city'] ?? '') != '')
                                Text(
                                  u['city'],
                                  style: const TextStyle(fontSize: 12),
                                ),
                            ],
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              key: const ValueKey('lenta-close'),
                              tooltip: _st(
                                'Закрыть Bulka Lenta',
                                'Bulka Lenta жабу',
                              ),
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.close, color: _bulkaBrown),
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                            if (own)
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: () => settings(),
                                icon: const Icon(
                                  Icons.settings_outlined,
                                  color: _bulkaBrown,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                    if ((u['bio'] ?? '') != '')
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(u['bio']),
                      ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 6,
                      children: [
                        InkWell(
                          onTap: () => connections(false),
                          child: Text(
                            '${_st("Подписчики", "Жазылушылар")} · ${u["followers"] ?? 0}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        InkWell(
                          onTap: () => connections(true),
                          child: Text(
                            '${_st("Подписки", "Жазылымдар")} · ${u["following"] ?? 0}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 10,
                      runSpacing: 5,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (own)
                          Text(
                            '${_st("Лайки", "Лайктар")} · ${stats["likes"] ?? 0}',
                            style: bold.copyWith(fontSize: 12),
                          )
                        else if (u.isNotEmpty)
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: gold,
                              foregroundColor: _bulkaBrown,
                            ),
                            onPressed: following ? null : follow,
                            child: Text(
                              u['subscribed'] == true
                                  ? _st('Отписаться', 'Жазылымнан шығу')
                                  : _followTitle(u),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (own)
                InkWell(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => _LentaAccountPage(widget.api),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _st('Бонусы в Ленте', 'Лента бонустары'),
                            style: bold,
                          ),
                        ),
                        Text(total, style: bold),
                        const Icon(Icons.chevron_right, color: _bulkaBrown),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (own)
          Wrap(
            spacing: 5,
            alignment: WrapAlignment.start,
            children: [
              chip('${_st("Мои посты", "Жазбаларым")} · $n', 0),
              chip(_st('Ответы', 'Жауаптар'), 1),
            ],
          ),
        if (panel == 1)
          FutureBuilder<Map<String, dynamic>>(
            future: answers,
            builder: (_, s) {
              if (s.hasError)
                return TextButton(
                  onPressed: () => setState(() {
                    answers = widget.api._get('${root}replies');
                  }),
                  child: Text(_st('Повторить', 'Қайталау')),
                );
              if (!s.hasData) return const BulkaLoading();
              final list = s.data!['items'] as List;
              return box(
                list.isEmpty
                    ? Text(_st('Ответов пока нет', 'Жауаптар жоқ'))
                    : Column(
                        children: [
                          for (final m in list)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(m['body']),
                              subtitle: Text(
                                m['original'],
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                      ),
              );
            },
          ),
        const SizedBox(height: 10),
      ],
    );
  }

  void tab(bool profile, {bool saved = false, String? user}) {
    final regular = visiting == null && !savedOnly;
    final target = user == null && !saved;
    if (regular && target && mine == profile && fetched != null) {
      if (panel != 0) setState(() => panel = 0);
      if (scroll.hasClients)
        scroll.animateTo(0, duration: riseDuration, curve: riseCurve);
      return;
    }
    if (mine != profile) startRise();
    if (regular && fetched != null) {
      tabs[mine] = (
        rows: List.of(posts),
        more: more,
        filter: author,
        offset: panel == 0 && scroll.hasClients ? scroll.offset : 0.0,
        fetched: fetched!,
      );
    }
    // If all of my posts are in the feed, the profile needs no extra request.
    if (regular &&
        !mine &&
        target &&
        profile &&
        fetched != null &&
        !tabs.containsKey(true)) {
      final owned = posts.where((p) => p['mine'] == true).toList();
      if (owned.length == stats['posts'] && !more) {
        tabs[true] = (
          rows: [
            ...owned.where((p) => p['pinned'] == true),
            ...owned.where((p) => p['pinned'] != true),
          ],
          more: false,
          filter: '',
          offset: 0.0,
          fetched: fetched!,
        );
      }
    }
    final cached = target ? tabs.remove(profile) : null;
    final token = ++generation;
    if (scroll.hasClients) scroll.jumpTo(0);
    setState(() {
      loading = false;
      failed = false;
      mine = profile;
      visiting = user;
      visitor = {};
      panel = saved ? 3 : 0;
      savedOnly = saved;
      author = cached?.filter ?? '';
      posts.clear();
      if (cached != null) posts.addAll(cached.rows);
      more = cached?.more ?? false;
      fetched = cached?.fetched;
    });
    if (cached == null) {
      load();
      return;
    }
    if (cached.offset > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && generation == token && scroll.hasClients) {
          scroll.jumpTo(
            cached.offset.clamp(0.0, scroll.position.maxScrollExtent),
          );
        }
      });
    } else if (cached.rows.length <= 20 &&
        DateTime.now().difference(cached.fetched).inSeconds >= 30) {
      load();
    }
  }

  Future<void> removePost(Map<String, dynamic> p) async {
    final id = p['id'] as String;
    if (!busy.add(id)) return;
    setState(() {});
    try {
      final confirmed = await showModalBottomSheet<bool>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        backgroundColor: const Color(0xfffffdfa),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
        builder: (c) => SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xffe2d3c3),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                postTitle(
                  _st('Удалить пост?', 'Жазбаны жою керек пе?'),
                  () => Navigator.pop(c, false),
                ),
                const SizedBox(height: 14),
                postAuthor(p),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xfff7f1e8),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    p['body'],
                    maxLines: 5,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.45,
                      color: _bulkaBrown,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  _st(
                    'Пост исчезнет из ленты вместе с комментариями.',
                    'Жазба пікірлерімен бірге таспадан жойылады.',
                  ),
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: Color(0xff806959),
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton(
                  style: postButtonStyle(const Color(0xffad3429), Colors.white),
                  onPressed: () => Navigator.pop(c, true),
                  child: Text(_st('Удалить', 'Жою')),
                ),
                const SizedBox(height: 6),
                TextButton(
                  onPressed: () => Navigator.pop(c, false),
                  child: Text(
                    _st('Отмена', 'Бас тарту'),
                    style: const TextStyle(
                      color: _bulkaBrown,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      if (confirmed != true || !mounted) return;
      await widget.api._post('${root}delete', {'id': id});
      if (mounted) {
        author = '';
        invalidateTabs();
        p['_removed'] = true;
        posts.remove(p);
        if (bookmarks.contains(id)) toggleBookmark(id);
        if (mine) load();
      }
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_st('Попробуйте ещё раз', 'Қайталап көріңіз')),
          ),
        );
    } finally {
      busy.remove(id);
      if (mounted) setState(() {});
    }
  }

  Future<void> editor([Map<String, dynamic>? post]) async {
    if (post != null) {
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => _LentaEditor(widget.api, post, widget.customer, this),
        ),
      );
      if (mounted) setState(() {});
      return;
    }
    final sent = await showModalBottomSheet<({int stars, int credit})>(
      context: context,
      sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : const AnimationStyle(duration: riseDuration),
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xfffffdfa),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      builder: (_) => _LentaEditor(widget.api, post, widget.customer),
    );
    if (!mounted || sent == null) return;
    invalidateTabs();
    tab(false);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xfffffdfa),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      builder: (_) => _LentaPublished(sent),
    );
  }

  Widget card(Widget body) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 9),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
    ),
    child: body,
  );
  final bookmarks = <String>{};
  String get bookmarkKey => 'lenta.saved.${widget.customer?.id ?? "guest"}';
  Future<void> restoreBookmarks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted)
        setState(() {
          bookmarks
            ..clear()
            ..addAll(prefs.getStringList(bookmarkKey) ?? []);
        });
    } catch (_) {}
  }

  Future<void> toggleBookmark(String id) async {
    if (!mounted) return;
    setState(() {
      if (!bookmarks.remove(id)) {
        bookmarks.add(id);
      } else if (savedOnly) {
        posts.removeWhere((p) => p['id'] == id);
      }
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(bookmarkKey, bookmarks.toList());
  }

  ButtonStyle postButtonStyle(Color bg, Color fg) => FilledButton.styleFrom(
    backgroundColor: bg,
    foregroundColor: fg,
    minimumSize: const Size(0, 48),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
    textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
  );
  Widget postTitle(String title, VoidCallback close) => Row(
    children: [
      Expanded(
        child: Text(
          title,
          style: const TextStyle(
            color: _bulkaBrown,
            fontSize: 21,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      IconButton.filled(
        style: IconButton.styleFrom(
          backgroundColor: const Color(0xfff5efe9),
          foregroundColor: _bulkaBrown,
        ),
        tooltip: _st('Закрыть', 'Жабу'),
        onPressed: close,
        icon: const Icon(Icons.close, size: 21),
      ),
    ],
  );
  Widget postAuthor(Map p) => Row(
    children: [
      if (widget.customer != null)
        CustomerAvatar(
          avatarKey: widget.customer?.avatarKey,
          avatarUrl: widget.customer?.avatarUrl,
          size: 34,
        )
      else
        _lentaInitial(p['author']),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          p['author'],
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: _bulkaBrown,
            fontWeight: FontWeight.bold,
            fontSize: 15,
          ),
        ),
      ),
    ],
  );

  Future<void> searchLoaded() async {
    final choice = await Navigator.push<Map>(
      context,
      sectionRoute(
        PageStorage(
          bucket: sections.bucket,
          child: _LentaSearch(widget.api, visitGuest, sections),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice['nick'] != null) {
      final nick = choice['nick'];
      tab(true, user: nick == identity['nick'] ? null : nick);
    } else {
      final post = posts.firstWhere(
        (p) => p['id'] == choice['id'],
        orElse: () => choice as Map<String, dynamic>,
      );
      await editor(post);
    }
  }

  Widget lentaNav() {
    Widget link(
      String title,
      IconData glyph,
      VoidCallback tap, {
      bool selected = false,
    }) {
      return Expanded(
        child: Tooltip(
          message: title,
          child: Semantics(
            button: true,
            selected: selected,
            child: InkWell(
              onTap: tap,
              borderRadius: BorderRadius.circular(32),
              child: Center(
                child: Badge(
                  key: selected ? const ValueKey('lenta-line') : null,
                  isLabelVisible:
                      unread && glyph == Icons.notifications_none_rounded,
                  backgroundColor: const Color(0xffff414e),
                  smallSize: 9,
                  child: glyph == Icons.person_rounded
                      ? DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 1.5),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(1.5),
                            child: CustomerAvatar(
                              avatarKey:
                                  widget.customer?.avatarKey ??
                                  identity['avatar'],
                              avatarUrl: widget.customer?.avatarUrl,
                              size: 28,
                            ),
                          ),
                        )
                      : Icon(glyph, size: 28, color: _bulkaBrown),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final radius = BorderRadius.circular(40);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      child: Container(
        height: 62,
        margin: const EdgeInsets.only(bottom: 4),
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: const [
            BoxShadow(
              color: Color(0x2367300d),
              blurRadius: 20,
              offset: Offset(0, 5),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
            child: Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(color: Colors.white),
                gradient: const LinearGradient(
                  colors: [Color(0xedfffdf7), Color(0xd9ffefd1)],
                ),
              ),
              child: Material(
                type: MaterialType.transparency,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    link(_st('Лента', 'Лента'), Icons.home_rounded, () {
                      if (mine) {
                        tab(false);
                        return;
                      }
                      if (loading) return;
                      if (scroll.hasClients) {
                        scroll.animateTo(
                          0,
                          duration: riseDuration,
                          curve: riseCurve,
                        );
                      }
                      unawaited(load());
                    }, selected: !mine),
                    link(
                      _st('Поиск', 'Іздеу'),
                      Icons.search_rounded,
                      searchLoaded,
                    ),
                    Expanded(
                      child: Center(
                        child: IconButton.filled(
                          key: const ValueKey('lenta-new'),
                          tooltip: _st('Создать пост', 'Жазба қосу'),
                          style: IconButton.styleFrom(
                            backgroundColor: gold,
                            foregroundColor: _bulkaBrown,
                            fixedSize: const Size.square(44),
                            padding: EdgeInsets.zero,
                          ),
                          onPressed: () => editor(),
                          icon: const Icon(Icons.add_rounded, size: 32),
                        ),
                      ),
                    ),
                    link(
                      _st('Уведомления', 'Хабарламалар'),
                      Icons.notifications_none_rounded,
                      () async {
                        final target = await Navigator.push<Map>(
                          context,
                          sectionRoute(
                            PageStorage(
                              bucket: sections.bucket,
                              child: _LentaAlerts(
                                widget.api,
                                visitGuest,
                                sections,
                              ),
                            ),
                          ),
                        );
                        if (mounted) unawaited(refreshLikes());
                        if (!mounted || target == null) return;
                        if (target['nick'] != null) {
                          tab(true, user: target['nick']);
                        } else if (target['id'] != null) {
                          await editor(
                            posts.firstWhere(
                              (p) => p['id'] == target['id'],
                              orElse: () => target as Map<String, dynamic>,
                            ),
                          );
                        }
                      },
                    ),
                    link(
                      _st('Профиль', 'Профиль'),
                      Icons.person_rounded,
                      () => tab(true),
                      selected: mine,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> changeText(Map<String, dynamic> p, BuildContext page) async {
    final String original = p['body'];
    String draft = original;
    bool saving = false, failed = false;
    await Navigator.push<void>(
      page,
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => StatefulBuilder(
          builder: (c, update) {
            void close() {
              if (!saving) Navigator.pop(c);
            }

            Future<void> save() async {
              if (saving) return;
              final text = draft.trim();
              update(() {
                saving = true;
                failed = false;
              });
              try {
                await widget.api._post('${root}edit', {
                  'id': p['id'],
                  'body': text,
                });
                if (mounted) {
                  tabs.remove(!mine);
                  setState(() => p['body'] = text);
                }
                if (c.mounted) Navigator.pop(c);
              } catch (_) {
                if (c.mounted)
                  update(() {
                    saving = false;
                    failed = true;
                  });
              }
            }

            return PopScope(
              canPop: !saving,
              child: Scaffold(
                backgroundColor: const Color(0xfffffdfa),
                body: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final compact = box.maxHeight < 490;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            postTitle(
                              _st('Изменить пост', 'Жазбаны өзгерту'),
                              close,
                            ),
                            if (box.maxHeight > 310)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                child: postAuthor(p),
                              ),
                            Expanded(
                              child: TextFormField(
                                initialValue: original,
                                readOnly: saving,
                                maxLength: 1500,
                                expands: true,
                                minLines: null,
                                maxLines: null,
                                textAlignVertical: TextAlignVertical.top,
                                style: const TextStyle(
                                  fontSize: 16,
                                  height: 1.45,
                                  color: _bulkaBrown,
                                ),
                                onChanged: (v) => update(() {
                                  draft = v;
                                  failed = false;
                                }),
                                decoration: InputDecoration(
                                  filled: true,
                                  fillColor: Colors.white,
                                  contentPadding: const EdgeInsets.all(16),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(20),
                                    borderSide: const BorderSide(
                                      color: Color(0xffeadac7),
                                    ),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(20),
                                    borderSide: const BorderSide(
                                      color: Color(0xffdda029),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (!compact && p['product'] != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: _lentaReceipt(
                                  p,
                                  p['style'] ?? 0,
                                  stars: p['rating'] ?? 0,
                                ),
                              ),
                            if (failed)
                              Text(
                                _st(
                                  'Не удалось сохранить',
                                  'Сақтау мүмкін болмады',
                                ),
                                style: const TextStyle(
                                  color: Color(0xffad3429),
                                ),
                              ),
                            SizedBox(height: compact ? 8 : 18),
                            Row(
                              children: [
                                Expanded(
                                  child: FilledButton(
                                    style: postButtonStyle(
                                      const Color(0xfff4ede5),
                                      _bulkaBrown,
                                    ),
                                    onPressed: saving ? null : close,
                                    child: Text(_st('Отмена', 'Бас тарту')),
                                  ),
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: FilledButton(
                                    style: postButtonStyle(gold, _bulkaBrown),
                                    onPressed:
                                        saving ||
                                            draft.trim().isEmpty ||
                                            draft.trim() == original.trim()
                                        ? null
                                        : save,
                                    child: saving
                                        ? const SizedBox.square(
                                            dimension: 18,
                                            child: BulkaLoading(),
                                          )
                                        : Text(_st('Сохранить', 'Сақтау')),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget item(Map<String, dynamic> p, {_LentaEditorState? detail}) {
    final page = detail?.context ?? context;
    final own = p['mine'] == true;
    final id = p['id'] as String;
    final name = p['author'] as String;
    final displayName = (p['display_name'] as String?)?.trim() ?? '';
    final showName = displayName.isNotEmpty && name.startsWith('@');
    final rating = (p['rating'] as int? ?? 0).clamp(0, 5);
    const grey = Color(0xff818187);
    void open() {
      if (detail == null) {
        editor(p);
      } else {
        detail.focus.requestFocus();
      }
    }

    Widget counter(
      IconData icon,
      Object? value,
      VoidCallback? tap,
      String label, {
      bool active = false,
    }) => TextButton.icon(
      style: TextButton.styleFrom(
        minimumSize: const Size(52, 34),
        padding: const EdgeInsets.symmetric(horizontal: 9),
        backgroundColor: const Color(0xfff6f6f6),
        disabledForegroundColor: grey,
        foregroundColor: active ? const Color(0xffd94a46) : grey,
        shape: const StadiumBorder(),
      ),
      onPressed: tap,
      icon: Icon(icon, size: 20, semanticLabel: label),
      label: Text(
        '${value ?? 0}',
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
      ),
    );
    final content = <Widget>[
      Row(
        children: [
          Expanded(
            child: InkWell(
              key: ValueKey('post-author-$id'),
              borderRadius: BorderRadius.circular(20),
              onTap: () async {
                if (own) {
                  if (detail != null) Navigator.pop(page);
                  if (mine && visiting == null && !savedOnly) {
                    if (scroll.hasClients)
                      scroll.animateTo(
                        0,
                        duration: riseDuration,
                        curve: riseCurve,
                      );
                  } else {
                    tab(true);
                  }
                } else if (name.startsWith('@')) {
                  final nick = name.substring(1);
                  if (nick == visiting) {
                    if (detail != null) Navigator.pop(page);
                    if (scroll.hasClients)
                      scroll.animateTo(
                        0,
                        duration: riseDuration,
                        curve: riseCurve,
                      );
                    return;
                  }
                  await visitGuest(nick);
                }
              },
              child: Row(
                children: [
                  if (p["avatar"] != null)
                    CustomerAvatar(avatarKey: p["avatar"], size: 38)
                  else if (own && widget.customer != null)
                    CustomerAvatar(
                      avatarKey: widget.customer?.avatarKey,
                      avatarUrl: widget.customer?.avatarUrl,
                      size: 38,
                    )
                  else
                    _lentaInitial(name),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _signedName(
                          p,
                          Text(
                            showName ? displayName : name,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: Color(0xff343434),
                            ),
                          ),
                        ),
                        Text(
                          (p['pinned'] == true && mine
                                  ? _st('Закреплено · ', 'Бекітілді · ')
                                  : '') +
                              (showName
                                  ? '$name · ${_lentaAge(p["created"])}'
                                  : _lentaAge(p['created'])),
                          style: const TextStyle(color: grey, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (own)
            BulkaActionMenu(
              key: ValueKey('post-options-$id'),
              enabled: !busy.contains(id),
              tooltip: _st('Действия', 'Әрекеттер'),
              onSelected: (v) async {
                if (v == 'pin') {
                  if (!busy.add(id)) return;
                  try {
                    await widget.api._post('${root}pin', {
                      'id': id,
                      'active': p['pinned'] != true,
                    });
                    if (!mounted) return;
                    tabs.remove(!mine);
                    p['pinned'] = p['pinned'] != true;
                    for (final other in posts) {
                      if (other['id'] != id) other['pinned'] = false;
                    }
                    if (mine && !savedOnly) {
                      await load();
                    } else {
                      setState(() {});
                    }
                  } catch (_) {
                    if (mounted)
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            _st(
                              'Не удалось изменить закрепление',
                              'Бекіту өзгермеді',
                            ),
                          ),
                        ),
                      );
                  } finally {
                    busy.remove(id);
                  }
                } else if (v == 'edit') {
                  await changeText(p, page);
                } else {
                  await removePost(p);
                }
                if (detail != null && detail.mounted) {
                  if (p['_removed'] == true) {
                    Navigator.pop(page);
                  } else {
                    detail.refreshPost();
                  }
                }
              },
              actions: [
                BulkaMenuAction(
                  'pin',
                  p['pinned'] == true
                      ? _st('Открепить', 'Бекітуден алу')
                      : _st('Закрепить в профиле', 'Профильге бекіту'),
                  Icons.push_pin_outlined,
                ),
                BulkaMenuAction(
                  'edit',
                  _st('Изменить', 'Өзгерту'),
                  Icons.edit_outlined,
                ),
                BulkaMenuAction(
                  'delete',
                  _st('Удалить', 'Жою'),
                  Icons.delete_outline_rounded,
                  destructive: true,
                ),
              ],
            ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 10),
        child: Text(
          p['body'],
          style: const TextStyle(
            color: Color(0xff202020),
            height: 1.44,
            fontSize: 15,
          ),
        ),
      ),
      if (p['product'] != null)
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: const Color(0xfff7f7f7),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              InkWell(
                onTap: () => showModalBottomSheet<void>(
                  context: page,
                  showDragHandle: true,
                  builder: (_) => SafeArea(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: rating > 0
                          ? _lentaReceipt(p, p['style'] ?? 0, stars: rating)
                          : _lentaRow(p, false),
                    ),
                  ),
                ),
                child: _lentaReceipt(p, p['style'] ?? 0, inline: true),
              ),
              if (rating > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      for (int i = 0; i < 5; i++)
                        Text(
                          '★',
                          style: TextStyle(
                            color: i < rating
                                ? const Color(0xffffbf13)
                                : const Color(0xffdddddd),
                            fontSize: 17,
                          ),
                        ),
                      const SizedBox(width: 8),
                      Text(
                        '$rating,0',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: Colors.black87,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      const SizedBox(height: 5),
      Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: 8,
              children: [
                _FlightLike(
                  key: ValueKey('like-$id'),
                  like: likesById.putIfAbsent(id, () => _PostLike(p)),
                  api: widget.api,
                  id: id,
                ),
                counter(
                  Icons.chat_bubble_outline,
                  p['comments'],
                  open,
                  _st('Комментарии', 'Пікірлер'),
                ),
              ],
            ),
          ),
          _BookmarkFlip(
            key: ValueKey('bookmark-$id'),
            saved: bookmarks.contains(id),
            onTap: () {
              toggleBookmark(id);
              detail?.refreshPost();
            },
          ),
        ],
      ),
    ];
    return GestureDetector(
      key: ValueKey(id),
      onTap: detail == null ? open : null,
      child: card(
        detail == null
            ? LentaCascade(children: content)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: content,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (setup)
      return const Scaffold(body: Center(child: BulkaLoading()));
    final authors = posts.map((p) => p['author'] as String).toSet();
    final visible = posts
        .where((p) => author.isEmpty || p['author'] == author)
        .toList();
    final animate = entering && !MediaQuery.disableAnimationsOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        Scaffold(
          extendBody: visiting == null,
          backgroundColor: const Color(0xfff8f4ed),
          body: ClipRect(
            child: AnimatedBuilder(
              animation: rise,
              builder: (_, child) {
                final t = riseCurve.transform(rise.value);
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    if (previous != null)
                      Transform.translate(
                        offset: Offset(0, -26 * t),
                        child: RawImage(image: previous, fit: BoxFit.fill),
                      ),
                    rising(t, child!),
                  ],
                );
              },
              child: RepaintBoundary(
                key: surface,
                child: Scaffold(
                  backgroundColor: !mine && posts.isEmpty
                      ? Colors.white
                      : const Color(0xfff8f4ed),
                  appBar: mine
                      ? null
                      : PreferredSize(
                          preferredSize: const Size.fromHeight(64),
                          child: _LentaHeader(balance, stats['reactions']),
                        ),
                  body: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 120),
                    child:
                        animate || (loading && posts.isEmpty && fetched == null)
                        ? const _FeedSkeleton()
                        : BulkaRefresh(
                            onRefresh: () => load(),
                            child: LayoutBuilder(
                              builder: (context, box) => ListView.builder(
                                controller: scroll,
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: visiting != null
                                    ? const EdgeInsets.only(bottom: 30)
                                    : EdgeInsets.fromLTRB(
                                        14,
                                        mine
                                            ? MediaQuery.paddingOf(
                                                    context,
                                                  ).top +
                                                  8
                                            : 14,
                                        14,
                                        90 +
                                            MediaQuery.viewPaddingOf(
                                              context,
                                            ).bottom,
                                      ),
                                itemCount: panel == 1 ? 1 : visible.length + 2,
                                itemBuilder: (c, i) {
                                  if (i == 0 && visiting != null)
                                    return portrait();
                                  if (i == 0 && mine) return profileHeader();
                                  if (i == 0)
                                    return !mine &&
                                            (authors.length > 1 ||
                                                author.isNotEmpty)
                                        ? SingleChildScrollView(
                                            scrollDirection: Axis.horizontal,
                                            child: Row(
                                              children: [
                                                for (final a in authors)
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                          right: 8,
                                                          bottom: 10,
                                                        ),
                                                    child: ChoiceChip(
                                                      side: BorderSide.none,
                                                      shape:
                                                          const StadiumBorder(),
                                                      backgroundColor:
                                                          Colors.white,
                                                      showCheckmark: false,
                                                      label: Text(
                                                        a,
                                                        style: const TextStyle(
                                                          fontSize: 12,
                                                          fontWeight:
                                                              FontWeight.bold,
                                                        ),
                                                      ),
                                                      selected: author == a,
                                                      selectedColor: gold,
                                                      onSelected: (v) =>
                                                          setState(
                                                            () => author = v
                                                                ? a
                                                                : '',
                                                          ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          )
                                        : const SizedBox.shrink();
                                  if (i <= visible.length)
                                    return item(visible[i - 1]);
                                  if (loading)
                                    return const Center(
                                      child: BulkaLoading(),
                                    );
                                  if (failed || more)
                                    return TextButton(
                                      onPressed: () => load(
                                        next:
                                            (savedOnly || posts.isNotEmpty) &&
                                            more,
                                      ),
                                      child: Text(
                                        failed
                                            ? _st('Повторить', 'Қайталау')
                                            : _st(
                                                'Показать ещё',
                                                'Тағы көрсету',
                                              ),
                                      ),
                                    );
                                  if (posts.isNotEmpty)
                                    return const SizedBox.shrink();
                                  if (visiting != null) return emptyPortrait();
                                  if (mine)
                                    return Padding(
                                      padding: const EdgeInsets.all(24),
                                      child: Text(
                                        savedOnly
                                            ? _st(
                                                'Здесь появятся сохранённые посты',
                                                'Сақталған жазбалар осында көрінеді',
                                              )
                                            : _st(
                                                'У вас пока нет постов',
                                                'Жазбаларыңыз жоқ',
                                              ),
                                        textAlign: TextAlign.center,
                                      ),
                                    );
                                  return ConstrainedBox(
                                    constraints: BoxConstraints(
                                      minHeight: max(0.0, box.maxHeight - 30),
                                    ),
                                    child: Center(
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Stack(
                                              alignment: Alignment.center,
                                              children: [
                                                Icon(
                                                  Icons.favorite_rounded,
                                                  size: 98,
                                                  color: gold,
                                                ),
                                                Icon(
                                                  Icons.favorite_border_rounded,
                                                  size: 100,
                                                  color: _bulkaBrown,
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 18),
                                            Text(
                                              _st(
                                                'Здесь пока тихо',
                                                'Әзірге жазба жоқ',
                                              ),
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(
                                                fontSize: 26,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            const SizedBox(height: 12),
                                            Text(
                                              _st(
                                                'Поделитесь первым впечатлением.\n+10 Б за пост с покупкой и +1 Б за каждый уникальный лайк.',
                                                'Алғашқы пікіріңізді жазыңыз.\nСатып алуыңыз тіркелген жазба үшін +10 Б, әр бірегей лайк үшін +1 Б.',
                                              ),
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(
                                                height: 1.5,
                                              ),
                                            ),
                                            const SizedBox(height: 22),
                                            FilledButton.icon(
                                              style: FilledButton.styleFrom(
                                                backgroundColor: _bulkaBrown,
                                                foregroundColor: Colors.white,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 24,
                                                      vertical: 15,
                                                    ),
                                              ),
                                              onPressed: () => editor(),
                                              icon: const Icon(Icons.add),
                                              label: Text(
                                                _st(
                                                  'Создать пост',
                                                  'Жазба қосу',
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
          bottomNavigationBar: visiting == null ? lentaNav() : null,
        ),
        if (visiting != null)
          Positioned(
            top: MediaQuery.paddingOf(context).top + 12,
            left: 12,
            child: const Material(
              shape: CircleBorder(),
              color: Color(0xfffff6e2),
              child: BackButton(
                key: ValueKey('guest-back'),
                color: _bulkaBrown,
              ),
            ),
          ),
        if (visiting != null && visitor.isNotEmpty)
          Positioned(
            key: const ValueKey('guest-actions'),
            top: MediaQuery.paddingOf(context).top + 12,
            right: 12,
            child: Material(
              shape: const CircleBorder(),
              color: const Color(0xfffff6e2),
              child: _profileActions(
                context, widget.api, visitor, following ? null : follow,
                () => Navigator.pop(context),
                buttonColor: Colors.transparent,
              ),
            ),
          ),
        if (animate)
          _BrandEntry(onDone: () {
            if (mounted) setState(() => entering = false);
          }),
      ],
    );
  }
}

class _BrandEntry extends StatelessWidget {
  const _BrandEntry({required this.onDone, this.game = false});
  final VoidCallback onDone;
  final bool game;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    duration: Duration(milliseconds: game ? 1520 : 1900),
    tween: Tween(begin: 0, end: game ? 1520.0 : 1900.0),
    onEnd: onDone,
    child: SafeArea(
      child: Stack(
        children: [
          Positioned(
            right: 16,
            top: 14,
            child: IconButton.filled(
              style: IconButton.styleFrom(
                backgroundColor: Colors.white54,
                foregroundColor: _bulkaBrown,
              ),
              onPressed: () => Navigator.maybePop(context),
              icon: const Icon(Icons.close),
            ),
          ),
          // The brand asset has a separate tagline below row 264 of 350.
          Align(
            alignment: const Alignment(0, .86),
            child: ClipRect(
              child: Align(
                heightFactor: 264 / 350,
                widthFactor: .45,
                alignment: Alignment.topCenter,
                child: Image.asset(
                  'assets/brand/bulka_logo.png',
                  key: ValueKey(game ? 'play-entry-logo' : 'lenta-entry-logo'),
                  width: 260,
                  height: 91,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
    builder: (context, t, child) {
      if (t >= 1520) return const SizedBox.shrink();
      return FractionalTranslation(
        translation: Offset(
          0,
          game ? 0 : 1 - Curves.easeOutCubic.transform((t / 240).clamp(0, 1)),
        ),
        child: Opacity(
          opacity: (game ? min(t / 126, (1520 - t) / 152) : (1520 - t) / 180)
              .clamp(0.0, 1.0),
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: RadialGradient(
                radius: .93,
                colors: [Color(0xffffcc48), Color(0xffffb315)],
              ),
            ),
            child: CustomPaint(painter: _ReviewRipple(t, game), child: game
                ? Stack(fit: StackFit.expand, children: [
                    Center(child: LayoutBuilder(builder: (context, box) {
                      final phase = t * 2 * pi / 940;
                      final lift = pow(max(0.0,sin(phase)),2).toDouble();
                      final side = min(box.biggest.shortestSide * .47,210.0);
                      return Transform.translate(offset:Offset(0,side*(.035-.105*lift)),
                        child:Transform.rotate(angle:.09*sin(phase),
                          child:SizedBox.square(dimension:side,child:_DancingBaker(phase))));
                    })),
                    child!,
                  ]) : child),
          ),
        ),
      );
    },
  );
}

class _ReviewRipple extends CustomPainter {
  const _ReviewRipple(this.t, this.game);
  final bool game;
  final double t;
  @override
  void paint(Canvas c, Size size) {
    c.translate(size.width / 2, size.height / 2);
    for (int i = 0; i < 3; i++) {
      final elapsed = t / 1000 + .43 - i * .4;
      if (elapsed < 0) continue;
      final u = elapsed / 1.55;
      if (u >= 1) continue;
      final r =
          size.shortestSide * .475 * (.18 + 1.77 * Curves.easeOut.transform(u));
      c.drawCircle(
        Offset.zero,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0x00ffffff),
              Colors.white.withValues(alpha: .36 * 4 * u * (1 - u)),
              const Color(0x00ffffff),
            ],
            stops: game ? const [.78, .85, 1] : const [.62, .89, 1],
          ).createShader(Rect.fromCircle(center: Offset.zero, radius: r)),
      );
    }
    if (game) {
      final progress = (t / 1520).clamp(0.0, 1.0);
      final angle = progress * 2 * pi;
      final pulse = sin(pi * progress);
      final edge = size.shortestSide;
      final paint = Paint()..color = Colors.white.withValues(alpha: pulse);
      final crown = Path()
        ..moveTo(-10, -6)
        ..lineTo(-5, 0)
        ..lineTo(0, -9)
        ..lineTo(5, 0)
        ..lineTo(10, -6)
        ..lineTo(7, 6)
        ..lineTo(-7, 6)
        ..close()
        ..addRect(const Rect.fromLTWH(-7, 7, 14, 2));
      final star = Path()
        ..moveTo(0, -10)
        ..quadraticBezierTo(1, -1, 10, 0)
        ..quadraticBezierTo(1, 1, 0, 10)
        ..quadraticBezierTo(-1, 1, -10, 0)
        ..quadraticBezierTo(-1, -1, 0, -10)
        ..close();
      for (var j = 0; j < 10; j++) {
        final orbit = j * pi / 5 + angle / 4;
        c.save();
        c.translate(edge * .34 * cos(orbit), edge * .39 * sin(orbit));
        c.rotate(pi / 15 * sin(angle + j));
        c.scale(edge * .003 * (.45 + .5 * sin(j + angle).abs()));
        c.drawPath(j % 3 == 0 ? crown : star, paint);
        c.restore();
      }
      return;
    }
    final edge = (size.shortestSide * .19).clamp(56.0, 74.0);
    c.scale(edge / 64);
    c.translate(-32, -32);
    final ink = Paint()
      ..color = const Color(0xff542509)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    c.drawPath(
      Path()
        ..moveTo(18, 9)
        ..lineTo(46, 9)
        ..quadraticBezierTo(56, 9, 56, 19)
        ..lineTo(56, 39)
        ..quadraticBezierTo(56, 48, 46, 48)
        ..lineTo(29, 48)
        ..lineTo(15, 57)
        ..lineTo(15, 48)
        ..quadraticBezierTo(8, 47, 8, 39)
        ..lineTo(8, 19)
        ..quadraticBezierTo(8, 9, 18, 9)
        ..close(),
      ink,
    );
    final heart = Path()
      ..moveTo(32, 39)
      ..lineTo(22, 29)
      ..cubicTo(15, 21, 26, 15, 32, 22)
      ..cubicTo(38, 15, 49, 21, 42, 29)
      ..close();
    // Entry 05: the bubble stays still while the heart flies out and returns.
    double segment(double start, double end) => Curves.easeInOut.transform(
      ((t / 1800 - start) / (end - start)).clamp(0.0, 1.0),
    );
    final shrink = segment(0, .14);
    final lift = segment(.14, .40);
    final reset = segment(.40, .41);
    final rise = segment(.41, .58);
    final settle = segment(.58, .67);
    final opacity = (1 - lift + rise).clamp(0.0, 1.0);
    final dy = -46 * lift + 66 * reset - 24 * rise + 4 * settle;
    final scale = 1 - .24 * shrink + .64 * lift - .40 * reset;
    c.save();
    c.translate(32, 29 + dy);
    c.scale(scale);
    c.translate(-32, -29);
    // Expand the filled path with a round stroke as a single faded layer.
    if (opacity < 1) {
      c.saveLayer(
        const Rect.fromLTWH(16, 14, 32, 30),
        Paint()..color = Colors.white.withValues(alpha: opacity),
      );
    }
    c.drawPath(heart, ink..strokeWidth = 2);
    c.drawPath(heart, ink..style = PaintingStyle.fill);
    if (opacity < 1) c.restore();
    c.restore();
  }

  @override
  bool shouldRepaint(_ReviewRipple old) => old.t != t || old.game != game;
}

class _FeedSkeleton extends StatelessWidget {
  const _FeedSkeleton();
  @override
  Widget build(BuildContext context) {
    Widget bar(double w, double h) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: const Color(0xfff3ede5),
        borderRadius: BorderRadius.circular(24),
      ),
    );
    return QuietLight(child: ListView.builder(
      key: const ValueKey('lenta-skeleton'),
      physics: const NeverScrollableScrollPhysics(),
      itemCount: 5,
      itemBuilder: (_, i) => Container(
        margin: const EdgeInsets.fromLTRB(14, 12, 14, 0),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [bar(42, 42), const SizedBox(width: 10), bar(106, 14)],
            ),
            const SizedBox(height: 18),
            bar(double.infinity, 13),
            const SizedBox(height: 9),
            FractionallySizedBox(
              widthFactor: .7,
              child: bar(double.infinity, 13),
            ),
            const SizedBox(height: 20),
            Row(children: [bar(60, 28), const SizedBox(width: 8), bar(60, 28)]),
          ],
        ),
      ),
    ));
  }
}

class _LentaEditor extends StatefulWidget {
  const _LentaEditor(this.api, this.post, this.customer, [this.owner]);
  final _LentaState? owner;
  final Customer? customer;
  final BulkaApiClient api;
  final Map<String, dynamic>? post;
  @override
  State<_LentaEditor> createState() => _LentaEditorState();
}

class _LentaEditorState extends State<_LentaEditor> {
  final text = TextEditingController();
  late final String id;
  bool get reply => widget.post != null;
  bool sending = false, error = false, loading = false;
  List? items;
  String? purchase;
  @override
  void initState() {
    super.initState();
    final rng = Random.secure();
    id =
        widget.post?['id'] ??
        'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replaceAllMapped(
          RegExp('[xy]'),
          (m) => (m[0] == 'x' ? rng.nextInt(16) : 8 + rng.nextInt(4))
              .toRadixString(16),
        );
    if (reply) {
      fetch();
      live = _LiveRefresh(
        widget.api,
        {'lenta.changed'},
        syncDiscussion,
        fallbackInterval: const Duration(seconds: 4),
      );
    }
  }

  _LiveRefresh? live;
  Future<void> syncDiscussion() async {
    if (!mounted ||
        loading ||
        sending ||
        items == null ||
        ModalRoute.of(context)?.isCurrent == false)
      return;
    final r = await widget.api._get('/api/customer/lenta/counts?ids=$id');
    if (!mounted || sending || loading) return;
    final row = (r['items'] as List).firstOrNull;
    if (row == null) return;
    final model = widget.owner?.likesById[id];
    if (model != null && !model.sending) model.remote(row);
    if (row['comments'] == null || row['comments'] == widget.post!['comments'])
      return;
    final fresh = await widget.api._get('/api/customer/lenta/comments?id=$id');
    if (!mounted || sending || loading) return;
    final list = fresh['items'] as List;
    final ids = list.map((m) => m['id']).toSet();
    setState(() {
      items = [...list, ...items!.where((m) => !ids.contains(m['id']))];
      widget.post!['comments'] = row['comments'];
      moreComments = items!.length < row['comments'];
    });
  }

  @override
  void dispose() {
    live?.dispose();
    discussion.dispose();
    focus.dispose();
    text.dispose();
    super.dispose();
  }

  Future<void> fetch({bool next = false}) async {
    setState(() {
      loading = true;
      error = false;
    });
    try {
      final r = await widget.api._get(
        '/api/customer/lenta/' +
            (reply
                ? "comments?id=$id${next ? '&before=${items!.last['id']}' : ''}"
                : 'purchases'),
      );
      if (mounted)
        setState(() {
          final rows = r['items'] as List;
          items = [if (next) ...items!, ...rows];
          moreComments = rows.length == 100;
        });
    } catch (_) {
      if (mounted) setState(() => error = true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> send() async {
    if (sending || text.text.trim().isEmpty) return;
    setState(() {
      sending = true;
      error = false;
    });
    try {
      final response = await widget.api._post(
        '/api/customer/lenta/' + (reply ? 'comment' : 'post'),
        {
          'id': id,
          if (parent != null) 'parent': parent,
          'body': recipient == null
              ? text.text.trim()
              : '$recipient, ${text.text.trim()}',
          if (purchase != null) ...{
            'purchase': purchase,
            'rating': rating,
            'style': receiptStyle,
          },
        },
      );
      if (reply) {
        widget.post!['comments']++;
        if (!mounted) return;
        focus.unfocus();
        text.clear();
        setState(() {
          if (parent != null) expanded.add(parent!);
          if (response['item'] != null) items = [response['item'], ...?items];
          recipient = null;
          parent = null;
          sending = false;
        });
        if (response['item'] == null) await fetch();
        return;
      }
      final amount = response['credited'];
      if (purchase != null && amount != 10 && response['attached'] != true) {
        final feed = await widget.api._get('/api/customer/lenta/feed?mine=1');
        if (!(feed['posts'] as List).any(
          (p) => p['id'] == id && p['product'] != null && p['rating'] == rating,
        ))
          throw StateError('Purchase missing');
      }
      if (mounted)
        Navigator.pop(context, (
          stars: purchase == null ? 0 : rating,
          credit: purchase != null && amount is int && amount > 0 ? amount : 0,
        ));
    } catch (_) {
      if (mounted)
        setState(() {
          sending = false;
          error = true;
        });
    }
  }

  bool picking = false;
  Future<void> choosePurchase() async {
    if (picking ||
        sending ||
        loading ||
        ModalRoute.of(context)?.isCurrent != true)
      return;
    setState(() => picking = true);
    try {
      FocusScope.of(context).unfocus();
      await fetch();
      if (!mounted ||
          error ||
          items == null ||
          sending ||
          ModalRoute.of(context)?.isCurrent != true)
        return;
      final result = await Navigator.of(context).push<(String, int)>(
        MaterialPageRoute(
          builder: (_) => _LentaPurchases(items!, purchase, receiptStyle),
        ),
      );
      if (!mounted || result == null) return;
      setState(() {
        if (result.$1 != purchase) rating = 0;
        purchase = result.$1.isEmpty ? null : result.$1;
        receiptStyle = result.$2;
      });
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  int rating = 0, receiptStyle = 0;
  Widget compose(BuildContext context) {
    final customer = widget.customer;
    final name = customer?.name.trim() ?? '';
    final selected = items?.where((i) => i['id'] == purchase).firstOrNull;
    const cream = Color(0xfff7f3ee);
    const muted = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w400,
      height: 1.35,
      color: Color(0xff80685a),
    );
    return Theme(
      data: Theme.of(context).copyWith(
        outlinedButtonTheme: const OutlinedButtonThemeData(),
        filledButtonTheme: const FilledButtonThemeData(),
        textButtonTheme: const TextButtonThemeData(),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            10,
            20,
            MediaQuery.viewInsetsOf(context).bottom + 22,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xffe1d6ca),
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _st('Новый пост', 'Жаңа жазба'),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  CloseButton(
                    style: IconButton.styleFrom(
                      backgroundColor: cream,
                      foregroundColor: _bulkaBrown,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  CustomerAvatar(
                    avatarKey: customer?.avatarKey,
                    avatarUrl: customer?.avatarUrl,
                    size: 44,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      name.isEmpty ? _st('Вы', 'Сіз') : name.split(' ').first,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.fromLTRB(14, 14, 8, 0),
                decoration: BoxDecoration(
                  color: cream,
                  borderRadius: BorderRadius.circular(19),
                ),
                child: Column(
                  children: [
                    TextField(
                      controller: text,
                      enabled: !sending,
                      maxLength: 1500,
                      minLines: 5,
                      maxLines: 5,
                      style: const TextStyle(
                        fontSize: 16,
                        height: 1.45,
                        color: _bulkaBrown,
                      ),
                      decoration: InputDecoration(
                        isCollapsed: true,
                        filled: false,
                        contentPadding: EdgeInsets.zero,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        errorBorder: InputBorder.none,
                        focusedErrorBorder: InputBorder.none,
                        hintMaxLines: 2,
                        hintStyle: const TextStyle(
                          color: Color(0xff897567),
                          fontSize: 16,
                          height: 1.45,
                          fontWeight: FontWeight.w400,
                        ),
                        hintText: _st(
                          'Что вам понравилось сегодня?',
                          'Бүгін сізге не ұнады?',
                        ),
                      ),
                      buildCounter:
                          (
                            _, {
                            required currentLength,
                            required isFocused,
                            required maxLength,
                          }) => null,
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        ValueListenableBuilder(
                          valueListenable: text,
                          builder: (_, value, child) => Text(
                            '${value.text.characters.length} / 1500',
                            style: muted,
                          ),
                        ),
                        TextButton(
                          onPressed: sending ? null : text.clear,
                          child: Text(
                            _st('Очистить', 'Тазалау'),
                            style: muted.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (selected != null) ...[
                Text(
                  _st('Оцените покупку', 'Сатып алуды бағалаңыз'),
                  textAlign: TextAlign.center,
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (int k = 1; k <= 5; k++)
                      Flexible(
                        child: IconButton(
                          tooltip: '$k / 5',
                          onPressed: sending
                              ? null
                              : () => setState(() => rating = k),
                          icon: Text(
                            '★',
                            style: TextStyle(
                              fontSize: 25,
                              color: rating >= k
                                  ? const Color(0xffefa600)
                                  : const Color(0xffd5c9bc),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                InkWell(
                  onTap: sending || picking ? null : choosePurchase,
                  child: _lentaReceipt(selected, receiptStyle),
                ),
                TextButton(
                  onPressed: sending || picking ? null : choosePurchase,
                  child: Text(
                    loading
                        ? _st('Загружаем покупки…', 'Жүктелуде…')
                        : _st(
                            'Изменить или убрать',
                            'Өзгерту немесе алып тастау',
                          ),
                  ),
                ),
              ] else
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(68),
                    foregroundColor: _bulkaBrown,
                    side: const BorderSide(color: Color(0xffeddfcd)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(17),
                    ),
                    padding: const EdgeInsets.all(12),
                  ),
                  onPressed: loading || sending || picking
                      ? null
                      : choosePurchase,
                  child: Row(
                    children: [
                      if (loading)
                        const SizedBox.square(
                          dimension: 20,
                          child: BulkaLoading(),
                        )
                      else
                        const Icon(Icons.shopping_bag_outlined),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              selected?['product'] ??
                                  _st(
                                    'Прикрепить покупку',
                                    'Сатып алуды тіркеу',
                                  ),
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              purchase == null
                                  ? _st('За последние 7 дней', 'Соңғы 7 күнде')
                                  : _st(
                                      'Изменить или убрать',
                                      'Өзгерту немесе алып тастау',
                                    ),
                              style: muted,
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xffffefbd),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Text(
                          '+10 $_bonusUnit',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (error)
                Text(
                  _st(
                    'Не удалось выполнить действие. Попробуйте ещё раз.',
                    'Қайталап көріңіз.',
                  ),
                ),
              const SizedBox(height: 16),
              ValueListenableBuilder(
                valueListenable: text,
                builder: (_, value, child) => FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _LentaState.gold,
                    disabledBackgroundColor: const Color(0xffeee8df),
                    disabledForegroundColor: const Color(0xff917c6e),
                    elevation: 0,
                    foregroundColor: _bulkaBrown,
                    minimumSize: const Size.fromHeight(52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed:
                      sending ||
                          picking ||
                          loading ||
                          (purchase != null && rating == 0) ||
                          value.text.trim().isEmpty
                      ? null
                      : send,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        sending ? '…' : _st('Опубликовать', 'Жариялау'),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(width: 10),
                      const Icon(Icons.arrow_forward_rounded),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  final focus = FocusNode();
  String? recipient;
  final reacting = <String>{};
  Future<void> likeComment(Map m) async {
    final key = m['id'] as String;
    if (!reacting.add(key)) return;
    final active = m['liked'] != true;
    try {
      final r = await widget.api._post('/api/customer/lenta/comment-like', {
        'id': id,
        'comment': key,
        'active': active,
      });
      if (mounted)
        setState(() {
          m['liked'] = active;
          m['likes'] = r['likes'];
          error = false;
        });
    } catch (_) {
      if (mounted) setState(() => error = true);
    } finally {
      reacting.remove(key);
    }
  }

  String? parent;
  final expanded = <String>{};
  bool moreComments = false;
  final discussion = ScrollController();
  void refreshPost() {
    if (mounted) setState(() {});
  }

  Widget comment(Map m) {
    final author = m['author'] as String;
    final fullName = (m['display_name'] as String?)?.trim() ?? '';
    final hasNick = author.startsWith('@');
    final subtitle = [
      if (fullName.isNotEmpty && hasNick) author,
      _lentaAge(m['created']),
    ].where((v) => v.isNotEmpty).join(' · ');
    final liked = m['liked'] == true;
    const grey = Color(0xff88888e);
    void respond() {
      setState(() {
        recipient = author;
        parent = m['parent_id'] ?? m['id'];
      });
      focus.requestFocus();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 11, 10, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (m['mine'] == true && widget.customer != null)
            CustomerAvatar(
              avatarKey: widget.customer?.avatarKey,
              avatarUrl: widget.customer?.avatarUrl,
              size: 35,
            )
          else
            _lentaInitial(author),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _signedName(
                            m,
                            Text(
                              fullName.isEmpty ? author : fullName,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: Colors.black87,
                              ),
                            ),
                          ),
                          if (subtitle.isNotEmpty)
                            Text(
                              subtitle,
                              style: const TextStyle(color: grey, fontSize: 12),
                            ),
                        ],
                      ),
                    ),
                    PopupMenuButton<String>(
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 140),
                      icon: const Icon(Icons.more_horiz, size: 20, color: grey),
                      onSelected: (v) {
                        if (v == 'copy') {
                          Clipboard.setData(ClipboardData(text: m['body']));
                        } else {
                          respond();
                        }
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'copy',
                          child: Text(_st('Скопировать', 'Көшіру')),
                        ),
                        PopupMenuItem(
                          value: 'reply',
                          child: Text(_st('Ответить', 'Жауап беру')),
                        ),
                      ],
                    ),
                  ],
                ),
                Text(
                  m['body'],
                  style: const TextStyle(
                    fontSize: 14,
                    color: Colors.black,
                    height: 1.35,
                  ),
                ),
                Row(
                  children: [
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(39, 36),
                        foregroundColor: grey,
                        disabledForegroundColor: grey,
                      ),
                      onPressed: m['mine'] == true || m['id'] == null
                          ? null
                          : () => likeComment(m),
                      icon: Icon(
                        liked
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        size: 19,
                        color: liked ? Colors.red : grey,
                      ),
                      label: Text('${m["likes"] ?? 0}'),
                    ),
                    IconButton(
                      tooltip: _st('Ответить', 'Жауап беру'),
                      onPressed: respond,
                      icon: const Icon(
                        Icons.chat_bubble_outline,
                        color: grey,
                        size: 19,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!reply) return compose(context);
    final post = widget.post!;
    final all = items ?? [];
    final ids = all.map((m) => m['id']).toSet();
    final roots = all
        .where((m) => m['parent_id'] == null || !ids.contains(m['parent_id']))
        .toList();
    final groups = <String, List>{};
    for (final m in all.reversed) {
      if (m['parent_id'] != null) (groups[m['parent_id']] ??= []).add(m);
    }
    return Scaffold(
      backgroundColor: const Color(0xfff6f6f6),
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        centerTitle: true,
        title: Text(
          _st('Отзыв', 'Пікір'),
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: CustomScrollView(
                controller: discussion,
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: widget.owner!.item(post, detail: this),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(15, 16, 15, 8),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(22),
                        ),
                      ),
                      child: Text(
                        _st('Комментарии', 'Пікірлер'),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: Colors.black87,
                        ),
                      ),
                    ),
                  ),
                  SliverList.builder(
                    itemCount: roots.length,
                    itemBuilder: (_, i) {
                      final m = roots[i], key = m['id'];
                      final children = groups[key] ?? [];
                      final shown = expanded.contains(key);
                      return ColoredBox(
                        color: Colors.white,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TweenAnimationBuilder<double>(
                              key: ValueKey(m['id']),
                              tween: Tween(begin: 0.0, end: 1.0),
                              duration: MediaQuery.disableAnimationsOf(context)
                                  ? Duration.zero
                                  : const Duration(milliseconds: 360),
                              curve: Curves.easeOut,
                              builder: (_, t, child) => Opacity(
                                opacity: t,
                                child: Transform.translate(
                                  offset: Offset(0, 7 * (1 - t)),
                                  child: child,
                                ),
                              ),
                              child: comment(m),
                            ),
                            if (shown)
                              for (final child in children)
                                Padding(
                                  padding: const EdgeInsets.only(left: 40),
                                  child: comment(child),
                                ),
                            if (children.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(left: 50),
                                child: TextButton(
                                  onPressed: () => setState(() {
                                    if (!expanded.remove(key))
                                      expanded.add(key);
                                  }),
                                  child: Text(
                                    shown
                                        ? _st(
                                            'Скрыть ответы  ⌃',
                                            'Жауаптарды жасыру',
                                          )
                                        : _st(
                                            'Показать ответы · ${children.length}  ⌄',
                                            'Жауаптар · ${children.length}',
                                          ),
                                    style: const TextStyle(
                                      color: Colors.grey,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ),
                            const Divider(height: 1, color: Color(0xffeeeeee)),
                          ],
                        ),
                      );
                    },
                  ),
                  SliverToBoxAdapter(
                    child: ColoredBox(
                      color: Colors.white,
                      child: loading
                          ? const _CommentLoading(
                              key: ValueKey('comments-loading'),
                            )
                          : moreComments || items == null
                          ? TextButton(
                              onPressed: () => fetch(next: items != null),
                              child: Text(
                                _st(
                                  'Загрузить комментарии',
                                  'Пікірлерді жүктеу',
                                ),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ),
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: ColoredBox(color: Colors.white),
                  ),
                ],
              ),
            ),
            if (error) Text(_st('Попробуйте ещё раз', 'Қайталап көріңіз')),
            if (recipient != null)
              Row(
                children: [
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text('${_st("Ответ для", "Жауап")} $recipient'),
                  ),
                  IconButton(
                    onPressed: () => setState(() {
                      parent = null;
                      recipient = null;
                    }),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Color(0xffeeeeee))),
              ),
              child: Container(
                padding: const EdgeInsets.only(left: 6),
                decoration: BoxDecoration(
                  color: const Color(0xfff7f7f7),
                  border: Border.all(color: const Color(0xffe6e6e6)),
                  borderRadius: BorderRadius.circular(25),
                ),
                child: Row(
                  children: [
                    CustomerAvatar(
                      avatarKey: widget.customer?.avatarKey,
                      avatarUrl: widget.customer?.avatarUrl,
                      size: 32,
                    ),
                    Expanded(
                      child: TextField(
                        controller: text,
                        focusNode: focus,
                        minLines: 1,
                        maxLines: 3,
                        readOnly: sending,
                        maxLength:
                            500 -
                            (recipient == null ? 0 : recipient!.length + 2),
                        style: const TextStyle(fontSize: 14),
                        decoration:
                            InputDecoration.collapsed(
                              hintText: _st(
                                'Добавить комментарий',
                                'Пікір қосу',
                              ),
                            ).copyWith(
                              counterText: '',
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 10,
                              ),
                            ),
                      ),
                    ),
                    ValueListenableBuilder(
                      valueListenable: text,
                      builder: (_, value, child) => IconButton.filled(
                        tooltip: _st('Отправить', 'Жіберу'),
                        style: IconButton.styleFrom(
                          backgroundColor: _LentaState.gold,
                          foregroundColor: _bulkaBrown,
                          disabledBackgroundColor: const Color(0xffb3b3b3),
                          disabledForegroundColor: Colors.white,
                        ),
                        onPressed:
                            sending || loading || value.text.trim().isEmpty
                            ? null
                            : send,
                        icon: const Icon(Icons.arrow_upward_rounded),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LentaPurchases extends StatelessWidget {
  const _LentaPurchases(this.items, this.selected, this.style);
  final List items;
  final String? selected;
  final int style;
  @override
  Widget build(BuildContext context) {
    final groups = <String, List>{};
    for (final row in items) {
      final d = DateTime.tryParse(row['created_at'] ?? '')?.toLocal();
      final label = d == null
          ? _st('Покупки', 'Сатып алулар')
          : '${d.day}.${d.month.toString().padLeft(2, '0')}.${d.year}';
      (groups[label] ??= []).add(row);
    }
    return Scaffold(
      backgroundColor: const Color(0xfffaf7f2),
      appBar: AppBar(
        backgroundColor: const Color(0xfffaf7f2),
        foregroundColor: _bulkaBrown,
        scrolledUnderElevation: 0,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
          children: [
            Text(
              _st('Мои покупки', 'Менің сатып алуларым'),
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              _st('За последние 7 дней', 'Соңғы 7 күнде'),
              style: const TextStyle(color: Color(0xff80685a)),
            ),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Text(
                  _st('Нет доступных покупок', 'Қолжетімді сатып алулар жоқ'),
                  textAlign: TextAlign.center,
                ),
              ),
            for (final g in groups.entries) ...[
              Padding(
                padding: const EdgeInsets.only(top: 23, bottom: 9),
                child: Text(
                  g.key,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              for (final item in g.value)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(19),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () async {
                        final result = await showModalBottomSheet<int>(
                          context: context,
                          isScrollControlled: true,
                          useSafeArea: true,
                          backgroundColor: const Color(0xfffffdfa),
                          shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(28),
                            ),
                          ),
                          builder: (_) => _LentaStyles(
                            item,
                            item['id'] == selected ? style : 0,
                          ),
                        );
                        if (result != null && context.mounted)
                          Navigator.pop(context, (
                            item['id'] as String,
                            result,
                          ));
                      },
                      child: _lentaRow(item, true),
                    ),
                  ),
                ),
            ],
            TextButton(
              onPressed: () => Navigator.pop(context, ('', 0)),
              child: Text(_st('Без покупки', 'Сатып алусыз')),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _lentaRow(Map item, bool list) {
  final name = item['product'] as String;
  final gift = name.toLowerCase().contains('сертификат');
  final amount = double.tryParse(item['amount'].toString());
  return Container(
    padding: EdgeInsets.symmetric(vertical: list ? 16 : 12, horizontal: 10),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: const Color(0xffffedb5),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            gift ? Icons.card_giftcard_rounded : Icons.shopping_bag_outlined,
            color: _bulkaBrown,
            size: 21,
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.2,
                  fontWeight: FontWeight.bold,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text(
                gift
                    ? _st('Цифровой', 'Цифрлық')
                    : _st('Покупка в Bulka', 'Bulka дүкенінен'),
                style: const TextStyle(color: Color(0xff80685a), fontSize: 12),
              ),
            ],
          ),
        ),
        const SizedBox(width: 5),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (amount != null)
              Text(
                '${formatMoney(amount)} ₸',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
            if (list)
              const Text(
                '+10 $_bonusUnit',
                style: TextStyle(fontSize: 12, color: Color(0xff905310)),
              ),
          ],
        ),
      ],
    ),
  );
}

const _lentaPrint = DecorationImage(
  image: AssetImage('assets/brand/launch-brandbook-pattern.webp'),
  fit: BoxFit.cover,
  opacity: 0.32,
);
Widget _lentaReceipt(
  Map item,
  int index, {
  int stars = 0,
  bool inline = false,
}) {
  const colors = [
    [Color(0xffffe59c), Color(0xffffbb20)],
    [Color(0xff51260f), Color(0xff87472c)],
    [Color(0xffdceeb9), Color(0xff97c69b)],
    [Color(0xffffd5ce), Color(0xffefa080)],
    [Color(0xffffde73), Color(0xffffbe18)],
  ];
  return Container(
    padding: const EdgeInsets.all(9),
    decoration: BoxDecoration(
      borderRadius: inline
          ? const BorderRadius.vertical(bottom: Radius.circular(16))
          : BorderRadius.circular(20),
      gradient: LinearGradient(colors: colors[index]),
      image: index == 4 ? _lentaPrint : null,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _lentaRow(item, false),
        if (inline && item['rating'] != null)
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .85),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                _st(
                  'Бонус за отзыв  +${(item["post_reward"] ?? 10) - (item["reversed"] ?? 0)} Б',
                  'Пікір үшін  +${(item["post_reward"] ?? 10) - (item["reversed"] ?? 0)} Б',
                ),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          ),
        if (!inline) ...[
          const SizedBox(height: 7),
          Text(
            stars > 0
                ? '★' * stars
                : _st('За отзыв  +10 Б', 'Пікір үшін  +10 Б'),
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: stars > 0 ? 16 : 13,
              color: index == 1 ? Colors.white : _bulkaBrown,
            ),
          ),
        ],
      ],
    ),
  );
}

class _LentaStyles extends StatefulWidget {
  const _LentaStyles(this.item, this.initial);
  final Map item;
  final int initial;
  @override
  State<_LentaStyles> createState() => _LentaStylesState();
}

class _LentaStylesState extends State<_LentaStyles> {
  late int selected = widget.initial;
  late final pages = PageController(
    viewportFraction: .88,
    initialPage: selected,
  );
  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          children: [
            Container(
              height: 4,
              width: 42,
              decoration: BoxDecoration(
                color: const Color(0xffe1d6ca),
                borderRadius: BorderRadius.circular(5),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _st('Добавление покупки', 'Сатып алуды қосу'),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const CloseButton(),
                ],
              ),
            ),
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 18),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(19),
                color: const Color(0xffffd76a),
                image: _lentaPrint,
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _bulkaBrown,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Text(
                      '+10 $_bonusUnit',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 19,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      _st('За отзыв о покупке', 'Сатып алу туралы пікір үшін'),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _st(
                    'Выберите оформление покупки в посте',
                    'Жазбадағы сатып алу көрінісін таңдаңыз',
                  ),
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xff80685a),
                  ),
                ),
              ),
            ),
            SizedBox(
              height:
                  126 *
                  max(1.0, MediaQuery.textScalerOf(context).scale(14) / 14),
              child: PageView.builder(
                controller: pages,
                itemCount: 5,
                onPageChanged: (i) => setState(() => selected = i),
                itemBuilder: (_, i) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: _lentaReceipt(widget.item, i),
                ),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < 5; i++)
                  InkWell(
                    onTap: () => pages.animateToPage(
                      i,
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOut,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 14,
                      ),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        height: 7,
                        width: i == selected ? 18 : 7,
                        decoration: BoxDecoration(
                          color: i == selected
                              ? _bulkaBrown
                              : const Color(0xffe1d6ca),
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: FilledButtonTheme(
                data: const FilledButtonThemeData(),
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, selected),
                  style: FilledButton.styleFrom(
                    backgroundColor: _LentaState.gold,
                    foregroundColor: _bulkaBrown,
                    minimumSize: const Size.fromHeight(52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: Text(
                    _st('Добавить покупку', 'Сатып алуды қосу'),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _LentaPublished extends StatelessWidget {
  const _LentaPublished(this.result);
  final ({int stars, int credit}) result;
  @override
  Widget build(BuildContext context) {
    final value = result.credit;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
        child: Column(
          children: [
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xffe1d6ca),
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            const SizedBox(height: 10),
            Stack(
              alignment: Alignment.topCenter,
              children: [
                Center(
                  child: TweenAnimationBuilder<double>(
                    duration: Duration(milliseconds: reduced ? 0 : 550),
                    curve: Curves.easeOutBack,
                    tween: Tween(begin: .45, end: 1.0),
                    builder: (_, v, child) =>
                        Transform.scale(scale: v, child: child),
                    child: const CustomPaint(
                      size: Size(110, 98),
                      painter: _LentaMedal(),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.topRight,
                  child: CloseButton(
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0xfff5efe6),
                      foregroundColor: _bulkaBrown,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              _st('Пост опубликован', 'Жазба жарияланды'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            if (value > 0) ...[
              const SizedBox(height: 8),
              Text(
                _st('В Ленте накоплено +$value Б', 'Лентада +$value Б жиналды'),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              const Divider(color: Color(0xffeee4da)),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _st(
                          'За покупку в посте',
                          'Жазбаға тіркелген сатып алу үшін',
                        ),
                      ),
                    ),
                    TweenAnimationBuilder<int>(
                      duration: Duration(milliseconds: reduced ? 0 : 700),
                      curve: Curves.easeOutCubic,
                      tween: IntTween(begin: 0, end: value),
                      builder: (_, v, child) => Text(
                        '+$v $_bonusUnit',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (result.stars > 0) ...[
              const SizedBox(height: 6),
              Text(
                _st('Ваша оценка', 'Сіздің бағаңыз'),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              Text(
                '★' * result.stars,
                semanticsLabel: '${result.stars} / 5',
                style: const TextStyle(
                  fontSize: 25,
                  color: Color(0xffefaa00),
                  letterSpacing: 3,
                ),
              ),
            ],
            const SizedBox(height: 18),
            FilledButtonTheme(
              data: const FilledButtonThemeData(),
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                style: FilledButton.styleFrom(
                  backgroundColor: _LentaState.gold,
                  foregroundColor: _bulkaBrown,
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Text(
                  _st('Понятно', 'Түсінікті'),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LentaMedal extends CustomPainter {
  const _LentaMedal();
  @override
  void paint(Canvas c, Size size) {
    final p = Paint()..color = const Color(0xffa45120);
    c.drawPath(
      Path()
        ..moveTo(36, 58)
        ..lineTo(18, 92)
        ..lineTo(35, 88)
        ..lineTo(44, 98)
        ..lineTo(55, 67)
        ..lineTo(68, 98)
        ..lineTo(77, 88)
        ..lineTo(93, 92)
        ..lineTo(74, 58)
        ..close(),
      p,
    );
    const center = Offset(55, 41);
    c.drawCircle(const Offset(55, 45), 39, p..color = const Color(0xffed9411));
    c.drawCircle(center, 39, p..color = _LentaState.gold);
    c.drawCircle(center, 30, p..color = const Color(0xffffdf75));
    c.drawCircle(
      center,
      30,
      p
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = const Color(0xfffff1ab),
    );
    c.drawPath(
      Path()
        ..moveTo(40, 41)
        ..lineTo(51, 52)
        ..lineTo(71, 30),
      p
        ..color = _bulkaBrown
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_LentaMedal oldDelegate) => false;
}

class _BookmarkFlip extends StatefulWidget {
  const _BookmarkFlip({super.key, required this.saved, required this.onTap});
  final bool saved;
  final VoidCallback onTap;
  @override
  State<_BookmarkFlip> createState() => _BookmarkFlipState();
}

class _BookmarkFlipState extends State<_BookmarkFlip>
    with SingleTickerProviderStateMixin {
  late final flip = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 630),
  );
  static const angles = [0.0, 90.0, 205.0, 360.0];
  @override
  void dispose() {
    flip.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: widget.saved,
      child: IconButton(
        tooltip: _st('Закладка', 'Бетбелгі'),
        style: IconButton.styleFrom(
          backgroundColor: widget.saved
              ? const Color(0xffffebae)
              : Colors.transparent,
          minimumSize: const Size.square(44),
        ),
        onPressed: () {
          if (!BulkaMotion.reduced(context)) flip.forward(from: 0);
          widget.onTap();
        },
        icon: AnimatedBuilder(
          animation: flip,
          child: CustomPaint(
            size: const Size.square(22),
            painter: _PostBookmark(widget.saved),
          ),
          builder: (_, child) {
            final step =
                const Cubic(.22, .68, .26, 1).transform(flip.value) * 3;
            final i = min(2, step.floor());
            final degrees =
                angles[i] + (angles[i + 1] - angles[i]) * (step - i);
            final scale = 1 + .45 * max(0.0, 1 - (step - 2).abs());
            return Transform(
              key: const ValueKey('bookmark-rotation'),
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, .01)
                ..rotateY((widget.saved ? 1 : -1) * degrees * pi / 180)
                ..scaleByDouble(scale, scale, 1, 1),
              child: child,
            );
          },
        ),
      ),
    );
  }
}

class _PostBookmark extends CustomPainter {
  const _PostBookmark(this.saved);
  final bool saved;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(4, 20)
      ..lineTo(4, 4)
      ..quadraticBezierTo(4, 2, 6, 2)
      ..lineTo(16, 2)
      ..quadraticBezierTo(18, 2, 18, 4)
      ..lineTo(18, 20)
      ..lineTo(11, 15.5)
      ..close();
    if (saved) canvas.drawPath(path, Paint()..color = const Color(0xff74360b));
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 1.8
        ..color = _bulkaBrown,
    );
  }

  @override
  bool shouldRepaint(_PostBookmark oldDelegate) => saved != oldDelegate.saved;
}

Widget _lentaInitial(String name) => CircleAvatar(
  radius: 18,
  backgroundColor: const Color(0xffffedc5),
  child: Text(
    name.isEmpty ? '?' : name.characters.first,
    style: const TextStyle(color: _bulkaBrown, fontWeight: FontWeight.bold),
  ),
);
String _lentaAge(dynamic raw) {
  final date = DateTime.tryParse(raw.toString())?.toLocal();
  if (date == null) return '';
  final d = DateTime.now().difference(date);
  if (d.inMinutes < 1) return _st('сейчас', 'қазір');
  if (d.inHours < 1)
    return _st('${d.inMinutes} мин. назад', '${d.inMinutes} мин бұрын');
  if (d.inDays < 1)
    return _st('${d.inHours} ч. назад', '${d.inHours} сағ бұрын');
  if (d.inDays < 7) return _st('${d.inDays} д. назад', '${d.inDays} күн бұрын');
  return '${date.day}.${date.month.toString().padLeft(2, "0")}.${date.year}';
}

class _CommentLoading extends StatelessWidget {
  const _CommentLoading({super.key});
  @override
  Widget build(BuildContext context) => Semantics(
    label: _st('Загрузка комментариев', 'Пікірлер жүктелуде'),
    child: const QuietLight(child: CustomPaint(
      size: Size(double.infinity, 294),
      painter: _CommentGleam(),
    )),
  );
}

class _CommentGleam extends CustomPainter {
  const _CommentGleam();
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final fill = Paint()..color = const Color(0xfff0ece6);
    final rule = Paint()..color = const Color(0xffeeeeee);
    for (int i = 0; i < 3; i++) {
      final y = i * 98.0;
      canvas.drawCircle(Offset(34, y + 33), 18, fill);
      final widths = [.36 + .05 * i, .79 + .06 * i, .22];
      for (int j = 0; j < 3; j++) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(64, y + 19 + j * 23, (w - 80) * widths[j], 11),
            const Radius.circular(6),
          ),
          fill,
        );
      }
      canvas.drawLine(Offset(16, y + 97), Offset(w - 16, y + 97), rule);
    }
  }

  @override
  bool shouldRepaint(_CommentGleam old) => false;
}

class LentaCascade extends StatefulWidget {
  const LentaCascade({super.key, required this.children});
  final List<Widget> children;
  @override
  State<LentaCascade> createState() => _LentaCascadeState();
}

class _LentaCascadeState extends State<LentaCascade>
    with SingleTickerProviderStateMixin {
  late final motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 745),
  );
  ScrollPosition? position;
  bool visible = false, pending = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    position?.removeListener(schedule);
    position = BulkaMotion.reduced(context)
        ? null
        : Scrollable.maybeOf(context)?.position;
    if (position == null) {
      motion.value = 1;
      visible = true;
    } else {
      position!.addListener(schedule);
      schedule();
    }
  }

  void schedule() {
    if (pending) return;
    pending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      pending = false;
      if (!mounted || position == null) return;
      final box = context.findRenderObject() as RenderBox?;
      final viewport = context.findAncestorRenderObjectOfType<RenderViewport>();
      if (box == null || !box.attached || !box.hasSize || viewport == null) {
        motion.value = 1;
        return;
      }
      final y = box.localToGlobal(Offset.zero, ancestor: viewport).dy;
      final h = box.size.height;
      final shown = min(y + h, viewport.size.height) - max(y, 0.0);
      if (shown <= 0) {
        if (visible) motion.reset();
        visible = false;
      } else if (!visible && shown >= min(h * .12, 36.0)) {
        visible = true;
        motion.forward(from: 0);
      }
    });
  }

  @override
  void dispose() {
    position?.removeListener(schedule);
    motion.dispose();
    super.dispose();
  }

  Widget stage(Widget child, int index) => AnimatedBuilder(
    animation: motion,
    child: child,
    builder: (_, body) {
      final t = const Cubic(
        .19,
        .85,
        .22,
        1,
      ).transform(((motion.value * 745 - index * 75) / 520).clamp(0.0, 1.0));
      return Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 24 * (1 - t)),
          transformHitTests: false,
          child: body,
        ),
      );
    },
  );
  @override
  Widget build(BuildContext context) {
    if (position != null) schedule();
    var i = 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final child in widget.children)
          child is SizedBox ? child : stage(child, i++),
      ],
    );
  }
}

class _PostLike extends ChangeNotifier {
  _PostLike(Map post) {
    sync(post);
  }
  bool confirmed = false, desired = false, sending = false, closed = false;
  int count = 0, revision = 0, incoming = 0;
  int get shown => max(0, count + (desired ? 1 : 0) - (confirmed ? 1 : 0));
  bool get watching => hasListeners && !closed && !sending;
  void remote(Map post) {
    if (count == post['likes'] && confirmed == post['liked']) return;
    final before = shown;
    final wasLiked = desired;
    sync(post);
    if (shown > before && wasLiked == desired) incoming++;
    notifyListeners();
  }

  void sync(Map post) {
    confirmed = desired = post['liked'] == true;
    count = post['likes'] as int? ?? 0;
  }

  @override
  void dispose() {
    closed = true;
    super.dispose();
  }

  Future<void> toggle(BulkaApiClient api, String id) async {
    desired = !desired;
    revision++;
    notifyListeners();
    if (sending) return;
    sending = true;
    try {
      // Serialize writes per post. Only the latest intent needs another request.
      while (confirmed != desired) {
        final target = desired;
        final result = await api._post('/api/customer/lenta/like', {
          'id': id,
          'active': target,
        });
        count = result['likes'] as int;
        confirmed = target;
      }
    } catch (_) {
      desired = confirmed;
    } finally {
      sending = false;
      revision++;
      if (!closed) notifyListeners();
    }
  }
}

class _FlightLike extends StatefulWidget {
  const _FlightLike({
    super.key,
    required this.like,
    required this.api,
    required this.id,
  });
  final _PostLike like;
  final BulkaApiClient api;
  final String id;
  @override
  State<_FlightLike> createState() => _FlightLikeState();
}

class _FlightLikeState extends State<_FlightLike>
    with SingleTickerProviderStateMixin {
  late final clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1145),
  );
  bool rising = false;
  @override
  void dispose() {
    clock.dispose();
    super.dispose();
  }

  void tap() {
    rising = !widget.like.desired;
    if (!BulkaMotion.reduced(context)) {
      clock.duration = Duration(milliseconds: rising ? 1145 : 300);
      clock.forward(from: 0);
    } else {
      clock.reset();
    }
    widget.like.toggle(widget.api, widget.id);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.like,
    builder: (_, child) {
      final active = widget.like.desired;
      final icon = Icon(
        active ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        size: 20,
        semanticLabel: _st('Лайк', 'Ұнату'),
      );
      return Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.centerLeft,
        children: [
          TextButton.icon(
            style: TextButton.styleFrom(
              minimumSize: const Size(52, 34),
              padding: const EdgeInsets.symmetric(horizontal: 9),
              backgroundColor: active
                  ? const Color(0xffffebdf)
                  : const Color(0xfff6f6f6),
              foregroundColor: active
                  ? const Color(0xffe54c39)
                  : const Color(0xff818187),
              shape: const StadiumBorder(),
              animationDuration: Duration.zero,
            ),
            onPressed: tap,
            icon: AnimatedBuilder(
              animation: clock,
              child: icon,
              builder: (_, heart) {
                if (!clock.isAnimating) return heart!;
                final t = Curves.easeOut.transform(
                  (clock.value * (rising ? 1145 / 460 : 1)).clamp(0.0, 1.0),
                );
                final scale = rising
                    ? (t < .5 ? 0.5 + 1.76 * t : 1 + .76 * (1 - t))
                    : (t < .5 ? 1.18 - 1.06 * t : 1 - .7 * (1 - t));
                return Transform.scale(scale: scale, child: heart);
              },
            ),
            label: _IncomingCount(
              key: ValueKey(widget.id),
              count: widget.like.shown,
              incoming: widget.like.incoming,
            ),
          ),
          if (active && rising)
            Positioned(
              left: 12,
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: AnimatedBuilder(
                    animation: clock,
                    builder: (_, child) {
                      if (!clock.isAnimating) return const SizedBox.shrink();
                      return Stack(
                        clipBehavior: Clip.none,
                        children: [for (int i = 0; i < 4; i++) particle(i)],
                      );
                    },
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
  Widget particle(int i) {
    final t = Curves.easeOut.transform(
      ((clock.value * 1145 - i * 105) / 830).clamp(0.0, 1.0),
    );
    if (t == 0 || t == 1) return const SizedBox.square(dimension: 14);
    final mid = i.isEven ? -10.0 : 12.0;
    final x = t < .5 ? mid * t * 2 : mid + (i * 12 - 16 - mid) * (2 * t - 1);
    return Transform.translate(
      offset: Offset(x, t < .5 ? -72 * t : 8 - 88 * t),
      child: Opacity(
        opacity: min(1.0, 2 * (1 - t)),
        child: Transform.scale(
          scale: t < .5 ? 0.4 + 1.2 * t : 1 - .8 * (t - .5),
          child: Icon(
            Icons.favorite_rounded,
            size: 14,
            color: const [
              Color(0xffffbb11),
              Color(0xfff66547),
              Color(0xfffa9357),
            ][i % 3],
          ),
        ),
      ),
    );
  }
}

class _LentaHeader extends StatelessWidget {
  const _LentaHeader(this.balance, this.reactions);
  final String balance;
  final Object? reactions;

  void showBalance(BuildContext context) {
    final earned = num.tryParse(reactions?.toString() ?? '');
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      barrierColor: const Color(0x50321b0e),
      builder: (c) => LayoutBuilder(
        builder: (c, size) => Align(
          alignment: Alignment.topRight,
          child: Padding(
            padding: const EdgeInsets.only(top: 68, right: 12, bottom: 8),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: (size.maxWidth * .78).clamp(240.0, 360.0).toDouble(),
              ),
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                elevation: 6,
                shadowColor: const Color(0x4454250e),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 8, 12, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _st('Баланс бонусов', 'Бонус теңгерімі'),
                              style: const TextStyle(
                                color: _bulkaBrown,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          IconButton.filled(
                            tooltip: MaterialLocalizations.of(
                              c,
                            ).closeButtonTooltip,
                            onPressed: () => Navigator.pop(c),
                            style: IconButton.styleFrom(
                              backgroundColor: const Color(0xfff8f4ed),
                              foregroundColor: _bulkaBrown,
                            ),
                            icon: const Icon(Icons.close, size: 19),
                          ),
                        ],
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          balance,
                          style: const TextStyle(
                            color: _bulkaBrown,
                            fontWeight: FontWeight.bold,
                            fontSize: 29,
                          ),
                        ),
                      ),
                      const Divider(height: 25, color: Color(0xffeee4d9)),
                      Wrap(
                        spacing: 8,
                        runSpacing: 5,
                        alignment: WrapAlignment.spaceBetween,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.favorite_border_rounded,
                                size: 18,
                                color: _bulkaBrown,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  _st('За лайки', 'Лайктар үшін'),
                                  style: const TextStyle(
                                    color: _bulkaBrown,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Text(
                            earned == null
                                ? '—'
                                : '+${formatGroupedNumber(earned.toDouble())} Б',
                            style: const TextStyle(
                              color: _bulkaBrown,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: _LentaState.gold,
                          foregroundColor: _bulkaBrown,
                          minimumSize: const Size(0, 42),
                        ),
                        onPressed: () => Navigator.pop(c),
                        child: Text(
                          _st('Вернуться в ленту', 'Таспаға оралу'),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [Color(0xffffe198), Color(0xffffbb19)],
      ),
      image: _lentaPrint,
      borderRadius: BorderRadius.vertical(bottom: Radius.circular(23)),
    ),
    child: SafeArea(
      bottom: false,
      child: SizedBox(
        height: 64,
        child: LayoutBuilder(
          builder: (context, box) {
            final width = box.maxWidth;
            final inset = width * .034;
            final cap = width * .257;
            return Stack(
              alignment: Alignment.center,
              children: [
                Positioned(
                  left: inset,
                  child: Material(
                    color: const Color(0x99ffffff),
                    shape: const CircleBorder(),
                    child: SizedBox.square(
                      dimension: 44,
                      child: BackButton(
                        color: _bulkaBrown,
                        style: IconButton.styleFrom(
                          iconSize: 21,
                          padding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: width * .37,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'Bulka Lenta',
                      style: TextStyle(
                        fontSize: (width * .0425).clamp(15.0, 19.0),
                        fontWeight: FontWeight.bold,
                        color: _bulkaBrown,
                        letterSpacing: -.45,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: inset,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: cap),
                    child: TextButton(
                      key: const ValueKey('lenta-balance'),
                      onPressed: balance.isEmpty
                          ? null
                          : () => showBalance(context),
                      style: TextButton.styleFrom(
                        backgroundColor: const Color(0x99ffffff),
                        foregroundColor: _bulkaBrown,
                        minimumSize: const Size(52, 38),
                        padding: EdgeInsets.symmetric(horizontal: width * .026),
                        shape: const StadiumBorder(),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          balance.isEmpty ? '…' : balance,
                          style: TextStyle(
                            fontSize: (width * .0335).clamp(12.0, 15.0),
                            fontWeight: FontWeight.bold,
                            color: _bulkaBrown,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class _SocialSettings extends StatefulWidget {
  const _SocialSettings(this.api, this.data, this.first, this.displayName);
  final String displayName;
  final BulkaApiClient api;
  final Map data;
  final bool first;
  @override
  State<_SocialSettings> createState() => _SocialSettingsState();
}

class _SocialSettingsState extends State<_SocialSettings> {
  late String nick = widget.data['nick'] ?? '',
      city = widget.data['city'] ?? '',
      bio = widget.data['bio'] ?? '',
      avatar = widget.data['avatar'] ?? 'kz_male_01';
  bool busy = false;
  String? error;
  Future<void> save() async {
    if (busy) return;
    final v = nick.trim().toLowerCase().replaceFirst(RegExp(r'^@'), '');
    if (v != widget.data['nick'] && !RegExp(r'^[a-z]{3,24}$').hasMatch(v)) {
      setState(
        () => error = _st(
          'Только английские буквы, от 3 до 24.',
          'Тек ағылшын әріптері, 3-тен 24-ке дейін.',
        ),
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = await widget.api._post('/api/customer/lenta/identity', {
        'nick': v,
        'bio': bio,
        'city': city,
        'avatar': avatar,
      });
      if (!mounted) return;
      if (r['taken'] == true) {
        setState(() => error = _st('Этот ник уже занят', 'Бұл ат бос емес'));
        return;
      }
      if (r['identity'] is! Map) throw StateError('identity');
      Navigator.pop(context, r['identity'] as Map);
    } catch (_) {
      if (mounted)
        setState(
          () => error = _st(
            'Не удалось сохранить. Попробуйте ещё раз',
            'Сақталмады. Қайталап көріңіз',
          ),
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  late final handle = TextEditingController(text: widget.first ? '' : nick);
  Timer? debounce;
  String? available;
  @override
  void dispose() {
    debounce?.cancel();
    handle.dispose();
    super.dispose();
  }

  bool get valid => RegExp(r'^[a-z]{3,24}$').hasMatch(nick);
  void changeNick(String raw) {
    debounce?.cancel();
    final v = raw.trim().toLowerCase().replaceFirst(RegExp(r'^@'), '');
    if (raw.startsWith('@'))
      handle.value = TextEditingValue(
        text: raw.substring(1),
        selection: TextSelection.collapsed(offset: raw.length - 1),
      );
    setState(() {
      nick = v;
      error = null;
      available = null;
    });
    if (!valid || nick == widget.data['nick']) return;
    debounce = Timer(const Duration(milliseconds: 450), () async {
      try {
        final r = await widget.api._get('/api/customer/lenta/people?nick=$v');
        if (!mounted || nick != v || busy || error != null) return;
        final taken = (r['items'] as List).any((m) => m['nick'] == v);
        setState(() {
          if (taken) {
            error = _st('Этот ник уже занят', 'Бұл ат бос емес');
          } else {
            available = _st('Ник свободен', 'Бұл ат бос');
          }
        });
      } catch (_) {}
    });
  }

  Future<void> chooseAvatar() async {
    final next = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      builder: (c) => SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _st('Выберите аватар', 'Аватар таңдаңыз'),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final a in customerAvatarOptions)
                    InkWell(
                      onTap: () => Navigator.pop(c, a.key),
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            width: 3,
                            color: a.key == avatar
                                ? _LentaState.gold
                                : Colors.transparent,
                          ),
                        ),
                        child: CustomerAvatar(avatarKey: a.key, size: 48),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted && next != null) setState(() => avatar = next);
  }

  @override
  Widget build(BuildContext context) {
    final editing = !widget.first;
    const cream = Color(0xfffffcf7);
    final suggestions = [
      if (nick.isNotEmpty)
        for (final prefix in ['its', 'hey', 'real'])
          if (prefix.length + nick.length <= 24) '$prefix$nick',
    ];
    final enabled =
        nick != widget.data['nick'] &&
        valid &&
        !busy &&
        error != _st('Этот ник уже занят', 'Бұл ат бос емес');

    return Scaffold(
      backgroundColor: cream,
      body: SafeArea(
        top: false,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xffffe198), Color(0xffffbb19)],
                ),
                image: _lentaPrint,
              ),
              child: SafeArea(
                bottom: false,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          IconButton.filled(
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.white60,
                              foregroundColor: _bulkaBrown,
                            ),
                            onPressed: busy
                                ? null
                                : () => Navigator.pop(context),
                            icon: const RotatedBox(
                              quarterTurns: 2,
                              child: Icon(Icons.arrow_forward_rounded),
                            ),
                          ),
                          const Expanded(
                            child: Text(
                              'Bulka Lenta',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: _bulkaBrown,
                              ),
                            ),
                          ),
                          const SizedBox(width: 48),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (editing)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Row(
                          children: [
                            CustomerAvatar(avatarKey: avatar, size: 62),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (widget.displayName.isNotEmpty)
                                    Text(
                                      widget.displayName,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: _bulkaBrown,
                                      ),
                                    ),
                                  Text(
                                    '@${widget.data["nick"] ?? ""}',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: _bulkaBrown,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Semantics(
                        button: true,
                        label: _st('Сменить аватар', 'Аватарды өзгерту'),
                        child: GestureDetector(
                          onTap: busy ? null : chooseAvatar,
                          child: Stack(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(5),
                                decoration: const BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                ),
                                child: CustomerAvatar(
                                  avatarKey: avatar,
                                  size: 102,
                                ),
                              ),
                              Positioned(
                                bottom: 0,
                                right: 0,
                                child: Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: _LentaState.gold,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 2,
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.edit_outlined,
                                    size: 16,
                                    color: _bulkaBrown,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 24),
                    const SizedBox(
                      height: 30,
                      width: double.infinity,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: cream,
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(30),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    editing
                        ? _st('Изменить ник', 'Лақап атты өзгерту')
                        : _st('Придумайте ник', 'Лақап ат таңдаңыз'),

                    textAlign: editing ? TextAlign.start : TextAlign.center,
                    style: const TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.bold,
                      color: _bulkaBrown,
                      letterSpacing: -.8,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _st(
                      'По нику вас найдут другие гости Bulka.',

                      'Басқа қонақтар сізді осы атпен табады.',
                    ),
                    textAlign: editing ? TextAlign.start : TextAlign.center,
                    style: const TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    editing
                        ? _st('Новый никнейм', 'Жаңа лақап ат')
                        : _st('Ваш никнейм', 'Лақап атыңыз'),

                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: handle,
                    enabled: !busy,
                    onChanged: changeNick,
                    maxLength: 24,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp('[a-zA-Z]')),
                    ],
                    autocorrect: false,
                    enableSuggestions: false,
                    onSubmitted: (_) {
                      if (enabled) save();
                    },
                    decoration: InputDecoration(
                      counterText: editing ? null : '',
                      filled: true,
                      fillColor: Colors.white,

                      prefixIcon: const Center(
                        widthFactor: 1,
                        heightFactor: 1,
                        child: Text(
                          '@',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      suffixIcon: handle.text.isEmpty
                          ? null
                          : IconButton(
                              onPressed: busy
                                  ? null
                                  : () {
                                      handle.clear();
                                      changeNick('');
                                    },
                              icon: const Icon(Icons.close, size: 20),
                            ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(17),
                        borderSide: const BorderSide(color: Color(0xffdfcbb6)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(17),
                        borderSide: const BorderSide(
                          color: Color(0xffcf8000),
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    error ??
                        available ??
                        _st(
                          'Только английские буквы, от 3 до 24.',
                          'Тек ағылшын әріптері, 3-тен 24-ке дейін.',
                        ),
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.5,
                      color: error != null || nick.isNotEmpty && !valid
                          ? Colors.red.shade800
                          : _bulkaBrown,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (!editing)
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final v in suggestions)
                          TextButton(
                            style: TextButton.styleFrom(
                              backgroundColor: const Color(0xfffff0c7),
                              foregroundColor: _bulkaBrown,
                              textStyle: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                              ),
                            ),
                            onPressed: busy
                                ? null
                                : () {
                                    handle.text = v;
                                    changeNick(v);
                                  },
                            child: Text('@$v'),
                          ),
                      ],
                    ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: _LentaState.gold,
                      foregroundColor: _bulkaBrown,
                      minimumSize: const Size(0, 52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    onPressed: enabled ? save : null,
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(Icons.arrow_forward_rounded),
                    label: Text(
                      busy
                          ? '…'
                          : editing
                          ? _st('Сохранить', 'Сақтау')
                          : _st('Войти в Ленту', 'Лентаға кіру'),
                    ),
                  ),
                  if (editing)
                    TextButton(
                      onPressed: busy ? null : () => Navigator.pop(context),
                      child: Text(_st('Отмена', 'Бас тарту')),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionMemory {
  var bucket = PageStorageBucket();
  String query = '';
  int tab = 0, filter = 0;
  ({List people, List posts, DateTime at})? search;
  ({
    List<Map<String, dynamic>> rows,
    int unread,
    String? latest,
    bool more,
    DateTime at,
  })?
  alerts;
  bool dirty = false;
  void reset() {
    bucket = PageStorageBucket();
    search = null;
    alerts = null;
  }
}

class _LentaSearch extends StatefulWidget {
  const _LentaSearch(this.api, this.visit, this.memory);
  final _SectionMemory memory;
  final Future<void> Function(String) visit;
  final BulkaApiClient api;
  @override
  State<_LentaSearch> createState() => _LentaSearchState();
}

class _LentaSearchState extends State<_LentaSearch> {
  final input = TextEditingController();
  Timer? timer;
  int tab = 0, version = 0;
  List people = [], results = [];
  bool loading = true, failed = false;
  void blocksChanged() {
    if (mounted) fetch();
  }

  @override
  void initState() {
    super.initState();
    _blockChanges.addListener(blocksChanged);
    final m = widget.memory;
    input.text = m.query;
    tab = m.tab;
    final cached = m.search;
    if (cached == null) {
      fetch();
      return;
    }
    people = cached.people;
    results = cached.posts;
    loading = false;
    if (DateTime.now().difference(cached.at).inSeconds >= 30)
      fetch(silent: true);
  }

  @override
  void dispose() {
    _blockChanges.removeListener(blocksChanged);
    timer?.cancel();
    input.dispose();
    super.dispose();
  }

  void change(String value) {
    widget.memory.query = value;
    widget.memory.search = null;
    timer?.cancel();
    version++;
    setState(() {
      loading = true;
      failed = false;
    });
    timer = Timer(const Duration(milliseconds: 280), fetch);
  }

  void clear() {
    input.clear();
    setState(() => widget.memory.tab = tab = 0);
    change('');
  }

  Future<void> fetch({bool silent = false}) async {
    final id = ++version;
    try {
      final data = await widget.api._get(
        '${_LentaState.root}search?q=${Uri.encodeQueryComponent(input.text.trim())}',
      );
      if (!mounted || id != version) return;
      setState(() {
        people = data['items'];
        results = data['posts'];
        widget.memory.search = (
          people: people,
          posts: results,
          at: DateTime.now(),
        );
        loading = false;
        failed = false;
      });
    } catch (_) {
      if (!silent && mounted && id == version)
        setState(() {
          loading = false;
          failed = true;
        });
    }
  }

  Widget heading(String s) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 10),
    child: Text(
      s,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.bold,
        color: _bulkaBrown,
      ),
    ),
  );
  Widget avatar(Map u, double size) =>
      CustomerAvatar(avatarKey: u['avatar'], size: size);
  Widget tile(Map item, Widget content) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => item['nick'] != null
            ? widget.visit(item['nick'])
            : Navigator.pop(context, item),
        child: Padding(padding: const EdgeInsets.all(14), child: content),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final labels = [
      _st('Все', 'Барлығы'),
      _st('Люди', 'Адамдар'),
      _st('Посты', 'Жазбалар'),
    ];
    final rail = tab == 0 && input.text.trim().isEmpty;
    const bold = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.bold,
      color: _bulkaBrown,
    );
    return Scaffold(
      backgroundColor: const Color(0xfff8f4ed),
      body: Column(
        children: [
          Container(
            decoration: const BoxDecoration(
              image: _lentaPrint,
              gradient: LinearGradient(
                colors: [Color(0xffffdf85), Color(0xffffbf22)],
              ),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
                child: Column(
                  children: [
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: BackButton(color: _bulkaBrown),
                        ),
                        Text(
                          _st('Поиск', 'Іздеу'),
                          style: bold.copyWith(fontSize: 18),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      child: TextField(
                        controller: input,
                        onChanged: change,
                        textInputAction: TextInputAction.search,
                        style: const TextStyle(fontSize: 14),
                        decoration:
                            InputDecoration.collapsed(
                              hintText: _st(
                                '@ник или текст поста',
                                '@ат немесе жазба мәтіні',
                              ),
                            ).copyWith(
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 15,
                              ),
                              prefixIcon: const Icon(
                                Icons.search,
                                color: _bulkaBrown,
                              ),
                              suffixIcon: input.text.isEmpty
                                  ? null
                                  : IconButton(
                                      onPressed: clear,
                                      icon: const Icon(Icons.close, size: 18),
                                    ),
                            ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 2),
            child: Row(
              children: [
                for (int i = 0; i < 3; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: TextButton(
                        style: TextButton.styleFrom(
                          backgroundColor: tab == i
                              ? _LentaState.gold
                              : Colors.white,
                          foregroundColor: _bulkaBrown,
                          padding: EdgeInsets.zero,
                        ),
                        onPressed: () =>
                            setState(() => widget.memory.tab = tab = i),
                        child: Text(
                          labels[i],
                          style: bold.copyWith(fontSize: 12),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: loading
                ? const Center(child: BulkaLoading())
                : failed
                ? Center(
                    child: TextButton(
                      onPressed: () => change(input.text),
                      child: Text(_st('Повторить поиск', 'Қайта іздеу')),
                    ),
                  )
                : ListView(
                    key: PageStorageKey('search-$tab-${input.text}'),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(15, 0, 15, 36),
                    children: [
                      if (tab != 2 && people.isNotEmpty) ...[
                        heading(rail ? _st('Авторы', 'Авторлар') : labels[1]),
                        if (rail)
                          SizedBox(
                            height: 98,
                            child: ListView.builder(
                              scrollDirection: Axis.horizontal,
                              itemCount: people.length,
                              itemBuilder: (_, i) {
                                final u = people[i];
                                return InkWell(
                                  onTap: () => widget.visit(u['nick']),
                                  child: SizedBox(
                                    width: 87,
                                    child: Column(
                                      children: [
                                        avatar(u, 62),
                                        const SizedBox(height: 7),
                                        Text(
                                          '@${u["nick"]}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: bold.copyWith(fontSize: 11),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          )
                        else
                          for (final u in people)
                            tile(
                              u,
                              Row(
                                children: [
                                  avatar(u, 46),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if ((u['display_name'] ?? '')
                                            .isNotEmpty)
                                          _signedName(
                                            u,
                                            Text(
                                              u['display_name'],
                                              style: bold,
                                            ),
                                          ),
                                        Text(
                                          '@${u["nick"]}',
                                          style: const TextStyle(fontSize: 13),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(Icons.chevron_right),
                                ],
                              ),
                            ),
                      ],
                      if (tab != 1 && results.isNotEmpty) ...[
                        heading(labels[2]),
                        for (final p in results)
                          tile(
                            p,
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    avatar(p, 32),
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: Text(p['author'], style: bold),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  p['body'],
                                  maxLines: 4,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    height: 1.5,
                                    color: _bulkaBrown,
                                  ),
                                ),
                                const SizedBox(height: 9),
                                Row(
                                  children: [
                                    for (int j = 0; j < (p['rating'] ?? 0); j++)
                                      const SizedBox.square(
                                        dimension: 15,
                                        child: DecoratedBox(
                                          decoration: ShapeDecoration(
                                            color: Color(0xffffae00),
                                            shape: StarBorder(
                                              points: 5,
                                              innerRadiusRatio: .48,
                                              pointRounding: .15,
                                            ),
                                          ),
                                        ),
                                      ),
                                    const SizedBox(width: 6),
                                    Text(
                                      _lentaAge(p['created']),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Color(0xff876b58),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                      ],
                      if ((tab == 2 || people.isEmpty) &&
                          (tab == 1 || results.isEmpty))
                        Center(
                          child: Column(
                            children: [
                              heading(
                                _st('Ничего не найдено', 'Ештеңе табылмады'),
                              ),
                              TextButton(
                                onPressed: clear,
                                child: Text(
                                  _st('Сбросить поиск', 'Іздеуді тазалау'),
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
    );
  }
}

class _LentaAlerts extends StatefulWidget {
  const _LentaAlerts(this.api, this.visit, this.memory);
  final _SectionMemory memory;
  final Future<void> Function(String) visit;
  final BulkaApiClient api;
  @override
  State<_LentaAlerts> createState() => _LentaAlertsState();
}

class _LentaAlertsState extends State<_LentaAlerts> {
  static const root = _LentaState.root;
  final items = <Map<String, dynamic>>[];
  final kinds = ['all', 'new', 'like', 'comment', 'follow', 'bonus'];
  int selected = 0, unread = 0, ticket = 0;
  String? latest;
  bool loading = true, more = false, error = false, busy = false;
  void blocksChanged() {
    if (mounted) load();
  }

  @override
  void initState() {
    super.initState();
    _blockChanges.addListener(blocksChanged);
    final m = widget.memory;
    selected = m.filter;
    final saved = m.alerts;
    if (saved == null) {
      load();
    } else {
      items.addAll(saved.rows);
      unread = saved.unread;
      latest = saved.latest;
      more = saved.more;
      loading = false;
      if (m.dirty || DateTime.now().difference(saved.at).inSeconds >= 30)
        load(silent: true);
    }
    live = _LiveRefresh(widget.api, {'lenta.changed'}, () async {
      if (!mounted ||
          busy ||
          loading ||
          ModalRoute.of(context)?.isCurrent == false)
        return;
      final r = await widget.api._get('${root}counts?ids=');
      if (mounted &&
          !busy &&
          !loading &&
          (r['latest'] != latest || r['unread'] != (unread > 0)))
        await load(silent: true);
    }, fallbackInterval: const Duration(seconds: 8));
  }

  late final _LiveRefresh live;
  @override
  void dispose() {
    _blockChanges.removeListener(blocksChanged);
    live.dispose();
    super.dispose();
  }

  void rememberAlerts() {
    widget.memory.alerts = (
      rows: List.of(items),
      unread: unread,
      latest: latest,
      more: more,
      at: DateTime.now(),
    );
    widget.memory.dirty = false;
  }

  Future<void> load({bool next = false, bool silent = false}) async {
    final id = ++ticket;
    setState(() {
      error = false;
      loading = !silent;
      if (!next && !silent) {
        widget.memory.alerts = null;
        items.clear();
        more = false;
      }
    });
    try {
      final data = await widget.api._get(
        '${root}alerts?filter=${kinds[selected]}${next ? '&before=${items.last["id"]}' : ''}',
      );
      if (!mounted || ticket != id) return;
      setState(() {
        if (silent) {
          if (busy) return;
          if (latest == data['latest'] && unread == data['unread']) {
            rememberAlerts();
            return;
          }
          items.clear();
        }
        items.addAll((data['items'] as List).cast<Map<String, dynamic>>());
        unread = data['unread'];
        latest = data['latest'];
        more = data['more'] == true;
        rememberAlerts();
        loading = false;
      });
    } catch (_) {
      if (!silent && mounted && ticket == id)
        setState(() {
          error = true;
          loading = false;
        });
    }
  }

  Future<void> open([Map<String, dynamic>? item]) async {
    if (busy || loading) return;
    setState(() => busy = true);
    try {
      if (item == null || item['seen'] != true) {
        await widget.api._post('${root}seen', {
          'id': item?['id'] ?? latest,
          'all': item == null,
        });
        if (!mounted) {
          widget.memory.alerts = null;
          return;
        }
        setState(() {
          if (item == null) {
            unread = 0;
            for (final m in items) {
              m['seen'] = true;
            }
            if (selected == 1) {
              items.clear();
              more = false;
            }
          } else {
            item['seen'] = true;
            unread = max(
              0,
              unread -
                  (int.tryParse('${item['new_count'] ?? item['grouped']}') ??
                      1),
            );
          }
          rememberAlerts();
        });
      }
      if (item == null) return;
      final target = item['post'] == null
          ? item
          : (await widget.api._get(
              '${root}alert-post?id=${item["post"]}',
            ))['post'];
      if (mounted) {
        if (target['nick'] != null) {
          await widget.visit(target['nick']);
        } else {
          Navigator.pop(context, target);
        }
      }
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _st('Не удалось открыть. Попробуйте ещё раз', 'Қайталап көріңіз'),
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void choose(int i) {
    if (busy) return;
    widget.memory.filter = selected = i;
    load();
  }

  Widget card(Map<String, dynamic> m) {
    final kind = m['kind'],
        bonus = kind == 'bonus',
        like = kind == 'like',
        follow = kind == 'follow';
    final group = int.tryParse('${m['grouped']}') ?? 1;
    final title = bonus
        ? _st('Бонус за отзыв', 'Пікір үшін бонус')
        : ((m['display_name'] ?? '').isEmpty
              ? '@${m["nick"] ?? "Bulka"}'
              : m['display_name']);
    final desc = bonus
        ? _st('За пост с покупкой', 'Сатып алу туралы жазба үшін')
        : like
        ? group > 1
              ? _st(
                  'и ещё ${group - 1} оценили ваш пост',
                  'және тағы ${group - 1} адам жазбаңызды бағалады',
                )
              : _st('Лайк вашему посту', 'Жазбаңызға лайк')
        : follow
        ? _st('Теперь читает ваши посты', 'Сізге жазылды')
        : _st('Комментарий к посту', 'Жазбаға пікір');
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Material(
        color: m['seen'] ? Colors.white : const Color(0xfffaf6ef),
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => open(m),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            child: Row(
              children: [
                if (bonus)
                  const CircleAvatar(
                    radius: 22,
                    backgroundColor: _LentaState.gold,
                    child: Text(
                      _bonusUnit,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: _bulkaBrown,
                      ),
                    ),
                  )
                else
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      CustomerAvatar(avatarKey: m['avatar'], size: 44),
                      Positioned(
                        bottom: -2,
                        right: -2,
                        child: CircleAvatar(
                          radius: 11,
                          backgroundColor: Colors.white,
                          child: CircleAvatar(
                            radius: 9,
                            backgroundColor: like
                                ? const Color(0xffff5974)
                                : follow
                                ? _bulkaBrown
                                : const Color(0xff6385df),
                            child: Icon(
                              like
                                  ? Icons.favorite_rounded
                                  : follow
                                  ? Icons.person_rounded
                                  : Icons.chat_bubble_outline,
                              size: 12,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(desc, style: const TextStyle(fontSize: 13)),
                      const SizedBox(height: 4),
                      Text(
                        follow ? '@${m["nick"]}' : '«${m["preview"]}»',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xff886953),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _lentaAge(m['created']),
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xff886953),
                        ),
                      ),
                    ],
                  ),
                ),
                if (like || bonus)
                  Container(
                    margin: const EdgeInsets.only(left: 4),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xffffefbb),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      like ? '+$group Б' : '+${m["post_reward"] ?? 10} Б',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                if (!m['seen'])
                  const Padding(
                    padding: EdgeInsets.only(left: 7),
                    child: CircleAvatar(
                      radius: 4,
                      backgroundColor: Color(0xffffb700),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final labels = [
      _st('Все', 'Барлығы'),
      _st('Новые', 'Жаңа') + ' · $unread',
      _st('Лайки', 'Лайктар'),
      _st('Комментарии', 'Пікірлер'),
      _st('Подписки', 'Жазылулар'),
      _st('Бонусы', 'Бонустар'),
    ];
    return Scaffold(
      body: DefaultTextStyle(
        style: const TextStyle(
          color: _bulkaBrown,
          fontSize: 13,
          fontFamily: _descriptionFont,
        ),
        child: Container(
          decoration: const BoxDecoration(
            color: _LentaState.gold,
            image: _lentaPrint,
          ),
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Material(
                        color: Color(0x99ffffff),
                        shape: CircleBorder(),
                        child: BackButton(color: _bulkaBrown),
                      ),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _st('Уведомления', 'Хабарламалар'),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      BulkaActionMenu(
                        key: const ValueKey('alert-actions'),
                        tooltip: _st('Меню уведомлений', 'Хабарлама мәзірі'),
                        buttonColor: const Color(0x99ffffff),
                        actions: [
                          for (int i = 0; i < labels.length; i++)
                            BulkaMenuAction(
                              '$i',
                              labels[i],
                              const [
                                Icons.notifications_none_rounded,
                                Icons.check,
                                Icons.favorite_border_rounded,
                                Icons.chat_bubble_outline,
                                Icons.person_rounded,
                                Icons.card_giftcard_rounded,
                              ][i],
                              selected: i == selected,
                            ),
                          BulkaMenuAction(
                            'blocked',
                            _st('Заблокированные', 'Бұғатталғандар'),
                            Icons.person_rounded,
                          ),
                          BulkaMenuAction(
                            'settings',
                            _st(
                              'Настройки уведомлений',
                              'Хабарлама параметрлері',
                            ),
                            Icons.settings_outlined,
                          ),
                        ],
                        onSelected: (value) {
                          if (value == 'blocked') {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => _LentaBlocked(widget.api),
                              ),
                            );
                          } else if (value == 'settings') {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => _LentaAccountPage(
                                  widget.api,
                                  settings: true,
                                ),
                              ),
                            );
                          } else {
                            choose(int.parse(value));
                          }
                        },
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 17),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${_st("Новых", "Жаңа")} · $unread',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Flexible(
                        child: TextButton(
                          onPressed: unread == 0 || busy || loading
                              ? null
                              : () => open(),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              _st('✓ Прочитать все', '✓ Бәрін оқу'),
                              style: const TextStyle(
                                color: _bulkaBrown,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: 39,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    children: [
                      for (int i = 0; i < labels.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: TextButton(
                            style: TextButton.styleFrom(
                              backgroundColor: i == selected
                                  ? _bulkaBrown
                                  : Colors.white,
                              foregroundColor: i == selected
                                  ? Colors.white
                                  : _bulkaBrown,
                            ),
                            onPressed: () => choose(i),
                            child: Text(
                              labels[i],
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: Container(
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(26),
                      ),
                    ),
                    child: BulkaRefresh(
                      onRefresh: () => load(),
                      child: ListView(
                        key: PageStorageKey('alerts-$selected'),
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 36),
                        children: [
                          for (final seen in [false, true])
                            if (items.any((m) => m['seen'] == seen)) ...[
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 13,
                                ),
                                child: Text(
                                  seen
                                      ? _st('Прочитанные', 'Оқылған')
                                      : _st('Непрочитанные', 'Оқылмаған'),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                              for (final m in items)
                                if (m['seen'] == seen) card(m),
                            ],
                          if (loading)
                            const Center(child: BulkaLoading())
                          else if (error || more)
                            TextButton(
                              onPressed: () => load(next: items.isNotEmpty),
                              child: Text(
                                error
                                    ? _st('Повторить', 'Қайталау')
                                    : _st('Показать ещё', 'Тағы көрсету'),
                              ),
                            )
                          else if (items.isEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 66),
                              child: Center(
                                child: Text(
                                  _st(
                                    'Здесь пока нет уведомлений',
                                    'Әзірге хабарлама жоқ',
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Connections extends StatefulWidget {
  const _Connections(this.api, this.nick, this.initial, this.open);
  final BulkaApiClient api;
  final String nick;
  final bool initial;
  final Future<void> Function(String) open;
  @override
  State<_Connections> createState() => _ConnectionsState();
}

class _ConnectionsState extends State<_Connections> {
  late bool subs = widget.initial;
  final search = TextEditingController();
  final scroll = ScrollController();
  final pending = <String>{};
  List items = [];
  Map totals = {};
  Timer? timer;
  int generation = 0;
  bool busy = false, more = false, failed = false;
  @override
  void initState() {
    super.initState();
    fetch();
  }

  @override
  void dispose() {
    timer?.cancel();
    search.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> fetch({bool next = false, bool reset = false}) async {
    timer?.cancel();
    final token = ++generation;
    if (reset && scroll.hasClients) scroll.jumpTo(0);
    setState(() {
      busy = true;
      failed = false;
      if (reset) items = [];
    });
    try {
      final params = Uri(
        queryParameters: {
          'nick': widget.nick,
          'list': subs ? 'following' : 'followers',
          'term': search.text.trim(),
          if (next) 'after': items.last['nick'].toString(),
        },
      );
      final r = await widget.api._get('${_LentaState.root}connections$params');
      if (!mounted || generation != token) return;
      setState(() {
        items = [if (next) ...items, ...r['items']];
        totals = r;
        more = r['more'] == true;
        busy = false;
      });
    } catch (_) {
      if (mounted && generation == token)
        setState(() {
          failed = true;
          busy = false;
        });
    }
  }

  Future<void> toggle(Map user) async {
    final String nick = user['nick'];
    if (!pending.add(nick)) return;
    setState(() {});
    try {
      await widget.api._post('${_LentaState.root}follow', {
        'nick': nick,
        'active': user['subscribed'] != true,
      });
      if (mounted) await fetch();
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _st('Не удалось обновить подписку', 'Жазылу өзгермеді'),
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => pending.remove(nick));
    }
  }

  Widget tab(bool value, String title) {
    final count = totals[value ? 'following' : 'followers'];
    return Expanded(
      child: TextButton(
        style: TextButton.styleFrom(
          backgroundColor: value == subs
              ? const Color(0xffffcb42)
              : Colors.transparent,
          foregroundColor: _bulkaBrown,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 4),
        ),
        onPressed: () {
          if (subs == value) return;
          subs = value;
          search.clear();
          fetch(reset: true);
        },
        child: FittedBox(
          child: Text(
            count == null ? title : '$title · $count',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }

  Widget card(Map u) {
    final String nick = u['nick'];
    final on = u['subscribed'] == true;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(21),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () async {
          await widget.open(nick);
          if (mounted) await fetch();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 10),
          child: Row(
            children: [
              CustomerAvatar(avatarKey: u['avatar'], size: 46),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _signedName(
                      u,
                      Text(
                        u['display_name'] ?? nick,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '@$nick',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xff896c5b),
                      ),
                    ),
                  ],
                ),
              ),
              if (on && u['mine'] != true)
                _profileActions(
                  context,
                  widget.api,
                  u,
                  pending.contains(nick) ? null : () => toggle(u),
                  () => fetch(reset: true),
                  caption: _friends(u) ? _st('Друг', 'Дос') : _st('Подписан', 'Жазылды'),
                )
              else if (u['mine'] != true)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 120),
                  child: TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(103, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      backgroundColor: on
                          ? const Color(0xfffff3d1)
                          : const Color(0xffffcb42),
                      foregroundColor: _bulkaBrown,
                    ),
                    onPressed: pending.contains(nick) ? null : () => toggle(u),
                    child: Text(
                      _followTitle(u),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const cream = Color(0xfff8f4ed);
    return Scaffold(
      backgroundColor: cream,
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Container(
              padding: EdgeInsets.fromLTRB(14, MediaQuery.paddingOf(context).top + 14, 14, 14),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(24),
                ),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      BackButton(onPressed: () => Navigator.pop(context)),
                      Expanded(
                        child: Text(
                          '@${widget.nick}',
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 48),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: cream,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Row(
                      children: [
                        tab(false, _st('Подписчики', 'Жазылушылар')),
                        tab(true, _st('Подписки', 'Жазылымдар')),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: search,
                    onChanged: (_) {
                      generation++;
                      timer?.cancel();
                      timer = Timer(
                        const Duration(milliseconds: 280),
                        () => fetch(reset: true),
                      );
                    },
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: _st('Имя или @никнейм', 'Аты немесе @ник'),
                      filled: true,
                      fillColor: cream,
                      isDense: true,
                      border: OutlineInputBorder(
                        borderSide: BorderSide.none,
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.separated(
                controller: scroll,
                padding: const EdgeInsets.all(10),
                itemCount: items.length + 1,
                separatorBuilder: (_, i) => const SizedBox(height: 7),
                itemBuilder: (_, i) {
                  if (i < items.length) return card(items[i]);
                  if (busy)
                    return const Center(child: BulkaLoading());
                  if (failed || more)
                    return TextButton(
                      onPressed: () => fetch(next: !failed),
                      child: Text(
                        failed
                            ? _st('Повторить', 'Қайталау')
                            : _st('Показать ещё', 'Тағы көрсету'),
                      ),
                    );
                  if (items.isNotEmpty) return const SizedBox.shrink();
                  return Center(
                    child: Text(
                      search.text.isNotEmpty
                          ? _st('Никого не нашли', 'Ешкім табылмады')
                          : subs
                          ? _st('Пока нет подписок', 'Жазылымдар жоқ')
                          : _st('Пока нет подписчиков', 'Жазылушылар жоқ'),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LentaAccountPage extends StatefulWidget {
  const _LentaAccountPage(this.api, {this.settings = false});
  final BulkaApiClient api;
  final bool settings;
  @override
  State<_LentaAccountPage> createState() => _LentaAccountState();
}

class _LentaAccountState extends State<_LentaAccountPage> {
  final rows = [];
  Map prefs = {};
  bool busy = false, failed = false, more = false;
  @override
  void initState() {
    super.initState();
    read();
  }

  Future<void> read() async {
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      final data = await widget.api._get(
        '/api/customer/lenta/' +
            (widget.settings
                ? 'preferences'
                : 'earnings${rows.isEmpty ? "" : "?before=${rows.last['id']}"}'),
      );
      if (!mounted) return;
      if (widget.settings) {
        prefs = data;
      } else {
        spend = num.tryParse('${data['spend']}');
        pending = int.tryParse('${data['pending']}') ?? 0;
        rows.addAll(data['items']);
        more = data['more'] == true;
      }
    } catch (_) {
      failed = true;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  int pending = 0, filter = 0;
  num? spend;
  String money(num n) => n
      .toStringAsFixed(n % 1 == 0 ? 0 : 2)
      .replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]} ')
      .replaceAll('.', ',');
  List<Widget> bonusCards() {
    final now = DateTime.now().toUtc().add(const Duration(hours: 5));
    final month = now.month;
    final next = _st(
      'января февраля марта апреля мая июня июля августа сентября октября ноября декабря',
      'қаңтар ақпан наурыз сәуір мамыр маусым шілде тамыз қыркүйек қазан қараша желтоқсан',
    ).split(' ')[month % 12];
    final current = _st(
      'январе феврале марте апреле мае июне июле августе сентябре октябре ноябре декабре',
      'қаңтар ақпан наурыз сәуір мамыр маусым шілде тамыз қыркүйек қазан қараша желтоқсан',
    ).split(' ')[month - 1];
    const bold = TextStyle(fontWeight: FontWeight.w700, color: _bulkaBrown);
    Widget box(List<Widget> children, {bool gold = false}) => Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        gradient: gold
            ? const LinearGradient(
                colors: [Color(0xffffdf87), Color(0xffffbd1a)],
              )
            : null,
        image: gold ? _lentaPrint : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
    bool like(Map r) =>
        r['like'] == true ||
        r['description'].toString().toLowerCase().contains('лайк');
    final shown = rows.where((r) => filter == 0 || like(r) == (filter == 1));
    final amount = spend;
   final initial = busy && rows.isEmpty;
   Widget placeholder(double height, {bool gold = false}) => SizedBox(
     height: height,
     child: QuietLight(
       child: Column(
         mainAxisAlignment: MainAxisAlignment.spaceBetween,
         crossAxisAlignment: CrossAxisAlignment.start,
         children: [
           for (final width in [.47, .73, .32])
             FractionallySizedBox(
               widthFactor: width,
               child: Container(
                 height: width == .73 ? 20 : 14,
                 decoration: BoxDecoration(
                   color: gold ? Colors.white54 : const Color(0xfff3ede5),
                   borderRadius: BorderRadius.circular(12),
                 ),
               ),
             ),
         ],
       ),
     ),
   );
    return [
      if (initial) ...[
       box([placeholder(110, gold: true)], gold: true),
       box([placeholder(102)]),
     ] else
       box([
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_st('К переводу', 'Аударуға'), style: bold),
                    Text(
                      '${money(pending)} $_bonusUnit',
                      style: bold.copyWith(fontSize: 34),
                    ),
                  ],
                ),
              ),
              Container(
                width: 60,
                height: 60,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _LentaState.gold,
                  border: Border.all(color: Colors.white70, width: 3),
                ),
                child: Text(_bonusUnit, style: bold.copyWith(fontSize: 30)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white70,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              _st('Проверка · 1 $next', 'Тексеру · 1 $next'),
              style: bold,
            ),
          ),
        ], gold: true),
      if (!initial && amount != null)
        box([
          Text(
            _st('Покупки в $current', 'Сатып алулар · $current'),
            style: bold.copyWith(fontSize: 17),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            children: [
              Text('${money(amount)} ₸', style: bold),
              Text(_st('Цель 10 000 ₸', 'Мақсат 10 000 ₸')),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: LinearProgressIndicator(
                value: (amount / 10000).clamp(0.0, 1.0),
                minHeight: 8,
                color: _LentaState.gold,
                backgroundColor: const Color(0xfff6efe5),
              ),
            ),
          ),
          Text(
            amount >= 10000
                ? _st('Цель достигнута', 'Мақсат орындалды')
                : _st(
                    'Осталось ${money(10000 - amount)} ₸',
                    '${money(10000 - amount)} ₸ қалды',
                  ),
          ),
        ]),
      box([
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          shape: const Border(),
          title: Text(
            _st('Как это работает?', 'Қалай жұмыс істейді?'),
            style: bold,
          ),
          children: [
            Text(
              _st(
                '10 Б за пост с уникальной подтверждённой покупкой, 1 Б за уникальный лайк другого гостя. Первого числа переводим бонусы на основной баланс, если за прошлый месяц покупки онлайн и во всех точках Bulka за вычетом возвратов составили от 10 000 ₸. Иначе бонусы сохраняются, а покупки считаются заново.',
                'Расталған бірегей сатып алу туралы жазбаға 10 Б, басқа қонақтың бірегей лайкына 1 Б. Өткен айдағы онлайн және барлық Bulka нүктелеріндегі сатып алулар қайтарымдарды шегергенде кемінде 10 000 ₸ болса, айдың бірінші күні бонустар негізгі балансқа аударылады. Әйтпесе бонустар сақталады, сатып алулар қайта есептеледі.',
              ),
            ),
          ],
        ),
      ]),
      box([
        Text(
          _st('История бонусов', 'Бонус тарихы'),
          style: bold.copyWith(fontSize: 18),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (int i = 0; i < 3; i++)
              TextButton(
                style: TextButton.styleFrom(
                  backgroundColor: i == filter
                      ? _bulkaBrown
                      : const Color(0xfffaf3e7),
                  foregroundColor: i == filter ? Colors.white : _bulkaBrown,
                ),
                onPressed: () => setState(() => filter = i),
                child: Text(
                  [
                    _st('Все', 'Бәрі'),
                    _st('Лайки', 'Лайктар'),
                    _st('Посты', 'Жазбалар'),
                  ][i],
                ),
              ),
          ],
        ),
        if (initial) ...[
         const SizedBox(height: 12),
         placeholder(92),
       ],
       if (shown.isEmpty && !busy)
          Text(
            more
                ? _st('Загрузите ещё операции', 'Тағы жүктеңіз')
                : _st('Начислений пока нет', 'Бонустар әзірге жоқ'),
          ),
        for (final r in shown)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            leading: CircleAvatar(
              radius: 17,
              backgroundColor: const Color(0xffffefc2),
              child: Icon(
                like(r) ? Icons.favorite_rounded : Icons.shopping_bag_outlined,
                color: _bulkaBrown,
                size: 18,
              ),
            ),
            title: Text(
              r['description'].toString().replaceFirst('Bulka Lenta · ', ''),
              style: bold.copyWith(fontSize: 13),
            ),
            subtitle: Text(
              DateTime.parse(
                r['timestamp'],
              ).toLocal().toString().substring(0, 16),
              style: const TextStyle(fontSize: 12),
            ),
            trailing: Text(
              '${r['amount'].toString().startsWith("-") ? "" : "+"}${num.parse(r['amount'].toString()).toInt()} Б',
              style: bold,
            ),
            children: [
              Text(
                r['pending'] == true
                    ? _st('К переводу', 'Аударуға')
                    : _st(
                        'Учтено на основном балансе',
                        'Негізгі баланста есептелді',
                      ),
              ),
            ],
          ),
      ]),
    ];
  }

  Widget pushSettings(Map<String, String> labels) {
    final keys = labels.keys.toList();
    final on = keys.where((k) => prefs[k] == true).toList();
    final hints = [
      _st('Когда оценили ваш пост', 'Жазбаңызды бағалағанда'),
      _st('Когда ответили на ваш пост', 'Жазбаңызға жауап бергенде'),
      _st('Когда на вас подписались', 'Сізге жазылғанда'),
    ];
    const icons = [
      Icons.favorite_border_rounded,
      Icons.chat_bubble_outline,
      Icons.person_rounded,
    ];
    const bg = [Color(0xffffe9e2), Color(0xfffff0bd), Color(0xfff2e9df)];
    const fg = [Color(0xffd84c36), Color(0xffa66109), Color(0xff734329)];
    Widget symbol(int i) => Container(
      width: 41,
      height: 41,
      decoration: BoxDecoration(
        color: bg[i],
        borderRadius: BorderRadius.circular(15),
      ),
      child: Icon(icons[i], size: 22, color: fg[i]),
    );
    void preview() => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xfff8f4ed),
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              _st('Предпросмотр', 'Алдын ала қарау'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            if (on.isEmpty)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  _st(
                    'Push-уведомления выключены. В самой Ленте события останутся.',
                    'Push өшірулі. Оқиғалар Лентада қалады.',
                  ),
                ),
              ),
            for (final key in on)
              Card(
                color: Colors.white,
                child: ListTile(
                  leading: symbol(keys.indexOf(key)),
                  title: const Text('Bulka Lenta'),
                  subtitle: Text(
                    [
                      _st('Алия оценила ваш пост', 'Әлия жазбаңызды бағалады'),
                      _st(
                        'Данияр оставил комментарий',
                        'Данияр пікір қалдырды',
                      ),
                      _st(
                        'Амина теперь читает ваши посты',
                        'Амина сізге жазылды',
                      ),
                    ][keys.indexOf(key)],
                  ),
                ),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(_st('Готово', 'Дайын')),
            ),
          ],
        ),
      ),
    );
    return Scaffold(
      backgroundColor: const Color(0xfff8f4ed),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: EdgeInsets.fromLTRB(
                  14,
                  MediaQuery.paddingOf(context).top + 10,
                  14,
                  52,
                ),
                decoration: const BoxDecoration(
                  color: _LentaState.gold,
                  image: _lentaPrint,
                  borderRadius: BorderRadius.vertical(
                    bottom: Radius.circular(34),
                  ),
                ),
                child: Column(
                  children: [
                    const Row(
                      children: [
                        Material(
                          shape: CircleBorder(),
                          color: Color(0xbbffffff),
                          child: BackButton(),
                        ),
                        Expanded(
                          child: Text(
                            'Bulka Lenta',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        SizedBox(width: 48),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Transform.rotate(
                      angle: -.15,
                      child: Container(
                        width: 80,
                        height: 80,
                        decoration: BoxDecoration(
                          color: const Color(0xfffff9e4),
                          borderRadius: BorderRadius.circular(28),
                        ),
                        child: const Icon(
                          Icons.notifications_none_rounded,
                          size: 43,
                          color: _bulkaBrown,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      _st('Push-уведомления', 'Push-хабарламалар'),
                      style: const TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.bold,
                        color: _bulkaBrown,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _st(
                        'Выберите, о чём сообщать на телефон',
                        'Телефонға келетін хабарламаларды таңдаңыз',
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ],
                ),
              ),
              Transform.translate(
                offset: const Offset(0, -25),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            if (prefs.isEmpty)
                              Padding(
                                padding: const EdgeInsets.all(24),
                                child: failed
                                    ? TextButton(
                                        onPressed: read,
                                        child: Text(
                                          _st('Повторить', 'Қайталау'),
                                        ),
                                      )
                                    : const BulkaLoading(),
                              )
                            else
                              for (int i = 0; i < 3; i++) ...[
                                if (i > 0)
                                  const Divider(
                                    height: 1,
                                    indent: 14,
                                    endIndent: 14,
                                    color: Color(0xfff4ece4),
                                  ),
                                MergeSemantics(
                                  child: InkWell(
                                    onTap: busy
                                        ? null
                                        : () => save(
                                            keys[i],
                                            prefs[keys[i]] != true,
                                          ),
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        14,
                                        16,
                                        7,
                                        16,
                                      ),
                                      child: Row(
                                        children: [
                                          symbol(i),
                                          const SizedBox(width: 11),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  labels[keys[i]]!,
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 14,
                                                    color: _bulkaBrown,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  hints[i],
                                                  style: const TextStyle(
                                                    color: Color(0xff876b55),
                                                    fontSize: 11,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Switch(
                                            key: ValueKey(keys[i]),
                                            value: on.contains(keys[i]),
                                            activeTrackColor: _LentaState.gold,
                                            thumbColor:
                                                const WidgetStatePropertyAll(
                                                  Colors.white,
                                                ),
                                            trackOutlineWidth:
                                                const WidgetStatePropertyAll(0),
                                            inactiveTrackColor: const Color(
                                              0xffe5dfda,
                                            ),
                                            onChanged: busy
                                                ? null
                                                : (v) => save(keys[i], v),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                          ],
                        ),
                      ),
                      if (prefs.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: _LentaState.gold,
                            foregroundColor: _bulkaBrown,
                            minimumSize: const Size(0, 50),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(19),
                            ),
                          ),
                          onPressed: preview,
                          child: Text(
                            _st(
                              'Предпросмотр · ${on.length} из 3',
                              'Алдын ала қарау · ${on.length}/3',
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: busy ? null : () => save(null, on.isEmpty),
                          child: Text(
                            on.isEmpty
                                ? _st('Включить все', 'Барлығын қосу')
                                : _st('Выключить все', 'Барлығын өшіру'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> save(String? key, bool value) async {
    if (busy) return;
    final old = prefs;
    final next = <String, dynamic>{
      for (final k in ['push_like', 'push_comment', 'push_follow'])
        k: key == null || key == k ? value : prefs[k] == true,
    };
    setState(() {
      prefs = next;
      busy = true;
    });
    try {
      await widget.api._post('/api/customer/lenta/preferences-save', next);
      prefs = next;
    } catch (_) {
      prefs = old;
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_st('Не удалось сохранить', 'Сақталмады'))),
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final labels = {
      'push_like': _st('Лайки', 'Лайктар'),
      'push_comment': _st('Комментарии', 'Пікірлер'),
      'push_follow': _st('Новые подписчики', 'Жаңа жазылушылар'),
    };
    if (widget.settings) return pushSettings(labels);
    return Scaffold(
      backgroundColor: const Color(0xfff8f4ed),
      appBar: AppBar(
        backgroundColor: _LentaState.gold,
        title: Text(_st('Бонусы в Ленте', 'Лента бонустары')),
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [

          if (!widget.settings) ...[
            if (!failed || rows.isNotEmpty)
              for (final entry in bonusCards().indexed)
                TweenAnimationBuilder<double>(
                  key: ValueKey((busy && rows.isEmpty, entry.$1)),
                  tween: Tween(begin: 0.0, end: 1.0),
                  duration: BulkaMotion.reduced(context) || (busy && rows.isEmpty) ? Duration.zero : const Duration(milliseconds: 380),
                  builder: (_, value, child) => Opacity(opacity: value, child: child),
                  child: entry.$2,
                ),
          ],
          if (busy && rows.isNotEmpty) const BulkaLoading(),
          if (!busy && (more || failed))
            TextButton(
              onPressed: read,
              child: Text(
                failed
                    ? _st('Повторить', 'Қайталау')
                    : _st('Показать ещё', 'Тағы көрсету'),
              ),
            ),
        ],
      ),
    );
  }
}

class _OfficialSeal extends CustomPainter {
  const _OfficialSeal();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 32, size.height / 32);
    final seal = Path()..moveTo(16, 2);
    for (var i = 1; i < 20; i++) {
      final radius = i.isEven ? 14.0 : 12.0;
      final angle = i * pi / 10;
      seal.lineTo(16 + sin(angle) * radius, 16 - cos(angle) * radius);
    }
    seal.close();
    final paint = Paint()..color = const Color(0xffffc83e);
    canvas.drawPath(seal, paint);
    paint
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 2;
    canvas.drawPath(seal, paint);
    final tick = Path()
      ..moveTo(9.8, 16.2)
      ..lineTo(13.9, 20.3)
      ..lineTo(22.3, 11.7);
    canvas.drawPath(
      tick,
      paint
        ..color = const Color(0xff57280e)
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 3.1,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OfficialSeal oldDelegate) => false;
}

Widget _signedName(Map data, Widget label, {bool center = false}) =>
    data['official'] != true
    ? label
    : Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: center
            ? MainAxisAlignment.center
            : MainAxisAlignment.start,
        children: [
          Flexible(child: label),
          const SizedBox(width: 5),
          Semantics(
            label: _st('Официальный аккаунт Bulka', 'Bulka ресми парақшасы'),
            child: const CustomPaint(
              size: Size.square(21),
              painter: _OfficialSeal(),
            ),
          ),
        ],
      );
String _followTitle(Map u) => u['subscribed'] == true
    ? _st('Вы подписаны', 'Жазылдыңыз')
    : u['follows_me'] == true
    ? _st('Подписаться в ответ', 'Жауап ретінде жазылу')
    : _st('Подписаться', 'Жазылу');
bool _friends(Map u) => u['subscribed'] == true && u['follows_me'] == true;
Widget _profileActions(
  BuildContext context,
  BulkaApiClient api,
  Map u,
  VoidCallback? toggle,
  VoidCallback blocked, {
  String? caption,
  Color? buttonColor,
}) => BulkaActionMenu(
      buttonColor: buttonColor,
      caption: caption,
      enabled: toggle != null,
      actions: [
        if (u['subscribed'] == true) BulkaMenuAction(
          'unfollow',
          _st('Отписаться', 'Жазылымнан шығу'),
          Icons.person_rounded,
        ),
        BulkaMenuAction(
          'block',
          _st('Заблокировать', 'Бұғаттау'),
          Icons.close,
          destructive: true,
        ),
      ],
      onSelected: (action) async {
        if (action == 'unfollow') {
          if (u['subscribed'] == true) toggle?.call();
          return;
        }
        final nick = u['nick'];
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(
              _st(
                'Заблокировать @$nick?',
                '@$nick қолданушысын бұғаттау керек пе?',
              ),
            ),
            content: Text(
              _st(
                'Обе подписки будут отменены. Вы перестанете видеть профили и посты друг друга.',
                'Екі жазылым да тоқтатылады. Бір-біріңіздің профильдеріңіз бен жазбаларыңызды көрмейсіздер.',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(_st('Отмена', 'Бас тарту')),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(
                  _st('Заблокировать', 'Бұғаттау'),
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            ],
          ),
        );
        if (ok != true || !context.mounted) return;
        try {
          await api._post('/api/customer/lenta/block', {
            'nick': nick,
            'active': true,
          });
          _blockChanges.value++;
          if (context.mounted) blocked();
        } catch (_) {
          if (context.mounted)
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  _st('Не удалось заблокировать', 'Бұғаттау мүмкін болмады'),
                ),
              ),
            );
        }
      },
    );

class _LentaBlocked extends StatefulWidget {
  const _LentaBlocked(this.api);
  final BulkaApiClient api;
  @override
  State<_LentaBlocked> createState() => _LentaBlockedState();
}

class _LentaBlockedState extends State<_LentaBlocked> {
  late Future<Map> list = read();
  Future<Map> read() async =>
      await widget.api._get('/api/customer/lenta/blocked');
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(_st('Заблокированные', 'Бұғатталғандар'))),
    body: FutureBuilder<Map>(
      future: list,
      builder: (_, snapshot) {
        if (snapshot.hasError)
          return Center(
            child: TextButton(
              onPressed: () => setState(() => list = read()),
              child: Text(_st('Повторить', 'Қайталау')),
            ),
          );
        if (!snapshot.hasData)
          return const Center(child: BulkaLoading());
        final people = snapshot.data!['items'] as List;
        if (people.isEmpty)
          return Center(child: Text(_st('Список пуст', 'Тізім бос')));
        return ListView.builder(
          itemCount: people.length,
          itemBuilder: (_, i) => ListTile(
            title: Text('@${people[i]["nick"]}'),
            trailing: TextButton(
              onPressed: () async {
                try {
                  await widget.api._post('/api/customer/lenta/block', {
                    'nick': people[i]['nick'],
                    'active': false,
                  });
                  _blockChanges.value++;
                  if (mounted) setState(() => list = read());
                } catch (_) {
                  if (mounted)
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          _st('Попробуйте ещё раз', 'Қайталап көріңіз'),
                        ),
                      ),
                    );
                }
              },
              child: Text(_st('Разблокировать', 'Бұғаттан шығару')),
            ),
          ),
        );
      },
    ),
  );
}

final _blockChanges = ValueNotifier<int>(0);

class _IncomingCount extends StatefulWidget {
  const _IncomingCount({
    super.key,
    required this.count,
    required this.incoming,
  });
  final int count, incoming;
  @override
  State<_IncomingCount> createState() => _IncomingCountState();
}

class _IncomingCountState extends State<_IncomingCount>
    with SingleTickerProviderStateMixin {
  late final motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 400),
    value: 1,
  );
  int previous = 0;
  @override
  void didUpdateWidget(_IncomingCount old) {
    super.didUpdateWidget(old);
    if (old.count == widget.count) return;
    if (widget.incoming != old.incoming &&
        widget.count > old.count &&
        !BulkaMotion.reduced(context)) {
      previous = old.count;
      motion.forward(from: 0);
    } else {
      motion.value = 1;
    }
  }

  @override
  void dispose() {
    motion.dispose();
    super.dispose();
  }

  static const curve = Cubic(.2, .68, .3, 1);
  Widget number(int n) => Text(
    '$n',
    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
  );
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: motion,
    child: number(widget.count),
    builder: (_, current) {
      if (motion.isCompleted) return current!;
      final enter = curve.transform(motion.value);
      final exit = curve.transform(min(1.0, motion.value * 400 / 350));
      return Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Transform.translate(
            offset: Offset(0, 15 * (1 - enter)),
            child: Opacity(opacity: enter, child: current),
          ),
          if (exit < 1)
            Positioned(
              child: ExcludeSemantics(
                child: Transform.translate(
                  key: const ValueKey('incoming-old'),
                  offset: Offset(0, -18 * exit),
                  child: Opacity(opacity: 1 - exit, child: number(previous)),
                ),
              ),
            ),
        ],
      );
    },
  );
}
