part of '../main.dart';

class FamilyScreen extends StatefulWidget {
  const FamilyScreen({
    required this.api,
    required this.onRefreshProfile,
    this.invitationTarget,
    super.key,
  });
  final BulkaApiClient api;
  final NotificationTarget? invitationTarget;
  final Future<void> Function() onRefreshProfile;
  @override
  State<FamilyScreen> createState() => _FamilyScreenState();
}

class _FamilyScreenState extends State<FamilyScreen> {
  static const _overviewBackground = Color(0xFFFCF7ED);

  Map<String, dynamic>? _family;
  String? _error;
  bool _loading = true;
  bool _refreshing = false;
  bool _working = false;
  bool _letterHandled = false;
  bool _letterOpen = false;
  int _requestRevision = 0;
  String? _identity;
  bool get _owner => _family?['isOwner'] == true;
  bool get _canManage => _owner || _family?['groupId'] == null;
  List<Map<String, dynamic>> _items(String key) =>
      (_family?[key] is List ? _family![key] as List : const [])
          .map(_asMap)
          .toList();

  @override
  void initState() {
    super.initState();
    _identity = widget.api.sessionCacheScope;
    unawaited(_load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.invitationTarget != null) {
      unawaited(precacheImage(_envelopeImage, context));
    }
  }

  @override
  void didUpdateWidget(FamilyScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.api != widget.api ||
        _identity != widget.api.sessionCacheScope) {
      _identity = widget.api.sessionCacheScope;
      _family = null;
      _letterHandled = true;
      _error = null;
      _loading = true;
      _working = false;
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _requestRevision++;
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    final revision = ++_requestRevision;
    final api = widget.api;
    final identity = api.sessionCacheScope;
    bool current() =>
        mounted &&
        revision == _requestRevision &&
        api == widget.api &&
        identity == widget.api.sessionCacheScope;
    setState(() => _refreshing = true);
    try {
      final target = widget.invitationTarget;
      var id = target?.resourceId;
      final notice = target?.notificationId;
      // Earlier app notifications carried only the ID of the inbox entry.
      if (!_letterHandled && id == null && notice != null) {
        final items = await api.getNotifications();
        if (!current()) return;
        final entry = items
            .where(
              (item) => item.id == notice && item.type == 'family_invitation',
            )
            .firstOrNull;
        if (entry != null) id = resolveNotificationTarget(entry).resourceId;
      }
      final family = await api.getFamily();
      if (current()) {
        setState(() {
          _family = family;
          _error = null;
          _loading = false;
        });
        if (target != null && !_letterHandled) {
          _letterHandled = true;
          final item = _items('invitations')
              .where((e) => id != null && id.isNotEmpty && e['id'] == id)
              .firstOrNull;
          if (item == null) {
            setState(() => _error = _familyText('letterGone'));
          } else {
            if (notice != null &&
                RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(notice)) {
              unawaited(api.markNotificationRead(notice).catchError((_) {}));
            }
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (current()) unawaited(_showLetter(item));
            });
          }
        }
      }
    } catch (error) {
      if (current()) {
        setState(() {
          _error = _familyError(error);
          _loading = false;
        });
      }
    } finally {
      if (current()) setState(() => _refreshing = false);
    }
  }

  Future<bool> _confirm(String title, String message, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text('cancel_btn'.tr),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ==
      true;

  Future<void> _act(Future<Object?> Function() operation) async {
    if (_working) return;
    final api = widget.api;
    final identity = api.sessionCacheScope;
    bool current() =>
        mounted &&
        api == widget.api &&
        identity == widget.api.sessionCacheScope;
    _requestRevision++;
    setState(() {
      _working = true;
      _refreshing = false;
      _error = null;
    });
    try {
      await operation();
      if (!current()) return;
      await _load();
      if (!current()) return;
      await widget.onRefreshProfile();
    } catch (error) {
      if (current()) setState(() => _error = _familyError(error));
    } finally {
      if (current()) setState(() => _working = false);
    }
  }

  Future<void> _showLetter(Map<String, dynamic> invitation) async {
    if (_working || _letterOpen) return;
    final identity = _identity;
    _letterOpen = true;
    try {
      final answer = await _openFamilyLetter(context, invitation);
      if (answer == null ||
          !mounted ||
          identity != widget.api.sessionCacheScope) {
        return;
      }
      if (!answer &&
          !await _confirm(
            _familyText('declineTitle'),
            _familyText('declineBody'),
            _familyText('decline'),
          )) {
        return;
      }
      if (mounted && identity == widget.api.sessionCacheScope) {
        await _answer(invitation, answer);
      }
    } finally {
      _letterOpen = false;
    }
  }

  Future<void> _answer(Map<String, dynamic> invitation, bool accept) async {
    final identity = _identity;
    if (accept &&
        !await _confirm(
          _familyText('joinTitle'),
          _familyText('joinHelp'),
          _familyText('accept'),
        )) {
      return;
    }
    if (!mounted || identity != widget.api.sessionCacheScope) return;
    await _act(
      () => widget.api.answerFamilyInvitation(
        _asString(invitation['id']),
        accept: accept,
      ),
    );
  }

  Future<void> _form({bool child = false, Map<String, dynamic>? member}) async {
    _requestRevision++;
    _refreshing = false;
    final form = FamilyFormScreen(
      api: widget.api,
      child: child,
      member: member,
    );
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: BulkaMotion.sheetStyle(context),
      showDragHandle: false,
      barrierColor: const Color(0x6124140A),
      constraints: const BoxConstraints(maxWidth: 480),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      clipBehavior: Clip.antiAlias,
      backgroundColor: _overviewBackground,
      builder: (_) => form,
    );
    if (!mounted) return;
    await _load();
    if (changed == true && mounted) {
      await widget.onRefreshProfile();
    }
  }

  Future<void> _remove(String id, {bool leave = false}) async {
    final action = _familyText(leave ? 'leave' : 'remove');
    if (!await _confirm(
      action,
      _familyText(leave ? 'leaveHelp' : 'removeHelp'),
      action,
    )) {
      return;
    }
    await _act(() => widget.api.removeFamilyMember(id));
  }

  @override
  Widget build(BuildContext context) {
    final members = _items('members');
    final childLimitReached =
        members.where((m) => m['isChild'] == true).length >= 5;
    final mine = members
        .where((m) => m['id'] == _family?['memberId'])
        .firstOrNull;
    return Scaffold(
      backgroundColor: _overviewBackground,
      appBar: _familyBar(context,refresh:_working || _loading || _refreshing ? null : _load),
      body: SafeArea(
        child: _loading
            ? const Center(child: BulkaLoading())
            : BulkaRefresh(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 580),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_error != null) ...[
                              _InlineAlert(
                                message: _error!,
                                icon: Icons.info_outline,
                              ),
                              const SizedBox(height: 12),
                              if (_family == null)
                                TextButton(
                                  onPressed: _load,
                                  child: Text('retry_btn'.tr),
                                ),
                            ],
                            if (_working) const BulkaLoading.wide(),
                            if (_family != null) ...[
                              _FamilyOverviewBonus(
                                balance: _asDouble(_family!['sharedBalance']),
                                owner: _owner || _family!['groupId'] == null
                                    ? null
                                    : _asString(_family!['ownerName']),
                              ),
                              const SizedBox(height: 24),
                              if (_items('invitations').isNotEmpty) ...[
                                _heading(_familyText('invitations')),
                                for (final invitation in _items('invitations'))
                                  _invitationCard(invitation),
                              ],
                              if (_family!['groupId'] != null) ...[
                                _heading(
                                  _familyText('members'),
                                  count: members.length,
                                ),
                                if (members.isEmpty) Text(_familyText('empty')),
                                if (members.isNotEmpty) _memberRow(members),
                              ],
                              if (_canManage) ...[
                                const SizedBox(height: 4),
                                _addAction(child: false),
                                const SizedBox(height: 8),
                                if (childLimitReached)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    child: Text(
                                      _familyText('childLimit'),
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: context.bulkaColors.mutedText,
                                      ),
                                    ),
                                  )
                                else
                                  _addAction(child: true),
                              ],
                              if (!_owner &&
                                  mine != null &&
                                  mine['blocked'] != true &&
                                  _asDouble(mine['dailyLimit']) > 0) ...[
                                const SizedBox(height: 12),
                                FilledButton.icon(
                                  onPressed: _working
                                      ? null
                                      : () => _openPaymentQr(mine),
                                  icon: const Icon(Icons.qr_code_rounded),
                                  label: Text(_familyText('paymentQr')),
                                ),
                              ],
                              if (!_owner && _family!['memberId'] != null)
                                TextButton(
                                  onPressed: _working
                                      ? null
                                      : () => _remove(
                                          _asString(_family!['memberId']),
                                          leave: true,
                                        ),
                                  child: Text(
                                    _familyText('leave'),
                                    style: const TextStyle(color: _errorRed),
                                  ),
                                ),
                              if (_owner &&
                                  _items('sentInvitations').isNotEmpty) ...[
                                const SizedBox(height: 16),
                                _heading(_familyText('sent')),
                                for (final invitation in _items(
                                  'sentInvitations',
                                ))
                                  _sentCard(invitation),
                              ],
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

  Widget _addAction({required bool child}) => TextButton.icon(
    key: ValueKey(child ? 'family-add-child' : 'family-invite'),
    onPressed: _working ? null : () => _form(child: child),
    style: TextButton.styleFrom(
      alignment: Alignment.center,
      foregroundColor: const Color(0xFF582914),
      disabledBackgroundColor: context.bulkaColors.disabledSurface,
      backgroundColor: child ? _overviewBackground : const Color(0xFFFFB300),
      minimumSize: const Size(0, 46),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      side: child ? BorderSide(color: context.bulkaColors.cardBorder) : null,
    ),
    icon: Icon(
      child ? Icons.face_rounded : Icons.person_add_alt_1_rounded,
      size: 19,
    ),
    label: Text(_familyText(child ? 'addChild' : 'invite')),
  );

  Widget _memberRow(List<Map<String, dynamic>> members) {
    final behavior = ScrollConfiguration.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final minWidth = max(
              112.0,
              MediaQuery.textScalerOf(context).scale(100),
            );
            final width = max(minWidth, constraints.maxWidth / members.length);
            return ScrollConfiguration(
              behavior: behavior.copyWith(
                dragDevices: {
                  ...behavior.dragDevices,
                  ui.PointerDeviceKind.mouse,
                },
                scrollbars: false,
              ),
              child: Scrollbar(
                interactive: false,
                child: SingleChildScrollView(
                  key: const ValueKey('family-members-row'),
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final member in members)
                        SizedBox(
                          key: ValueKey(member['id']),
                          width: width,
                          child: _memberCard(member),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _memberCard(Map<String, dynamic> member) {
    final isBlocked = member['blocked'] == true;
    final dailyLimit = _asDouble(member['dailyLimit']);
    final name = _asString(member['name']);
    final isChild = member['isChild'] == true;
    final secondary = TextStyle(
      fontSize: 12,
      color: context.bulkaColors.mutedText,
    );
    return InkWell(
      onTap: _owner && !_working ? () => _form(member: member) : null,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: _FamilyPortrait(
                    name: name,
                    child: isChild,
                    avatarKey: _nullableString(member['avatarKey']),
                    avatarUrl: _nullableString(member['avatarUrl']),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: _headingFont,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  _familyRole(_asString(member['relation'])),
                  textAlign: TextAlign.center,
                  style: secondary,
                ),
                if (isBlocked) ...[
                  const SizedBox(height: 4),
                  Text(
                    _familyText('blocked'),
                    textAlign: TextAlign.center,
                    style: secondary.copyWith(color: _errorRed),
                  ),
                ],
                if (dailyLimit > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    '${formatMoney(dailyLimit)} ₸ / ${_familyText('perDay')}',
                    textAlign: TextAlign.center,
                    style: secondary.copyWith(fontSize: 11),
                  ),
                ],
              ],
            ),
          ),
          if (_owner)
            const PositionedDirectional(
              top: 8,
              end: 6,
              child: CircleAvatar(
                radius: 15,
                backgroundColor: _overviewBackground,
                child: Icon(
                  Icons.tune_rounded,
                  color: Color(0xFF70452D),
                  size: 17,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _invitationCard(Map<String, dynamic> invitation) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: _FamilyPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: _working ? null : () => _showLetter(invitation),
            child: Row(
              children: [
                _FamilyAvatar(name: _asString(invitation['ownerName'])),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _asString(invitation['ownerName']),
                        style: const TextStyle(
                          fontFamily: _headingFont,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _familyRole(_asString(invitation['relation'])),
                        style: TextStyle(
                          fontSize: 12,
                          color: context.bulkaColors.mutedText,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_asDouble(invitation['dailyLimit']) > 0) ...[
            const SizedBox(height: 12),
            Text(
              '${_familyText('dailyLimit')}: ${formatMoney(_asDouble(invitation['dailyLimit']))} ₸',
              style: const TextStyle(fontSize: 12),
            ),
          ],
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: _working ? null : () => _answer(invitation, true),
                child: Text(_familyText('accept'), softWrap: false),
              ),
              TextButton(
                onPressed: _working ? null : () => _answer(invitation, false),
                child: Text(_familyText('decline'), softWrap: false),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _sentCard(Map<String, dynamic> invitation) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: _FamilyPanel(
      padding: 14,
      child: Row(
        children: [
          Icon(
            Icons.mail_outline_rounded,
            color: context.bulkaColors.mutedText,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _asString(invitation['name']),
                  style: const TextStyle(
                    fontFamily: _headingFont,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${_familyRole(_asString(invitation['relation']))} · ${_familyText(_asString(invitation['status']))}',
                  style: TextStyle(
                    fontSize: 11,
                    color: context.bulkaColors.mutedText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  void _openPaymentQr(Map<String, dynamic> mine) => Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => Scaffold(
        backgroundColor: _familyCanvas(context),
        appBar: AppBar(
          title: _BulkaPageTitle(_familyText('payment')),
          backgroundColor: _familyCanvas(context),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _FamilyPanel(
                      child: FamilyQrWidget(api: widget.api, payment: true),
                    ),
                    const SizedBox(height: 16),
                    _FamilyPanel(
                      child: Text(
                        '${_familyText('dailyLimit')}: ${formatMoney(_asDouble(mine['dailyLimit']))} ₸',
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

  Widget _heading(String text, {int? count}) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontFamily: _headingFont, fontSize: 16),
          ),
        ),
        if (count != null) _FamilyRoleChip('$count'),
      ],
    ),
  );
}

class _FamilyPortrait extends StatelessWidget {
  const _FamilyPortrait({
    required this.name,
    required this.child,
    this.avatarKey,
    this.avatarUrl,
    this.size = 76,
  });
  final String name;
  final bool child;
  final double size;
  final String? avatarKey;
  final String? avatarUrl;

  bool get hasAvatar =>
      _customerAvatarByKey(avatarKey) != null ||
      (avatarKey == 'custom' && (avatarUrl?.trim().isNotEmpty ?? false));
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: const Color(0xFFFFB300), width: 2),
    ),
    child: CircleAvatar(
      backgroundColor: const Color(0xFFFFEDBF),
      child: child
          ? ClipOval(
              child: SizedBox.square(
                dimension: size - 10,
                child: OverflowBox(
                  alignment: const Alignment(0, -0.1),
                  minWidth: (size - 10) * 3.75,
                  maxWidth: (size - 10) * 3.75,
                  minHeight: 0,
                  maxHeight: double.infinity,
                  child: Image.asset(
                    'assets/brand/family_overview.webp',
                    excludeFromSemantics: true,
                  ),
                ),
              ),
            )
          : hasAvatar
          ? CustomerAvatar(
              avatarKey: avatarKey,
              avatarUrl: avatarUrl,
              size: size - 10,
            )
          : Text(
              name.trim().isEmpty
                  ? 'B'
                  : name.trim().characters.first.toUpperCase(),
              style: const TextStyle(
                fontFamily: _headingFont,
                fontSize: 24,
                color: Color(0xFF582914),
              ),
            ),
    ),
  );
}

AppBar _familyBar(BuildContext context,{VoidCallback? back,VoidCallback? refresh}){ return AppBar(leading: back == null ? null : BackButton(onPressed:back),
        backgroundColor: _FamilyScreenState._overviewBackground,
        centerTitle: true,
        scrolledUnderElevation: 0,
        title: _BulkaPageTitle(_familyText('title')),
        actions: [
          IconButton(
            onPressed: refresh,
            tooltip: 'retry_btn'.tr,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
       );
}
