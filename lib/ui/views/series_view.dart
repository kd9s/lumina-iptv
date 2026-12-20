import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/cinema_theme.dart';
import '../../core/utils/crypto_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../data/models/media_models.dart';
import '../../data/models/playlist_profile.dart';
import '../../data/services/xtream_client.dart';
import '../../providers/navigation_provider.dart';
import '../../providers/playlist_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/user_data_provider.dart';
import '../player/lumina_player_screen.dart';
import '../widgets/category_sidebar.dart';
import '../widgets/media_poster_card.dart';

class SeriesView extends ConsumerStatefulWidget {
  const SeriesView({super.key});

  @override
  ConsumerState<SeriesView> createState() => _SeriesViewState();
}

class _SeriesViewState extends ConsumerState<SeriesView> {
  String _selectedCat = 'all';
  String _localSearch = '';
  SeriesItem? _selectedSeries;

  @override
  Widget build(BuildContext context) {
    if (_selectedSeries != null) {
      return _SeriesDetailView(
        series: _selectedSeries!,
        onBack: () => setState(() => _selectedSeries = null),
      );
    }

    final s = AppStrings.of(context);
    final playlistState = ref.watch(playlistProvider);
    final catalog = playlistState.catalog;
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
          (f) => f.profileId == playlistState.activeProfileId && f.kind == MediaKind.series,
        )
        .map((f) => f.itemId)
        .toSet();

    final q = (_localSearch.isNotEmpty ? _localSearch : globalSearch).trim().toLowerCase();
    final items = catalog.series.where((sr) {
      if (lockedSet.contains(sr.categoryId)) return false;
      if (_selectedCat != 'all' && sr.categoryId != _selectedCat) return false;
      if (q.isNotEmpty &&
          !sr.name.toLowerCase().contains(q) &&
          !sr.categoryName.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile =
            PlatformUtils.screenClassForWidth(constraints.maxWidth) == ScreenClass.mobile;
        final gridWidth = isMobile ? constraints.maxWidth : constraints.maxWidth - 235;
        final cols = PlatformUtils.posterGridColumns(gridWidth);

        final body = Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: const BoxDecoration(
                color: CinemaColors.surface,
                border: Border(bottom: BorderSide(color: CinemaColors.border)),
              ),
              child: Row(
                children: [
                  Text(
                    s.t('series.title'),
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
                      s.t('app.seriesCount', {'count': items.length}),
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
                          hintText: s.t('app.searchPlaceholder'),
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
                categories: catalog.seriesCategories,
                totalCount: catalog.series.length,
                selectedCategoryId: _selectedCat,
                onSelectCategory: (id) => setState(() => _selectedCat = id),
                isMobileStrip: true,
              ),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Text(
                        s.t('app.noResults'),
                        style: const TextStyle(color: CinemaColors.textMuted),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.all(14),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                        childAspectRatio: 0.64,
                      ),
                      itemCount: items.length,
                      itemBuilder: (context, index) {
                        final sr = items[index];
                        return MediaPosterCard(
                          title: sr.name,
                          subtitle: sr.year != null
                              ? '${sr.year} · ${sr.categoryName}'
                              : sr.categoryName,
                          imageUrl: sr.poster,
                          rating: sr.rating,
                          isFavorite: favIds.contains(sr.id),
                          fallbackIcon: Icons.video_library_rounded,
                          onToggleFavorite: () => ref
                              .read(favoritesProvider.notifier)
                              .toggle(MediaKind.series, sr.id),
                          onTap: () => setState(() => _selectedSeries = sr),
                        );
                      },
                    ),
            ),
          ],
        );

        if (isMobile) return body;
        return Row(
          children: [
            CategorySidebar(
              categories: catalog.seriesCategories,
              totalCount: catalog.series.length,
              selectedCategoryId: _selectedCat,
              onSelectCategory: (id) => setState(() => _selectedCat = id),
            ),
            Expanded(child: body),
          ],
        );
      },
    );
  }
}

class _SeriesDetailView extends ConsumerStatefulWidget {
  final SeriesItem series;
  final VoidCallback onBack;

  const _SeriesDetailView({required this.series, required this.onBack});

  @override
  ConsumerState<_SeriesDetailView> createState() => _SeriesDetailViewState();
}

class _SeriesDetailViewState extends ConsumerState<_SeriesDetailView> {
  List<SeriesSeason> _seasons = const [];
  bool _loading = false;
  int _activeSeasonNum = 1;

  @override
  void initState() {
    super.initState();
    _loadSeasons();
  }

  Future<void> _loadSeasons() async {
    if (widget.series.seasons != null && widget.series.seasons!.isNotEmpty) {
      setState(() {
        _seasons = widget.series.seasons!;
        _activeSeasonNum = _seasons.first.seasonNumber;
      });
      return;
    }

    final profile = ref.read(playlistProvider).activeProfile;
    if (profile == null ||
        profile.type != PlaylistType.xtream ||
        widget.series.seriesId == null) {
      return;
    }

    setState(() => _loading = true);
    try {
      final fetched = await XtreamClient.fetchSeriesSeasons(
        profile,
        widget.series.seriesId!,
        ref.read(settingsProvider).userAgent,
      );
      if (mounted) {
        setState(() {
          _seasons = fetched;
          if (fetched.isNotEmpty) _activeSeasonNum = fetched.first.seasonNumber;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  PlayableMedia _buildPlayableEpisode(
    List<SeriesEpisode> eps,
    int index,
    Map<String, int> resumeMap,
  ) {
    final ep = eps[index];
    return PlayableMedia(
      id: ep.id,
      kind: PlayableKind.episode,
      title:
          '${widget.series.name} · S${ep.seasonNumber.toString().padLeft(2, '0')}E${ep.episodeNum.toString().padLeft(2, '0')}',
      subtitle: ep.title,
      poster: ep.poster ?? widget.series.poster,
      url: ep.url,
      categoryName: widget.series.categoryName,
      seriesId: widget.series.id,
      seasonNumber: ep.seasonNumber,
      episodeNumber: ep.episodeNum,
      resumeSeconds: resumeMap[ep.id] ?? 0,
      userAgent: ep.userAgent,
      referer: ep.referer,
      nextEpisode: index + 1 < eps.length
          ? _buildPlayableEpisode(eps, index + 1, resumeMap)
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final activeProfileId = ref.watch(playlistProvider).activeProfileId;
    final history = ref.watch(watchHistoryProvider);
    final favorites = ref.watch(favoritesProvider);

    final isFav = favorites.any(
      (f) =>
          f.profileId == activeProfileId &&
          f.kind == MediaKind.series &&
          f.itemId == widget.series.id,
    );

    final resumeMap = <String, int>{};
    final progressMap = <String, double>{};
    for (final h in history) {
      if (h.profileId == activeProfileId && h.kind == PlayableKind.episode) {
        resumeMap[h.itemId] = h.currentSeconds;
        progressMap[h.itemId] = h.progressRatio;
      }
    }

    final currentSeason = _seasons.isEmpty
        ? null
        : _seasons.firstWhere(
            (se) => se.seasonNumber == _activeSeasonNum,
            orElse: () => _seasons.first,
          );

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: widget.onBack,
              icon: const Icon(Icons.arrow_back_rounded, size: 17),
              label: Text(s.t('app.back')),
            ),
            const Spacer(),
            IconButton(
              onPressed: () => ref
                  .read(favoritesProvider.notifier)
                  .toggle(MediaKind.series, widget.series.id),
              style: IconButton.styleFrom(
                backgroundColor: isFav
                    ? CinemaColors.accent.withValues(alpha: 0.2)
                    : Colors.white10,
              ),
              icon: Icon(
                isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                color: isFav ? CinemaColors.accent : Colors.white,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: CinemaColors.panel,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: CinemaColors.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.series.poster != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.network(
                    widget.series.poster!,
                    width: 115,
                    height: 165,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.series.name,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 10,
                      children: [
                        if (widget.series.rating != null)
                          Text(
                            '★ ${widget.series.rating}',
                            style: const TextStyle(
                              color: CinemaColors.gold,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        if (widget.series.year != null)
                          Text(
                            widget.series.year!,
                            style: const TextStyle(
                              color: CinemaColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        Text(
                          widget.series.genre ?? widget.series.categoryName,
                          style: const TextStyle(
                            color: CinemaColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      (widget.series.plot != null && widget.series.plot!.isNotEmpty)
                          ? widget.series.plot!
                          : s.t('movies.noPlot'),
                      style: const TextStyle(
                        fontSize: 12,
                        color: CinemaColors.textSecondary,
                        height: 1.6,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        if (_loading)
          Padding(
            padding: const EdgeInsets.all(32),
            child: Center(
              child: Column(
                children: [
                  const CircularProgressIndicator(color: CinemaColors.accent),
                  const SizedBox(height: 12),
                  Text(s.t('series.loadingEpisodes')),
                ],
              ),
            ),
          )
        else if (_seasons.isEmpty)
          Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                s.t('series.noEpisodes'),
                style: const TextStyle(color: CinemaColors.textMuted),
              ),
            ),
          )
        else ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _seasons
                .map(
                  (se) => ChoiceChip(
                    selected: se.seasonNumber == currentSeason?.seasonNumber,
                    selectedColor: CinemaColors.accent,
                    label: Text(
                      '${s.t('series.seasonLabel', {'num': se.seasonNumber})} (${se.episodes.length})',
                    ),
                    onSelected: (_) =>
                        setState(() => _activeSeasonNum = se.seasonNumber),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 16),
          ...List.generate(currentSeason?.episodes.length ?? 0, (idx) {
            final ep = currentSeason!.episodes[idx];
            final pct = progressMap[ep.id] ?? 0;
            final resumeSec = resumeMap[ep.id] ?? 0;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: CinemaColors.card,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => LuminaPlayerScreen.open(
                    context,
                    media: _buildPlayableEpisode(
                      currentSeason.episodes,
                      idx,
                      resumeMap,
                    ),
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: CinemaColors.border),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 96,
                          height: 60,
                          decoration: BoxDecoration(
                            color: Colors.black45,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if ((ep.poster ?? widget.series.poster) != null)
                                Image.network(
                                  (ep.poster ?? widget.series.poster)!,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => const Icon(
                                    Icons.play_arrow_rounded,
                                    color: CinemaColors.textMuted,
                                  ),
                                ),
                              Container(
                                color: Colors.black38,
                                alignment: Alignment.center,
                                child: const Icon(
                                  Icons.play_circle_fill_rounded,
                                  color: Colors.white,
                                  size: 28,
                                ),
                              ),
                              if (pct > 0)
                                Positioned(
                                  left: 0,
                                  right: 0,
                                  bottom: 0,
                                  child: LinearProgressIndicator(
                                    value: pct,
                                    minHeight: 3,
                                    color: CinemaColors.accent,
                                    backgroundColor: Colors.white24,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    s.t('series.episodeLabel', {'num': ep.episodeNum}),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: CinemaColors.accent,
                                    ),
                                  ),
                                  if (ep.duration != null) ...[
                                    const SizedBox(width: 8),
                                    Text(
                                      ep.duration!,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: CinemaColors.textMuted,
                                      ),
                                    ),
                                  ],
                                  if (resumeSec > 10) ...[
                                    const SizedBox(width: 8),
                                    Text(
                                      formatDurationSeconds(resumeSec),
                                      style: const TextStyle(
                                        fontSize: 10,
                                        color: CinemaColors.gold,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                ep.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (ep.plot != null && ep.plot!.isNotEmpty)
                                Text(
                                  ep.plot!,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: CinemaColors.textSecondary,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        ],
      ],
    );
  }
}
