library;

import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../controller.dart';
import '../l10n.dart';
import '../logic.dart';
import '../models.dart';
import '../money.dart';
import '../store.dart';
import '../update.dart';
import 'common.dart';
import 'editors.dart';
import 'theme.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.controller,
    required this.strings,
  });
  final AppController controller;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    // Re-derive so a language change applies instantly on this screen too.
    final s = c.stringsFor(
      WidgetsBinding.instance.platformDispatcher.locale.languageCode == 'ar',
    );
    final settings = c.settings;
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: ListView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
            children: [
              Row(
                children: [
                  PressScale(
                    onTap: () => Navigator.pop(context),
                    semanticLabel: s.t('back'),
                    child: GlassSurface(
                      borderRadius: 999,
                      padding: const EdgeInsets.all(10),
                      child: Icon(
                        Directionality.of(context) == TextDirection.rtl
                            ? Icons.arrow_forward_rounded
                            : Icons.arrow_back_rounded,
                        size: 21,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    s.t('settings'),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ],
              ),
              SectionTitle(s.t('language')),
              AppCard(
                child: Column(
                  children: [
                    _choiceRow(
                      context,
                      label: s.t('language_auto'),
                      selected: settings.languageMode == LanguageMode.auto,
                      onTap: () => c.updateSettings(
                        (st) => st.languageMode = LanguageMode.auto,
                      ),
                    ),
                    _choiceRow(
                      context,
                      label: s.t('language_arabic'),
                      selected: settings.languageMode == LanguageMode.arabic,
                      onTap: () => c.updateSettings(
                        (st) => st.languageMode = LanguageMode.arabic,
                      ),
                    ),
                    _choiceRow(
                      context,
                      label: s.t('language_english'),
                      selected: settings.languageMode == LanguageMode.english,
                      onTap: () => c.updateSettings(
                        (st) => st.languageMode = LanguageMode.english,
                      ),
                    ),
                  ],
                ),
              ),
              SectionTitle(s.t('theme')),
              GlassSegmented(
                labels: [
                  s.t('theme_auto'),
                  s.t('theme_light'),
                  s.t('theme_dark'),
                ],
                index: settings.themeChoice.index,
                onChanged: (i) => c.updateSettings(
                  (st) => st.themeChoice = ThemeChoice.values[i],
                ),
              ),
              SectionTitle(s.t('currency')),
              AppCard(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final currency in kCurrencies)
                      ChoiceChip(
                        label: Text(
                          '${currency.name(s.arabic)} (${currency.symbol(s.arabic)})',
                        ),
                        selected: settings.currencyCode == currency.code,
                        onSelected: (_) => c.updateSettings(
                          (st) => st.currencyCode = currency.code,
                        ),
                      ),
                  ],
                ),
              ),
              SectionTitle(s.t('payday')),
              AppCard(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var day = 1; day <= 31; day++)
                      ChoiceChip(
                        label: Text('$day'),
                        selected: settings.paydayDay == day,
                        onSelected: (_) => c.updateSettings(
                          (st) => st.paydayDay = day,
                          strings: s,
                        ),
                      ),
                  ],
                ),
              ),
              SectionTitle(s.t('manage_accounts')),
              AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                child: Column(
                  children: [
                    for (final account in c.data.accounts)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: IconAvatar(
                          icon: account.icon,
                          colorValue: account.colorValue,
                          size: 40,
                        ),
                        title: Text(
                          s.displayName(account.name, account.nameKey),
                        ),
                        subtitle: Text(
                          money(c, s, accountBalance(c.data, account.id)),
                        ),
                        trailing: const Icon(Icons.edit_outlined, size: 19),
                        onTap: () =>
                            showAccountEditor(context, c, s, existing: account),
                      ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(
                        Icons.add_circle_outline_rounded,
                        color: SarftiColors.green,
                      ),
                      title: Text(s.t('add_account')),
                      onTap: () => showAccountEditor(context, c, s),
                    ),
                  ],
                ),
              ),
              SectionTitle(s.t('manage_categories')),
              AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 10, bottom: 4),
                      child: Text(
                        s.t('expense_categories'),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    for (final category in c.data.categories.where(
                      (cat) => cat.kind == CategoryKind.expense,
                    ))
                      _categoryTile(context, category),
                    Padding(
                      padding: const EdgeInsets.only(top: 10, bottom: 4),
                      child: Text(
                        s.t('income_categories'),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    for (final category in c.data.categories.where(
                      (cat) => cat.kind == CategoryKind.income,
                    ))
                      _categoryTile(context, category),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(
                        Icons.add_circle_outline_rounded,
                        color: SarftiColors.green,
                      ),
                      title: Text(s.t('add_category')),
                      onTap: () => showCategoryEditor(context, c, s),
                    ),
                  ],
                ),
              ),
              SectionTitle(s.t('reminders')),
              AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                child: Column(
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(s.t('reminders')),
                      value: settings.remindersEnabled,
                      activeThumbColor: SarftiColors.green,
                      onChanged: (v) async {
                        if (v) {
                          final granted = await c.reminders.requestPermission();
                          if (!granted && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  s.t('notification_permission_denied'),
                                ),
                              ),
                            );
                          }
                        }
                        await c.updateSettings(
                          (st) => st.remindersEnabled = v,
                          strings: s,
                        );
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(s.t('budget_alerts')),
                      value: settings.budgetAlertsEnabled,
                      activeThumbColor: SarftiColors.green,
                      onChanged: (v) =>
                          c.updateSettings((st) => st.budgetAlertsEnabled = v),
                    ),
                  ],
                ),
              ),
              SectionTitle(s.t('app_lock')),
              AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                child: Column(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.pin_rounded),
                      title: Text(
                        s.t(settings.lockEnabled ? 'change_pin' : 'set_pin'),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => _setPin(context),
                    ),
                    if (settings.lockEnabled) ...[
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(s.t('biometric_unlock')),
                        value: settings.biometricEnabled,
                        activeThumbColor: SarftiColors.green,
                        onChanged: (v) =>
                            c.updateSettings((st) => st.biometricEnabled = v),
                      ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(
                          Icons.lock_open_rounded,
                          color: SarftiColors.danger,
                        ),
                        title: Text(s.t('disable_lock')),
                        onTap: () async {
                          if (await confirmDelete(
                            context,
                            s,
                            body: s.t('disable_lock'),
                          )) {
                            await c.disableLock();
                          }
                        },
                      ),
                    ],
                  ],
                ),
              ),
              SectionTitle(s.t('data_section')),
              AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                child: Column(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.table_view_rounded),
                      title: Text(s.t('export_csv')),
                      onTap: () => _export(context, excel: false),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.grid_on_rounded),
                      title: Text(s.t('export_excel')),
                      onTap: () => _export(context, excel: true),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.lock_rounded),
                      title: Text(s.t('backup')),
                      onTap: () => _backup(context),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.restore_rounded),
                      title: Text(s.t('restore')),
                      onTap: () => _restore(context),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.system_update_rounded,
                    color: SarftiColors.green,
                  ),
                  title: Text(s.t('update_check')),
                  trailing: const Icon(Icons.chevron_right_rounded, size: 19),
                  onTap: () => _checkUpdates(context),
                ),
              ),
              const SizedBox(height: 22),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.t('about'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text('${s.appName} · ${s.t('tagline')}'),
                    const SizedBox(height: 4),
                    Text(
                      s.t('privacy_note'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${s.t('version')} 1.0.0',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _choiceRow(
    BuildContext context, {
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      trailing: selected
          ? const Icon(Icons.check_circle_rounded, color: SarftiColors.green)
          : const Icon(Icons.circle_outlined),
      onTap: onTap,
    );
  }

  Widget _categoryTile(BuildContext context, Category category) {
    final c = controller;
    final s = strings;
    return ListTile(
      contentPadding: EdgeInsetsDirectional.only(
        start: category.parentId == null ? 0 : 28,
      ),
      leading: IconAvatar(
        icon: category.icon,
        colorValue: category.colorValue,
        size: 36,
      ),
      title: Text(s.displayName(category.name, category.nameKey)),
      subtitle: category.kind == CategoryKind.expense
          ? Text(s.t('bucket_${category.bucket.name}'))
          : null,
      trailing: const Icon(Icons.edit_outlined, size: 19),
      onTap: () => showCategoryEditor(context, c, s, existing: category),
    );
  }

  /// Manual update check: the only network use in the app, and only on
  /// this explicit tap. Delta patch when it matches exactly, verified
  /// full APK otherwise; install always via the system installer.
  Future<void> _checkUpdates(BuildContext context) async {
    final s = strings;
    void snack(String message) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }

    if (kUpdateManifestUrl.isEmpty) {
      snack(s.t('update_not_configured'));
      return;
    }
    snack(s.t('update_checking'));
    try {
      final installed = await UpdatePlatform.installedInfo();
      final manifest = await fetchManifest(kUpdateManifestUrl);
      final plan = planUpdate(
        manifest,
        installedVersionCode: installed.versionCode,
        deviceAbis: installed.abis,
      );
      if (plan.kind == UpdatePlanKind.upToDate) {
        snack(s.t('update_up_to_date'));
        return;
      }
      if (!context.mounted) return;
      final notes = s.arabic ? manifest.notesAr : manifest.notesEn;
      final go = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            s.t('update_available').replaceAll('{version}', manifest.version),
          ),
          content: notes.isEmpty ? null : Text(notes),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(s.t('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(
                plan.kind == UpdatePlanKind.patch
                    ? s.t('update_download_patch')
                    : s.t('update_download_full'),
              ),
            ),
          ],
        ),
      );
      if (go != true) return;
      var lastPercent = -1;
      final apk = await prepareUpdateApk(
        plan,
        installed,
        onProgress: (received, total) {
          final percent = total == 0 ? 0 : (received * 100 ~/ total);
          if (percent != lastPercent && percent % 25 == 0) {
            lastPercent = percent;
            snack(
              s.t('update_downloading').replaceAll('{percent}', '$percent'),
            );
          }
        },
        onFallback: (_) => snack(s.t('update_patch_fallback')),
      );
      snack(s.t('update_ready'));
      if (!await UpdatePlatform.canInstall()) {
        snack(s.t('update_install_permission'));
        await UpdatePlatform.openInstallSettings();
        return;
      }
      await UpdatePlatform.installApk(apk.path);
    } on UpdateFailure catch (e) {
      snack(
        e.code == 'low-storage'
            ? s.t('update_low_storage')
            : (e.code.contains('mismatch') ||
                      e.code == 'bad-manifest' ||
                      e.code == 'bad-apk'
                  ? s.t('update_verify_failed')
                  : s.t('update_failed')),
      );
    } catch (_) {
      snack(s.t('update_failed'));
    }
  }

  Future<void> _setPin(BuildContext context) async {
    final c = controller;
    final s = strings;
    final first = TextEditingController();
    final second = TextEditingController();
    String? error;
    await showAppSheet<void>(
      context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            8,
            20,
            24 + MediaQuery.of(context).padding.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SheetHeader(title: s.t('set_pin')),
              const SizedBox(height: 16),
              TextField(
                controller: first,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 8,
                decoration: InputDecoration(labelText: s.t('create_pin')),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: second,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 8,
                decoration: InputDecoration(labelText: s.t('confirm_pin')),
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(
                  error!,
                  style: const TextStyle(color: SarftiColors.danger),
                ),
              ],
              const SizedBox(height: 18),
              PrimaryButton(
                label: s.t('save'),
                onPressed: () async {
                  if (first.text.length < 4) {
                    setState(() => error = s.t('create_pin'));
                    return;
                  }
                  if (first.text != second.text) {
                    setState(() => error = s.t('pin_mismatch'));
                    return;
                  }
                  await c.setPin(first.text);
                  if (context.mounted) Navigator.pop(context);
                },
              ),
            ],
          ),
        ),
      ),
    );
    first.dispose();
    second.dispose();
  }

  Future<File> _writeExport(String name, String contents) async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/$name');
    await file.writeAsString(contents, flush: true);
    return file;
  }

  Future<void> _export(BuildContext context, {required bool excel}) async {
    final c = controller;
    final s = strings;
    final stamp = dateKey(c.today);
    final file = excel
        ? await _writeExport('sarfti-$stamp.xls', exportExcelXml(c.data, s))
        : await _writeExport('sarfti-$stamp.csv', exportCsv(c.data, s));
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path)], subject: s.appName),
    );
  }

  Future<String?> _askPassword(
    BuildContext context, {
    required String title,
  }) async {
    final s = strings;
    final password = TextEditingController();
    final result = await showAppSheet<String>(
      context,
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          8,
          20,
          24 + MediaQuery.of(context).padding.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetHeader(title: title),
            const SizedBox(height: 16),
            TextField(
              controller: password,
              obscureText: true,
              autofocus: true,
              decoration: InputDecoration(
                labelText: s.t('backup_password'),
                helperText: s.t('backup_password_hint'),
                helperMaxLines: 2,
              ),
            ),
            const SizedBox(height: 18),
            PrimaryButton(
              label: s.t('done'),
              onPressed: () => Navigator.pop(context, password.text),
            ),
          ],
        ),
      ),
    );
    password.dispose();
    return (result == null || result.isEmpty) ? null : result;
  }

  Future<void> _backup(BuildContext context) async {
    final c = controller;
    final s = strings;
    final password = await _askPassword(context, title: s.t('backup'));
    if (password == null) return;
    final envelope = await c.makeBackup(password);
    final file = await _writeExport(
      'sarfti-backup-${dateKey(c.today)}.json',
      envelope,
    );
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path)], subject: s.t('backup')),
    );
  }

  Future<void> _restore(BuildContext context) async {
    final c = controller;
    final s = strings;
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (picked.isEmpty) return;
    final bytes = await picked.first.readAsBytes();
    if (!context.mounted) return;
    if (!await confirmDelete(context, s, body: s.t('restore_warn'))) return;
    if (!context.mounted) return;
    final password = await _askPassword(context, title: s.t('restore'));
    if (password == null || !context.mounted) return;
    try {
      await c.restoreBackup(utf8.decode(bytes), password, strings: s);
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(s.t('restore_done'))));
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(s.t('restore_failed'))));
      }
    }
  }
}
