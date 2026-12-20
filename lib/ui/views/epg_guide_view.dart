import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/cinema_theme.dart';
import '../../core/utils/crypto_utils.dart';
import '../../data/models/epg_models.dart';
import '../../data/models/media_models.dart';
import '../../data/services/epg_parser.dart';
import '../../providers/epg_provider.dart';
import '../../providers/playlist_provider.dart';
import '../../providers/settings_provider.dart';
import '../player/lumina_player_screen.dart';

class EpgGuideView extends ConsumerStatefulWidget {
  const EpgGuideView({super.key});

  @override
  ConsumerState<EpgGuideView> createState() => _EpgGuideViewState();
}

class _EpgGuideViewState extends ConsumerState<EpgGuideView> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final catalog = ref.watch(playlistProvider).catalog;
    final epgState = ref.watch(epgProvider);
    final settings = ref.watch(settingsProvider);
    final unlocked = ref.watch(parentalUnlockedProvider);

    final lockedSet = (settings.parentalControl.enabled && !unlocked)
        ? settings.parentalControl.lockedCategories.toSet()
        : <String>{};

    final now = DateTime.now().millisecondsSinceEpoch;
    final q = _query.trim().toLowerCase();

    final rows = <(LiveChannel, NowNextInfo, List<EpgProgram>)>[];
    if (catalog != null && epgState.data != null && !epgState.data!.isEmpty) {
      for (final ch in catalog.liveChannels) {
        if (lockedSet.contains(ch.categoryId)) continue;
        final upcoming = EpgParser.getProgramsForChannel(
          epgState.data,
          epgChannelId: ch.epgChannelId,
          tvgId: ch.tvgId,
          tvgName: ch.tvgName,
          name: ch.name,
        ).where((p) => p.stopMs > now).take(5).toList();

        if (upcoming.isEmpty) continue;
        if (q.isNotEmpty &&
            !ch.name.toLowerCase().contains(q) &&
            !upcoming.any((p) => p.title.toLowerCase().contains(q))) {
          continue;
        }
        rows.add((ch, EpgParser.getChannelNowNext(epgState.data, ch, nowMs: now), upcoming));
      }
    }

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: const BoxDecoration(
            color: CinemaColors.surface,
            border: Border(bottom: BorderSide(color: CinemaColors.border)),
          ),
          child: Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.t('epg.title'),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    s.t('epg.subtitle'),
                    style: const TextStyle(
                      fontSize: 11,
                      color: CinemaColors.textSecondary,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 210,
                    child: TextField(
                      onChanged: (v) => setState(() => _query = v),
                      style: const TextStyle(fontSize: 12),
                      decoration: InputDecoration(
                        hintText: s.t('epg.searchChannel'),
                        prefixIcon: const Icon(Icons.search_rounded, size: 16),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    onPressed: epgState.isLoading
                        ? null
                        : () => ref.read(epgProvider.notifier).syncEpg(),
                    icon: epgState.isLoading
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.refresh_rounded, size: 17),
                    label: Text(
                      epgState.isLoading ? s.t('epg.syncing') : s.t('epg.syncNow'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: (epgState.data == null || epgState.data!.isEmpty)
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.calendar_month_rounded,
                          size: 48,
                          color: CinemaColors.textMuted,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          s.t('epg.noEpgTitle'),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          s.t('epg.noEpgDesc'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12,
                            color: CinemaColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : rows.isEmpty
                  ? Center(
                      child: Text(
                        s.t('app.noResults'),
                        style: const TextStyle(color: CinemaColors.textMuted),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(14),
                      itemCount: rows.length,
                      itemExtent: 126,
                      itemBuilder: (context, idx) {
                        final (ch, nowNext, upcoming) = rows[idx];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: CinemaColors.card,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: CinemaColors.border),
                            ),
                            child: Row(
                              children: [
                                InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: () => LuminaPlayerScreen.open(
                                    context,
                                    media: PlayableMedia.fromLiveChannel(ch),
                                    liveChannelContext: catalog!.liveChannels,
                                  ),
                                  child: Container(
                                    width: 170,
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: CinemaColors.panel,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.live_tv_rounded,
                                          size: 20,
                                          color: CinemaColors.accent,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Column(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                ch.name,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              Text(
                                                ch.categoryName,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 10,
                                                  color: CinemaColors.textMuted,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: ListView.builder(
                                    scrollDirection: Axis.horizontal,
                                    itemCount: upcoming.length,
                                    itemBuilder: (_, pIdx) {
                                      final prog = upcoming[pIdx];
                                      final isCurrent = nowNext.current?.id == prog.id;
                                      return Container(
                                        width: 230,
                                        margin: const EdgeInsetsDirectional.only(end: 8),
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: isCurrent
                                              ? CinemaColors.accent.withValues(alpha: 0.16)
                                              : CinemaColors.panel,
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(
                                            color: isCurrent
                                                ? CinemaColors.accent.withValues(alpha: 0.5)
                                                : CinemaColors.border,
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.spaceBetween,
                                              children: [
                                                Container(
                                                  padding: const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 2,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: isCurrent
                                                        ? CinemaColors.accent
                                                        : Colors.white10,
                                                    borderRadius: BorderRadius.circular(5),
                                                  ),
                                                  child: Text(
                                                    isCurrent
                                                        ? s.t('epg.now')
                                                        : s.t('epg.upcoming'),
                                                    style: const TextStyle(
                                                      fontSize: 9,
                                                      fontWeight: FontWeight.w800,
                                                      color: Colors.white,
                                                    ),
                                                  ),
                                                ),
                                                Text(
                                                  '${formatClockMs(prog.startMs, settings.language)}–${formatClockMs(prog.stopMs, settings.language)}',
                                                  style: const TextStyle(
                                                    fontSize: 10,
                                                    color: CinemaColors.textSecondary,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            Text(
                                              prog.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            if (isCurrent)
                                              ClipRRect(
                                                borderRadius: BorderRadius.circular(99),
                                                child: LinearProgressIndicator(
                                                  value: nowNext.progressPercent / 100.0,
                                                  minHeight: 3,
                                                  backgroundColor: Colors.white12,
                                                  color: CinemaColors.accent,
                                                ),
                                              )
                                            else
                                              Text(
                                                prog.description ?? '',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 10,
                                                  color: CinemaColors.textMuted,
                                                ),
                                              ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}
