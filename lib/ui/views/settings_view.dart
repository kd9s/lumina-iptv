import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_constants.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/cinema_theme.dart';
import '../../core/utils/crypto_utils.dart';
import '../../data/models/user_state_models.dart';
import '../../providers/playlist_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/storage_provider.dart';
import '../widgets/cloud_sync_card.dart';

class SettingsView extends ConsumerStatefulWidget {
  const SettingsView({super.key});

  @override
  ConsumerState<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends ConsumerState<SettingsView> {
  late final TextEditingController _uaCtrl;
  final TextEditingController _pinCtrl = TextEditingController();
  String _catSearch = '';

  @override
  void initState() {
    super.initState();
    _uaCtrl = TextEditingController(text: ref.read(settingsProvider).userAgent);
  }

  @override
  void dispose() {
    _uaCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final catalog = ref.watch(playlistProvider).catalog;

    final allCats = catalog == null
        ? []
        : [
            ...catalog.liveCategories,
            ...catalog.movieCategories,
            ...catalog.seriesCategories,
          ];
    final q = _catSearch.trim().toLowerCase();
    final filteredCats = q.isEmpty
        ? allCats
        : allCats.where((c) => c.name.toLowerCase().contains(q)).toList();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              s.t('settings.title'),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 18),

            // 0. Cloud Sync Across Devices (Windows <-> iPhone/iPad) + Offline Backup
            const CloudSyncCard(),
            const SizedBox(height: 14),

            // 1. Language (Arabic RTL / English LTR)
            _sectionCard(
              icon: Icons.language_rounded,
              title: s.t('settings.general'),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.t('settings.language'),
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                        ),
                        Text(
                          s.t('settings.languageDesc'),
                          style: const TextStyle(
                            fontSize: 11,
                            color: CinemaColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('العربية (RTL)'),
                        selected: settings.language == 'ar',
                        selectedColor: CinemaColors.accent,
                        onSelected: (_) => notifier.setLanguage('ar'),
                      ),
                      ChoiceChip(
                        label: const Text('English (LTR)'),
                        selected: settings.language == 'en',
                        selectedColor: CinemaColors.accent,
                        onSelected: (_) => notifier.setLanguage('en'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // 2. Network & User-Agent
            _sectionCard(
              icon: Icons.wifi_rounded,
              title: s.t('settings.network'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.t('settings.userAgent'),
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    s.t('settings.userAgentDesc'),
                    style: const TextStyle(
                      fontSize: 11,
                      color: CinemaColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _uaCtrl,
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton(
                        onPressed: () {
                          final next = _uaCtrl.text.trim();
                          notifier.setUserAgent(
                            next.isEmpty ? AppConstants.defaultUserAgent : next,
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(s.t('app.save'))),
                          );
                        },
                        child: Text(s.t('app.save')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // 3. Playback Engine (libmpv) & Subtitles
            _sectionCard(
              icon: Icons.play_circle_outline_rounded,
              title: s.t('settings.playback'),
              child: Column(
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeThumbColor: CinemaColors.accent,
                    title: Text(
                      s.t('settings.hwAccel'),
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                    subtitle: Text(
                      s.t('settings.hwAccelDesc'),
                      style: const TextStyle(
                        fontSize: 11,
                        color: CinemaColors.textSecondary,
                      ),
                    ),
                    value: settings.hardwareAcceleration,
                    onChanged: notifier.setHardwareAcceleration,
                  ),
                  const Divider(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<AspectFitMode>(
                          initialValue: settings.defaultAspectFit,
                          decoration: InputDecoration(
                            labelText: s.t('settings.defaultFit'),
                          ),
                          dropdownColor: CinemaColors.panel,
                          items: [
                            DropdownMenuItem(
                              value: AspectFitMode.contain,
                              child: Text(s.t('player.fitContain')),
                            ),
                            DropdownMenuItem(
                              value: AspectFitMode.cover,
                              child: Text(s.t('player.fitCover')),
                            ),
                            DropdownMenuItem(
                              value: AspectFitMode.fill,
                              child: Text(s.t('player.fitFill')),
                            ),
                            DropdownMenuItem(
                              value: AspectFitMode.ratio16x9,
                              child: Text(s.t('player.fit169')),
                            ),
                            DropdownMenuItem(
                              value: AspectFitMode.ratio4x3,
                              child: Text(s.t('player.fit43')),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) notifier.setDefaultAspectFit(v);
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: settings.subtitleEncoding,
                          decoration: InputDecoration(
                            labelText: s.t('settings.defaultSubEncoding'),
                          ),
                          dropdownColor: CinemaColors.panel,
                          items: [
                            DropdownMenuItem(
                              value: 'auto',
                              child: Text(s.t('player.encodingAuto')),
                            ),
                            DropdownMenuItem(
                              value: 'utf-8',
                              child: Text(s.t('player.encodingUtf8')),
                            ),
                            DropdownMenuItem(
                              value: 'windows-1256',
                              child: Text(s.t('player.encodingWin1256')),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) notifier.setSubtitleEncoding(v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeThumbColor: CinemaColors.accent,
                    title: Text(
                      s.t('settings.autoPlayNext'),
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                    value: settings.autoPlayNextEpisode,
                    onChanged: notifier.setAutoPlayNext,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // 4. Parental Control (PIN)
            _sectionCard(
              icon: Icons.shield_rounded,
              title: s.t('settings.parental'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeThumbColor: CinemaColors.accent,
                    title: Text(
                      s.t('settings.enableParental'),
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                    value: settings.parentalControl.enabled,
                    onChanged: notifier.setParentalEnabled,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _pinCtrl,
                          obscureText: true,
                          keyboardType: TextInputType.number,
                          maxLength: 8,
                          decoration: InputDecoration(
                            labelText: s.t('settings.setPin'),
                            counterText: '',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton(
                        onPressed: () async {
                          if (_pinCtrl.text.trim().length < 4) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(s.t('settings.pinInvalid'))),
                            );
                            return;
                          }
                          await notifier.setParentalPin(_pinCtrl.text);
                          _pinCtrl.clear();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(s.t('settings.pinSaved'))),
                            );
                          }
                        },
                        child: Text(s.t('settings.savePin')),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${s.t('settings.lockedCategories')} (${settings.parentalControl.lockedCategories.length})',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                      ),
                      if (allCats.isNotEmpty)
                        TextButton.icon(
                          onPressed: () {
                            final adultIds = allCats
                                .where(
                                  (c) => AppConstants.adultCategoryKeywords.any(
                                    c.name.toLowerCase().contains,
                                  ),
                                )
                                .map((c) => c.id as String);
                            notifier.addLockedCategories(adultIds);
                          },
                          icon: const Icon(
                            Icons.auto_awesome_rounded,
                            size: 15,
                            color: CinemaColors.gold,
                          ),
                          label: Text(
                            s.t('settings.autoLockAdult'),
                            style: const TextStyle(fontSize: 11, color: CinemaColors.gold),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (allCats.isEmpty)
                    Text(
                      s.t('settings.noCategoriesLoaded'),
                      style: const TextStyle(
                        fontSize: 12,
                        color: CinemaColors.textMuted,
                      ),
                    )
                  else ...[
                    TextField(
                      onChanged: (v) => setState(() => _catSearch = v),
                      style: const TextStyle(fontSize: 12),
                      decoration: InputDecoration(
                        hintText: s.t('live.categories'),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 180,
                      child: ListView.builder(
                        itemCount: filteredCats.length.clamp(0, 200),
                        itemBuilder: (_, i) {
                          final cat = filteredCats[i];
                          final locked = settings.parentalControl.lockedCategories
                              .contains(cat.id);
                          return CheckboxListTile(
                            dense: true,
                            activeColor: CinemaColors.gold,
                            value: locked,
                            title: Text(
                              cat.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12),
                            ),
                            onChanged: (_) => notifier.toggleLockedCategory(cat.id),
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),

            // 5. Storage Cache
            _sectionCard(
              icon: Icons.storage_rounded,
              title: s.t('settings.storage'),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    s.t('settings.clearCache'),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final bytes =
                          await ref.read(localStorageProvider).clearAllCaches();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              s.t('settings.cacheCleared', {'size': formatBytes(bytes)}),
                            ),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.delete_sweep_rounded, size: 17),
                    label: Text(s.t('app.delete')),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionCard({
    required IconData icon,
    required String title,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: CinemaColors.panel,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: CinemaColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: CinemaColors.accent),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}
