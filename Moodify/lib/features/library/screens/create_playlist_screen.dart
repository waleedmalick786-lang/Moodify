import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/artwork_image.dart';
import '../../../core/widgets/moodify_back_button.dart';
import '../../../core/widgets/moodify_background.dart';
import '../../../core/widgets/moodify_button.dart';
import '../../../core/widgets/moodify_text_field.dart';
import '../providers/library_provider.dart';

/// 12 Create Playlist Screen — name, optional cover artwork, submits to `/api/playlists`.
class CreatePlaylistScreen extends StatefulWidget {
  const CreatePlaylistScreen({super.key});

  @override
  State<CreatePlaylistScreen> createState() => _CreatePlaylistScreenState();
}

class _CreatePlaylistScreenState extends State<CreatePlaylistScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descController = TextEditingController();
  final _coverController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _coverController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSubmitting = true);

    final library = context.read<LibraryProvider>();
    final created = await library.createPlaylist(
      name: _nameController.text,
      description: _descController.text,
      coverUrl: _coverController.text,
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (created != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Playlist "${created.name}" created!'),
          backgroundColor: AppColors.success,
        ),
      );
      context.pop();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(library.errorMessage ?? 'Failed to create playlist'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: MoodifyBackground(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      MoodifyBackButton(onPressed: () => context.pop()),
                      const SizedBox(width: 14),
                      Text(
                        'Create Playlist',
                        style: AppTextStyles.headingMedium,
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  Center(
                    child: ArtworkImage(
                      url: _coverController.text,
                      size: 132,
                      borderRadius: 24,
                      fallbackIcon: Icons.queue_music_rounded,
                    ),
                  ),
                  const SizedBox(height: 28),
                  MoodifyTextField(
                    controller: _nameController,
                    hintText: 'Playlist Name',
                    prefixIcon: Icons.music_note_rounded,
                    validator: (v) =>
                        Validators.requiredField(v, 'Playlist name'),
                  ),
                  const SizedBox(height: 16),
                  MoodifyTextField(
                    controller: _descController,
                    hintText: 'Description (optional)',
                    prefixIcon: Icons.notes_rounded,
                  ),
                  const SizedBox(height: 16),
                  MoodifyTextField(
                    controller: _coverController,
                    hintText: 'Cover Artwork URL (optional)',
                    prefixIcon: Icons.image_outlined,
                    keyboardType: TextInputType.url,
                    validator: (v) =>
                        Validators.optionalHttpUrl(v, label: 'cover URL'),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 32),
                  MoodifyButton(
                    label: 'Create Playlist',
                    isLoading: _isSubmitting,
                    onPressed: _submit,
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
