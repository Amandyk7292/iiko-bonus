part of '../main.dart';

class FamilyChildLoginScreen extends StatefulWidget {
  const FamilyChildLoginScreen({
    required this.onLogin,
    required this.onBack,
    this.onClose,
    this.onInlineLoading,
    super.key,
  });
  final Future<String?> Function(String login, String password) onLogin;
  final VoidCallback onBack;
  final VoidCallback? onClose;
  final ValueChanged<bool>? onInlineLoading;
  @override
  State<FamilyChildLoginScreen> createState() => _FamilyChildLoginScreenState();
}

class _FamilyChildLoginScreenState extends State<FamilyChildLoginScreen> {
  final _login = TextEditingController();
  final _password = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _visible = false;
  bool _loading = false;
  String? _error;

  Future<void> _submit() async {
    if (_loading || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    widget.onInlineLoading?.call(true);
    try {
      final error = await widget.onLogin(_login.text.trim(), _password.text);
      if (mounted) setState(() => _error = error);
    } catch (error) {
      if (mounted) setState(() => _error = _familyError(error));
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        widget.onInlineLoading?.call(false);
      }
    }
  }

  @override
  void dispose() {
    _login.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    final inline = widget.onInlineLoading != null;
    final decoration = inline ? _webCredentialDecoration : _authInputDecoration;
    final fields = AutofillGroup(
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!inline) ...[
              Center(
                child: CircleAvatar(
                  backgroundColor: _authControlBackground,
                  foregroundColor: colors.brandBrown,
                  child: const Icon(Icons.person_outline_rounded, size: 20),
                ),
              ),
              const SizedBox(height: 24),
            ],
            if (inline) _webFieldLabel('login_child_name'.tr),
            TextFormField(
              controller: _login,
              decoration: decoration(
                context: context,
                label: inline ? 'login_child_name'.tr : _familyText('login'),
                icon: Icons.person_outline_rounded,
              ),
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username],
              validator: (value) => value == null || value.trim().length < 3
                  ? _familyText('required')
                  : null,
            ),
            const SizedBox(height: 10),
            if (inline) _webFieldLabel(_familyText('password')),
            TextFormField(
              controller: _password,
              obscureText: !_visible,
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: const [AutofillHints.password],
              onFieldSubmitted: (_) => _submit(),
              decoration:
                  decoration(
                    context: context,
                    label: _familyText('password'),
                    icon: Icons.lock_outline_rounded,
                  ).copyWith(
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _visible = !_visible),
                      tooltip:
                          (_visible
                                  ? 'auth_hide_password'
                                  : 'auth_show_password')
                              .tr,
                      icon: Icon(
                        _visible ? Icons.visibility_off : Icons.visibility,
                      ),
                    ),
                  ),
              validator: (value) =>
                  value?.isNotEmpty != true ? _familyText('required') : null,
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: _LoginAlert(message: _error!, icon: Icons.info_rounded),
              ),
            SizedBox(height: inline ? 18 : 24),
            _AuthSubmitButton(
              prominent: inline,
              patterned: inline,
              text: 'auth_login_button'.tr,
              loading: _loading,
              onPressed: _loading ? null : _submit,
            ),
          ],
        ),
      ),
    );
    if (inline) return fields;
    return Scaffold(
      backgroundColor: _storefrontBackground,
      appBar: AppBar(
        backgroundColor: _storefrontBackground,
        foregroundColor: colors.brandBrown,
        leading: IconButton(
          onPressed: _loading ? null : widget.onBack,
          tooltip: 'back_tooltip'.tr,
          icon: const Icon(Icons.arrow_back),
        ),
        title: _BulkaPageTitle(_familyText('childLogin')),
        actions: [
          if (widget.onClose != null)
            IconButton(
              onPressed: widget.onClose,
              tooltip: 'close_tooltip'.tr,
              icon: const Icon(Icons.close),
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Padding(padding: const EdgeInsets.all(12), child: fields),
            ),
          ),
        ),
      ),
    );
  }
}
