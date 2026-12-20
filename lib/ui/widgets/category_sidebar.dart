import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/cinema_theme.dart';
import '../../data/models/media_models.dart';
import '../../providers/settings_provider.dart';
import 'parental_pin_dialog.dart';

class CategorySidebar extends ConsumerStatefulWidget {
  final List<CategoryItem> categories;
  final int totalCount;
  final String selectedCategoryId;
  final ValueChanged<String> onSelectCategory;
  final bool isMobileStrip;

  const CategorySidebar({
    super.key,
    required this.categories,
    required this.totalCount,
    required this.selectedCategoryId,
    required this.onSelectCategory,
    this.isMobileStrip = false,
  });

  @override
  ConsumerState<CategorySidebar> createState() => _CategorySidebarState();
}

class _CategorySidebarState extends ConsumerState<CategorySidebar> {
  String _query = '';

  Future<void> _handleTap(CategoryItem cat, bool isLocked) async {
    if (isLocked) {
      final unlocked = await showParentalPinDialog(context, ref);
      if (!unlocked) return;
    }
    widget.onSelectCategory(cat.id);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final parental = ref.watch(settingsProvider).parentalControl;
    final unlocked = ref.watch(parentalUnlockedProvider);
    final lockedSet = (parental.enabled && !unlocked)
        ? parental.lockedCategories.toSet()
        : <String>{};

    final allEntry = CategoryItem(
      id: 'all',
      name: s.t('app.allCategories'),
      kind: MediaKind.live,
      count: widget.totalCount,
    );

    final q = _query.trim().toLowerCase();
    final filtered = [
      allEntry,
      if (q.isEmpty)
        ...widget.categories
      else
        ...widget.categories.where((c) => c.name.toLowerCase().contains(q)),
    ];

    if (widget.isMobileStrip) {
      return SizedBox(
        height: 48,
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          itemCount: filtered.length,
          itemBuilder: (context, idx) {
            final cat = filtered[idx];
            final selected = cat.id == widget.selectedCategoryId;
            final isLocked = cat.id != 'all' && lockedSet.contains(cat.id);
            return Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(
                selected: selected,
                selectedColor: CinemaColors.accent,
                backgroundColor: CinemaColors.card,
                side: BorderSide(
                  color: selected ? CinemaColors.accent : CinemaColors.border,
                ),
                avatar: isLocked
                    ? const Icon(Icons.lock_rounded, size: 14, color: CinemaColors.gold)
                    : null,
                label: Text(
                  '${cat.name} (${cat.count})',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? Colors.white : CinemaColors.textPrimary,
                  ),
                ),
                onSelected: (_) => _handleTap(cat, isLocked),
              ),
            );
          },
        ),
      );
    }

    return Container(
      width: 235,
      decoration: const BoxDecoration(
        color: CinemaColors.panel,
        border: BorderDirectional(
          end: BorderSide(color: CinemaColors.border),
        ),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(10),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              style: const TextStyle(fontSize: 12),
              decoration: InputDecoration(
                hintText: s.t('live.categories'),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  size: 16,
                  color: CinemaColors.textMuted,
                ),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(8),
              itemCount: filtered.length,
              itemExtent: 42,
              itemBuilder: (context, index) {
                final cat = filtered[index];
                final selected = cat.id == widget.selectedCategoryId;
                final isLocked = cat.id != 'all' && lockedSet.contains(cat.id);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Material(
                    color: selected
                        ? CinemaColors.accent.withValues(alpha: 0.2)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _handleTap(cat, isLocked),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: selected
                                ? CinemaColors.accent.withValues(alpha: 0.55)
                                : Colors.transparent,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isLocked
                                  ? Icons.lock_rounded
                                  : Icons.folder_rounded,
                              size: 15,
                              color: isLocked
                                  ? CinemaColors.gold
                                  : (selected
                                      ? CinemaColors.accent
                                      : CinemaColors.textMuted),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                cat.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight:
                                      selected ? FontWeight.w700 : FontWeight.w500,
                                  color: selected
                                      ? Colors.white
                                      : CinemaColors.textPrimary,
                                ),
                              ),
                            ),
                            Text(
                              '${cat.count}',
                              style: const TextStyle(
                                fontSize: 10,
                                color: CinemaColors.textMuted,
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
      ),
    );
  }
}
