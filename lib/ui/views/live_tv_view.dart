import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/cinema_theme.dart';
import '../../core/utils/crypto_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../data/models/media_models.dart';
import '../../data/services/epg_parser.dart';
import '../../providers/epg_provider.dart';
import '../../providers/navigation_provider.dart';
import '../../providers/playlist_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/user_data_provider.dart';
import '../player/lumina_player_screen.dart';
import '../widgets/category_sidebar.dart';

class LiveTvView extends ConsumerStatefulWidget {
  const LiveTvView({super.key});

  @override
  ConsumerState<LiveTvView> createState() => _LiveTvViewState();
}

class _LiveTvViewState extends ConsumerState<LiveTvView> {
  String _selectedCat = 'all';
  String _localSearch = '';

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final playlistState = ref.watch(playlistProvider);
    final catalog = playlistState.catalog;
    final epgData = ref.watch(epgProvider).data;
    final globalSearch = ref.watch(globalSearchProvider);
    final settings = ref.watch(settingsProvider);
    final unlocked = ref.watch(parentalUnlockedProvider);
    final favorites = ref.watch(favoritesProvider);

    if (catalog == null) {
      return Center(
        child: Text(
          s.t('app.noResults'),
          style: const TextStyle(color: CinemaColors.textMuted),
        ),
      );
    }

    final lockedSet = (settings.parentalControl.enabled && !unlocked)
        ? settings.parentalControl.lockedCategories.toSet()
        : <String>{};

    final favIds = favorites
        .where(
          (f) => f.profileId == playlistState.activeProfileId && f.kind == MediaKind.live,
        )
        .map((f) => f.itemId)
        .toSet();

    final q = (_localSearch.isNotEmpty ? _localSearch : globalSearch).trim().toLowerCase();
    final channels = catalog.liveChannels.where((ch) {
      if (lockedSet.contains(ch.categoryId)) return false;
      if (_selectedCat != 'all' && ch.categoryId != _selectedCat) return false;
      if (q.isNotEmpty &&
          !ch.name.toLowerCase().contains(q) &&
          !ch.categoryName.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile =
            PlatformUtils.screenClassForWidth(constraints.maxWidth) == ScreenClass.mobile;

        final listBody = Column(
          children: [
            // Toolbar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: const BoxDecoration(
                color: CinemaColors.surface,
                border: Border(bottom: BorderSide(color: CinemaColors.border)),
              ),
              child: Row(
                children: [
                  Text(
                    s.t('live.title'),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      s.t('app.channelsCount', {'count': channels.length}),
                      style: const TextStyle(
                        fontSize: 11,
                        color: CinemaColors.textSecondary,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (!isMobile)
                    SizedBox(
                      width: 220,
                      child: TextField(
                        onChanged: (v) => setState(() => _localSearch = v),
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
                ],
              ),
            ),
            if (isMobile)
              CategorySidebar(
                categories: catalog.liveCategories,
                totalCount: catalog.liveChannels.length,
                selectedCategoryId: _selectedCat,
                onSelectCategory: (id) => setState(() => _selectedCat = id),
                isMobileStrip: true,
              ),
            Expanded(
              child: channels.isEmpty
                  ? Center(
                      child: Text(
                        s.t('app.noResults'),
                        style: const TextStyle(color: CinemaColors.textMuted),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: channels.length,
                      itemExtent: 86,
                      itemBuilder: (context, index) {
                        final ch = channels[index];
                        final nowNext = EpgParser.getChannelNowNext(epgData, ch);
                        final isFav = favIds.contains(ch.id);

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Material(
                            color: CinemaColors.card,
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => LuminaPlayerScreen.open(
                                context,
                                media: PlayableMedia.fromLiveChannel(ch),
                                liveChannelContext: channels,
                              ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: CinemaColors.border),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 48,
                                      height: 48,
                                      decoration: BoxDecoration(
                                        color: Colors.black45,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: CinemaColors.border),
                                      ),
                                      padding: const EdgeInsets.all(5),
                                      child: ch.logo != null
                                          ? Image.network(
                                              ch.logo!,
                                              fit: BoxFit.contain,
                                              errorBuilder: (_, _, _) => const Icon(
                                                Icons.live_tv_rounded,
                                                color: CinemaColors.textMuted,
                                              ),
                                            )
                                          : const Icon(
                                              Icons.live_tv_rounded,
                                              color: CinemaColors.textMuted,
                                            ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  ch.name,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w700,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Container(
                                                padding: const EdgeInsets.symmetric(
                                                  horizontal: 6,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: Colors.white.withValues(alpha: 0.06),
                                                  borderRadius: BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  ch.categoryName,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 10,
                                                    color: CinemaColors.textSecondary,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 5),
                                          if (nowNext.current != null) ...[
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    nowNext.current!.title,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontSize: 11,
                                                      color: CinemaColors.textSecondary,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Text(
                                                  '${formatClockMs(nowNext.current!.startMs, settings.language)} · ${s.t('live.remaining', {'min': nowNext.remainingMinutes})}',
                                                  style: const TextStyle(
                                                    fontSize: 10,
                                                    color: CinemaColors.textMuted,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 4),
                                            ClipRRect(
                                              borderRadius: BorderRadius.circular(99),
                                              child: LinearProgressIndicator(
                                                value: nowNext.progressPercent / 100.0,
                                                minHeight: 3,
                                                backgroundColor: Colors.white12,
                                                color: CinemaColors.accent,
                                              ),
                                            ),
                                          ] else
                                            Text(
                                              s.t('live.noEpg'),
                                              style: const TextStyle(
                                                fontSize: 11,
                                                color: CinemaColors.textMuted,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    IconButton(
                                      onPressed: () => ref
                                          .read(favoritesProvider.notifier)
                                          .toggle(MediaKind.live, ch.id),
                                      icon: Icon(
                                        isFav
                                            ? Icons.favorite_rounded
                                            : Icons.favorite_border_rounded,
                                        color: isFav
                                            ? CinemaColors.accent
                                            : CinemaColors.textMuted,
                                        size: 20,
                                      ),
                                    ),
                                    const Icon(
                                      Icons.play_circle_fill_rounded,
                                      color: CinemaColors.accent,
                                      size: 28,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );

        if (isMobile) return listBody;

        return Row(
          children: [
            CategorySidebar(
              categories: catalog.liveCategories,
              totalCount: catalog.liveChannels.length,
              selectedCategoryId: _selectedCat,
              onSelectCategory: (id) => setState(() => _selectedCat = id),
            ),
            Expanded(child: listBody),
          ],
        );
      },
    );
  }
}
