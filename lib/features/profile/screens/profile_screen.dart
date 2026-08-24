// Profile screen — Firestore CRUD + image upload sample UI.
//
// Shows LoadingIndicator / ErrorStateWidget / EmptyStateWidget, and an edit
// form with CustomTextField + CustomButton. Photo button uses ImageUploadService.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_result.dart';
import '../../../core/widgets/custom_app_bar.dart';
import '../../../core/widgets/custom_button.dart';
import '../../../core/widgets/custom_text_field.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../core/widgets/error_state_widget.dart';
import '../../../core/widgets/loading_indicator.dart';
import '../../auth/providers/auth_provider.dart';
import '../models/user_profile.dart';
import '../providers/profile_provider.dart';

/// Displays and edits the signed-in user's Firestore profile.
class ProfileScreen extends ConsumerStatefulWidget {
  /// Creates the profile screen.
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _nameController = TextEditingController();
  final _bioController = TextEditingController();
  String? _boundUid;

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  /// Syncs text controllers when a profile loads (once per uid/version).
  void _syncControllers(UserProfile profile) {
    if (_boundUid == profile.uid &&
        _nameController.text == profile.name &&
        _bioController.text == profile.bio) {
      return;
    }
    _boundUid = profile.uid;
    _nameController.text = profile.name;
    _bioController.text = profile.bio;
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(currentUserProfileProvider);
    final action = ref.watch(profileActionProvider);
    final isSaving = action.isLoading;
    final actionError = action.hasError
        ? (action.error is FailureException
            ? (action.error! as FailureException).message
            : action.error.toString())
        : null;

    return Scaffold(
      appBar: CustomAppBar(
        title: 'Profile',
        actions: [
          IconButton(
            tooltip: 'Sign out',
            onPressed: () => ref.read(authActionProvider.notifier).signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: profileAsync.when(
        loading: () => const LoadingIndicator(),
        error: (error, _) {
          final failure = error is FailureException
              ? error.toFailure<UserProfile>()
              : Failure<UserProfile>(
                  message: error.toString(),
                  code: 'UNKNOWN',
                );

          // Missing profile → empty/create UI instead of a hard error.
          if (failure.code == 'NOT_FOUND') {
            return _CreateProfileView(
              nameController: _nameController,
              bioController: _bioController,
              isSaving: isSaving,
              errorMessage: actionError,
              onCreate: () async {
                await ref.read(profileActionProvider.notifier).createProfile(
                      name: _nameController.text.trim(),
                      bio: _bioController.text.trim(),
                    );
              },
            );
          }

          return ErrorStateWidget<UserProfile>(
            failure: failure,
            onRetry: () => ref.invalidate(currentUserProfileProvider),
          );
        },
        data: (profile) {
          if (profile == null) {
            return const EmptyStateWidget(
              message: 'Sign in to view your profile',
            );
          }

          _syncControllers(profile);

          return _EditProfileView(
            profile: profile,
            nameController: _nameController,
            bioController: _bioController,
            isSaving: isSaving,
            errorMessage: actionError,
            onSave: () async {
              await ref.read(profileActionProvider.notifier).updateProfile(
                    name: _nameController.text.trim(),
                    bio: _bioController.text.trim(),
                  );
            },
            onEditPhoto: () async {
              final ok =
                  await ref.read(profileActionProvider.notifier).updatePhoto(
                        context: context,
                      );
              if (!context.mounted) return;
              if (ok) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Photo updated')),
                );
              }
            },
          );
        },
      ),
    );
  }
}

/// Empty / first-time create form when no profile document exists.
class _CreateProfileView extends StatelessWidget {
  const _CreateProfileView({
    required this.nameController,
    required this.bioController,
    required this.isSaving,
    required this.onCreate,
    this.errorMessage,
  });

  final TextEditingController nameController;
  final TextEditingController bioController;
  final bool isSaving;
  final VoidCallback onCreate;
  final String? errorMessage;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const EmptyStateWidget(
          message: 'No profile yet — create one to get started',
          icon: Icons.person_outline,
        ),
        const SizedBox(height: 24),
        CustomTextField(
          label: 'Name',
          controller: nameController,
          enabled: !isSaving,
        ),
        const SizedBox(height: 16),
        CustomTextField(
          label: 'Bio',
          controller: bioController,
          enabled: !isSaving,
          maxLines: 3,
        ),
        if (errorMessage != null) ...[
          const SizedBox(height: 16),
          Text(
            errorMessage!,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
          ),
        ],
        const SizedBox(height: 24),
        CustomButton(
          label: 'Create profile',
          isLoading: isSaving,
          onPressed: onCreate,
        ),
      ],
    );
  }
}

/// Edit form for an existing profile, including photo upload.
class _EditProfileView extends StatelessWidget {
  const _EditProfileView({
    required this.profile,
    required this.nameController,
    required this.bioController,
    required this.isSaving,
    required this.onSave,
    required this.onEditPhoto,
    this.errorMessage,
  });

  final UserProfile profile;
  final TextEditingController nameController;
  final TextEditingController bioController;
  final bool isSaving;
  final VoidCallback onSave;
  final VoidCallback onEditPhoto;
  final String? errorMessage;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Center(
          child: Stack(
            alignment: Alignment.bottomRight,
            children: [
              CircleAvatar(
                radius: 48,
                backgroundColor: colorScheme.surfaceContainerHighest,
                backgroundImage: profile.photoUrl != null
                    ? CachedNetworkImageProvider(profile.photoUrl!)
                    : null,
                child: profile.photoUrl == null
                    ? Icon(Icons.person, size: 48, color: colorScheme.onSurfaceVariant)
                    : null,
              ),
              Material(
                color: colorScheme.primary,
                shape: const CircleBorder(),
                child: IconButton(
                  tooltip: 'Edit photo',
                  onPressed: isSaving ? null : onEditPhoto,
                  icon: Icon(Icons.camera_alt, color: colorScheme.onPrimary),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        CustomTextField(
          label: 'Name',
          controller: nameController,
          enabled: !isSaving,
        ),
        const SizedBox(height: 16),
        CustomTextField(
          label: 'Bio',
          controller: bioController,
          enabled: !isSaving,
          maxLines: 3,
        ),
        if (errorMessage != null) ...[
          const SizedBox(height: 16),
          Text(
            errorMessage!,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
          ),
        ],
        const SizedBox(height: 24),
        CustomButton(
          label: 'Save changes',
          isLoading: isSaving,
          onPressed: onSave,
        ),
      ],
    );
  }
}
