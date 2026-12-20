import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/cinema_theme.dart';
import '../../providers/settings_provider.dart';

Future<bool> showParentalPinDialog(BuildContext context, WidgetRef ref) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => const _ParentalPinDialog(),
  );
  return result == true;
}

class _ParentalPinDialog extends ConsumerStatefulWidget {
  const _ParentalPinDialog();

  @override
  ConsumerState<_ParentalPinDialog> createState() => _ParentalPinDialogState();
}

class _ParentalPinDialogState extends ConsumerState<_ParentalPinDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final s = AppStrings.of(context);
    final ok = ref.read(settingsProvider.notifier).verifyPin(_controller.text);
    if (ok) {
      ref.read(parentalUnlockedProvider.notifier).state = true;
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _error = s.t('parental.wrongPin');
        _controller.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return AlertDialog(
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: CinemaColors.gold.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.lock_rounded, color: CinemaColors.gold, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              s.t('parental.enterPinTitle'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              s.t('parental.enterPinSubtitle'),
              style: const TextStyle(fontSize: 12, color: CinemaColors.textSecondary),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              autofocus: true,
              obscureText: true,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              maxLength: 8,
              style: const TextStyle(
                fontSize: 22,
                letterSpacing: 8,
                fontWeight: FontWeight.w800,
              ),
              decoration: const InputDecoration(
                hintText: '••••',
                counterText: '',
              ),
              onSubmitted: (_) => _submit(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFFEF4444),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(s.t('app.cancel')),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: Text(s.t('parental.unlock')),
        ),
      ],
    );
  }
}
