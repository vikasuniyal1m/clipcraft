// Compact Filter / Adjust panel — per-clip [ClipFilterState], live callbacks.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/clip_filter_state.dart';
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
  });

  final ClipFilterState state;
  final ValueChanged<ClipFilterState> onChanged;
  final VoidCallback onConfirm;
  final VoidCallback? onBack;

  @override
  State<EditorFilterPanel> createState() => _EditorFilterPanelState();
}

class _EditorFilterPanelState extends State<EditorFilterPanel>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;
  late ClipFilterState _state;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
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
            tabs: const [Tab(text: 'FILTER'), Tab(text: 'ADJUST')],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                _filterTab(home),
                _adjustTab(home),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterTab(EditorHomeTheme home) {
    return Column(
      children: [
        Expanded(
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
            itemCount: FilterCatalog.filters.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final filter = FilterCatalog.filters[index];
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
                        const SizedBox(height: 4),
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
      ],
    );
  }

  Widget _adjustTab(EditorHomeTheme home) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      children: [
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
