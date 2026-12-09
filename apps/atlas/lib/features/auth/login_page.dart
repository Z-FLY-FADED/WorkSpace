import 'package:flutter/material.dart';
import '../../core/theme/atlas_theme.dart';
import '../../shared/error_message.dart';
import '../../shared/widgets/atlas_widgets.dart';
import 'auth_service.dart';
import '../updates/update_page.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.auth});
  final AuthService auth;
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _form = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  bool _registering = false;
  String? _error;
  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_registering) {
        await widget.auth.register(_username.text, _password.text);
      } else {
        await widget.auth.login(_username.text, _password.text);
      }
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(-.8, -.6),
          radius: 1.25,
          colors: [AtlasColors.accentSoft, AtlasColors.background],
        ),
      ),
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 920;
            return SingleChildScrollView(
              padding: EdgeInsets.all(wide ? 48 : 20),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - (wide ? 96 : 40)).clamp(
                    0,
                    double.infinity,
                  ),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1120),
                    child: wide
                        ? Row(
                            children: [
                              const Expanded(child: _WelcomeStory()),
                              const SizedBox(width: 32),
                              SizedBox(width: 424, child: _formCard(context)),
                            ],
                          )
                        : ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 440),
                            child: Column(
                              children: [
                                const Padding(
                                  padding: EdgeInsets.only(top: 12, bottom: 30),
                                  child: AtlasBrand(),
                                ),
                                _formCard(context),
                              ],
                            ),
                          ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );

  Widget _formCard(BuildContext context) => AtlasEntrance(
    child: Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: EdgeInsets.all(
          MediaQuery.sizeOf(context).width < 500 ? 24 : 32,
        ),
        child: AutofillGroup(
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    _registering ? '创建账号' : '登录工作台',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _registering ? '设置用户名和密码。' : '使用你的 WorkSpace 账号继续。',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 28),
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  style: SegmentedButton.styleFrom(
                    minimumSize: const Size(0, 46),
                  ),
                  segments: const [
                    ButtonSegment(value: false, label: Text('登录')),
                    ButtonSegment(value: true, label: Text('注册')),
                  ],
                  selected: {_registering},
                  onSelectionChanged: _busy
                      ? null
                      : (selection) => setState(() {
                          _registering = selection.first;
                          _error = null;
                        }),
                ),
                const SizedBox(height: 26),
                TextFormField(
                  controller: _username,
                  enabled: !_busy,
                  autofillHints: const [AutofillHints.username],
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: '用户名',
                    hintText: '中文、字母、数字或下划线',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  validator: (v) => !_registering && (v ?? '').contains('@')
                      ? null
                      : AuthService.usernameError(v ?? ''),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _password,
                  enabled: !_busy,
                  autofillHints: [
                    _registering
                        ? AutofillHints.newPassword
                        : AutofillHints.password,
                  ],
                  obscureText: _obscure,
                  onFieldSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    labelText: '密码',
                    hintText: _registering ? '至少8个字符' : null,
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      tooltip: _obscure ? '显示密码' : '隐藏密码',
                      onPressed: () => setState(() => _obscure = !_obscure),
                      icon: Icon(
                        _obscure
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                  validator: (v) => _registering
                      ? AuthService.passwordError(v ?? '')
                      : (v ?? '').isEmpty
                      ? '请输入密码'
                      : null,
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Theme.of(
                          context,
                        ).colorScheme.error.withValues(alpha: .08),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (_busy) ...[
                        const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 9),
                      ],
                      Flexible(
                        child: Text(
                          _busy
                              ? (_registering ? '正在创建账号…' : '登录中…')
                              : (_registering ? '注册并进入工作台' : '登录'),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      if (!_busy) ...[
                        const SizedBox(width: 9),
                        const Icon(Icons.arrow_forward_rounded, size: 18),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  _registering
                      ? '只需用户名和密码。请记住这两个信息。'
                      : '同一用户名可在电脑和手机登录，数据按账号隔离。',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => Scaffold(
                              appBar: AppBar(title: const Text('WorkSpace')),
                              body: const AppUpdatePage(),
                            ),
                          ),
                        ),
                  child: const Text('关于与更新'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _WelcomeStory extends StatelessWidget {
  const _WelcomeStory();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AtlasColors.surface, Color(0xFFE4EEFD)],
        ),
        border: Border.all(color: AtlasColors.border),
        borderRadius: BorderRadius.circular(AtlasStyle.dialogRadius),
        boxShadow: AtlasStyle.chromeShadow,
      ),
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AtlasBrand(),
            const SizedBox(height: 36),
            Text('安排工作与学习', style: text.headlineLarge),
            const SizedBox(height: 8),
            Text(
              '在 Windows 和 Android 上接续同一份进度。',
              style: text.bodyMedium?.copyWith(color: AtlasColors.muted),
            ),
            const SizedBox(height: 26),
            for (final (icon, title, subtitle, color) in [
              (
                Icons.check_circle_outline,
                '个人任务',
                '安排日程，记录专注时间',
                AtlasColors.accent,
              ),
              (
                Icons.auto_stories_outlined,
                '知识库',
                '整理笔记和参考资料',
                AtlasColors.blue,
              ),
              (Icons.translate_rounded, '语言学习', '练习表达与词汇复习', AtlasColors.teal),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AtlasColors.surface.withValues(alpha: .78),
                    borderRadius: BorderRadius.circular(
                      AtlasStyle.controlRadius,
                    ),
                    border: Border.all(color: AtlasColors.border),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Row(
                      children: [
                        AtlasIconTile(icon, color: color, size: 38),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title, style: text.titleMedium),
                              Text(subtitle, style: text.bodySmall),
                            ],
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
    );
  }
}
