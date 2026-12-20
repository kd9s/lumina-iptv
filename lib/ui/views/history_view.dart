import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/cinema_theme.dart';
import '../../core/utils/crypto_utils.dart';
import '../../data/models/media_models.dart';
import '../../providers/playlist_provider.dart';
import '../../providers/user_data_provider.dart';
import '../player/lumina_player_screen.dart';

class HistoryView extends ConsumerWidget {
  const HistoryView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    final playlistState = ref.watch(playlistProvider);
    final allHistory = ref.watch(watchHistoryProvider);
    final activeItems = allHistory
        .where((h) => h.profileId == playlistState.activeProfileId)
        .toList();
    final items = activeItems.isNotEmpty ? activeItems : allHistory;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              s.t('history.title'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            if (items.isNotEmpty)
              OutlinedButton.icon(
                onPressed: () => ref.read(watchHistoryProvider.notifier).clearAll(),
                icon: const Icon(Icons.delete_outline_rounded, size: 17),
                label: Text(s.t('history.clearAll')),
              ),
          ],
        ),
        const SizedBox(height: 18),
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 64),
            child: Column(
              children: [
                const Icon(
                  Icons.history_rounded,
                  size: 48,
                  color: CinemaColors.textMuted,
                ),
                const SizedBox(height: 12),
                Text(
                  s.t('history.empty'),
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 4),
                Text(
                  s.t('history.emptyHint'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    color: CinemaColors.textSecondary,
                  ),
                ),
              ],
            ),
          )
        else
          ...items.map((item) {
            return Card(
              color: CinemaColors.card,
              margin: const EdgeInsets.only(bottom: 10),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => LuminaPlayerScreen.open(
                  context,
                  media: PlayableMedia(
                    id: item.itemId,
                    kind: item.kind,
                    title: item.title,
                    subtitle: item.subtitle,
                    poster: item.poster,
                    url: item.url,
                    fallbackUrl: item.fallbackUrl,
                    resumeSeconds:
                        item.kind != PlayableKind.live ? item.currentSeconds : 0,
                    categoryName: item.categoryName,
                    tvgId: item.tvgId,
                    epgChannelId: item.epgChannelId,
                    streamId: item.streamId,
                    userAgent: item.userAgent,
                    referer: item.referer,
                  ),
                  liveChannelContext: item.kind == PlayableKind.live
                      ? (playlistState.catalog?.liveChannels ?? const [])
                      : const [],
                ),
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(
                        item.kind == PlayableKind.live
                            ? Icons.live_tv_rounded
                            : item.kind == PlayableKind.movie
                                ? Icons.movie_rounded
                                : Icons.video_library_rounded,
                        color: CinemaColors.accent,
                      ),
                      title: Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                      subtitle: Text(
                        item.categoryName ?? item.subtitle ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11),
                      ),
                      trailing: item.kind != PlayableKind.live && item.currentSeconds > 5
                          ? Text(
                              '${formatDurationSeconds(item.currentSeconds)}${item.durationSeconds > 0 ? ' / ${formatDurationSeconds(item.durationSeconds)}' : ''}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: CinemaColors.gold,
                                fontWeight: FontWeight.w700,
                              ),
                            )
                          : const Icon(
                              Icons.play_circle_fill_rounded,
                              color: CinemaColors.accent,
                            ),
                    ),
                    if (item.progressRatio > 0)
                      LinearProgressIndicator(
                        value: item.progressRatio,
                        minHeight: 3,
                        backgroundColor: Colors.white12,
                        color: CinemaColors.accent,
                      ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}
