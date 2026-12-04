import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/config/env_config.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glass_card.dart';
import '../providers/auth_notifier.dart';
import '../widgets/animated_brand_header.dart';

/// Glassmorphic Email/Password & Google OAuth login screen.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _showResendConfirmation = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? AppColors.rose : null,
        ),
      );
  }

  Future<void> _submitLogin() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    try {
      await ref.read(authNotifierProvider.notifier).signInWithEmail(
            email: _emailController.text,
            password: _passwordController.text,
          );
    } catch (error) {
      final msg = error.toString();
      if (msg.toLowerCase().contains('confirm')) {
        setState(() => _showResendConfirmation = true);
      }
      _showSnackBar(msg, isError: true);
    }
  }

  Future<void> _signInWithGoogle() async {
    try {
      await ref.read(authNotifierProvider.notifier).signInWithGoogle();
    } catch (error) {
      _showSnackBar(error.toString(), isError: true);
    }
  }

  Future<void> _resendConfirmation() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      _showSnackBar('Enter a valid email address first.', isError: true);
      return;
    }
    try {
      await ref
          .read(authNotifierProvider.notifier)
          .resendConfirmationEmail(email);
      _showSnackBar('Confirmation email sent to $email');
    } catch (error) {
      _showSnackBar(error.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isBusy = ref.watch(authNotifierProvider.select((s) => s.isBusy));
    final isConfigured = EnvConfig.isSupabaseConfigured;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const AnimatedBrandHeader(
                    title: 'EC Communication V2',
                    subtitle: 'Sign in to continue across languages',
                  ),
                  const SizedBox(height: 24),
                  GlassCard(
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextFormField(
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.email],
                            decoration: const InputDecoration(
                              labelText: 'Email',
                              hintText: 'you@example.com',
                              prefixIcon: Icon(Icons.email_outlined),
                            ),
                            validator: (value) {
                              final v = value?.trim() ?? '';
                              if (v.isEmpty) return 'Email is required';
                              if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                  .hasMatch(v)) {
                                return 'Enter a valid email address';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            autofillHints: const [AutofillHints.password],
                            decoration: InputDecoration(
                              labelText: 'Password',
                              prefixIcon: const Icon(Icons.lock_outline_rounded),
                              suffixIcon: IconButton(
                                tooltip: _obscurePassword
                                    ? 'Show password'
                                    : 'Hide password',
                                onPressed: () => setState(
                                  () => _obscurePassword = !_obscurePassword,
                                ),
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                            validator: (value) {
                              if ((value ?? '').length < 6) {
                                return 'Password must be at least 6 characters';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 8),
                          if (_showResendConfirmation)
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: isBusy ? null : _resendConfirmation,
                                child: const Text('Resend confirmation email'),
                              ),
                            ),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: isBusy ? null : _submitLogin,
                            child: isBusy
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text('Sign In'),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: isBusy ? null : _signInWithGoogle,
                            icon: const Icon(Icons.g_mobiledata_rounded, size: 26),
                            label: const Text('Continue with Google'),
                          ),
                          if (!isConfigured) ...[
                            const SizedBox(height: 12),
                            TextButton.icon(
                              onPressed: isBusy
                                  ? null
                                  : () => ref
                                      .read(authNotifierProvider.notifier)
                                      .signInPreview(),
                              icon: const Icon(Icons.arrow_forward_rounded),
                              label: const Text('Continue to Home (Preview)'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text('New to EC Communication?'),
                      TextButton(
                        onPressed: isBusy
                            ? null
                            : () => context.push(AppRoutes.register),
                        child: const Text('Create account'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
