import 'package:flutter/material.dart';

import '../theme.dart';
import '../updater.dart';

/// Shows a red bar when GitHub has a newer Mead Hall.
class UpdateBanner extends StatefulWidget {
  const UpdateBanner({super.key});

  @override
  State<UpdateBanner> createState() => _UpdateBannerState();
}

class _UpdateBannerState extends State<UpdateBanner> {
  static bool _checked = false;
  UpdateInfo? info = Updater.available;

  @override
  void initState() {
    super.initState();
    if (!_checked) {
      _checked = true;
      Updater.check().then((i) {
        if (mounted && i != null) setState(() => info = i);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final i = info;
    if (i == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: RK.redDark,
        border: Border.all(color: RK.red),
        borderRadius: BorderRadius.circular(6),
        boxShadow: const [BoxShadow(color: RK.redGlow, blurRadius: 16)],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.system_update, color: RK.white),
        const SizedBox(width: 12),
        Text('Mead Hall ${i.version} is available (you have $appVersion)'),
        const SizedBox(width: 16),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: RK.white, foregroundColor: RK.black),
          onPressed: () => showUpdateDialog(context, i),
          child: const Text('UPDATE NOW'),
        ),
      ]),
    );
  }
}

Future<void> showUpdateDialog(BuildContext context, UpdateInfo info) {
  return showDialog<void>(context: context, barrierDismissible: false, builder: (_) => _UpdateDialog(info: info));
}

class _UpdateDialog extends StatefulWidget {
  final UpdateInfo info;
  const _UpdateDialog({required this.info});

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  double? progress;
  String? error;

  Future<void> _go() async {
    setState(() {
      progress = 0;
      error = null;
    });
    try {
      await Updater.downloadAndInstall(widget.info, (p) {
        if (mounted) setState(() => progress = p);
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          progress = null;
          error = 'The update couldn\'t be downloaded. Check your internet and try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = progress;
    return AlertDialog(
      title: Text('UPDATE TO ${widget.info.version}'),
      content: SizedBox(
        width: 460,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Your heroes and campaign are kept. Mead Hall closes, installs the update and opens again.'),
          if (widget.info.notes.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(widget.info.notes.trim(), style: const TextStyle(color: RK.grey)),
          ],
          if (p != null) ...[
            const SizedBox(height: 16),
            LinearProgressIndicator(value: p > 0 ? p : null),
            const SizedBox(height: 6),
            Text(p >= 1 ? 'Installing...' : 'Downloading ${(p * 100).round()}%'),
          ],
          if (error != null) ...[
            const SizedBox(height: 12),
            Text(error!, style: const TextStyle(color: Color(0xFFFF8A8A))),
          ],
        ]),
      ),
      actions: [
        if (p == null) TextButton(onPressed: () => Navigator.pop(context), child: const Text('LATER')),
        if (p == null) FilledButton(onPressed: _go, child: const Text('DOWNLOAD AND INSTALL')),
      ],
    );
  }
}
