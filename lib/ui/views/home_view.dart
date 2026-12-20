import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/cinema_theme.dart';
import '../../core/utils/crypto_utils.dart';
import '../../data/models/media_models.dart';
import '../../providers/navigation_provider.dart';
import '../../providers/playlist_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/user_data_provider.dart';
import '../player/lumina_player_screen.dart';

class HomeView extends ConsumerWidget {
  const HomeView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    final playlistState = ref.watch(playlistProvider);
    final settings = ref.watch(settingsProvider);
    final parentalUnlocked = ref.watch(parentalUnlockedProvider);
    final globalSearch = ref.watch(globalSearchProvider).trim().toLowerCase();
    final allHistory = ref.watch(watchHistoryProvider);
    final activeHistory = allHistory
        .where((h) => h.profileId == playlistState.activeProfileId)
        .toList();
    // Show active profile's history, falling back to any synced history so watched movies always show up
    final history = (activeHistory.isNotEmpty ? activeHistory : allHistory)
        .take(12)
        .toList();
    final favorites = ref
        .watch(favoritesProvider)
        .where((f) => f.profileId == playlistState.activeProfileId)
        .toList();

    final profile = playlistState.activeProfile;
    final catalog = playlistState.catalog;

    if (profile == null || catalog == null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Container(
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [CinemaColors.card, CinemaColors.surface],
                ),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: CinemaColors.borderStrong),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [CinemaColors.accentHover, Color(0xFF9F1239)],
                      ),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Icon(
                      Icons.live_tv_rounded,
                      color: Colors.white,
                      size: 34,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    s.t('home.welcomeTitle'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    s.t('home.welcomeSubtitle'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      color: CinemaColors.textSecondary,
                      height: 1.6,
                    ),
                  ),
                  const SizedBox(height: 26),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    alignment: WrapAlignment.center,
                    children: [
                      ElevatedButton.icon(
                        onPressed: () => ref
                            .read(activeTabProvider.notifier)
                            .state = NavTab.playlists,
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text(s.t('home.addPlaylistBtn')),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          await ref
                              .read(playlistProvider.notifier)
                              .loadDemoPlaylist();
                          ref.read(activeTabProvider.notifier).state = NavTab.live;
                        },
                        icon: const Icon(
                          Icons.auto_awesome_rounded,
                          size: 18,
                          color: CinemaColors.gold,
                        ),
                        label: Text(s.t('home.loadDemoBtn')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final lockedSet =
        (settings.parentalControl.enabled && !parentalUnlocked)
            ? settings.parentalControl.lockedCategories.toSet()
            : <String>{};

    final favLiveIds = favorites
        .where((f) => f.kind == MediaKind.live)
        .map((f) => f.itemId)
        .toSet();
    final favChannels = catalog.liveChannels
        .where((c) => favLiveIds.contains(c.id))
        .take(8)
        .toList();

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        // Instant Cross-Section Search Results
        if (globalSearch.isNotEmpty) ...[
          _buildSearchResults(context, ref, s, catalog, globalSearch, lockedSet),
          const SizedBox(height: 20),
        ],

        // Active Profile & Stats Hero Banner
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [CinemaColors.card, CinemaColors.panel, CinemaColors.surface],
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: CinemaColors.borderStrong),
          ),
          child: Wrap(
            spacing: 20,
            runSpacing: 16,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: CinemaColors.emerald.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(
                        color: CinemaColors.emerald.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      '${s.t('home.activeProfile')}: ${profile.name}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: CinemaColors.emerald,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    s.t('app.name'),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    s.t('app.tagline'),
                    style: const TextStyle(
                      fontSize: 12,
                      color: CinemaColors.textSecondary,
                    ),
                  ),
                  if (profile.accountInfo != null) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 14,
                      runSpacing: 6,
                      children: [
                        Text(
                          '${s.t('home.status')}: ${profile.accountInfo!.status}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: CinemaColors.emerald,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${s.t('home.expiryDate')}: ${formatExpDate(profile.accountInfo!.expDate, settings.language)}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: CinemaColors.textSecondary,
                          ),
                        ),
                        if (profile.accountInfo!.maxConnections != null)
                          Text(
                            '${s.t('home.connections')}: ${profile.accountInfo!.activeCons ?? '0'}/${profile.accountInfo!.maxConnections}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: CinemaColors.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _statCard(
                    icon: Icons.live_tv_rounded,
                    color: CinemaColors.accent,
                    count: catalog.liveChannels.length,
                    label: s.t('nav.live'),
                    onTap: () =>
                        ref.read(activeTabProvider.notifier).state = NavTab.live,
                  ),
                  _statCard(
                    icon: Icons.movie_rounded,
                    color: CinemaColors.gold,
                    count: catalog.movies.length,
                    label: s.t('nav.movies'),
                    onTap: () =>
                        ref.read(activeTabProvider.notifier).state = NavTab.movies,
                  ),
                  _statCard(
                    icon: Icons.video_library_rounded,
                    color: CinemaColors.sky,
                    count: catalog.series.length,
                    label: s.t('nav.series'),
                    onTap: () =>
                        ref.read(activeTabProvider.notifier).state = NavTab.series,
                  ),
                ],
              ),
            ],
          ),
        ),

        // Continue Watching Carousel
        if (history.isNotEmpty) ...[
          const SizedBox(height: 26),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                s.t('home.continueWatching'),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              TextButton(
                onPressed: () =>
                    ref.read(activeTabProvider.notifier).state = NavTab.history,
                child: Text(s.t('home.seeAll')),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 165,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: history.length,
              itemBuilder: (context, idx) {
                final item = history[idx];
                return Padding(
                  padding: const EdgeInsetsDirectional.only(end: 12),
                  child: SizedBox(
                    width: 220,
                    child: Material(
                      color: CinemaColors.card,
                      borderRadius: BorderRadius.circular(16),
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
                            resumeSeconds: item.kind != PlayableKind.live
                                ? item.currentSeconds
                                : 0,
                            categoryName: item.categoryName,
                            tvgId: item.tvgId,
                            epgChannelId: item.epgChannelId,
                            streamId: item.streamId,
                            userAgent: item.userAgent,
                            referer: item.referer,
                          ),
                          liveChannelContext: item.kind == PlayableKind.live
                              ? catalog.liveChannels
                              : const [],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  if (item.poster != null)
                                    Image.network(
                                      item.poster!,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => const Center(
                                        child: Icon(
                                          Icons.live_tv_rounded,
                                          color: CinemaColors.textMuted,
                                        ),
                                      ),
                                    )
                                  else
                                    const Center(
                                      child: Icon(
                                        Icons.live_tv_rounded,
                                        color: CinemaColors.textMuted,
                                      ),
                                    ),
                                  Container(
                                    color: Colors.black38,
                                    alignment: Alignment.center,
                                    child: const Icon(
                                      Icons.play_circle_fill_rounded,
                                      size: 40,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (item.progressRatio > 0)
                              LinearProgressIndicator(
                                value: item.progressRatio,
                                minHeight: 3,
                                backgroundColor: Colors.white12,
                                color: CinemaColors.accent,
                              ),
                            Padding(
                              padding: const EdgeInsets.all(10),
                              child: Text(
                                item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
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

        // Quick Favorites
        if (favChannels.isNotEmpty) ...[
          const SizedBox(height: 26),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                s.t('home.yourFavorites'),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              TextButton(
                onPressed: () =>
                    ref.read(activeTabProvider.notifier).state = NavTab.favorites,
                child: Text(s.t('home.seeAll')),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: favChannels
                .map(
                  (ch) => ActionChip(
                    backgroundColor: CinemaColors.card,
                    side: const BorderSide(color: CinemaColors.border),
                    avatar: const Icon(
                      Icons.live_tv_rounded,
                      size: 16,
                      color: CinemaColors.accent,
                    ),
                    label: Text(
                      ch.name,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    onPressed: () => LuminaPlayerScreen.open(
                      context,
                      media: PlayableMedia.fromLiveChannel(ch),
                      liveChannelContext: catalog.liveChannels,
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ],
    );
  }

  Widget _statCard({
    required IconData icon,
    required Color color,
    required int count,
    required String label,
    required VoidCallback onTap,
  }) {
    return Material(
      color: CinemaColors.bg.withValues(alpha: 0.7),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          width: 112,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: CinemaColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(height: 8),
              Text(
                '$count',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  color: CinemaColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchResults(
    BuildContext context,
    WidgetRef ref,
    AppStrings s,
    PlaylistCatalog catalog,
    String q,
    Set<String> lockedSet,
  ) {
    final live = catalog.liveChannels
        .where((c) => !lockedSet.contains(c.categoryId) && c.name.toLowerCase().contains(q))
        .take(8)
        .toList();
    final movies = catalog.movies
        .where((m) => !lockedSet.contains(m.categoryId) && m.name.toLowerCase().contains(q))
        .take(8)
        .toList();
    final series = catalog.series
        .where((sr) => !lockedSet.contains(sr.categoryId) && sr.name.toLowerCase().contains(q))
        .take(8)
        .toList();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CinemaColors.panel,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: CinemaColors.accent.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '"$q" (${live.length + movies.length + series.length})',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
          ),
          const SizedBox(height: 10),
          if (live.isEmpty && movies.isEmpty && series.isEmpty)
            Text(
              s.t('app.noResults'),
              style: const TextStyle(color: CinemaColors.textSecondary, fontSize: 12),
            ),
          if (live.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: live
                  .map(
                    (ch) => ActionChip(
                      avatar: const Icon(Icons.live_tv_rounded, size: 15, color: CinemaColors.accent),
                      label: Text(ch.name, style: const TextStyle(fontSize: 12)),
                      onPressed: () => LuminaPlayerScreen.open(
                        context,
                        media: PlayableMedia.fromLiveChannel(ch),
                        liveChannelContext: catalog.liveChannels,
                      ),
                    ),
                  )
                  .toList(),
            ),
          if (movies.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: movies
                  .map(
                    (m) => ActionChip(
                      avatar: const Icon(Icons.movie_rounded, size: 15, color: CinemaColors.gold),
                      label: Text(m.name, style: const TextStyle(fontSize: 12)),
                      onPressed: () => LuminaPlayerScreen.open(
                        context,
                        media: PlayableMedia(
                          id: m.id,
                          kind: PlayableKind.movie,
                          title: m.name,
                          subtitle: m.categoryName,
                          poster: m.poster,
                          url: m.url,
                          categoryName: m.categoryName,
                          userAgent: m.userAgent,
                          referer: m.referer,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
          if (series.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: series
                  .map(
                    (sr) => ActionChip(
                      avatar: const Icon(Icons.video_library_rounded, size: 15, color: CinemaColors.sky),
                      label: Text(sr.name, style: const TextStyle(fontSize: 12)),
                      onPressed: () =>
                          ref.read(activeTabProvider.notifier).state = NavTab.series,
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }
}
