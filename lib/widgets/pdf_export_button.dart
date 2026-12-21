import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Tombol "Ekspor PDF" dengan indikator loading & pesan galat yang seragam.
class PdfExportButton extends StatefulWidget {
  final Future<void> Function() onExport;
  final String label;

  /// `true` = tombol ikon kecil (untuk header), `false` = tombol bergaris penuh.
  final bool compact;

  const PdfExportButton({
    super.key,
    required this.onExport,
    this.label = 'Ekspor PDF',
    this.compact = false,
  });

  @override
  State<PdfExportButton> createState() => _PdfExportButtonState();
}

class _PdfExportButtonState extends State<PdfExportButton> {
  bool _busy = false;

  Future<void> _run() async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() => _busy = true);
    try {
      await widget.onExport();
    } catch (e) {
      messenger?.showSnackBar(
        SnackBar(
          content: Text('Gagal mengekspor PDF: $e'),
          backgroundColor: StudySnapColors.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final icon = _busy
        ? const SizedBox(
            width: 17,
            height: 17,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.picture_as_pdf_rounded, size: 18);

    if (widget.compact) {
      return IconButton(
        onPressed: _busy ? null : _run,
        icon: icon,
        color: StudySnapColors.primary,
        tooltip: widget.label,
      );
    }

    return OutlinedButton(
      onPressed: _busy ? null : _run,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          icon,
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
