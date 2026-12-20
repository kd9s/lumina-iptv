import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/cinema_theme.dart';
import '../../core/utils/crypto_utils.dart';
import '../../providers/settings_provider.dart';
import '../../providers/sync_provider.dart';

class CloudSyncCard extends ConsumerWidget {
  const CloudSyncCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    final syncState = ref.watch(cloudSyncProvider);
    final notifier = ref.read(cloudSyncProvider.notifier);
    final lang = ref.watch(settingsProvider).language;
    final cfg = syncState.config;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            CinemaColors.card,
            CinemaColors.panel,
            if (cfg.isLinked) CinemaColors.emerald.withValues(alpha: 0.08),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: cfg.isLinked
              ? CinemaColors.emerald.withValues(alpha: 0.45)
              : CinemaColors.borderStrong,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    cfg.isLinked
                        ? Icons.cloud_done_rounded
                        : Icons.cloud_sync_rounded,
                    size: 20,
                    color: cfg.isLinked ? CinemaColors.emerald : CinemaColors.accent,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    s.t('sync.title'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: CinemaColors.emerald.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: CinemaColors.emerald.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.verified_user_rounded,
                      size: 13,
                      color: CinemaColors.emerald,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      s.t('sync.e2eeBadge'),
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: CinemaColors.emerald,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            s.t('sync.subtitle'),
            style: const TextStyle(
              fontSize: 12,
              color: CinemaColors.textSecondary,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 16),

          if (!cfg.isLinked) ...[
            // Unlinked state: 1-click Generate or Link
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                ElevatedButton.icon(
                  onPressed: syncState.isSyncing
                      ? null
                      : () async {
                          final err = await notifier.enableNewSync();
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                err ?? s.t('sync.syncedOk'),
                              ),
                            ),
                          );
                        },
                  icon: syncState.isSyncing
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.auto_awesome_rounded, size: 17),
                  label: Text(
                    syncState.isSyncing
                        ? s.t('sync.syncing')
                        : s.t('sync.enableBtn'),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: syncState.isSyncing
                      ? null
                      : () => _showLinkDialog(context, ref),
                  icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                  label: Text(s.t('sync.linkBtn')),
                ),
              ],
            ),
          ] else ...[
            // Linked state: Sync Code + QR Code + Auto-sync + Sync Now
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 520;
                final qrBox = Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: QrImageView(
                    data: cfg.syncCode!,
                    version: QrVersions.auto,
                    size: 124,
                    backgroundColor: Colors.white,
                  ),
                );

                final details = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.t('sync.codeLabel'),
                      style: const TextStyle(
                        fontSize: 11,
                        color: CinemaColors.textSecondary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: CinemaColors.bg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: CinemaColors.borderStrong),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: SelectableText(
                              cfg.syncCode!,
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.1,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: cfg.syncCode!));
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(s.t('sync.copied'))),
                              );
                            },
                            tooltip: s.t('sync.copyCode'),
                            icon: const Icon(
                              Icons.copy_rounded,
                              size: 18,
                              color: CinemaColors.accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      s.t('sync.qrHint'),
                      style: const TextStyle(
                        fontSize: 11,
                        color: CinemaColors.textMuted,
                      ),
                    ),
                    if (cfg.lastSyncedAt != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        '${s.t('sync.lastSynced', {'time': formatClockMs(cfg.lastSyncedAt!, lang)})}  •  v${cfg.lastRevision}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: CinemaColors.emerald,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                );

                if (wide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      qrBox,
                      const SizedBox(width: 18),
                      Expanded(child: details),
                    ],
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(child: qrBox),
                    const SizedBox(height: 14),
                    details,
                  ],
                );
              },
            ),
            const SizedBox(height: 14),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              activeThumbColor: CinemaColors.emerald,
              title: Text(
                s.t('sync.autoSync'),
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              value: cfg.autoSync,
              onChanged: notifier.setAutoSync,
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                ElevatedButton.icon(
                  onPressed: syncState.isSyncing
                      ? null
                      : () async {
                          final err = await notifier.syncNow();
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(err ?? s.t('sync.syncedOk'))),
                          );
                        },
                  icon: syncState.isSyncing
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.sync_rounded, size: 17),
                  label: Text(
                    syncState.isSyncing
                        ? s.t('sync.syncing')
                        : s.t('sync.syncNow'),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: syncState.isSyncing
                      ? null
                      : () => notifier.unlinkDevice(deleteCloud: false),
                  icon: const Icon(Icons.link_off_rounded, size: 17),
                  label: Text(s.t('sync.unlink')),
                ),
                TextButton.icon(
                  onPressed: syncState.isSyncing
                      ? null
                      : () => notifier.unlinkDevice(deleteCloud: true),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFEF4444),
                  ),
                  icon: const Icon(Icons.delete_forever_rounded, size: 17),
                  label: Text(s.t('sync.unlinkErase')),
                ),
              ],
            ),
          ],

          if (syncState.lastError != null) ...[
            const SizedBox(height: 10),
            Text(
              syncState.lastError!,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFFEF4444),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],

          const Divider(height: 28),

          // Offline 1-Click Backup Export / Import
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                s.t('sync.backupTitle'),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: CinemaColors.textSecondary,
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () async {
                      final savedPath = await notifier.exportBackupToFile();
                      if (savedPath != null && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(s.t('sync.backupExported'))),
                        );
                      }
                    },
                    icon: const Icon(Icons.download_rounded, size: 16),
                    label: Text(s.t('sync.exportBackup')),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      try {
                        final ok = await notifier.importBackupFromFile();
                        if (ok && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(s.t('sync.backupImported'))),
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(e.toString())),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.upload_rounded, size: 16),
                    label: Text(s.t('sync.importBackup')),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showLinkDialog(BuildContext context, WidgetRef ref) {
    final controller = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) {
        final s = AppStrings.of(ctx);
        bool linking = false;
        String? errMsg;
        return StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            title: Text(
              s.t('sync.enterCodeTitle'),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            content: SizedBox(
              width: 380,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    s.t('sync.enterCodeHint'),
                    style: const TextStyle(
                      fontSize: 12,
                      color: CinemaColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: controller,
                          autofocus: true,
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w700,
                          ),
                          decoration: const InputDecoration(
                            hintText: 'LUMN-XXXX-XXXX-XXXX',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: () async {
                          final clip = await Clipboard.getData('text/plain');
                          if (clip?.text != null) {
                            controller.text = clip!.text!.trim();
                          }
                        },
                        child: Text(s.t('sync.paste')),
                      ),
                    ],
                  ),
                  if (errMsg != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      errMsg!,
                      style: const TextStyle(
                        color: Color(0xFFEF4444),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: linking ? null : () => Navigator.pop(ctx),
                child: Text(s.t('app.cancel')),
              ),
              ElevatedButton(
                onPressed: linking
                    ? null
                    : () async {
                        setDialogState(() {
                          linking = true;
                          errMsg = null;
                        });
                        final err = await ref
                            .read(cloudSyncProvider.notifier)
                            .linkWithCode(controller.text);
                        if (!ctx.mounted) return;
                        if (err == null) {
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(s.t('sync.syncedOk'))),
                          );
                        } else {
                          setDialogState(() {
                            linking = false;
                            errMsg = err;
                          });
                        }
                      },
                child: linking
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(s.t('sync.connect')),
              ),
            ],
          ),
        );
      },
    );
  }
}
