import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/components/glass_dialog.dart';
import '../../../../core/design_system/components/glass_text_field.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/session/session_providers.dart';
import '../../../../core/session/session_scope.dart';
import '../providers/child_profile_providers.dart';

/// Glass confirmation dialog requiring typed child name confirmation per Phase 06 text.md §10.4.
class ChildProfileDeleteDialog extends ConsumerStatefulWidget {
  const ChildProfileDeleteDialog({
    super.key,
    required this.childId,
    required this.childName,
  });

  final String childId;
  final String childName;

  /// Shows the delete dialog as a modal barrier.
  static Future<bool?> show(
    BuildContext context, {
    required String childId,
    required String childName,
  }) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => ChildProfileDeleteDialog(
        childId: childId,
        childName: childName,
      ),
    );
  }

  @override
  ConsumerState<ChildProfileDeleteDialog> createState() =>
      _ChildProfileDeleteDialogState();
}

class _ChildProfileDeleteDialogState
    extends ConsumerState<ChildProfileDeleteDialog> {
  final _confirmationController = TextEditingController();
  bool _isDeleting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _confirmationController.dispose();
    super.dispose();
  }

  bool get _isNameMatched =>
      _confirmationController.text.trim().toLowerCase() ==
      widget.childName.trim().toLowerCase();

  Future<void> _handleDelete() async {
    if (!_isNameMatched || _isDeleting) return;

    setState(() {
      _isDeleting = true;
      _errorMessage = null;
    });

    final sessionManager = ref.read(sessionManagerProvider);
    final repository = ref.read(childProfileRepositoryProvider);

    final parentSession = await sessionManager.getSession(Role.parent);
    final parentId = parentSession?.actorId ?? sessionManager.currentSession?.actorId;

    if (parentId == null || parentId.isEmpty) {
      setState(() {
        _isDeleting = false;
        _errorMessage = 'Active parent session not found.';
      });
      return;
    }

    final result = await repository.deleteChildProfile(
      parentId: parentId,
      childId: widget.childId,
    );

    if (!mounted) return;

    switch (result) {
      case ApiSuccess():
        Navigator.of(context).pop(true);
      case ApiFailure(:final error):
        setState(() {
          _isDeleting = false;
          _errorMessage = error.message;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    return GlassDialog(
      title: 'Delete Child Profile',
      content:
          "Deleting this profile is permanent. Your child's login will stop working immediately. You can create a new child profile afterwards.",
      confirmLabel: 'Delete Profile',
      dismissLabel: 'Cancel',
      isDestructive: true,
      confirmEnabled: _isNameMatched && !_isDeleting,
      confirmLoading: _isDeleting,
      onConfirm: _handleDelete,
      onDismiss: () => Navigator.of(context).pop(false),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: EklavyaSpacing.space4),
          Text(
            'To confirm, type the student name "${widget.childName}":',
            style: EklavyaTypography.bodySmall.copyWith(
              color: EklavyaColors.textSecondary,
            ),
          ),
          const SizedBox(height: EklavyaSpacing.space2),
          GlassTextField(
            key: const Key('delete_confirm_name_field'),
            label: 'Student Name',
            hintText: widget.childName,
            controller: _confirmationController,
            errorText: _errorMessage,
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    );
  }
}
