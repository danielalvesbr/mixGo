import 'package:flutter/material.dart';

import '../theme/mixgo_theme.dart';
import 'controller_beta_screen.dart';
import 'controller_full_screen.dart';
import 'signup_screen.dart';
import '../services/auth_service.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  static const routeName = '/login';

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _authService = AuthService.shared;

  //Variável que controla se o botão foi apertado e está processando algo
  bool _carregando = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  //Função para fazer o login
  Future<void> _fazerLogin() async {
    //Valida campos vazios
    if (_emailController.text.trim().isEmpty ||
        _passwordController.text.trim().isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Preencha e-mail e senha.')));
      return;
    }

    setState(() => _carregando = true);
    try {
      final user = await _authService.login(
        email: _emailController.text,
        password: _passwordController.text,
      );
      if (!mounted) return;
      setState(() => _carregando = false);

      if (user == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Email ou senha inválidos.'),
            backgroundColor: Colors.redAccent,
          ),
        );
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Login realizado com sucesso!'),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.pushNamedAndRemoveUntil(
        context,
        ControllerFullScreen.routeName,
        (route) => false,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _carregando = false);
      debugPrint('Login failed (${error.runtimeType}).');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Não foi possível realizar o login '
            '(erro ${error.runtimeType}). Tente novamente.',
          ),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 62, 18, 28),
          child: Column(
            children: [
              const _LoginLock(),
              const SizedBox(height: 18),
              Text(
                'Desbloqueie todo o potencial',
                style: TextStyle(
                  color: palette.text,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 7),
              Text(
                'Faça login para aproveitar suas transições personalizadas.',
                textAlign: TextAlign.center,
                style: TextStyle(color: palette.secondaryText, fontSize: 7),
              ),
              const SizedBox(height: 22),
              _LoginField(
                label: 'E-mail',
                hint: 'seu-email@gmail.com',
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 12),
              _LoginField(
                label: 'Senha',
                hint: '••••••••',
                controller: _passwordController,
                obscureText: true,
              ),
              const SizedBox(height: 15),
              SizedBox(
                width: double.infinity,
                height: 34,
                child: ElevatedButton(
                  onPressed: _carregando ? null : _fazerLogin,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: palette.green,
                    foregroundColor: palette.accentForeground,
                    elevation: 8,
                    shadowColor: palette.green.withValues(alpha: 0.55),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(7),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 8,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  child: _carregando
                      ? const SizedBox(
                          height: 15,
                          width: 15,
                          child: CircularProgressIndicator(
                            color: Colors.black,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text('ENTRAR'),
                ),
              ),
              const SizedBox(height: 7),
              SizedBox(
                width: double.infinity,
                height: 34,
                child: OutlinedButton(
                  onPressed: () => Navigator.pushReplacementNamed(
                    context,
                    ControllerBetaScreen.routeName,
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: palette.text,
                    backgroundColor: palette.surface,
                    side: BorderSide(color: palette.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(7),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 7,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: const Text('Continuar no Modo Demo'),
                ),
              ),
              const SizedBox(height: 55),
              Text(
                'Não tem uma conta?',
                style: TextStyle(color: palette.mutedText, fontSize: 7),
              ),
              TextButton(
                onPressed: () =>
                    Navigator.pushNamed(context, SignupScreen.routeName),
                style: TextButton.styleFrom(
                  foregroundColor: palette.green,
                  textStyle: const TextStyle(
                    fontSize: 7,
                    fontWeight: FontWeight.w800,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                ),
                child: const Text('CRIAR CONTA GRÁTIS'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoginLock extends StatelessWidget {
  const _LoginLock();

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return Container(
      width: 42,
      height: 42,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: palette.surfaceAlt,
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFC323FF).withValues(alpha: 0.3),
            blurRadius: 12,
          ),
        ],
      ),
      child: Icon(Icons.lock_outline_rounded, color: palette.purple, size: 22),
    );
  }
}

class _LoginField extends StatelessWidget {
  const _LoginField({
    required this.label,
    required this.hint,
    required this.controller,
    this.obscureText = false,
    this.keyboardType,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final bool obscureText;
  final TextInputType? keyboardType;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(color: palette.secondaryText, fontSize: 7),
        ),
        const SizedBox(height: 5),
        SizedBox(
          height: 34,
          child: TextField(
            controller: controller,
            obscureText: obscureText,
            keyboardType: keyboardType,
            style: TextStyle(color: palette.text, fontSize: 8),
            cursorColor: palette.green,
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(color: palette.faintText, fontSize: 8),
              filled: true,
              fillColor: palette.surface,
              contentPadding: const EdgeInsets.symmetric(horizontal: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(7),
                borderSide: BorderSide(color: palette.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(7),
                borderSide: BorderSide(color: palette.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(7),
                borderSide: BorderSide(color: palette.green),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
