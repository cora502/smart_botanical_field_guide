import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_strings.dart';
import '../../models/hotspot_model.dart';
import '../../models/plant_model.dart';
import '../../repositories/plant_repository.dart';
import 'hotspot_web_listener.dart';

/// `.glb` 3D မော်ဒယ်ကို ၃၆၀° လှည့်ကြည့်နိုင်ပြီး Hotspot များကို
/// နှိပ်ကြည့်နိုင်သော Viewer Widget (FR-02)။
class ModelViewerCard extends StatefulWidget {
  const ModelViewerCard({
    super.key,
    required this.plant,
    this.height = 340,
    this.allowFullscreen = true,
  });

  final PlantModel plant;
  final double height;
  final bool allowFullscreen;

  /// Hotspot အသေးစိတ် Bottom Sheet ကို ဖွင့်ပြသည်။
  static void showHotspotSheet(BuildContext context, HotspotModel hotspot) {
    final strings = context.strings;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      backgroundColor: AppColors.surface,
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(22, 4, 22, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.touch_app_rounded,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hotspot.title(strings.isMyanmar),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          hotspot.title(strings.isMyanmar == false),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                hotspot.description(strings.isMyanmar),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              if (hotspot.description(strings.isMyanmar == false).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    hotspot.description(strings.isMyanmar == false),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  @override
  State<ModelViewerCard> createState() => _ModelViewerCardState();
}

class _ModelViewerCardState extends State<ModelViewerCard> {
  late Future<String> _source;
  bool _autoRotate = false;
  bool _viewerReady = kIsWeb;
  String? _viewerError;
  Timer? _readyFallbackTimer;
  VoidCallback? _removeWebHotspotListener;

  static const String _viewerBridgeScript = '''
(function () {
  function report(msg) {
    if (window.ModelViewerBridge && window.ModelViewerBridge.postMessage) {
      window.ModelViewerBridge.postMessage(String(msg));
    }
  }
  try {
    var c = document.createElement('canvas');
    var gl = c.getContext('webgl2') || c.getContext('webgl') || c.getContext('experimental-webgl');
    if (!gl) {
      report('error:webgl-unavailable');
      return;
    }
  } catch (e) {
    report('error:webgl-check-failed');
    return;
  }
  var mv = document.getElementById('plant-viewer');
  if (!mv) {
    report('error:viewer-element-missing');
    return;
  }
  if (mv.loaded) {
    report('ready');
  } else {
    mv.addEventListener('load', function () { report('ready'); });
    mv.addEventListener('error', function (ev) {
      report('error:' + (ev && ev.detail ? JSON.stringify(ev.detail) : 'model-load-failed'));
    });
  }
  mv.addEventListener('click', function (ev) {
    if (!ev.target || !ev.target.closest || !ev.target.closest('.Hotspot')) {
      var pins = mv.querySelectorAll('.Hotspot');
      for (var j = 0; j < pins.length; j++) {
        pins[j].classList.remove('is-open');
      }
    }
  });
})();
''';

  static const String _hotspotsCss = '''
.Hotspot {
  position: relative;
  width: 28px;
  height: 28px;
  padding: 0;
  border-radius: 50%;
  border: 2px solid #ffffff;
  background: rgba(27, 94, 32, 0.94);
  color: #ffffff;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  font-family: system-ui, -apple-system, sans-serif;
  box-shadow: 0 3px 10px rgba(0, 0, 0, 0.28);
  pointer-events: auto;
  cursor: pointer;
  transform: translate(-50%, -50%);
}
.Hotspot:focus {
  outline: none;
}
.mv-pin-num {
  font-size: 11px;
  font-weight: 700;
  line-height: 1;
}
.HotspotAnnotation {
  display: none;
  position: absolute;
  left: 50%;
  bottom: calc(100% + 8px);
  transform: translateX(-50%);
  background: rgba(255, 255, 255, 0.96);
  color: #1f2a1e;
  border: 1px solid #dce5d8;
  border-radius: 8px;
  padding: 5px 10px;
  font-size: 11px;
  font-weight: 700;
  white-space: nowrap;
  box-shadow: 0 4px 12px rgba(0, 0, 0, 0.2);
  pointer-events: none;
  z-index: 10;
}
.Hotspot.is-open .HotspotAnnotation,
.Hotspot:focus .HotspotAnnotation {
  display: block !important;
  opacity: 1 !important;
  visibility: visible !important;
}
''';

  @override
  void initState() {
    super.initState();
    _source = _resolveSource();
    _removeWebHotspotListener = listenForWebHotspotMessages(_handleHotspotTap);
    if (!kIsWeb) _armReadyFallback();
  }

  @override
  void didUpdateWidget(covariant ModelViewerCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.plant.plantId != widget.plant.plantId ||
        oldWidget.plant.modelUrl != widget.plant.modelUrl) {
      _viewerReady = kIsWeb;
      _viewerError = null;
      _source = _resolveSource();
      if (!kIsWeb) _armReadyFallback();
    }
  }

  @override
  void dispose() {
    _readyFallbackTimer?.cancel();
    _removeWebHotspotListener?.call();
    super.dispose();
  }

  void _armReadyFallback() {
    _readyFallbackTimer?.cancel();
    _readyFallbackTimer = Timer(const Duration(seconds: 6), () {
      if (!mounted || _viewerReady || _viewerError != null) return;
      setState(() => _viewerReady = true);
    });
  }

  Future<String> _resolveSource() {
    return context.read<PlantRepository>().resolveModelSource(widget.plant);
  }

  void _retry() {
    setState(() {
      _viewerReady = kIsWeb;
      _viewerError = null;
      _source = _resolveSource();
      if (!kIsWeb) _armReadyFallback();
    });
  }

  void _handleHotspotTap(String hotspotIdOrIndex) {
    if (!mounted) return;
    if (ModalRoute.of(context)?.isCurrent == false) return;
    final hotspots = widget.plant.hotspots;
    for (final hotspot in hotspots) {
      if (hotspot.hotspotId == hotspotIdOrIndex) {
        ModelViewerCard.showHotspotSheet(context, hotspot);
        return;
      }
    }
    final index = int.tryParse(hotspotIdOrIndex);
    if (index != null && index >= 0 && index < hotspots.length) {
      ModelViewerCard.showHotspotSheet(context, hotspots[index]);
    }
  }

  void _onBridgeMessage(String message) {
    if (!mounted) return;
    if (message == 'ready') {
      _readyFallbackTimer?.cancel();
      if (!_viewerReady || _viewerError != null) {
        setState(() {
          _viewerReady = true;
          _viewerError = null;
        });
      }
    } else if (message.startsWith('hotspot:')) {
      _handleHotspotTap(message.substring(8));
    } else if (message.startsWith('error:')) {
      _readyFallbackTimer?.cancel();
      setState(() {
        _viewerReady = false;
        _viewerError = message.substring(6);
      });
    }
  }

  void _openFullscreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => _FullscreenModelPage(plant: widget.plant),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: widget.height,
      decoration: BoxDecoration(
        color: AppColors.modelBackground,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.divider),
      ),
      child: FutureBuilder<String>(
        future: _source,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return _ModelLoading(plant: widget.plant);
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return _ModelError(onRetry: _retry);
          }
          if (_viewerError != null) {
            return _ModelError(onRetry: _retry, detail: _viewerError);
          }
          return _buildViewer(context, snapshot.data!);
        },
      ),
    );
  }

  String _hotspotsKey(List<HotspotModel> hotspots) {
    return hotspots
        .map(
          (h) =>
              '${h.hotspotId}:${h.positionX}:${h.positionY}:${h.positionZ}:${h.normalX}:${h.normalY}:${h.normalZ}:${h.titleEn}:${h.titleMy}:${h.order}',
        )
        .join('|');
  }

  String _escapeHtml(String value) {
    return value
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&#39;');
  }

  String _hotspotsHtml(List<HotspotModel> hotspots, bool isMyanmar) {
    if (hotspots.isEmpty) return '';
    final buffer = StringBuffer();
    for (var index = 0; index < hotspots.length; index++) {
      final hotspot = hotspots[index];
      final safeId = _escapeHtml(hotspot.hotspotId);
      final safeLabel = _escapeHtml(hotspot.title(isMyanmar));
      buffer.writeln(
        '<button class="Hotspot" '
        'slot="hotspot-$safeId" '
        'data-position="${hotspot.positionX}m ${hotspot.positionY}m ${hotspot.positionZ}m" '
        'data-normal="${hotspot.normalX}m ${hotspot.normalY}m ${hotspot.normalZ}m" '
        'data-hotspot-id="$safeId" '
        'data-hotspot-index="$index" '
        'type="button" '
        'tabindex="0" '
        'onclick="event.stopPropagation();var id=this.getAttribute(\'data-hotspot-id\');var w=this.classList.contains(\'is-open\');var r=this.closest(\'model-viewer\')||document;var a=r.querySelectorAll(\'.Hotspot\');for(var i=0;i&lt;a.length;i++){a[i].classList.remove(\'is-open\');}if(!w){this.classList.add(\'is-open\');}else{this.blur();}if(id){if(window.HotspotChannel&amp;&amp;window.HotspotChannel.postMessage){window.HotspotChannel.postMessage(id);}try{window.parent.postMessage(\'kandawgyi-hotspot:\'+id,\'*\');}catch(e){}}">'
        '<span class="mv-pin-num">${index + 1}</span>'
        '<div class="HotspotAnnotation">$safeLabel</div>'
        '</button>',
      );
    }
    return buffer.toString();
  }

  Widget _buildViewer(BuildContext context, String source) {
    final strings = context.strings;
    final hotspotsKey = _hotspotsKey(widget.plant.hotspots);
    final hotspotsHtml = _hotspotsHtml(
      widget.plant.hotspots,
      strings.isMyanmar,
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        ModelViewer(
          key: ValueKey(
            '$source-$_autoRotate-${strings.isMyanmar}-$hotspotsKey',
          ),
          id: 'plant-viewer',
          src: source,
          alt: widget.plant.name(strings.isMyanmar),
          backgroundColor: AppColors.modelBackground,
          loading: Loading.eager,
          reveal: Reveal.auto,
          cameraControls: true,
          disableZoom: false,
          autoRotate: _autoRotate,
          cameraOrbit: '25deg 68deg 105%',
          environmentImage: 'neutral',
          debugLogging: kDebugMode,
          exposure: 1.08,
          interactionPrompt: InteractionPrompt.none,
          innerModelViewerHtml: hotspotsHtml.isEmpty ? null : hotspotsHtml,
          relatedCss: hotspotsHtml.isEmpty ? null : _hotspotsCss,
          relatedJs: kIsWeb ? null : _viewerBridgeScript,
          javascriptChannels: kIsWeb
              ? null
              : {
                  JavascriptChannel(
                    'ModelViewerBridge',
                    onMessageReceived: (msg) =>
                        _onBridgeMessage(msg.message),
                  ),
                  JavascriptChannel(
                    'HotspotChannel',
                    onMessageReceived: (msg) =>
                        _handleHotspotTap(msg.message),
                  ),
                },
        ),
        if (!_viewerReady)
          IgnorePointer(
            child: Container(
              color: AppColors.modelBackground.withValues(alpha: 0.72),
              child: _ModelLoading(plant: widget.plant),
            ),
          ),
        // အပေါ်ဘယ် 3D အမှတ်အသား
        Positioned(
          top: 12,
          left: 12,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const _ViewerBadge(
                icon: Icons.view_in_ar_rounded,
                label: '360° 3D',
              ),
              if (widget.plant.modelSizeMb > 0) ...[
                const SizedBox(width: 6),
                _ViewerBadge(
                  icon: Icons.sd_storage_outlined,
                  label: '${widget.plant.modelSizeMb.toStringAsFixed(2)} MB',
                ),
              ],
            ],
          ),
        ),
        Positioned(
          top: 12,
          right: 12,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _ViewerAction(
                tooltip: context.tr('အလိုအလျောက်လှည့်ရန်', 'Auto-rotate'),
                icon: _autoRotate
                    ? Icons.pause_circle_outline_rounded
                    : Icons.rotate_right_rounded,
                active: _autoRotate,
                onTap: () => setState(() => _autoRotate = !_autoRotate),
              ),
              if (widget.allowFullscreen) ...[
                const SizedBox(width: 6),
                _ViewerAction(
                  tooltip: context.tr('မျက်နှာပြင်အပြည့်', 'Fullscreen'),
                  icon: Icons.fullscreen_rounded,
                  onTap: _openFullscreen,
                ),
              ],
            ],
          ),
        ),
        // အောက်ခြေ အကြံပြုချက်
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 26, 14, 12),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    AppColors.textPrimary.withValues(alpha: 0.55),
                  ],
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.threesixty_rounded,
                    color: Colors.white,
                    size: 17,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      strings.viewerHint,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _FullscreenModelPage extends StatelessWidget {
  const _FullscreenModelPage({required this.plant});

  final PlantModel plant;

  @override
  Widget build(BuildContext context) {
    final isMyanmar = context.strings.isMyanmar;
    return Scaffold(
      appBar: AppBar(title: Text(plant.name(isMyanmar))),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: LayoutBuilder(
            builder: (context, constraints) => ModelViewerCard(
              plant: plant,
              height: constraints.maxHeight,
              allowFullscreen: false,
            ),
          ),
        ),
      ),
    );
  }
}

class _ViewerAction extends StatelessWidget {
  const _ViewerAction({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.active = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active
            ? AppColors.primary
            : Colors.white.withValues(alpha: 0.92),
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 34,
            height: 34,
            child: Icon(
              icon,
              size: 18,
              color: active ? Colors.white : AppColors.primary,
            ),
          ),
        ),
      ),
    );
  }
}

class _ViewerBadge extends StatelessWidget {
  const _ViewerBadge({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: AppColors.primary),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppColors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _ModelLoading extends StatelessWidget {
  const _ModelLoading({required this.plant});

  final PlantModel plant;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 34,
            height: 34,
            child: CircularProgressIndicator(strokeWidth: 3),
          ),
          const SizedBox(height: 14),
          Text(
            context.strings.modelLoading,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 4),
          Text(
            plant.name(context.strings.isMyanmar),
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ],
      ),
    );
  }
}

class _ModelError extends StatelessWidget {
  const _ModelError({required this.onRetry, this.detail});

  final VoidCallback onRetry;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final isWebGlIssue =
        detail != null && detail!.toLowerCase().contains('webgl');
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.view_in_ar_outlined,
              size: 44,
              color: AppColors.textSecondary,
            ),
            const SizedBox(height: 10),
            Text(
              isWebGlIssue
                  ? context.tr(
                      'ဤစက်ပစ္စည်း/Emulator တွင် WebGL 3D ပံ့ပိုးမှု မရှိသေးပါ။',
                      'WebGL 3D rendering is not supported on this device/emulator.',
                    )
                  : context.strings.modelError,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (detail != null && detail!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                detail!,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(context.strings.retry),
            ),
          ],
        ),
      ),
    );
  }
}
