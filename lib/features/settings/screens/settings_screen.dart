// Settings screen — theme, notifications preference, sign-out, app version.
//
// Route: /settings (protected). Uses CustomButton + CustomDialog for sign-out.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../core/providers/fcm_providers.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/custom_app_bar.dart';
import '../../../core/widgets/custom_button.dart';
import '../../../core/widgets/custom_dialog.dart';
import '../../auth/providers/auth_provider.dart';
import '../providers/settings_provider.dart';

/// App settings: appearance, notifications, account, and version.
class SettingsScreen extends ConsumerStatefulWidget {
  /// Creates the settings screen.
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  String _versionLabel = '…';

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  /// Loads [PackageInfo] for the version footer.
  Future<void> _loadVersion() async {
    final info = await PackageInfo.fromPlatform();
    if (!mounted) return;
    setState(() {
      _versionLabel = '${info.version} (${info.buildNumber})';
    });
  }

  /// Label for the current [ThemeMode].
  String _themeLabel(ThemeMode mode) {
    return switch (mode) {
      ThemeMode.light => 'Light',
      ThemeMode.dark => 'Dark',
      ThemeMode.system => 'System',
    };
  }

  /// Confirms and signs the user out.
  Future<void> _confirmSignOut() async {
    final confirmed = await showCustomDialog(
      context: context,
      title: 'Sign out?',
      message: 'You will need to sign in again to use the app.',
      confirmLabel: 'Sign out',
      cancelLabel: 'Cancel',
      isDestructive: true,
    );
    if (confirmed != true || !mounted) return;
    await ref.read(authActionProvider.notifier).signOut();
  }

  void _goBack() {
    if (context.canPop()) {
      context.pop();
      return;
    }
    context.go(AppRoutes.projects);
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final notificationsOn = ref.watch(notificationsEnabledProvider);
    final colorScheme = Theme.of(context).colorScheme;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goBack();
      },
      child: Scaffold(
        appBar: CustomAppBar(
          title: 'Settings',
          automaticallyImplyLeading: false,
          leading: IconButton(
            tooltip: 'Back',
            onPressed: _goBack,
            icon: Icon(
              Icons.arrow_back_rounded,
              color: colorScheme.onSurface,
            ),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              'Appearance',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Theme'),
              subtitle: Text(_themeLabel(themeMode)),
            ),
            SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(
                  value: ThemeMode.light,
                  label: Text('Light'),
                  icon: Icon(Icons.light_mode_outlined),
                ),
                ButtonSegment(
                  value: ThemeMode.dark,
                  label: Text('Dark'),
                  icon: Icon(Icons.dark_mode_outlined),
                ),
              ],
              emptySelectionAllowed: false,
              selected: {
                themeMode == ThemeMode.dark ? ThemeMode.dark : ThemeMode.light,
              },
              onSelectionChanged: (selected) {
                ref
                    .read(themeModeProvider.notifier)
                    .setThemeMode(selected.first);
              },
            ),
            const Divider(height: 32),
            Text(
              'Notifications',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Push notifications'),
              subtitle: const Text(
                'When off, the app will not request or register for FCM.',
              ),
              value: notificationsOn,
              onChanged: (value) async {
                await ref
                    .read(notificationsEnabledProvider.notifier)
                    .setEnabled(value);
                // Re-init or tear down FCM for the current user.
                final user = ref.read(authStateProvider).asData?.value;
                final fcm = ref.read(fcmServiceProvider);
                await fcm.disposeHandlers();
                if (value && user != null) {
                  await fcm.initializeForUser(user.uid);
                }
              },
            ),
            const Divider(height: 32),
            Text(
              'Account',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            CustomButton(
              label: 'Sign out',
              onPressed: _confirmSignOut,
            ),
            const SizedBox(height: 32),
            Center(
              child: Text(
                'Version $_versionLabel',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
