import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/errors.dart';
import 'fields.dart';

/// Yes / no confirmation. Returns true only when confirmed.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: ctx.c.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      title: Text(title, style: ctx.tsH2),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Text(message, style: ctx.tsBody),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: ctx.c.bad,
                  foregroundColor: Colors.white,
                )
              : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Asks for a reason (and optionally offers quick suggestions). Returns the
/// text, or null when cancelled.
Future<String?> askReason(
  BuildContext context, {
  required String title,
  String? message,
  required String confirmLabel,
  String hint = 'Reason',
  bool required = true,
  bool destructive = true,
  List<String> suggestions = const [],
  String initial = '',
}) => showDialog<String>(
  context: context,
  builder: (ctx) => _ReasonDialog(
    title: title,
    message: message,
    confirmLabel: confirmLabel,
    hint: hint,
    required: required,
    destructive: destructive,
    suggestions: suggestions,
    initial: initial,
  ),
);

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.hint,
    required this.required,
    required this.destructive,
    required this.suggestions,
    required this.initial,
  });

  final String title;
  final String? message;
  final String confirmLabel;
  final String hint;
  final bool required;
  final bool destructive;
  final List<String> suggestions;
  final String initial;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (widget.required && text.length < 3) {
      setState(() => _error = 'Please write a short reason.');
      return;
    }
    Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      title: Text(widget.title, style: context.tsH2),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.message != null) ...[
              Text(widget.message!, style: context.tsBody),
              const SizedBox(height: 14),
            ],
            if (widget.suggestions.isNotEmpty) ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final s in widget.suggestions)
                    ActionChip(
                      label: Text(s, style: const TextStyle(fontSize: 12.5)),
                      backgroundColor: c.surfaceAlt,
                      side: BorderSide(color: c.border),
                      onPressed: () => setState(() {
                        _controller.text = s;
                        _controller.selection = TextSelection.collapsed(
                          offset: s.length,
                        );
                        _error = null;
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _controller,
              autofocus: true,
              minLines: 2,
              maxLines: 4,
              style: context.tsBody,
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              decoration: fieldDecoration(
                context,
                hint: widget.hint,
              ).copyWith(errorText: _error),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: widget.destructive
              ? FilledButton.styleFrom(
                  backgroundColor: c.bad,
                  foregroundColor: Colors.white,
                )
              : null,
          onPressed: _submit,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

/// Runs an admin action, then shows a success or an error message. Returns
/// true when it succeeded.
Future<bool> runAction(
  BuildContext context,
  Future<void> Function() action, {
  String? success,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
    if (success != null) _toast(messenger, success);
    return true;
  } catch (e) {
    _toast(messenger, describeError(e), error: true);
    return false;
  }
}

void showToast(BuildContext context, String message, {bool error = false}) =>
    _toast(ScaffoldMessenger.of(context), message, error: error);

void _toast(
  ScaffoldMessengerState messenger,
  String message, {
  bool error = false,
}) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? const Color(0xFF8E2B2B) : null,
        duration: Duration(seconds: error ? 6 : 3),
      ),
    );
}
