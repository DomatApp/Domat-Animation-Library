import 'package:flutter/material.dart';

import 'scene.dart';
import 'scene_painter.dart';

/// Statyczny obrazek z JSON-a (Map albo String). Przy błędnym JSON-ie pokazuje komunikat.
///
///   SceneView(json: modelResponse)
class SceneView extends StatelessWidget {
  const SceneView({super.key, required this.json});

  final Object json;

  @override
  Widget build(BuildContext context) {
    final scene = Scene.tryParse(json);
    if (scene == null) return const SceneError();
    return AspectRatio(
      aspectRatio: scene.width / scene.height,
      child: CustomPaint(painter: ScenePainter(scene), size: Size.infinite),
    );
  }
}

/// Animacja z JSON-a (scena + pole "animation"). Ma przycisk play/pauza, replay i suwak.
///
///   AnimatedSceneView(json: modelResponse)
class AnimatedSceneView extends StatefulWidget {
  const AnimatedSceneView({
    super.key,
    required this.json,
    this.autoplay = true,
    this.showControls = true,
  });

  final Object json;
  final bool autoplay;
  final bool showControls;

  @override
  State<AnimatedSceneView> createState() => _AnimatedSceneViewState();
}

class _AnimatedSceneViewState extends State<AnimatedSceneView> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);
  Scene? _scene;

  double get _duration => _scene?.animation?.duration ?? 1;
  bool get _loop => _scene?.animation?.loop ?? false;

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((_) {
      if (mounted) setState(() {});
    });
    _load();
  }

  @override
  void didUpdateWidget(AnimatedSceneView old) {
    super.didUpdateWidget(old);
    if (old.json != widget.json) _load();
  }

  void _load() {
    _scene = Scene.tryParse(widget.json);
    _c.duration = Duration(milliseconds: (_duration * 1000).round());
    _c.value = 0;
    if (widget.autoplay && _scene != null) _play(from: 0);
  }

  void _play({double? from}) {
    if (from != null) _c.value = from;
    if (_loop) {
      _c.repeat();
    } else {
      _c.forward(from: _c.value >= 1 ? 0 : null);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scene = _scene;
    if (scene == null) return const SceneError();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AspectRatio(
          aspectRatio: scene.width / scene.height,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) => CustomPaint(
              painter: ScenePainter(scene, time: _c.value * _duration),
              size: Size.infinite,
            ),
          ),
        ),
        if (widget.showControls)
          Row(
            children: [
              IconButton(
                icon: Icon(_c.isAnimating ? Icons.pause : Icons.play_arrow),
                onPressed: () => _c.isAnimating ? _c.stop() : _play(),
              ),
              IconButton(icon: const Icon(Icons.replay), onPressed: () => _play(from: 0)),
              Expanded(
                child: Slider(
                  value: _c.value.clamp(0.0, 1.0),
                  onChanged: (v) {
                    _c.stop();
                    _c.value = v;
                  },
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class SceneError extends StatelessWidget {
  const SceneError({super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border.all(color: Colors.black12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Text('Nie udało się wyświetlić grafiki.'),
      );
}
