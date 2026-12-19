import 'package:bigpay/utils/app_state.util.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:bigpay/l10n/app_localizations.dart';
import 'package:bigpay/ui/components/forms/input.dart';
import 'package:bigpay/ui/components/forms/radio_button.dart';
import 'package:bigpay/ui/theme/app_theme.dart';
import 'package:bigpay/ui/theme/app_typography.dart';
import 'package:bigpay/ui/theme/responsive.dart';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class FormSelectInput extends StatefulWidget {
  const FormSelectInput({
    super.key,
    required this.controller,
    this.label,
    this.placeholder,
    this.focusNode,
    this.next,
    this.onChanged,
    this.options = const [],
  });
  final TextEditingController controller;
  final String? label;
  final String? placeholder;
  final FocusNode? focusNode;
  final void Function(String value)? next;
  final void Function(String value)? onChanged;
  final List<FormSelectOption> options;

  @override
  State<FormSelectInput> createState() => _FormSelectInputState();
}

class _FormSelectInputState extends State<FormSelectInput> {
  final _searchController = TextEditingController();
  final _controller = TextEditingController();
  final _sheetController = DraggableScrollableController();
  static const _sheetMaxSize = 0.9;

  @override
  void initState() {
    super.initState();
    _syncDisplayFromController();
    _maybeAutoSelectOnlyOption();
  }

  @override
  void didUpdateWidget(FormSelectInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.options != widget.options) {
      _syncDisplayFromController();
      _maybeAutoSelectOnlyOption();
    }
  }

  /// Resolves a pre-filled [widget.controller] value — an option `id` saved
  /// with a beneficiary — back to its `label` so the field displays the chosen
  /// option instead of an empty box. Mirrors umb's `selectedOption` lookup
  /// (`lovValue == defaultValue` → `lovTitle`).
  void _syncDisplayFromController() {
    final value = widget.controller.text;
    if (value.isEmpty) return;
    for (final option in widget.options) {
      if (option.id == value) {
        _controller.text = option.label;
        return;
      }
    }
  }

  /// A single-option field has nothing to actually choose, so it selects
  /// itself rather than making the user open a picker just to tap the one
  /// row in it. It also overwrites a stale selection — a value no longer in
  /// the (now single-option) list, e.g. after a dependent field changed what
  /// options are available — but leaves a correct, already-applied selection
  /// alone.
  void _maybeAutoSelectOnlyOption() {
    if (widget.options.length != 1) return;

    final option = widget.options.first;
    // Already showing the single valid option — nothing to change.
    if (widget.controller.text == option.id) return;

    _controller.text = option.label;
    widget.controller.text = option.id;

    // Deferred: this can run from initState, before this widget's own
    // first build — calling widget.onChanged synchronously there risks
    // triggering setState on an ancestor still in the middle of building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onChanged?.call(option.label);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: _controller.text,
      child: InkWell(
        onTap: _onTap,
        highlightColor: Colors.transparent,
        focusColor: Colors.transparent,
        hoverColor: Colors.transparent,
        splashColor: Colors.transparent,
        child: AbsorbPointer(
          child: FormInput(
            readOnly: true,
            label: widget.label,
            placeholder: widget.placeholder,
            controller: _controller,
            focusNode: widget.focusNode,
            next: widget.next,
            onChanged: widget.onChanged,
            suffix: const Icon(Icons.expand_more_outlined),
            maxLines: 1,
          ),
        ),
      ),
    );
  }

  void _onTap() {
    FocusScope.of(context).unfocus();
    widget.focusNode?.requestFocus();
    if (widget.options.length <= 3) {
      _onShortList();
    } else {
      _onLongList();
    }
  }

  void _onShortList() {
    final cap = contentCapWidth(context);
    final l10n = AppLocalizations.of(context)!;
    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      useRootNavigator: true,
      isDismissible: true,
      constraints: cap == double.infinity
          ? null
          : BoxConstraints(maxWidth: cap),
      shape: RoundedRectangleBorder(
        borderRadius: .circular(20),
      ),
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        margin: const .all(20),
        padding: const .all(10),
        decoration: BoxDecoration(
          color: ctx.cardBg,
          borderRadius: .circular(16),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: .min,
            children: [
              Row(
                mainAxisSize: .max,
                crossAxisAlignment: .center,
                children: [
                  Expanded(
                    child: Text(
                      widget.label ?? l10n.commonSelect,
                      style: ctx.header1,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 12),
                  IconButton.filled(
                    tooltip: l10n.commonClose,
                    style: IconButton.styleFrom(
                      alignment: .center,
                      backgroundColor: ctx.divider,
                      fixedSize: Size(36, 36),
                    ),
                    onPressed: () {
                      ctx.pop();
                    },
                    icon: Icon(
                      Icons.close,
                      size: 16,
                      color: ctx.textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (widget.options.isEmpty)
                _emptyState(message: l10n.commonNoOptionsAvailable)
              else
                ...widget.options.map(_buildOption),
            ],
          ),
        ),
      ),
    );
  }

  void _onLongList() {
    _searchController.clear();
    final cap = contentCapWidth(context);
    final l10n = AppLocalizations.of(context)!;
    showModalBottomSheet(
      isScrollControlled: true,
      context: context,
      useRootNavigator: true,
      constraints: cap == double.infinity
          ? null
          : BoxConstraints(maxWidth: cap),
      shape: const RoundedRectangleBorder(
        borderRadius: .vertical(
          top: .circular(20),
        ),
      ),
      builder: (ctx) => Container(
        margin: const .symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: ctx.cardBg,
          borderRadius: .circular(20),
        ),
        child: DraggableScrollableSheet(
          controller: _sheetController,
          initialChildSize: 0.6,
          minChildSize: 0.4,
          maxChildSize: _sheetMaxSize,
          expand: false,
          builder: (_, scrollController) => Padding(
            padding: const .symmetric(vertical: 24),
            child: Column(
              children: [
                Row(
                  mainAxisSize: .max,
                  crossAxisAlignment: .center,
                  children: [
                    Expanded(
                      child: Text(
                        widget.label ?? l10n.commonSelect,
                        style: ctx.header1,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 12),
                    IconButton.filled(
                      tooltip: l10n.commonClose,
                      style: IconButton.styleFrom(
                        alignment: .center,
                        backgroundColor: ctx.divider,
                        fixedSize: Size(36, 36),
                      ),
                      onPressed: () {
                        ctx.pop();
                      },
                      icon: Icon(
                        Icons.close,
                        size: 16,
                        color: ctx.textPrimary,
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const .only(
                    top: 5,
                    bottom: 10,
                  ),
                  child: SizedBox(
                    height: 48,
                    child: TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: l10n.feedbackCategorySearchPlaceholder,
                        hintStyle: ctx.caption,
                        prefixIcon: const Icon(Icons.search),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: .circular(10),
                          borderSide: BorderSide(
                            color: ctx.border,
                            style: .solid,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: .circular(10),
                          borderSide: const BorderSide(
                            color: AppColors.primary,
                            style: .solid,
                            width: 2,
                          ),
                        ),
                        filled: true,
                        fillColor: ctx.divider,
                      ),
                      keyboardType: .text,
                      textInputAction: .search,
                      // Option labels are names/codes — corrections and
                      // predictions only mangle the query.
                      autocorrect: false,
                      enableSuggestions: false,
                      smartDashesType: .disabled,
                      smartQuotesType: .disabled,
                      maxLines: 1,
                      // The keyboard eats half the screen — give the list
                      // all the room the sheet has.
                      onTap: () {
                        if (_sheetController.isAttached) {
                          _sheetController.animateTo(
                            _sheetMaxSize,
                            duration: const Duration(milliseconds: 250),
                            curve: Curves.easeOut,
                          );
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  // Listens to the search text directly: the sheet is its
                  // own route, so setState on this field never rebuilt it.
                  child: ValueListenableBuilder(
                    valueListenable: _searchController,
                    builder: (context, search, _) {
                      final q = search.text.trim().toLowerCase();
                      final filtered = q.isEmpty
                          ? widget.options
                          : widget.options
                                .where((o) => o.label.toLowerCase().contains(q))
                                .toList();
                      if (filtered.isEmpty) {
                        return _emptyState(
                          message: q.isEmpty
                              ? l10n.commonNoOptionsAvailable
                              : l10n.commonNoResultsFound,
                          icon: q.isEmpty
                              ? Icons.inbox_outlined
                              : Icons.search_off_outlined,
                        );
                      }
                      return ListView.builder(
                        controller: scrollController,
                        // Last options stay reachable above the keyboard.
                        padding: .only(
                          bottom: MediaQuery.viewInsetsOf(context).bottom,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (_, i) => _buildOption(filtered[i]),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _emptyState({
    required String message,
    IconData icon = Icons.inbox_outlined,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: context.textTertiary),
          const SizedBox(height: 12),
          Text(
            message,
            style: context.smallDetails,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildOption(FormSelectOption option) {
    final selected = widget.controller.text == option.id;
    return Container(
      margin: const .only(bottom: 10),
      decoration: BoxDecoration(
        borderRadius: .circular(10),
        border: .all(
          color: context.border,
          width: 1,
        ),
      ),
      child: Material(
        borderRadius: .circular(10),
        child: ListTile(
          onTap: () => _onSelect(option),
          selected: selected,
          leading: _optionLeading(option),
          title: Text(option.label),
          contentPadding: .symmetric(horizontal: 10),
          trailing: FormRadioButton(selected: selected),
        ),
      ),
    );
  }

  /// The option's logo, when it has one. A full URL is used directly; a
  /// relative path is resolved against the account's image base URL.
  Widget? _optionLeading(FormSelectOption option) {
    final icon = option.icon;
    if (icon == null || icon.isEmpty) return null;

    final url = icon.startsWith('http')
        ? icon
        : '${AppState.currentUser?.imageBaseUrl ?? ''}'
              '${AppState.currentUser?.imageDirectory ?? ''}/$icon';

    return ClipRRect(
      borderRadius: .circular(6),
      child: CachedNetworkImage(
        imageUrl: url,
        memCacheWidth: 64,
        width: 32,
        height: 32,
        fit: .contain,
        errorWidget: (_, _, _) => const SizedBox(width: 32, height: 32),
      ),
    );
  }

  void _onSelect(FormSelectOption option) {
    _controller.text = option.label;
    widget.controller.text = option.id;
    widget.onChanged?.call(option.label);
    widget.next?.call(option.label);
    Navigator.pop(context);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _controller.dispose();
    _sheetController.dispose();
    super.dispose();
  }
}

class FormSelectOption {
  final String id;
  final String label;

  /// Optional leading icon — a full URL, or a relative path resolved against
  /// the image base URL.
  final String? icon;
  final dynamic data;

  FormSelectOption({
    required this.id,
    required this.label,
    this.icon,
    this.data,
  });
}
