import 'package:flutter/material.dart';

import '../models.dart';
import '../services/item_info.dart';
import 'common.dart';

/// Film ya da dizinin "ne hakkinda" bilgisi: afis, yil, puan, konu, tur,
/// oyuncular. [info] sonradan gelen ayrintili bilgidir; yoksa [base]'teki
/// bilgiler gosterilir.
class ItemDetails extends StatelessWidget {
  const ItemDetails({
    super.key,
    required this.base,
    this.info,
    this.loading = false,
    this.showTitle = true,
    this.maxPlotLines,
  });

  final Channel base;
  final ItemInfo? info;
  final bool loading;
  final bool showTitle;

  /// Konu en fazla kac satir gosterilsin (null: tamami).
  final int? maxPlotLines;

  @override
  Widget build(BuildContext context) {
    final plot = info?.plot ?? base.plot;
    final year = info?.year ?? base.year;
    final rating = ratingText(info?.rating ?? base.rating);
    final duration = durationText(info?.duration);
    final genre = info?.genre;
    final cast = info?.cast;
    final director = info?.director;
    final poster = base.logo ?? info?.poster;

    final chips = <String>[
      if (year != null && year.isNotEmpty) year,
      if (rating != null) '★ $rating',
      if (duration != null) duration,
      if (info?.country != null) info!.country!,
      if (base.country != 'Diğer' && info?.country == null) base.country,
    ];

    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showTitle)
          Text(
            base.name,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        if (chips.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final t in chips)
                Chip(
                  label: Text(t, style: const TextStyle(fontSize: 12)),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
        ],
        if (genre != null) ...[
          const SizedBox(height: 8),
          Text(genre, style: const TextStyle(color: Colors.white60, fontSize: 13)),
        ],
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (poster != null && poster.isNotEmpty)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  width: 88,
                  height: 128,
                  child: NetImage(poster, cacheWidth: 240),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: text),
            ],
          )
        else
          text,
        const SizedBox(height: 12),
        if (plot != null && plot.isNotEmpty)
          maxPlotLines == null
              ? SelectableText(
                  plot,
                  style: const TextStyle(color: Colors.white70, height: 1.35),
                )
              : Text(
                  plot,
                  maxLines: maxPlotLines,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, height: 1.35),
                )
        else if (loading)
          const Row(
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: 10),
              Text('Bilgi alınıyor…', style: TextStyle(color: Colors.white54)),
            ],
          )
        else
          const Text(
            'Bu içerik için konu bilgisi yok.',
            style: TextStyle(color: Colors.white54),
          ),
        if (cast != null) _labeled('Oyuncular', cast),
        if (director != null) _labeled('Yönetmen', director),
      ],
    );
  }

  Widget _labeled(String label, String value) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '$label: ',
                style: const TextStyle(
                  color: Colors.white54,
                  fontWeight: FontWeight.w600,
                ),
              ),
              TextSpan(text: value, style: const TextStyle(color: Colors.white70)),
            ],
          ),
          style: const TextStyle(fontSize: 13, height: 1.35),
        ),
      );
}

/// Konunun tamamini gosteren pencere (bolum ozetleri icin).
void showPlotDialog(BuildContext context, String title, String plot) {
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
      content: SingleChildScrollView(child: SelectableText(plot)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Kapat'),
        ),
      ],
    ),
  );
}
