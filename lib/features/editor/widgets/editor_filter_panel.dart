// Compact Filter / Adjust panel — per-clip [ClipFilterState], live callbacks.

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/clip_filter_state.dart';
import '../../projects/models/curve_point.dart';
import '../../projects/models/hsl_bands.dart';
import '../../projects/models/lut_cube.dart';
import '../../projects/models/preview_look.dart';
import '../models/filter_catalog.dart';
import 'editor_tool_panel_shell.dart';

class EditorFilterPanel extends StatefulWidget {
  const EditorFilterPanel({
    super.key,
    required this.state,
    required this.onChanged,
    required this.onConfirm,
    this.onBack,
    this.matchColorSources = const [],
    this.onMatchColor,
    this.onAutoColorGrade,
    this.autoColorGradeBusy = false,
  });

  final ClipFilterState state;
  final ValueChanged<ClipFilterState> onChanged;
  final VoidCallback onConfirm;
  final VoidCallback? onBack;

  /// Other clips available as Match Color sources (label + id).
  final List<({String id, String label})> matchColorSources;

  /// Called when user picks a source clip to copy grade from.
  final ValueChanged<String>? onMatchColor;

  /// One-tap Auto Color Grade (preset id string, e.g. `auto`, `cinematic`).
  final ValueChanged<String>? onAutoColorGrade;

  /// True while auto grade is sampling a frame.
  final bool autoColorGradeBusy;

  @override
  State<EditorFilterPanel> createState() => _EditorFilterPanelState();
}

class _EditorFilterPanelState extends State<EditorFilterPanel>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;
  late ClipFilterState _state;
  FilterStylePack? _packFilter;
  HslBandId _hslBand = HslBandId.red;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
    _state = widget.state;
  }

  @override
  void didUpdateWidget(covariant EditorFilterPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state) {
      _state = widget.state;
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  void _emit(ClipFilterState next) {
    setState(() => _state = next);
    widget.onChanged(next);
  }

  void _selectFilter(FilterSpec filter) {
    // Preset only — do not wipe independent adjustments.
    _emit(
      _state.copyWith(
        filterId: filter.id,
        intensity: filter.defaultIntensity,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    return EditorToolPanelShell(
      title: 'Filter',
      onConfirm: widget.onConfirm,
      onBack: widget.onBack,
      height: null,
      child: Column(
        children: [
          TabBar(
            controller: _tabs,
            dividerHeight: 0,
            labelColor: home.linkTextColor,
            unselectedLabelColor: home.actionLabelColor,
            tabs: const [
              Tab(text: 'FILTER'),
              Tab(text: 'ADJUST'),
              Tab(text: 'HSL'),
              Tab(text: 'CURVE'),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                _filterTab(home),
                _adjustTab(home),
                _hslTab(home),
                _curveTab(home),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterTab(EditorHomeTheme home) {
    final filters = _packFilter == null
        ? FilterCatalog.filters
        : FilterCatalog.filtersInPack(_packFilter!);
    // Needs ~216px of body; collage/photo docks give less, so scroll rather
    // than overflow (no Spacer/Expanded — they need bounded height).
    return SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 34,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(10, 4, 10, 0),
            children: [
              _packChip(home, null, 'All'),
              for (final pack in FilterStylePack.values)
                _packChip(home, pack, FilterCatalog.packLabel(pack)),
            ],
          ),
        ),
        // Fixed height — never Expanded here. Pack chips + intensity + LUT
        // already fill a compact dock; Expanded collapsed this strip to ~0.
        SizedBox(
          height: 72,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
            itemCount: filters.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final filter = filters[index];
              final selected = _state.filterId == filter.id;
              return AnimatedScale(
                scale: selected ? 1.05 : 1.0,
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeInOut,
                child: GestureDetector(
                  onTap: () => _selectFilter(filter),
                  child: SizedBox(
                    width: 58,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: selected
                                  ? home.linkTextColor
                                  : Colors.white24,
                              width: selected ? 2 : 1,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: ColorFiltered(
                            colorFilter: ColorFilter.matrix(
                              PreviewLook.filterMatrix(filter.name),
                            ),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    filter.thumbnail,
                                    Color.lerp(
                                          filter.thumbnail,
                                          Colors.white,
                                          0.35,
                                        ) ??
                                        filter.thumbnail,
                                    Color.lerp(
                                          filter.thumbnail,
                                          Colors.black,
                                          0.25,
                                        ) ??
                                        filter.thumbnail,
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          filter.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: home.brandTextColor,
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            children: [
              const Text(
                'Intensity',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
              ),
              const SizedBox(width: 8),
              Text(
                '${(_state.intensity * 100).toInt()}%',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: home.linkTextColor,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Slider(
                  value: _state.intensity.clamp(0.0, 1.0),
                  min: 0.0,
                  max: 1.0,
                  onChanged: (v) => _emit(_state.copyWith(intensity: v)),
                ),
              ),
              _miniReset(
                home,
                onTap: () => _emit(_state.copyWith(intensity: 1.0)),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
          child: Row(
            children: [
              TextButton.icon(
                onPressed: _importLut,
                icon: const Icon(Icons.upload_file, size: 16),
                label: Text(
                  _state.lutPath == null ? 'Import .cube LUT' : 'LUT attached',
                  style: const TextStyle(fontSize: 11),
                ),
              ),
              if (_state.lutPath != null)
                TextButton(
                  onPressed: () {
                    LutPreviewCache.invalidate(_state.lutPath);
                    _emit(_state.copyWith(clearLutPath: true));
                  },
                  child: const Text('Clear', style: TextStyle(fontSize: 11)),
                ),
              if (widget.matchColorSources.isNotEmpty &&
                  widget.onMatchColor != null) ...[
                const SizedBox(width: 4),
                TextButton.icon(
                  onPressed: () => _pickMatchColor(context),
                  icon: const Icon(Icons.palette_outlined, size: 16),
                  label: const Text(
                    'Match Color',
                    style: TextStyle(fontSize: 11),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
      ),
    );
  }

  Future<void> _pickMatchColor(BuildContext context) async {
    final sources = widget.matchColorSources;
    final onMatch = widget.onMatchColor;
    if (sources.isEmpty || onMatch == null) return;
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.editorHomeTheme.createCardColor,
      builder: (ctx) {
        final home = ctx.editorHomeTheme;
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Text(
                  'Match color from…',
                  style: TextStyle(
                    color: home.brandTextColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
              for (final source in sources)
                ListTile(
                  dense: true,
                  title: Text(
                    source.label,
                    style: TextStyle(color: home.brandTextColor),
                  ),
                  onTap: () => Navigator.pop(ctx, source.id),
                ),
            ],
          ),
        );
      },
    );
    if (picked != null) onMatch(picked);
  }

  Future<void> _importLut() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['cube'],
    );
    final path = file?.path;
    if (path == null) return;
    try {
      await LutCube.loadFile(path);
      _emit(_state.copyWith(lutPath: path));
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text('LUT attached — applied on export (not live preview)'),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('Invalid .cube LUT file')),
        );
      }
    }
  }

  Widget _packChip(EditorHomeTheme home, FilterStylePack? pack, String label) {
    final selected = _packFilter == pack;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: GestureDetector(
        onTap: () => setState(() => _packFilter = pack),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: selected
                ? home.linkTextColor.withValues(alpha: 0.18)
                : Colors.white10,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? home.linkTextColor : Colors.white24,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: selected ? home.linkTextColor : home.actionLabelColor,
            ),
          ),
        ),
      ),
    );
  }

  Widget _hslTab(EditorHomeTheme home) {
    final adj = _state.hslBands.band(_hslBand);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Select a color, then tune H / S / L',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: home.actionLabelColor,
                ),
              ),
            ),
            GestureDetector(
              onTap: () => _emit(
                _state.copyWith(hslBands: HslBandsState.identity),
              ),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  border: Border.all(color: home.actionLabelColor),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Reset',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: home.actionLabelColor,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: HslBandId.values.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final id = HslBandId.values[index];
              final selected = id == _hslBand;
              final active = !_state.hslBands.band(id).isIdentity;
              return GestureDetector(
                onTap: () => setState(() => _hslBand = id),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Color(id.swatchArgb),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected
                          ? home.linkTextColor
                          : active
                              ? Colors.white70
                              : Colors.white24,
                      width: selected ? 2.5 : 1,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _hslBand.label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: home.brandTextColor,
          ),
        ),
        const SizedBox(height: 8),
        _adjSlider(
          home,
          label: 'Hue',
          value: adj.hue,
          onChanged: (v) => _emit(
            _state.copyWith(
              hslBands: _state.hslBands.copyWithBand(
                _hslBand,
                adj.copyWith(hue: v),
              ),
            ),
          ),
          onReset: () => _emit(
            _state.copyWith(
              hslBands: _state.hslBands.copyWithBand(
                _hslBand,
                adj.copyWith(hue: 0),
              ),
            ),
          ),
        ),
        _adjSlider(
          home,
          label: 'Saturation',
          value: adj.saturation,
          onChanged: (v) => _emit(
            _state.copyWith(
              hslBands: _state.hslBands.copyWithBand(
                _hslBand,
                adj.copyWith(saturation: v),
              ),
            ),
          ),
          onReset: () => _emit(
            _state.copyWith(
              hslBands: _state.hslBands.copyWithBand(
                _hslBand,
                adj.copyWith(saturation: 0),
              ),
            ),
          ),
        ),
        _adjSlider(
          home,
          label: 'Luminance',
          value: adj.luminance,
          onChanged: (v) => _emit(
            _state.copyWith(
              hslBands: _state.hslBands.copyWithBand(
                _hslBand,
                adj.copyWith(luminance: v),
              ),
            ),
          ),
          onReset: () => _emit(
            _state.copyWith(
              hslBands: _state.hslBands.copyWithBand(
                _hslBand,
                adj.copyWith(luminance: 0),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _curveTab(EditorHomeTheme home) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Drag to add/move points',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: home.actionLabelColor,
                ),
              ),
              GestureDetector(
                onTap: () => _emit(_state.copyWith(curvePoints: kIdentityCurve)),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(color: home.actionLabelColor),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Reset',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: home.actionLabelColor,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _CurveEditor(
              points: _state.curvePoints,
              lineColor: home.linkTextColor,
              gridColor: home.actionLabelColor.withValues(alpha: 0.25),
              onChanged: (next) => _emit(_state.copyWith(curvePoints: next)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _adjustTab(EditorHomeTheme home) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      children: [
        if (widget.onAutoColorGrade != null) ...[
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final preset in const [
                  ('auto', 'Auto'),
                  ('cinematic', 'Cinema'),
                  ('vibrant', 'Vibrant'),
                  ('soft', 'Soft'),
                  ('cool', 'Cool'),
                  ('warm', 'Warm'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ActionChip(
                      label: Text(
                        widget.autoColorGradeBusy && preset.$1 == 'auto'
                            ? '…'
                            : preset.$2,
                        style: const TextStyle(fontSize: 11),
                      ),
                      onPressed: widget.autoColorGradeBusy
                          ? null
                          : () => widget.onAutoColorGrade!(preset.$1),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
        ],
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => _emit(
              ClipFilterState(
                filterId: _state.filterId,
                intensity: _state.intensity,
              ),
            ),
            child: Text(
              'Reset all adjustments',
              style: TextStyle(
                color: home.linkTextColor,
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
          ),
        ),
        _adjSlider(
          home,
          label: 'Brightness',
          value: _state.brightness,
          onChanged: (v) => _emit(_state.copyWith(brightness: v)),
          onReset: () => _emit(_state.copyWith(brightness: 0)),
        ),
        _adjSlider(
          home,
          label: 'Contrast',
          value: _state.contrast,
          onChanged: (v) => _emit(_state.copyWith(contrast: v)),
          onReset: () => _emit(_state.copyWith(contrast: 0)),
        ),
        _adjSlider(
          home,
          label: 'Saturation',
          value: _state.saturation,
          onChanged: (v) => _emit(_state.copyWith(saturation: v)),
          onReset: () => _emit(_state.copyWith(saturation: 0)),
        ),
        _adjSlider(
          home,
          label: 'Exposure',
          value: _state.exposure,
          onChanged: (v) => _emit(_state.copyWith(exposure: v)),
          onReset: () => _emit(_state.copyWith(exposure: 0)),
        ),
        _adjSlider(
          home,
          label: 'Temperature',
          value: _state.temperature,
          onChanged: (v) => _emit(_state.copyWith(temperature: v)),
          onReset: () => _emit(_state.copyWith(temperature: 0)),
          leftHint: 'Cool',
          rightHint: 'Warm',
        ),
        _adjSlider(
          home,
          label: 'Tint',
          value: _state.tint,
          onChanged: (v) => _emit(_state.copyWith(tint: v)),
          onReset: () => _emit(_state.copyWith(tint: 0)),
          leftHint: 'Green',
          rightHint: 'Magenta',
        ),
        _adjSlider(
          home,
          label: 'Hue (HSL)',
          value: _state.hue,
          onChanged: (v) => _emit(_state.copyWith(hue: v)),
          onReset: () => _emit(_state.copyWith(hue: 0)),
          leftHint: 'Shift −',
          rightHint: 'Shift +',
        ),
        _adjSlider(
          home,
          label: 'Highlights',
          value: _state.highlights,
          onChanged: (v) => _emit(_state.copyWith(highlights: v)),
          onReset: () => _emit(_state.copyWith(highlights: 0)),
        ),
        _adjSlider(
          home,
          label: 'Shadows',
          value: _state.shadows,
          onChanged: (v) => _emit(_state.copyWith(shadows: v)),
          onReset: () => _emit(_state.copyWith(shadows: 0)),
        ),
        _adjSlider(
          home,
          label: 'Sharpen',
          value: _state.sharpen,
          onChanged: (v) => _emit(_state.copyWith(sharpen: v)),
          onReset: () => _emit(_state.copyWith(sharpen: 0)),
        ),
        _adjSlider(
          home,
          label: 'Fade',
          value: _state.fade,
          min: 0,
          max: 1,
          onChanged: (v) => _emit(_state.copyWith(fade: v)),
          onReset: () => _emit(_state.copyWith(fade: 0)),
        ),
        _adjSlider(
          home,
          label: 'Vignette',
          value: _state.vignette,
          min: 0,
          max: 1,
          onChanged: (v) => _emit(_state.copyWith(vignette: v)),
          onReset: () => _emit(_state.copyWith(vignette: 0)),
        ),
        _adjSlider(
          home,
          label: 'Beauty',
          value: _state.beauty,
          min: 0,
          max: 1,
          onChanged: (v) => _emit(_state.copyWith(beauty: v)),
          onReset: () => _emit(_state.copyWith(beauty: 0)),
        ),
      ],
    );
  }

  Widget _miniReset(EditorHomeTheme home, {required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          border: Border.all(color: home.actionLabelColor),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          'Reset',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: home.actionLabelColor,
          ),
        ),
      ),
    );
  }

  Widget _adjSlider(
    EditorHomeTheme home, {
    required String label,
    required double value,
    required ValueChanged<double> onChanged,
    required VoidCallback onReset,
    double min = -1,
    double max = 1,
    String? leftHint,
    String? rightHint,
  }) {
    final display = min >= 0
        ? '${(value * 100).round()}'
        : () {
            final v = (value * 100).round();
            return v >= 0 ? '+$v' : '$v';
          }();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        if (leftHint != null && rightHint != null)
          Row(
            children: [
              Text(
                leftHint,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  color: home.actionLabelColor,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: Slider(
                    value: value.clamp(min, max),
                    min: min,
                    max: max,
                    divisions: 200,
                    onChanged: onChanged,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                rightHint,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  color: home.actionLabelColor,
                ),
              ),
            ],
          )
        else
          SizedBox(
            height: 48,
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              divisions: 200,
              onChanged: onChanged,
            ),
          ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              display,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: home.linkTextColor,
              ),
            ),
            GestureDetector(
              onTap: onReset,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  border: Border.all(color: home.actionLabelColor),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Reset',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: home.actionLabelColor,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}

/// Interactive tone-curve graph: drag points to move, tap the line to add a
/// point, double-tap a middle point to remove it. Endpoints (x=0, x=1) stay
/// fixed on x and can only move on y (gain/lift).
class _CurveEditor extends StatefulWidget {
  const _CurveEditor({
    required this.points,
    required this.lineColor,
    required this.gridColor,
    required this.onChanged,
  });

  final List<CurvePoint> points;
  final Color lineColor;
  final Color gridColor;
  final ValueChanged<List<CurvePoint>> onChanged;

  @override
  State<_CurveEditor> createState() => _CurveEditorState();
}

class _CurveEditorState extends State<_CurveEditor> {
  int? _dragIndex;

  // While dragging, the graph paints from this local copy — instant, since
  // it's a plain setState with no provider/video-preview rebuild — and only
  // pushes to [widget.onChanged] (which feeds the live color preview) at a
  // throttled cadence. Raw pointer-move events can fire far faster than the
  // preview needs to repaint, and forwarding every one of them was the
  // source of the lag/dropped frames.
  List<CurvePoint>? _localPoints;
  DateTime _lastEmit = DateTime.fromMillisecondsSinceEpoch(0);
  static const _emitInterval = Duration(milliseconds: 40);

  List<CurvePoint> get _points => _localPoints ?? widget.points;

  void _emit(List<CurvePoint> next, {bool force = false}) {
    setState(() => _localPoints = next);
    final now = DateTime.now();
    if (!force && now.difference(_lastEmit) < _emitInterval) return;
    _lastEmit = now;
    widget.onChanged(next);
  }

  int? _nearestPointIndex(Offset normalized, {double hitRadius = 0.07}) {
    var best = -1;
    var bestDist = double.infinity;
    for (var i = 0; i < _points.length; i++) {
      final p = _points[i];
      final d = (Offset(p.x, p.y) - normalized).distanceSquared;
      if (d < bestDist) {
        bestDist = d;
        best = i;
      }
    }
    if (best < 0) return null;
    return bestDist <= hitRadius * hitRadius ? best : null;
  }

  Offset _toNormalized(Offset local, Size size) {
    final x = (local.dx / size.width).clamp(0.0, 1.0);
    final y = (1 - local.dy / size.height).clamp(0.0, 1.0);
    return Offset(x, y);
  }

  void _onPanStart(DragStartDetails details, Size size) {
    final n = _toNormalized(details.localPosition, size);
    _dragIndex = _nearestPointIndex(n);
  }

  void _onPanUpdate(DragUpdateDetails details, Size size) {
    final index = _dragIndex;
    if (index == null) return;
    final n = _toNormalized(details.localPosition, size);
    final isEndpoint = index == 0 || index == _points.length - 1;
    final next = [..._points];
    final prevX = index == 0 ? 0.0 : next[index - 1].x + 0.02;
    final nextX = index == _points.length - 1 ? 1.0 : next[index + 1].x - 0.02;
    final x = isEndpoint ? next[index].x : n.dx.clamp(prevX, nextX);
    next[index] = CurvePoint(x, n.dy).clamped();
    _emit(next);
  }

  void _onPanEnd() {
    _dragIndex = null;
    // Guarantee the exact final value reaches the preview/provider even if
    // the last update landed inside the throttle window.
    final local = _localPoints;
    if (local != null) _emit(local, force: true);
  }

  void _onTapUp(TapUpDetails details, Size size) {
    final n = _toNormalized(details.localPosition, size);
    final hit = _nearestPointIndex(n);
    if (hit != null) return; // Handled as a drag target, not a new point.
    if (_points.length >= 7) return; // Keep the curve editable, not noisy.
    final next = [..._points, CurvePoint(n.dx, n.dy).clamped()]
      ..sort((a, b) => a.x.compareTo(b.x));
    _emit(next, force: true);
  }

  void _onDoubleTapAt(Offset local, Size size) {
    final n = _toNormalized(local, size);
    final hit = _nearestPointIndex(n);
    if (hit == null || hit == 0 || hit == _points.length - 1) return;
    final next = [..._points]..removeAt(hit);
    _emit(next, force: true);
  }

  @override
  void didUpdateWidget(covariant _CurveEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    // External change (e.g. Reset) — drop any stale local drag state.
    if (_dragIndex == null && oldWidget.points != widget.points) {
      _localPoints = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        Offset? lastTapLocal;
        return GestureDetector(
          onPanStart: (d) => _onPanStart(d, size),
          onPanUpdate: (d) => _onPanUpdate(d, size),
          onPanEnd: (_) => _onPanEnd(),
          onTapUp: (d) {
            lastTapLocal = d.localPosition;
            _onTapUp(d, size);
          },
          onDoubleTap: () {
            final local = lastTapLocal;
            if (local != null) _onDoubleTapAt(local, size);
          },
          child: CustomPaint(
            size: size,
            painter: _CurvePainter(
              points: _points,
              lineColor: widget.lineColor,
              gridColor: widget.gridColor,
            ),
          ),
        );
      },
    );
  }
}

class _CurvePainter extends CustomPainter {
  _CurvePainter({
    required this.points,
    required this.lineColor,
    required this.gridColor,
  });

  final List<CurvePoint> points;
  final Color lineColor;
  final Color gridColor;

  Offset _plot(CurvePoint p, Size size) =>
      Offset(p.x * size.width, (1 - p.y) * size.height);

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 1; i < 4; i++) {
      final x = size.width * i / 4;
      final y = size.height * i / 4;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final identityPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, 0),
      identityPaint,
    );

    final sorted = [...points]..sort((a, b) => a.x.compareTo(b.x));
    final curvePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    final path = Path()..moveTo(_plot(sorted.first, size).dx, _plot(sorted.first, size).dy);
    for (final p in sorted.skip(1)) {
      final o = _plot(p, size);
      path.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(path, curvePaint);

    final pointPaint = Paint()..color = lineColor;
    final pointBorder = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final p in sorted) {
      final o = _plot(p, size);
      canvas.drawCircle(o, 6, pointPaint);
      canvas.drawCircle(o, 6, pointBorder);
    }
  }

  @override
  bool shouldRepaint(covariant _CurvePainter oldPainter) =>
      oldPainter.points != points ||
      oldPainter.lineColor != lineColor ||
      oldPainter.gridColor != gridColor;
}
