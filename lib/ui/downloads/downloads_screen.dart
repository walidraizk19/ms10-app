import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/app_strings.dart';
import '../../core/app_theme.dart';
import '../../core/errors.dart';
import '../../core/formatters.dart';
import '../../data/models/download_task.dart';
import '../../services/file_saver.dart';
import '../widgets/common.dart';

class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({super.key});

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  int _filter = 0;

  List<DownloadTask> _visible(List<DownloadTask> all) {
    switch (_filter) {
      case 1:
        return all
            .where((DownloadTask t) =>
                t.status.isActive || t.status == TaskStatus.queued || t.status == TaskStatus.paused)
            .toList();
      case 2:
        return all.where((DownloadTask t) => t.status.isFinished).toList();
      default:
        return all;
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _fileName(String path) {
    final int slash = path.lastIndexOf('/');
    return slash >= 0 ? path.substring(slash + 1) : path;
  }

  Future<void> _open(DownloadTask task) async {
    final AppStrings s = AppStrings.of(context);
    final AppServices services = AppScope.of(context);
    final String? path = task.filePath;
    if (path == null) return;
    try {
      final bool opened = await services.files.openFile(path: path, mimeType: FileSaver.mimeFor(task.ext));
      if (!opened) await services.files.shareFile(path: path);
    } catch (error) {
      _snack(s.t(messageKeyFor(error)));
    }
  }

  Future<void> _save(DownloadTask task) async {
    final AppStrings s = AppStrings.of(context);
    final AppServices services = AppScope.of(context);
    final String? path = task.filePath;
    if (path == null) return;
    try {
      final String? saved = await services.files.saveToDownloads(
        path: path,
        fileName: _fileName(path),
        mimeType: FileSaver.mimeFor(task.ext),
      );
      if (saved == null) {
        await services.files.shareFile(path: path);
      } else {
        _snack(s.t('fileSaved'));
      }
    } catch (error) {
      _snack(s.t(messageKeyFor(error)));
    }
  }

  Future<void> _share(DownloadTask task) async {
    final AppStrings s = AppStrings.of(context);
    final AppServices services = AppScope.of(context);
    final String? path = task.filePath;
    if (path == null) return;
    try {
      await services.files.shareFile(path: path, text: task.title);
    } catch (error) {
      _snack(s.t(messageKeyFor(error)));
    }
  }

  Future<void> _delete(DownloadTask task) async {
    final AppStrings s = AppStrings.of(context);
    final AppServices services = AppScope.of(context);
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(s.t('delete')),
        content: Text(s.t('confirmDelete')),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: Text(s.t('no'))),
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: Text(s.t('yes'))),
        ],
      ),
    );
    if (confirmed == true) await services.downloads.remove(task);
  }

  @override
  Widget build(BuildContext context) {
    final AppStrings s = AppStrings.of(context);
    final AppServices services = AppScope.of(context);
    return SafeArea(
      child: AnimatedBuilder(
        animation: services.downloads,
        builder: (BuildContext context, Widget? child) {
          final List<DownloadTask> tasks = _visible(services.downloads.tasks);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 12, 6),
                child: Row(
                  children: <Widget>[
                    Text(s.t('downloads'), style: Theme.of(context).textTheme.headlineSmall),
                    const Spacer(),
                    if (services.downloads.tasks.any((DownloadTask t) => t.status.isFinished))
                      TextButton(
                        onPressed: services.downloads.clearCompleted,
                        child: Text(s.t('clearCompleted')),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Wrap(
                  spacing: 8,
                  children: <Widget>[
                    _filterChip(0, s.t('all')),
                    _filterChip(1, s.t('activeTab')),
                    _filterChip(2, s.t('doneTab')),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: tasks.isEmpty
                    ? ListView(
                        children: <Widget>[
                          EmptyState(
                            icon: Icons.download_rounded,
                            title: s.t('emptyDownloadsTitle'),
                            message: s.t('emptyDownloadsMessage'),
                          ),
                        ],
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                        itemCount: tasks.length,
                        itemBuilder: (BuildContext context, int index) {
                          final DownloadTask task = tasks[index];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _TaskCard(
                              task: task,
                              onPause: () => services.downloads.pause(task),
                              onResume: () => services.downloads.resume(task),
                              onCancel: () => services.downloads.cancel(task),
                              onRetry: () => services.downloads.retry(task),
                              onDelete: () => _delete(task),
                              onOpen: () => _open(task),
                              onSave: () => _save(task),
                              onShare: () => _share(task),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _filterChip(int index, String label) {
    final bool selected = _filter == index;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => setState(() => _filter = index),
      labelStyle: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: selected ? Colors.white : null,
      ),
      selectedColor: AppColors.primary,
      backgroundColor: Colors.transparent,
      side: BorderSide(color: selected ? Colors.transparent : Theme.of(context).dividerColor),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.chip)),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.task,
    required this.onPause,
    required this.onResume,
    required this.onCancel,
    required this.onRetry,
    required this.onDelete,
    required this.onOpen,
    required this.onSave,
    required this.onShare,
  });

  final DownloadTask task;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onCancel;
  final VoidCallback onRetry;
  final VoidCallback onDelete;
  final VoidCallback onOpen;
  final VoidCallback onSave;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final AppStrings s = AppStrings.of(context);
    final TextTheme text = Theme.of(context).textTheme;
    final bool showProgress = task.status.isActive || task.status == TaskStatus.paused;
    final double value = task.status == TaskStatus.preparing
        ? (task.prepareProgress ?? 0)
        : task.progress;
    final Color statusColor = switch (task.status) {
      TaskStatus.completed => AppColors.success,
      TaskStatus.failed => AppColors.danger,
      TaskStatus.canceled => AppColors.danger,
      TaskStatus.paused => AppColors.warning,
      TaskStatus.queued => AppColors.textMutedDark,
      TaskStatus.preparing => AppColors.accent,
      TaskStatus.downloading => AppColors.primary,
    };
    final String statusLabel = switch (task.status) {
      TaskStatus.completed => s.t('completed'),
      TaskStatus.failed => s.t('failed'),
      TaskStatus.canceled => s.t('canceled'),
      TaskStatus.paused => s.t('paused'),
      TaskStatus.queued => s.t('queued'),
      TaskStatus.preparing => s.t('preparing'),
      TaskStatus.downloading => s.t('downloading'),
    };

    return GlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ThumbBox(url: task.thumbnail, fallbackLabel: task.platform.label, size: 52, radius: 14),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      task.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _statusLine(s),
                      style: text.bodySmall?.copyWith(
                        color: task.status == TaskStatus.failed ? AppColors.danger : null,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              StatusPill(label: statusLabel, color: statusColor),
            ],
          ),
          if (showProgress) ...<Widget>[
            const SizedBox(height: 12),
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: value <= 0 ? 0 : value),
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOut,
              builder: (BuildContext context, double animated, _) => GlowProgressBar(
                value: value <= 0 ? null : animated,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Text(formatPercent(value), style: text.bodySmall),
                const Spacer(),
                if (task.status == TaskStatus.downloading) ...<Widget>[
                  Text(
                    '${formatSpeed(task.speedBytesPerSecond)} • ${s.t('remaining')} ${formatEta(task.etaSeconds)}',
                    style: text.bodySmall,
                  ),
                ],
              ],
            ),
          ],
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: _actions(context, s),
          ),
        ],
      ),
    );
  }

  String _statusLine(AppStrings s) {
    switch (task.status) {
      case TaskStatus.queued:
        return '${task.formatLabel} • ${s.t('queued')}';
      case TaskStatus.preparing:
        return task.prepareProgress == null
            ? s.t('preparing')
            : '${s.t('preparing')} • ${formatPercent(task.prepareProgress!)}';
      case TaskStatus.downloading:
        return '${task.formatLabel} • ${formatBytes(task.receivedBytes)} / ${formatBytes(task.totalBytes)}';
      case TaskStatus.paused:
        return '${task.formatLabel} • ${formatBytes(task.receivedBytes)} / ${formatBytes(task.totalBytes)}';
      case TaskStatus.completed:
        return '${task.formatLabel} • ${formatBytes(task.totalBytes)} • ${task.ext.toUpperCase()}';
      case TaskStatus.failed:
        return s.t(task.error ?? 'taskFailed');
      case TaskStatus.canceled:
        return s.t('canceled');
    }
  }

  List<Widget> _actions(BuildContext context, AppStrings s) {
    final List<Widget> widgets = <Widget>[];
    switch (task.status) {
      case TaskStatus.queued:
      case TaskStatus.preparing:
      case TaskStatus.downloading:
        widgets.add(_action(Icons.pause_rounded, s.t('pause'), onPause));
        widgets.add(_action(Icons.close_rounded, s.t('cancel'), onCancel));
        break;
      case TaskStatus.paused:
        widgets.add(_action(Icons.play_arrow_rounded, s.t('resume'), onResume));
        widgets.add(_action(Icons.close_rounded, s.t('cancel'), onCancel));
        break;
      case TaskStatus.failed:
        widgets.add(_action(Icons.refresh_rounded, s.t('retry'), onRetry));
        widgets.add(_action(Icons.delete_outline_rounded, s.t('delete'), onDelete));
        break;
      case TaskStatus.canceled:
        widgets.add(_action(Icons.refresh_rounded, s.t('retry'), onRetry));
        widgets.add(_action(Icons.delete_outline_rounded, s.t('delete'), onDelete));
        break;
      case TaskStatus.completed:
        widgets.add(_action(Icons.play_circle_outline_rounded, s.t('open'), onOpen));
        widgets.add(_action(Icons.save_alt_rounded, s.t('save'), onSave));
        widgets.add(_action(Icons.ios_share_rounded, s.t('share'), onShare));
        widgets.add(_action(Icons.delete_outline_rounded, s.t('delete'), onDelete));
        break;
    }
    return widgets;
  }

  Widget _action(IconData icon, String tooltip, VoidCallback onTap) {
    return IconButton(
      onPressed: onTap,
      icon: Icon(icon, size: 20),
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
    );
  }
}
