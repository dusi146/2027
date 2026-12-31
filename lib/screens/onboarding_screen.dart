import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../services/journal_repository.dart';
import '../theme/duvansi_theme.dart';
import '../widgets/motion.dart';

/// Youthful single-screen username creation — zero junk tutorial slides!
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.repository,
    required this.onComplete,
  });

  final JournalRepository repository;
  final VoidCallback onComplete;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _nameCtrl = TextEditingController();
  final _handleCtrl = TextEditingController();
  String _vibeId = DuvansiVibe.all.first.id;
  bool _saving = false;
  bool _handleTouched = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl.addListener(() {
      if (!_handleTouched) {
        final slug = _nameCtrl.text
            .trim()
            .toLowerCase()
            .replaceAll(RegExp(r'\s+'), '.')
            .replaceAll(RegExp(r'[^a-z0-9._]'), '');
        _handleCtrl.text = slug;
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _handleCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty || _saving) {
      HapticFeedback.heavyImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nhập tên của bạn để bắt đầu nhé')),
      );
      return;
    }
    setState(() => _saving = true);
    HapticFeedback.mediumImpact();
    await widget.repository.saveProfile(
      displayName: name,
      handle: _handleCtrl.text.isEmpty ? name : _handleCtrl.text,
      vibeId: _vibeId,
    );
    if (mounted) widget.onComplete();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final vibe = DuvansiVibe.byId(_vibeId);
    final previewName = _nameCtrl.text.trim().isEmpty ? 'Bạn' : _nameCtrl.text.trim();
    final previewHandle = _handleCtrl.text.trim().isEmpty ? 'duvansi' : _handleCtrl.text.trim();

    return Scaffold(
      body: Column(
        children: [
          AnimatedGlowHeader(
            primary: vibe.primary,
            secondary: vibe.secondary,
            bottomRadius: 36,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 28),
                child: Column(
                  children: [
                    const StaggeredEntrance(
                      index: 0,
                      child: DuvansiWordmark(fontSize: 22),
                    ),
                    const SizedBox(height: 22),
                    StaggeredEntrance(
                      index: 1,
                      child: FloatingAmbient(
                        amplitude: 6,
                        child: Container(
                          width: 96,
                          height: 96,
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(28),
                            color: Colors.white.withValues(alpha: 0.22),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.24),
                                blurRadius: 28,
                                offset: const Offset(0, 14),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(23),
                            child: Image.asset(
                              'assets/images/duvansi_logo.png',
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    StaggeredEntrance(
                      index: 2,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 240),
                        child: Text(
                          'Chào $previewName',
                          key: ValueKey(previewName),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontFamily: 'Unbounded',
                            fontSize: 22,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    StaggeredEntrance(
                      index: 3,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                        ),
                        child: Text(
                          '@$previewHandle',
                          style: const TextStyle(
                            fontFamily: 'BeVietnamPro',
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: DuvansiColors.litCyan,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 26, 22, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  StaggeredEntrance(
                    index: 4,
                    child: Text(
                      'Tên hiển thị',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                  ),
                  const SizedBox(height: 8),
                  StaggeredEntrance(
                    index: 5,
                    child: TextField(
                      controller: _nameCtrl,
                      textCapitalization: TextCapitalization.words,
                      maxLength: 24,
                      decoration: const InputDecoration(
                        hintText: 'Ví dụ: Minh Anh',
                        counterText: '',
                      ),
                      onSubmitted: (_) => _submit(),
                    ),
                  ),
                  const SizedBox(height: 18),
                  StaggeredEntrance(
                    index: 6,
                    child: Text(
                      'Username',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                  ),
                  const SizedBox(height: 8),
                  StaggeredEntrance(
                    index: 7,
                    child: TextField(
                      controller: _handleCtrl,
                      maxLength: 20,
                      onChanged: (_) {
                        _handleTouched = true;
                        setState(() {});
                      },
                      decoration: const InputDecoration(
                        prefixText: '@ ',
                        hintText: 'duvansi.2027',
                        counterText: '',
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  StaggeredEntrance(
                    index: 8,
                    child: Text(
                      'Chọn vibe màu',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                  ),
                  const SizedBox(height: 12),
                  StaggeredEntrance(
                    index: 9,
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: DuvansiVibe.all.map((item) {
                        final selected = item.id == _vibeId;
                        return BouncyPress(
                          onTap: () => setState(() => _vibeId = item.id),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 280),
                            curve: DuvansiMotion.springOut,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 11,
                            ),
                            decoration: BoxDecoration(
                              gradient: selected
                                  ? LinearGradient(
                                      colors: [item.primary, item.secondary],
                                    )
                                  : null,
                              color: selected
                                  ? null
                                  : (isDark
                                      ? DuvansiColors.cardDark
                                      : DuvansiColors.cardLight),
                              borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                              boxShadow: selected
                                  ? [
                                      BoxShadow(
                                        color: item.primary.withValues(alpha: 0.35),
                                        blurRadius: 16,
                                        offset: const Offset(0, 6),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 14,
                                  height: 14,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: LinearGradient(
                                      colors: [
                                        selected ? Colors.white : item.primary,
                                        selected
                                            ? Colors.white.withValues(alpha: 0.8)
                                            : item.secondary,
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  item.label,
                                  style: TextStyle(
                                    fontFamily: 'BeVietnamPro',
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: selected
                                        ? Colors.white
                                        : Theme.of(context).colorScheme.onSurface,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 30),
                  StaggeredEntrance(
                    index: 10,
                    child: BouncyPress(
                      onTap: _submit,
                      child: ShimmerSweep(
                        borderRadius: DuvansiRadii.pill,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          height: 58,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [vibe.primary, vibe.secondary],
                            ),
                            borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                            boxShadow: [
                              BoxShadow(
                                color: vibe.primary.withValues(alpha: 0.36),
                                blurRadius: 20,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: Center(
                            child: _saving
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text(
                                    'Bắt đầu hành trình 2027',
                                    style: TextStyle(
                                      fontFamily: 'BeVietnamPro',
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
