import 'package:flutter/material.dart';

import '../theme/mixgo_theme.dart';
import '../repositories/user_repository.dart';
import '../services/auth_service.dart';
import 'controller_beta_screen.dart';
import 'controller_full_screen.dart';
import 'login_screen.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  static const routeName = '/signup';

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _authService = AuthService.shared;
  bool _acceptedTerms = false;

  //Variável que controla se o botão foi apertado e está processando algo
  bool _carregando = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  //Realiza o cadastro no banco
  Future<void> _cadastrarUsuario() async {
    //Valida se os campos estão vazios
    if (_nameController.text.trim().isEmpty ||
        _emailController.text.trim().isEmpty ||
        _passwordController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Por favor, preencha todos os campos.')),
      );
      return;
    }
    //Valida se aceitou os termos
    if (!_acceptedTerms) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Você precisa aceitar os termos de uso.')),
      );
      return;
    }
    setState(() => _carregando = true);
    try {
      await _authService.register(
        name: _nameController.text,
        email: _emailController.text,
        password: _passwordController.text,
      );
      if (!mounted) return;
      setState(() => _carregando = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Conta criada com sucesso!'),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.pushNamedAndRemoveUntil(
        context,
        ControllerFullScreen.routeName,
        (route) => false,
      );
    } on DuplicateUserEmailException {
      if (!mounted) return;
      setState(() => _carregando = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Este e-mail já está cadastrado. Faça login.'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } on UserValidationException catch (error) {
      if (!mounted) return;
      setState(() => _carregando = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    } catch (error) {
      if (!mounted) return;
      setState(() => _carregando = false);
      debugPrint('Signup failed (${error.runtimeType}).');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Não foi possível criar a conta '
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
          padding: const EdgeInsets.fromLTRB(18, 57, 18, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Crie seu Deck Virtual',
                style: TextStyle(
                  color: palette.text,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Center(
                child: Text(
                  'Seja bem-vindo ao futuro do DJing\nintegrado com Inteligência Artificial.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: palette.secondaryText,
                    fontSize: 7,
                    height: 1.35,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              _SignupField(
                label: 'Nome artístico / DJ Name',
                hint: 'DJ Remix Master',
                controller: _nameController,
              ),
              const SizedBox(height: 12),
              _SignupField(
                label: 'E-mail',
                hint: 'dj@mixgo.com',
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 12),
              _SignupField(
                label: 'Senha',
                hint: '••••••••',
                controller: _passwordController,
                obscureText: true,
              ),
              const SizedBox(height: 11),
              InkWell(
                onTap: () => setState(() => _acceptedTerms = !_acceptedTerms),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 15,
                      height: 15,
                      child: Checkbox(
                        value: _acceptedTerms,
                        onChanged: (value) =>
                            setState(() => _acceptedTerms = value ?? false),
                        activeColor: palette.green,
                        checkColor: palette.accentForeground,
                        side: BorderSide(color: palette.green),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        'Aceito os Termos de Uso e Política de Privacidade do MixGo.',
                        style: TextStyle(
                          color: palette.secondaryText,
                          fontSize: 6,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 34,
                child: ElevatedButton(
                  onPressed: _carregando ? null : _cadastrarUsuario,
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
                          //Processo de carregamento
                          height: 15,
                          width: 15,
                          child: CircularProgressIndicator(
                            color: Colors.black,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text('CRIAR CONTA E TOCAR'),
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
              const SizedBox(height: 54),
              Center(
                child: Text(
                  'Já possui conta?',
                  style: TextStyle(color: palette.mutedText, fontSize: 7),
                ),
              ),
              Center(
                child: TextButton(
                  onPressed: () => Navigator.pushReplacementNamed(
                    context,
                    LoginScreen.routeName,
                  ),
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
                  child: const Text('FAZER LOGIN'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SignupField extends StatelessWidget {
  const _SignupField({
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
