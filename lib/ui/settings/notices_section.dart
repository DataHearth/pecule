import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/news.dart';
import '../../app/notices.dart';
import '../../app/preferences.dart';
import '../../l10n/l10n.dart';
import 'settings_widgets.dart';

/// What the app notifies of, on this device.
class NoticesSection extends ConsumerStatefulWidget {
  const NoticesSection({super.key});

  @override
  ConsumerState<NoticesSection> createState() => _NoticesSectionState();
}

class _NoticesSectionState extends ConsumerState<NoticesSection> {
  late final AppLifecycleListener _lifecycle;
  var _allowed = true;

  /// See [Notices.syncAllowed].
  bool? _sync;

  Notices get _notices => ref.read(noticesProvider)!;

  @override
  void initState() {
    super.initState();
    _read();
    // Back from the settings of the system, where it may have changed.
    _lifecycle = AppLifecycleListener(onResume: _read);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _read() async {
    final allowed = await _notices.allowed();
    final sync = await _notices.syncAllowed();
    if (!mounted) return;
    setState(() {
      _allowed = allowed;
      _sync = sync;
    });
  }

  Future<void> _set(String key, bool on) async {
    await ref.read(preferencesProvider.notifier).set(key, '$on');
    if (!on || !mounted) return;
    final allowed = await ref.read(newsProvider).ask();
    if (mounted) setState(() => _allowed = allowed);
  }

  /// Asks from the app the first time, then through the settings of the
  /// system, which may no longer show the question.
  Future<void> _allow() async {
    if (ref.read(prefsProvider).noticesAsked) return _notices.openSettings();
    final allowed = await ref.read(newsProvider).ask();
    if (mounted) setState(() => _allowed = allowed);
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(prefsProvider);
    final what = SettingsBlock(
      title: l10n.noticesWhat,
      note: _notices.looksWhenClosed
          ? l10n.noticesWhenClosed
          : l10n.noticesWhenOpen,
      children: [
        if (!_allowed)
          SettingRow(
            label: l10n.noticesBlocked,
            warning: l10n.noticesBlockedDesc,
            trailing: RowButton(
              label: l10n.noticesAllow,
              tone: ButtonTone.accent,
              onTap: _allow,
            ),
          ),
        ToggleRow(
          label: l10n.commonToReview,
          description: l10n.noticesReviewDesc,
          value: prefs.noticesReview,
          onChanged: (on) => _set('notices_review', on),
        ),
        ToggleRow(
          label: l10n.noticesBanks,
          description: l10n.noticesBanksDesc,
          value: prefs.noticesBanks,
          onChanged: (on) => _set('notices_banks', on),
        ),
      ],
    );
    final sync = _sync;
    // Blocked with all the others, it has nothing of its own to set.
    if (sync == null || !_allowed) return what;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 20,
      children: [
        what,
        SettingsBlock(
          title: l10n.settingsSync,
          note: l10n.noticesSyncNote,
          children: [
            SettingRow(
              label: l10n.syncBackgroundChannel,
              description: sync ? l10n.noticesSyncDesc : l10n.noticesSyncHidden,
              trailing: RowButton(
                label: sync ? l10n.commonHide : l10n.commonShow,
                semanticLabel: l10n.commonLabelValue(
                  l10n.syncBackgroundChannel,
                  sync ? l10n.commonHide : l10n.commonShow,
                ),
                onTap: _notices.openSyncSettings,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
