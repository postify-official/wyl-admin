import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

InputDecoration fieldDecoration(
  BuildContext context, {
  String? label,
  String? hint,
  String? helper,
  Widget? prefixIcon,
  String? prefixText,
  String? suffixText,
  Widget? suffix,
  bool dense = false,
}) {
  final c = context.c;
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: color, width: width),
      );
  return InputDecoration(
    labelText: label,
    hintText: hint,
    helperText: helper,
    helperMaxLines: 3,
    prefixIcon: prefixIcon,
    prefixText: prefixText,
    suffixText: suffixText,
    suffixIcon: suffix,
    isDense: dense,
    filled: true,
    fillColor: c.surface,
    labelStyle: TextStyle(color: c.muted, fontSize: 13.5),
    hintStyle: TextStyle(color: c.muted.tint(0.8), fontSize: 13.5),
    helperStyle: TextStyle(color: c.muted, fontSize: 12),
    contentPadding: EdgeInsets.symmetric(
      horizontal: 14,
      vertical: dense ? 11 : 15,
    ),
    border: border(c.border),
    enabledBorder: border(c.border),
    focusedBorder: border(c.primary, 1.6),
    errorBorder: border(c.bad),
    focusedErrorBorder: border(c.bad, 1.6),
    disabledBorder: border(c.border),
  );
}

/// Labelled text field with the console's look.
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.controller,
    this.label,
    this.hint,
    this.helper,
    this.validator,
    this.keyboardType,
    this.obscure = false,
    this.suffix,
    this.prefixText,
    this.suffixText,
    this.onSubmitted,
    this.autofocus = false,
    this.maxLines = 1,
    this.enabled = true,
    this.textInputAction,
    this.autofillHints,
    this.onChanged,
  });

  final TextEditingController controller;
  final String? label;
  final String? hint;
  final String? helper;
  final String? Function(String?)? validator;
  final TextInputType? keyboardType;
  final bool obscure;
  final Widget? suffix;
  final String? prefixText;
  final String? suffixText;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final bool autofocus;
  final int maxLines;
  final bool enabled;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    validator: validator,
    keyboardType: keyboardType,
    obscureText: obscure,
    autofocus: autofocus,
    enabled: enabled,
    maxLines: obscure ? 1 : maxLines,
    textInputAction: textInputAction,
    autofillHints: autofillHints,
    onFieldSubmitted: onSubmitted,
    onChanged: onChanged,
    style: context.tsBody.copyWith(fontSize: 14.5),
    decoration: fieldDecoration(
      context,
      label: label,
      hint: hint,
      helper: helper,
      suffix: suffix,
      prefixText: prefixText,
      suffixText: suffixText,
    ),
  );
}

/// Search box for list screens.
class SearchField extends StatefulWidget {
  const SearchField({
    super.key,
    required this.onChanged,
    this.hint = 'Search',
    this.width = 320,
  });

  final ValueChanged<String> onChanged;
  final String hint;
  final double width;

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return SizedBox(
      width: widget.width,
      height: 40,
      child: TextField(
        controller: _controller,
        onChanged: (v) {
          setState(() {});
          widget.onChanged(v);
        },
        style: context.tsBody,
        decoration: fieldDecoration(
          context,
          hint: widget.hint,
          dense: true,
          prefixIcon: Icon(Icons.search_rounded, size: 19, color: c.muted),
          suffix: _controller.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () {
                    _controller.clear();
                    setState(() {});
                    widget.onChanged('');
                  },
                ),
        ),
      ),
    );
  }
}

/// Compact dropdown used in filter bars: "Status: All".
class AppDropdown<T> extends StatelessWidget {
  const AppDropdown({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.label,
    this.minWidth = 150,
  });

  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;
  final String? label;
  final double minWidth;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      height: 40,
      constraints: BoxConstraints(minWidth: minWidth),
      padding: const EdgeInsets.only(left: 12, right: 6),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: c.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (label != null) Text('$label  ', style: context.tsSmall),
          DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              value: value,
              isDense: true,
              style: context.tsBodyStrong,
              dropdownColor: c.surface,
              borderRadius: BorderRadius.circular(8),
              icon: Icon(Icons.keyboard_arrow_down_rounded, color: c.muted),
              items: [
                for (final e in options.entries)
                  DropdownMenuItem<T>(value: e.key, child: Text(e.value)),
              ],
              onChanged: (v) {
                if (v is T) onChanged(v);
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Underlined tab switcher (used instead of TabBar to keep full control of
/// the look and avoid TabController plumbing).
class UnderlineTabs<T> extends StatelessWidget {
  const UnderlineTabs({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final e in options.entries)
              InkWell(
                onTap: () => onChanged(e.key),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(2, 10, 2, 11),
                  margin: const EdgeInsets.only(right: 22),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: e.key == value ? c.primary : Colors.transparent,
                        width: 2,
                      ),
                    ),
                  ),
                  child: Text(
                    e.value,
                    style: context.tsBodyStrong.copyWith(
                      color: e.key == value ? c.ink : c.muted,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
