import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';

import '../services/track_labels.dart';
import '../state/app_state.dart';

enum TrackKind { audio, subtitle }

/// Ses dili veya altyazi secim penceresi (oynatici kontrollerinden acilir).
void showTrackSheet(BuildContext context, TrackKind kind) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => _TrackSheet(kind: kind),
  );
}

class _Choice {
  const _Choice(this.id, this.label, this.audio, this.subtitle);

  final String id;
  final String label;
  final AudioTrack? audio;
  final SubtitleTrack? subtitle;
}

class _TrackSheet extends StatelessWidget {
  const _TrackSheet({required this.kind});

  final TrackKind kind;

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final p = app.player;
    final isAudio = kind == TrackKind.audio;

    return SafeArea(
      child: StreamBuilder<Tracks>(
        stream: p.stream.tracks,
        initialData: p.state.tracks,
        builder: (context, ts) => StreamBuilder<Track>(
          stream: p.stream.track,
          initialData: p.state.track,
          builder: (context, cs) {
            final tracks = ts.data ?? p.state.tracks;
            final cur = cs.data ?? p.state.track;

            final choices = <_Choice>[];
            var realCount = 0;
            String selected;

            if (isAudio) {
              choices.add(_Choice('auto', trackLabel(id: 'auto', kind: 'Ses', number: 0),
                  AudioTrack.auto(), null));
              for (final t in tracks.audio) {
                if (t.id == 'auto' || t.id == 'no') continue;
                realCount++;
                choices.add(_Choice(
                  t.id,
                  trackLabel(
                      id: t.id,
                      title: t.title,
                      language: t.language,
                      kind: 'Ses',
                      number: realCount),
                  t,
                  null,
                ));
              }
              selected = choices.any((c) => c.id == cur.audio.id && c.id != 'auto')
                  ? cur.audio.id
                  : 'auto';
            } else {
              choices.add(_Choice('no', trackLabel(id: 'no', kind: 'Altyazı', number: 0),
                  null, SubtitleTrack.no()));
              for (final t in tracks.subtitle) {
                if (t.id == 'auto' || t.id == 'no') continue;
                realCount++;
                choices.add(_Choice(
                  t.id,
                  trackLabel(
                      id: t.id,
                      title: t.title,
                      language: t.language,
                      kind: 'Altyazı',
                      number: realCount),
                  null,
                  t,
                ));
              }
              selected = choices.any((c) => c.id == cur.subtitle.id && c.id != 'no')
                  ? cur.subtitle.id
                  : 'no';
            }

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: Text(
                      isAudio ? 'Ses dili' : 'Altyazı',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                  ),
                  for (final c in choices)
                    ListTile(
                      dense: true,
                      title: Text(c.label),
                      selected: c.id == selected,
                      trailing:
                          c.id == selected ? const Icon(Icons.check) : null,
                      onTap: () {
                        if (isAudio) {
                          app.setAudioTrack(c.audio!);
                        } else {
                          app.setSubtitleTrack(c.subtitle!);
                        }
                        Navigator.of(context).pop();
                      },
                    ),
                  if (realCount == 0)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                      child: Text(
                        isAudio
                            ? 'Bu yayında seçilebilir başka ses yok.'
                            : 'Bu yayında altyazı yok.',
                        style: TextStyle(
                            fontSize: 13,
                            color: Theme.of(context).hintColor),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
