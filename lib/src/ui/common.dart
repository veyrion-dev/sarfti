library;

import 'package:flutter/material.dart';

import '../controller.dart';
import '../l10n.dart';
import '../models.dart';
import '../money.dart';
import 'theme.dart';

/// "1,234.5 ج.م" — number isolated so RTL order stays correct.
String money(
  AppController c,
  AppStrings s,
  int minor, {
  bool alwaysSign = false,
}) {
  final currency = c.settings.currency;
  final number = formatMinor(minor, currency, alwaysSign: alwaysSign);
  return '\u2066$number\u2069 ${currency.symbol(s.arabic)}';
}

String categoryName(AppController c, AppStrings s, String? categoryId) {
  final category = c.data.categoryById(categoryId);
  if (category == null) return s.t('uncategorized');
  return s.displayName(category.name, category.nameKey);
}

String accountName(AppController c, AppStrings s, String? accountId) {
  final account = c.data.accountById(accountId);
  if (account == null) return '—';
  return s.displayName(account.name, account.nameKey);
}

class TxTile extends StatelessWidget {
  const TxTile({
    super.key,
    required this.controller,
    required this.strings,
    required this.tx,
    this.onTap,
    this.showDate = true,
  });

  final AppController controller;
  final AppStrings strings;
  final Tx tx;
  final VoidCallback? onTap;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final s = strings;
    final category = controller.data.categoryById(tx.categoryId);
    final isTransfer = tx.type == TxType.transfer;
    final title = isTransfer
        ? '${accountName(controller, s, tx.accountId)} ← ${accountName(controller, s, tx.toAccountId)}'
        : categoryName(controller, s, tx.categoryId);
    final subtitleParts = <String>[
      if (showDate) formatDate(s, tx.dateTime),
      if (!isTransfer) accountName(controller, s, tx.accountId),
      if (tx.note.isNotEmpty) tx.note,
    ];
    final amountColor = switch (tx.type) {
      TxType.income => SarftiColors.income,
      TxType.expense => Theme.of(context).colorScheme.onSurface,
      TxType.transfer => Theme.of(context).colorScheme.onSurfaceVariant,
    };
    final signed = switch (tx.type) {
      TxType.income => tx.amountMinor,
      TxType.expense => -tx.amountMinor,
      TxType.transfer => tx.amountMinor,
    };
    return PressScale(
      onTap: onTap,
      semanticLabel: title,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            IconAvatar(
              icon: isTransfer ? 'wallet' : (category?.icon ?? 'tag'),
              colorValue: isTransfer
                  ? 0xFF6B7280
                  : (category?.colorValue ?? 0xFF6B7280),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    subtitleParts.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              money(controller, s, signed, alwaysSign: true),
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: amountColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Horizontal chip picker for accounts.
class AccountChips extends StatelessWidget {
  const AccountChips({
    super.key,
    required this.controller,
    required this.strings,
    required this.selectedId,
    required this.onChanged,
    this.excludeId,
  });

  final AppController controller;
  final AppStrings strings;
  final String? selectedId;
  final ValueChanged<String> onChanged;
  final String? excludeId;

  @override
  Widget build(BuildContext context) {
    final accounts =
        controller.data.accounts
            .where((a) => !a.archived && a.id != excludeId)
            .toList()
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final account in accounts)
          ChoiceChip(
            label: Text(strings.displayName(account.name, account.nameKey)),
            avatar: Icon(iconFor(account.icon), size: 17),
            selected: account.id == selectedId,
            onSelected: (_) => onChanged(account.id),
            selectedColor: SarftiColors.green.withValues(alpha: 0.18),
            labelStyle: TextStyle(
              fontWeight: FontWeight.w700,
              color: account.id == selectedId ? SarftiColors.deepGreen : null,
            ),
          ),
      ],
    );
  }
}

/// Grid picker for categories (top level first, subcategories indented
/// under their parent in a second row of smaller chips).
class CategoryPicker extends StatelessWidget {
  const CategoryPicker({
    super.key,
    required this.controller,
    required this.strings,
    required this.kind,
    required this.selectedId,
    required this.onChanged,
  });

  final AppController controller;
  final AppStrings strings;
  final CategoryKind kind;
  final String? selectedId;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final all =
        controller.data.categories
            .where((c) => !c.archived && c.kind == kind)
            .toList()
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final roots = all.where((c) => c.parentId == null).toList();
    final selectedRoot = () {
      final selected = controller.data.categoryById(selectedId);
      return selected?.parentId ?? selected?.id;
    }();
    final children = all
        .where((c) => c.parentId != null && c.parentId == selectedRoot)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final category in roots)
              _chip(context, category, selectedRoot == category.id),
          ],
        ),
        if (children.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final category in children)
                _chip(
                  context,
                  category,
                  selectedId == category.id,
                  small: true,
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _chip(
    BuildContext context,
    Category category,
    bool selected, {
    bool small = false,
  }) {
    final color = Color(category.colorValue);
    return ChoiceChip(
      label: Text(strings.displayName(category.name, category.nameKey)),
      avatar: Icon(iconFor(category.icon), size: small ? 15 : 17, color: color),
      selected: selected,
      onSelected: (_) => onChanged(category.id),
      selectedColor: color.withValues(alpha: 0.20),
      labelStyle: TextStyle(
        fontWeight: FontWeight.w700,
        fontSize: small ? 12.5 : 13.5,
      ),
      visualDensity: small ? VisualDensity.compact : null,
    );
  }
}

Future<bool> confirmDelete(
  BuildContext context,
  AppStrings s, {
  String? body,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(s.t('confirm_delete_title')),
      content: Text(body ?? s.t('confirm_delete_body')),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(s.t('cancel')),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: SarftiColors.danger),
          onPressed: () => Navigator.pop(context, true),
          child: Text(s.t('delete')),
        ),
      ],
    ),
  );
  return result ?? false;
}

void showUndoSnackBar(
  BuildContext context, {
  required String message,
  required String undoLabel,
  required VoidCallback onUndo,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 96),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        action: SnackBarAction(label: undoLabel, onPressed: onUndo),
      ),
    );
}

class AmountField extends StatelessWidget {
  const AmountField({
    super.key,
    required this.controller,
    required this.label,
    this.suffix,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String label;
  final String? suffix;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      autofocus: autofocus,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.end,
      decoration: InputDecoration(labelText: label, suffixText: suffix),
    );
  }
}

/// Initial text for an amount field from minor units (plain, editable).
String amountFieldText(int minor, CurrencyInfo currency) {
  if (minor == 0) return '';
  return formatMinor(minor, currency).replaceAll(',', '');
}

class IconColorPicker extends StatelessWidget {
  const IconColorPicker({
    super.key,
    required this.icon,
    required this.colorValue,
    required this.onIcon,
    required this.onColor,
  });

  final String icon;
  final int colorValue;
  final ValueChanged<String> onIcon;
  final ValueChanged<int> onColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in kIconChoices.entries)
              PressScale(
                onTap: () => onIcon(entry.key),
                semanticLabel: entry.key,
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(15),
                    color: entry.key == icon
                        ? Color(colorValue).withValues(alpha: 0.20)
                        : Theme.of(context).colorScheme.surfaceContainerHighest
                              .withValues(alpha: 0.5),
                    border: Border.all(
                      color: entry.key == icon
                          ? Color(colorValue)
                          : Colors.transparent,
                      width: 1.6,
                    ),
                  ),
                  child: Icon(
                    entry.value,
                    color: entry.key == icon
                        ? Color(colorValue)
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          children: [
            for (final value in kColorChoices)
              PressScale(
                onTap: () => onColor(value),
                semanticLabel: 'color',
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(value),
                    border: Border.all(
                      color: value == colorValue
                          ? Theme.of(context).colorScheme.onSurface
                          : Colors.transparent,
                      width: 2.4,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class SheetHeader extends StatelessWidget {
  const SheetHeader({super.key, required this.title, this.onDelete});
  final String title;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        if (onDelete != null)
          IconButton(
            onPressed: onDelete,
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: SarftiColors.danger,
            ),
          ),
      ],
    );
  }
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return PressScale(
      onTap: onPressed,
      semanticLabel: label,
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: onPressed == null
              ? null
              : const LinearGradient(
                  colors: [SarftiColors.green, SarftiColors.deepGreen],
                ),
          color: onPressed == null ? Colors.grey.shade400 : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, color: SarftiColors.cream),
              const SizedBox(width: 8),
            ],
            Text(
              label,
              style: const TextStyle(
                color: SarftiColors.cream,
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
