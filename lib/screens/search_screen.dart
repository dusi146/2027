import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../models/journal_models.dart';
import '../services/journal_repository.dart';
import '../theme/duvansi_theme.dart';
import '../widgets/motion.dart';
import '../widgets/photo_art.dart';
import 'day_detail_screen.dart';

/// Fast Vietnamese diacritics-insensitive keyword search across notes, tags, locations,
/// moods, Fujifilm/film filters, dates, Live Photos, and Videos.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, required this.repository});

  final JournalRepository repository;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _ctrl = TextEditingController();
  final FocusNode _focus = FocusNode();
  String _query = '';
  String _mediaFilter = 'all';
  MoodType? _moodFilter;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final vibe = DuvansiVibe.byId(widget.repository.profile.vibeId);

    return ListenableBuilder(
      listenable: widget.repository,
      builder: (context, _) {
        final results = widget.repository.searchPhotos(
          _query,
          mediaFilter: _mediaFilter,
          moodFilter: _moodFilter,
        );
        final mediaTabs = const [
          ('all', 'Tất cả'),
          ('photo', 'Ảnh'),
          ('live', 'Live'),
          ('video', 'Video'),
        ];

        return Scaffold(
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Search header bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                  child: Row(
                    children: [
                      BouncyPress(
                        onTap: () => Navigator.pop(context),
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: isDark ? DuvansiColors.cardDark : DuvansiColors.cardLight,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Container(
                          height: 48,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: isDark ? DuvansiColors.cardDark : DuvansiColors.cardLight,
                            borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                            boxShadow: [
                              BoxShadow(
                                color: vibe.primary.withValues(alpha: isDark ? 0.14 : 0.08),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.search_rounded, size: 20, color: vibe.primary),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: _ctrl,
                                  focusNode: _focus,
                                  textInputAction: TextInputAction.search,
                                  onChanged: (v) => setState(() => _query = v),
                                  style: Theme.of(context).textTheme.bodyLarge,
                                  decoration: const InputDecoration(
                                    hintText: 'Tìm ghi chú, địa điểm, tag, Fujifilm...',
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    filled: false,
                                    isDense: true,
                                    contentPadding: EdgeInsets.zero,
                                  ),
                                ),
                              ),
                              if (_query.isNotEmpty)
                                GestureDetector(
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    _ctrl.clear();
                                    setState(() => _query = '');
                                  },
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                    color: isDark ? Colors.white54 : DuvansiColors.textMutedLight,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Media filter chips
                SizedBox(
                  height: 40,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      ...mediaTabs.map((t) {
                        final active = _mediaFilter == t.$1;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: BouncyPress(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _mediaFilter = t.$1);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              decoration: BoxDecoration(
                                gradient: active
                                    ? LinearGradient(colors: [vibe.primary, vibe.secondary])
                                    : null,
                                color: active
                                    ? null
                                    : (isDark ? DuvansiColors.cardDark : DuvansiColors.cardLight),
                                borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                              ),
                              child: Text(
                                t.$2,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: active ? Colors.white : null,
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                      Container(
                        width: 1,
                        margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                        color: Colors.grey.withValues(alpha: 0.25),
                      ),
                      ...MoodType.values.map((m) {
                        final active = _moodFilter == m;
                        return Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: BouncyPress(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _moodFilter = active ? null : m);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: active ? m.color : m.color.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                              ),
                              child: Text(
                                m.label,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: active ? Colors.white : m.color,
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                  child: Row(
                    children: [
                      Text(
                        '${results.length} kết quả',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      const Spacer(),
                      if (_query.isNotEmpty || _mediaFilter != 'all' || _moodFilter != null)
                        GestureDetector(
                          onTap: () {
                            _ctrl.clear();
                            setState(() {
                              _query = '';
                              _mediaFilter = 'all';
                              _moodFilter = null;
                            });
                          },
                          child: Text(
                            'Xóa lọc',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: vibe.primary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    child: results.isEmpty
                        ? Center(
                            key: const ValueKey('empty'),
                            child: Padding(
                              padding: const EdgeInsets.all(32),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.search_off_rounded,
                                    size: 52,
                                    color: vibe.primary.withValues(alpha: 0.45),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Không tìm thấy khoảnh khắc nào',
                                    style: Theme.of(context).textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Thử tìm theo ghi chú, địa điểm, tag hoặc tên màu phim.',
                                    textAlign: TextAlign.center,
                                    style: Theme.of(context).textTheme.bodyMedium,
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView.builder(
                            key: ValueKey('res_${results.length}_$_mediaFilter'),
                            padding: const EdgeInsets.fromLTRB(18, 4, 18, 30),
                            itemCount: results.length,
                            itemBuilder: (context, i) {
                              final p = results[i];
                              final dt = p.capturedAtUtc.toLocal();
                              final filterPreset = CameraFilterPreset.byId(p.filterId);
                              return StaggeredEntrance(
                                index: i.clamp(0, 8),
                                offsetY: 18,
                                duration: const Duration(milliseconds: 360),
                                child: Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: BouncyPress(
                                    onTap: () => Navigator.push(
                                      context,
                                      MaterialPageRoute<void>(
                                        builder: (_) => DayDetailScreen(
                                          repository: widget.repository,
                                          dayKey: p.dayKey,
                                          initialPhotoId: p.photoId,
                                        ),
                                      ),
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? DuvansiColors.cardDark
                                            : DuvansiColors.cardLight,
                                        borderRadius: BorderRadius.circular(DuvansiRadii.lg),
                                      ),
                                      child: Row(
                                        children: [
                                          SizedBox(
                                            width: 74,
                                            height: 74,
                                            child: Hero(
                                              tag: 'photo_${p.photoId}',
                                              child: PhotoArt(photo: p, borderRadius: 18),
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
                                                      '${dt.day}/${dt.month}/${dt.year}',
                                                      style: Theme.of(context).textTheme.labelSmall,
                                                    ),
                                                    const SizedBox(width: 6),
                                                    Container(
                                                      width: 6,
                                                      height: 6,
                                                      decoration: BoxDecoration(
                                                        shape: BoxShape.circle,
                                                        color: p.mood.color,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 4),
                                                    Text(
                                                      p.mood.label,
                                                      style: TextStyle(
                                                        fontSize: 10.5,
                                                        fontWeight: FontWeight.w600,
                                                        color: p.mood.color,
                                                      ),
                                                    ),
                                                    if (filterPreset.id != 'original') ...[
                                                      const Spacer(),
                                                      Container(
                                                        padding: const EdgeInsets.symmetric(
                                                          horizontal: 6,
                                                          vertical: 2,
                                                        ),
                                                        decoration: BoxDecoration(
                                                          color: DuvansiColors.amber
                                                              .withValues(alpha: 0.16),
                                                          borderRadius: BorderRadius.circular(99),
                                                        ),
                                                        child: Text(
                                                          filterPreset.label,
                                                          style: const TextStyle(
                                                            fontSize: 9.5,
                                                            fontWeight: FontWeight.w700,
                                                            color: DuvansiColors.amber,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                                const SizedBox(height: 5),
                                                Text(
                                                  p.note.isEmpty
                                                      ? (p.isVideo
                                                          ? 'Video ${p.lensLabel}'
                                                          : 'Khoảnh khắc ${p.lensLabel}')
                                                      : p.note,
                                                  maxLines: 2,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: Theme.of(context).textTheme.bodyLarge,
                                                ),
                                                if (p.locationLabel != null || p.tags.isNotEmpty) ...[
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    [
                                                      if (p.locationLabel != null) p.locationLabel!,
                                                      ...p.tags.take(3).map((t) => '#$t'),
                                                    ].join(' · '),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: Theme.of(context).textTheme.labelSmall,
                                                  ),
                                                ],
                                              ],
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
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
