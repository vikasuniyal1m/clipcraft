// Phone OTP screen — step 1: phone number, step 2: 6-digit code.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/api_result.dart';
import '../../../core/widgets/custom_app_bar.dart';
import '../../../core/widgets/custom_button.dart';
import '../../../core/widgets/custom_text_field.dart';
import '../providers/auth_provider.dart';

/// Phone number + OTP verification screen.
///
/// Flow: enter E.164 phone → send OTP → enter 6-digit code → verify.
/// On success, [authStateProvider] updates and the router redirects to `/home`.
class OtpScreen extends ConsumerStatefulWidget {
  /// Creates the OTP screen.
  const OtpScreen({super.key});

  @override
  ConsumerState<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends ConsumerState<OtpScreen> {
  final _phoneController = TextEditingController();
  final _codeController = TextEditingController();

  bool _codeSent = false;
  String? _phoneError;
  String? _codeError;

  @override
  void dispose() {
    _phoneController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  /// Sends an OTP to the entered phone number.
  Future<void> _sendCode() async {
    final phone = _phoneController.text.trim();
    setState(() {
      _phoneError = phone.isEmpty
          ? 'Phone number is required'
          : (!phone.startsWith('+')
              ? 'Include country code, e.g. +15555550123'
              : null);
    });
    if (_phoneError != null) return;

    final ok = await ref.read(authActionProvider.notifier).sendOtp(phone);
    if (ok && mounted) {
      setState(() => _codeSent = true);
    }
  }

  /// Verifies the 6-digit SMS code.
  Future<void> _verifyCode() async {
    final code = _codeController.text.trim();
    setState(() {
      _codeError = code.length != 6 ? 'Enter the 6-digit code' : null;
    });
    if (_codeError != null) return;

    await ref.read(authActionProvider.notifier).verifyOtp(code);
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
      appBar: const CustomAppBar(title: 'Phone sign in'),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _codeSent ? 'Enter verification code' : 'Enter phone number',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                _codeSent
                    ? 'We sent a 6-digit code to ${_phoneController.text.trim()}.'
                    : 'Use E.164 format including country code.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 24),
              if (!_codeSent) ...[
                CustomTextField(
                  label: 'Phone number',
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.done,
                  errorText: _phoneError,
                  enabled: !isLoading,
                  autofillHints: const [AutofillHints.telephoneNumber],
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
                  label: 'Send code',
                  isLoading: isLoading,
                  onPressed: _sendCode,
                ),
              ] else ...[
                CustomTextField(
                  label: '6-digit code',
                  controller: _codeController,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  errorText: _codeError,
                  enabled: !isLoading,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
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
                  label: 'Verify',
                  isLoading: isLoading,
                  onPressed: _verifyCode,
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: isLoading
                      ? null
                      : () {
                          ref.read(authActionProvider.notifier).reset();
                          setState(() {
                            _codeSent = false;
                            _codeController.clear();
                          });
                        },
                  child: const Text('Change phone number'),
                ),
              ],
              const SizedBox(height: 16),
              TextButton(
                onPressed: isLoading ? null : () => context.go('/login'),
                child: const Text('Use email instead'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
