import 'package:material_ui/material_ui.dart';

import '../api/api.dart';
import '../theme/theme.dart';
import '../theme/theme_mode.dart';
import '../widgets/brand.dart';

/// دخول وتسجيل حساب جديد في شاشة واحدة
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.api, required this.theme});
  final Api api;
  final ThemeController theme;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _signup = false;
  bool _terms = false;
  bool _busy = false;
  bool _showPassword = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (_signup && !_terms) {
      setState(() => _error = 'لازم توافق على شروط الاستخدام');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      _signup
          ? await widget.api.register(name: _name.text.trim(), email: _email.text.trim(), password: _password.text)
          : await widget.api.login(_email.text.trim(), _password.text);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      floatingActionButtonLocation: FloatingActionButtonLocation.startTop,
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(top: TagseedSpace.s2),
        child: ThemeToggle(controller: widget.theme, color: c.ink),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(TagseedSpace.s6),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Brand(size: 52, fontSize: TagseedSize.s2xl),
                    const SizedBox(height: TagseedSpace.s8),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('تسجيل الدخول')),
                        ButtonSegment(value: true, label: Text('إنشاء حساب')),
                      ],
                      selected: {_signup},
                      showSelectedIcon: false,
                      onSelectionChanged: (s) => setState(() {
                        _signup = s.first;
                        _error = null;
                      }),
                      style: SegmentedButton.styleFrom(
                        selectedBackgroundColor: c.primary,
                        selectedForegroundColor: c.onPrimary,
                        foregroundColor: c.inkMuted,
                        side: BorderSide(color: c.borderSoft),
                        minimumSize: const Size(0, TagseedControl.min),
                      ),
                    ),
                    const SizedBox(height: TagseedSpace.s6),
                    Text(_signup ? 'أهلًا بيك في Tagseed' : 'أهلًا بعودتك',
                        style: context.text.headlineSmall?.copyWith(fontWeight: TagseedFont.bold)),
                    const SizedBox(height: TagseedSpace.s1),
                    Text(_signup ? 'حساب مجاني، بحد يومي من الطلبات والصور.' : 'سجّل الدخول علشان تكمل محادثاتك.',
                        style: TextStyle(color: c.inkMuted)),
                    const SizedBox(height: TagseedSpace.s6),
                    if (_signup) ...[
                      _label('الاسم'),
                      TextFormField(
                        controller: _name,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.name],
                        validator: (v) => (v ?? '').trim().length < 2 ? 'اكتب اسمك (حرفين على الأقل)' : null,
                      ),
                      const SizedBox(height: TagseedSpace.s4),
                    ],
                    _label('البريد الإلكتروني'),
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      textDirection: TextDirection.ltr,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.email],
                      decoration: const InputDecoration(hintText: 'name@example.com', hintTextDirection: TextDirection.ltr),
                      validator: (v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch((v ?? '').trim())
                          ? null
                          : 'اكتب بريدًا إلكترونيًا صحيحًا',
                    ),
                    const SizedBox(height: TagseedSpace.s4),
                    _label('كلمة المرور'),
                    TextFormField(
                      controller: _password,
                      obscureText: !_showPassword,
                      textDirection: TextDirection.ltr,
                      autofillHints: [_signup ? AutofillHints.newPassword : AutofillHints.password],
                      onFieldSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        suffixIcon: TextButton(
                          onPressed: () => setState(() => _showPassword = !_showPassword),
                          child: Text(_showPassword ? 'إخفاء' : 'إظهار'),
                        ),
                      ),
                      validator: (v) => _signup && (v ?? '').length < 8
                          ? 'كلمة المرور لازم تكون 8 حروف على الأقل'
                          : (v ?? '').isEmpty
                              ? 'اكتب كلمة المرور'
                              : null,
                    ),
                    if (_signup) ...[
                      const SizedBox(height: TagseedSpace.s3),
                      CheckboxListTile(
                        value: _terms,
                        onChanged: (v) => setState(() => _terms = v ?? false),
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: const Text('موافق على شروط الاستخدام وسياسة الخصوصية'),
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: TagseedSpace.s3),
                      Text(_error!, style: TextStyle(color: c.danger, fontWeight: TagseedFont.semibold)),
                    ],
                    const SizedBox(height: TagseedSpace.s6),
                    FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: Text(_busy ? 'لحظة…' : _signup ? 'إنشاء الحساب' : 'دخول'),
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

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: TagseedSpace.s2),
        child: Text(text, style: const TextStyle(fontWeight: TagseedFont.semibold)),
      );
}
