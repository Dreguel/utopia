import 'package:flutter/material.dart';

import '../core/secrets.dart';
import '../core/app_state.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/tv_text_field.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _name = TextEditingController();
  final _server = TextEditingController();
  final _user = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false;
  bool _showForm = false;
  bool _hidePass = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _showForm = AppState.I.accounts.isEmpty;
  }

  @override
  void dispose() {
    _name.dispose();
    _server.dispose();
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _login(Account a) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AppState.I.login(a);
    } catch (e) {
      if (mounted) setState(() => _error = sansSecrets(e.toString()));
    }
    if (mounted) setState(() => _busy = false);
  }

  void _submit() {
    final server = Account.normalizeServer(_server.text);
    if (server.isEmpty || _user.text.trim().isEmpty || _pass.text.isEmpty) {
      setState(() => _error = "Remplis l'URL du serveur, l'identifiant et le mot de passe.");
      return;
    }
    final host = Uri.tryParse(server)?.host ?? '';
    if (host.isEmpty) {
      setState(() => _error = "Cette adresse de serveur n'est pas valide. Exemple : http://exemple.com:8080");
      return;
    }
    final name = _name.text.trim().isEmpty ? host : _name.text.trim();
    _login(Account(name: name, server: server, username: _user.text.trim(), password: _pass.text));
  }

  Future<bool> _confirmDelete(Account a) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('Supprimer « ${a.name} » ?'),
          content: const Text('Il faudra retaper le serveur, l\'identifiant et le mot de passe pour le remettre.'),
          actions: [
            TextButton(autofocus: true, onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: Text('Supprimer', style: TextStyle(color: C.danger))),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
    final accounts = AppState.I.accounts;
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(-0.6, -0.8),
            radius: 1.4,
            colors: [Color(0xFF14213D), C.bg],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(child: BrandLogo(size: 84, withText: false)),
                    const SizedBox(height: 14),
                    const _Logo(),
                    const SizedBox(height: 8),
                    Text('Ta TV, tes films, tes séries.',
                        textAlign: TextAlign.center, style: TextStyle(color: C.muted)),
                    const SizedBox(height: 32),
                    if (!_showForm) ...[
                      const Text('Choisis un compte', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                      const SizedBox(height: 12),
                      for (var i = 0; i < accounts.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Focusable(
                            autofocus: i == 0,
                            focusScale: 1.03,
                            onTap: _busy ? null : () => _login(accounts[i]),
                            child: Container(
                              color: C.surface2,
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    backgroundColor: C.accent,
                                    child: Icon(Icons.live_tv_rounded, color: Colors.white),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(accounts[i].name, style: const TextStyle(fontWeight: FontWeight.w700)),
                                        Text(accounts[i].username, style: TextStyle(color: C.muted, fontSize: 13)),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Supprimer',
                                    icon: Icon(Icons.delete_outline, color: C.muted),
                                    onPressed: () async {
                                      if (!await _confirmDelete(accounts[i])) return;
                                      await AppState.I.removeAccount(accounts[i]);
                                      if (!mounted) return;
                                      setState(() => _showForm = AppState.I.accounts.isEmpty);
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 6),
                      PillButton(
                        label: 'Ajouter un compte',
                        icon: Icons.add_rounded,
                        onTap: () => setState(() => _showForm = true),
                      ),
                    ] else ...[
                      TvTextField(
                        child: TextField(
                        controller: _server,
                        autofocus: true,
                        keyboardType: tvKeyboardType(TextInputType.url),
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'URL du serveur',
                          hintText: 'http://exemple.com:8080',
                          prefixIcon: Icon(Icons.dns_outlined),
                        ),
                      )),
                      const SizedBox(height: 12),
                      TvTextField(
                        child: TextField(
                        keyboardType: tvKeyboardType(),
                        controller: _user,
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        decoration: const InputDecoration(labelText: 'Identifiant', prefixIcon: Icon(Icons.person_outline)),
                      )),
                      const SizedBox(height: 12),
                      TvTextField(
                        child: TextField(
                        keyboardType: tvKeyboardType(),
                        controller: _pass,
                        obscureText: _hidePass,
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        decoration: InputDecoration(
                          labelText: 'Mot de passe',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            icon: Icon(_hidePass ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                            onPressed: () => setState(() => _hidePass = !_hidePass),
                          ),
                        ),
                      )),
                      const SizedBox(height: 12),
                      TvTextField(
                        child: TextField(
                        keyboardType: tvKeyboardType(),
                        controller: _name,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _submit(),
                        decoration: const InputDecoration(
                          labelText: 'Nom du compte (facultatif)',
                          prefixIcon: Icon(Icons.label_outline),
                        ),
                      )),
                      const SizedBox(height: 20),
                      _busy
                          ? const Center(child: CircularProgressIndicator())
                          : PillButton(label: 'Se connecter', primary: true, onTap: _submit),
                      if (accounts.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        PillButton(label: 'Mes comptes', onTap: () => setState(() => _showForm = false)),
                      ],
                    ],
                    if (_busy && !_showForm) const Padding(
                      padding: EdgeInsets.only(top: 16),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: C.danger)),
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
}

class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      shaderCallback: (r) => LinearGradient(colors: [C.accent2, C.accent, C.pink]).createShader(r),
      child: const Text(
        'UTOPIA',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 56, fontWeight: FontWeight.w900, letterSpacing: 6, color: Colors.white),
      ),
    );
  }
}
