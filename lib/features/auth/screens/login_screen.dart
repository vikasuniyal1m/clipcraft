// Email/password login screen — uses core form widgets + authActionProvider.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/api_result.dart';
import '../../../core/widgets/custom_app_bar.dart';
import '../../../core/widgets/custom_button.dart';
import '../../../core/widgets/custom_text_field.dart';
import '../providers/auth_provider.dart';

/// Email + password sign-in screen.
///
/// On success, [authStateProvider] updates and the router redirects to `/home`.
class LoginScreen extends ConsumerStatefulWidget {
  /// Creates the login screen.
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  String? _emailError;
  String? _passwordError;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// Validates fields and submits credentials via [authActionProvider].
  Future<void> _submit() async {
    setState(() {
      _emailError = _emailController.text.trim().isEmpty
          ? 'Email is required'
          : null;
      _passwordError =
          _passwordController.text.isEmpty ? 'Password is required' : null;
    });
    if (_emailError != null || _passwordError != null) return;

    await ref.read(authActionProvider.notifier).signInWithEmail(
          email: _emailController.text,
          password: _passwordController.text,
        );
  }

  @override
  Widget build(BuildContext context) {
    final action = ref.watch(authActionProvider);
    final isLoading = action.isLoading;
    final errorMessage = action.hasError
        ? (action.error is FailureException
            ? (action.error! as FailureException).message
            : action.error.toString())
        : null;

    return Scaffold(
      appBar: const CustomAppBar(
        title: 'Sign in',
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Welcome back',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(
                  'Sign in with your email and password.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 24),
                CustomTextField(
                  label: 'Email',
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  errorText: _emailError,
                  enabled: !isLoading,
                  autofillHints: const [AutofillHints.email],
                ),
                const SizedBox(height: 16),
                CustomTextField(
                  label: 'Password',
                  controller: _passwordController,
                  obscureText: true,
                  textInputAction: TextInputAction.done,
                  errorText: _passwordError,
                  enabled: !isLoading,
                  autofillHints: const [AutofillHints.password],
                  onChanged: (_) {},
                ),
                if (errorMessage != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    errorMessage,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.error,
                        ),
                  ),
                ],
                const SizedBox(height: 24),
                CustomButton(
                  label: 'Sign in',
                  isLoading: isLoading,
                  onPressed: _submit,
                ),
                const SizedBox(height: 16),
                TextButton(
                  onPressed: isLoading ? null : () => context.go('/signup'),
                  child: const Text('Create an account'),
                ),
                TextButton(
                  onPressed: isLoading ? null : () => context.go('/otp'),
                  child: const Text('Sign in with phone'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
