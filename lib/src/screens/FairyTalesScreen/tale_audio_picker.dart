import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// Asks whether to use a ready audio file or a new recording.
Future<String?> chooseTaleAudio(BuildContext context) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    builder: (sheetContext) {
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.audio_file),
              title: const Text('Дайын аудио жүктеу'),
              onTap: () => Navigator.pop(sheetContext, 'file'),
            ),
            ListTile(
              leading: const Icon(Icons.mic),
              title: const Text('Өзім жазамын'),
              onTap: () => Navigator.pop(sheetContext, 'record'),
            ),
          ],
        ),
      );
    },
  );
  if (!context.mounted || choice == null) return null;
  if (choice == 'file') return pickTaleAudioFile();
  if (choice == 'record') return recordTaleAudio(context);
  return null;
}

Future<String?> pickTaleAudioFile() async {
  final result = await FilePicker.platform.pickFiles(type: FileType.audio);
  final path = result?.files.single.path;
  if (path == null) return null;
  final copy = File(
    '${Directory.systemTemp.path}/alippe-pick-${DateTime.now().microsecondsSinceEpoch}${_extension(path)}',
  );
  await File(path).copy(copy.path);
  return copy.path;
}

Future<String?> recordTaleAudio(BuildContext context) {
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _RecordDialog(),
  );
}

String _extension(String path) {
  final name = path.split(Platform.pathSeparator).last;
  final dot = name.lastIndexOf('.');
  if (dot < 0) return '.m4a';
  return name.substring(dot);
}

class _RecordDialog extends StatefulWidget {
  const _RecordDialog();

  @override
  State<_RecordDialog> createState() => _RecordDialogState();
}

class _RecordDialogState extends State<_RecordDialog> {
  final AudioRecorder _recorder = AudioRecorder();
  String? _path;
  String? _error;
  var _recording = false;
  var _busy = false;
  var _closed = false;

  @override
  void dispose() {
    if (!_closed) {
      _recorder.dispose();
    }
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_busy || _closed) return;
    setState(() => _busy = true);
    try {
      if (_recording) {
        final path = await _recorder.stop();
        if (!mounted) return;
        setState(() {
          _recording = false;
          _path = path;
          _busy = false;
          _error = path == null ? 'Жазба сақталмады' : null;
        });
        return;
      }
      final allowed = await _recorder.hasPermission();
      if (!allowed) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _error = 'Микрофонға рұқсат берілмеді';
        });
        return;
      }
      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}/alippe-rec-${DateTime.now().microsecondsSinceEpoch}.m4a';
      await _recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: path,
      );
      if (!mounted) return;
      setState(() {
        _recording = true;
        _path = null;
        _error = null;
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _recording = false;
        _error = 'Жазу басталмады';
      });
    }
  }

  Future<void> _close(String? path) async {
    if (_closed) return;
    _closed = true;
    try {
      if (_recording) await _recorder.cancel();
      if (path == null && _path != null) {
        final leftover = File(_path!);
        if (leftover.existsSync()) leftover.deleteSync();
      }
    } catch (_) {
      // The dialog still closes when the recorder is already stopped.
    }
    await _recorder.dispose();
    if (mounted) Navigator.pop(context, path);
  }

  @override
  Widget build(BuildContext context) {
    final status = _recording
        ? 'Жазылуда...'
        : (_path == null ? 'Батырманы басып сөйле' : 'Жазба дайын');
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close(null);
      },
      child: AlertDialog(
        title: const Text('Дауысты жазу'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _recording ? Icons.mic : Icons.mic_none,
              size: 48,
              color: _recording ? Colors.red : Colors.deepPurple,
            ),
            const SizedBox(height: 8),
            Text(status, textAlign: TextAlign.center),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.red),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => _close(null),
            child: const Text('Болдырмау'),
          ),
          FilledButton(
            onPressed: _busy ? null : _toggle,
            child: Text(_recording ? 'Тоқтату' : 'Жазу'),
          ),
          FilledButton(
            onPressed: _path == null || _busy ? null : () => _close(_path),
            child: const Text('Қолдану'),
          ),
        ],
      ),
    );
  }
}
