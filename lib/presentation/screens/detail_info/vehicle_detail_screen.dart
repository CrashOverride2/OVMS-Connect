import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import 'package:ovms_connect/core/models/vehicle.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/providers/metric_watch.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/mqtt_service.dart';
import 'package:ovms_connect/core/services/layout_bundle_zip.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/constants.dart' as constants;
import 'package:ovms_connect/core/utils/feature_hints.dart';
import 'package:ovms_connect/core/utils/vehicle_image_files.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/tab_swipe_detector.dart';
import 'package:ovms_connect/presentation/widgets/feature_hint_overlay.dart';
import 'package:ovms_connect/presentation/widgets/folding_tool_stack.dart';
import 'package:ovms_connect/presentation/widgets/metric_refresh_indicator.dart';
import 'package:ovms_connect/presentation/widgets/vehicle_overlays.dart';
import 'package:ovms_connect/presentation/widgets/layout_editor/data_point_editor_dialog.dart';
import 'package:ovms_connect/presentation/widgets/layout_editor/layout_editor_shared.dart';
import 'package:ovms_connect/presentation/widgets/layout_editor/layout_grid.dart';
import 'package:ovms_connect/presentation/widgets/layout_editor/layout_widget_type.dart';
import 'package:ovms_connect/presentation/widgets/layout_editor/stateful_icon_editor_dialog.dart';
import 'package:ovms_connect/presentation/widgets/layout_editor/tyre_data_editor_dialog.dart';
import 'package:ovms_connect/presentation/widgets/vehicle_render_image.dart';
import 'package:archive/archive.dart';
import 'package:file_selector/file_selector.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

/// The `layout.json` entry of an exported layout bundle. Its size must be the
/// encoded byte count, not the string length: a non-ASCII label would declare
/// a size standard unzip tools reject.
@visibleForTesting
ArchiveFile layoutDocumentArchiveFile(VehicleLayoutConfig layout) {
  final bytes = utf8.encode(jsonEncode(layout.toJson()));
  return ArchiveFile(kLayoutBundleDocumentEntry, bytes.length, bytes);
}

class VehicleDetailScreenController {
  final ValueNotifier<bool> isEditing = ValueNotifier<bool>(false);

  /// Whether the stage is zoomed in. The home shell reads it for its tab swipe:
  /// a zoomed stage keeps the one-finger drag for panning, an unzoomed one lets
  /// it through.
  final ValueNotifier<bool> isZoomed = ValueNotifier<bool>(false);
  VoidCallback? _toggleCallback;

  void toggleEdit() => _toggleCallback?.call();

  void _bind(VoidCallback callback) {
    _toggleCallback = callback;
  }

  void _unbind(VoidCallback callback) {
    if (_toggleCallback == callback) _toggleCallback = null;
  }

  void dispose() {
    isEditing.dispose();
    isZoomed.dispose();
  }
}

class VehicleDetailScreen extends StatefulWidget {
  final VehicleDetailScreenController? controller;

  /// Marks the car stage for the home shell's one-off hint. The editor's own
  /// hint belongs to this screen.
  final GlobalKey? hintStageKey;

  const VehicleDetailScreen({super.key, this.controller, this.hintStageKey});

  @override
  State<VehicleDetailScreen> createState() => _VehicleDetailScreenState();
}

class _VehicleDetailScreenState extends State<VehicleDetailScreen> {
  /// Stage aspect ratios. Fixed: the renders are drawn to them, and stored
  /// overlay positions are fractions of the box.
  static const double _topViewAspect = 2.0 / 3.0;
  static const double _sideViewAspect = 3.0 / 2.0;

  final GlobalKey _imageKey = GlobalKey();
  VehicleLayoutConfig? _editingLayout;
  Vehicle? _editingVehicle;
  bool _isEditMode = false;
  bool _isProcessingImport = false;
  bool _isEditingTopView = true;
  late final VoidCallback _controllerToggle;
  late OvmsDataProvider _provider;

  /// Changes on every entry into and exit from edit mode. A photo pick or
  /// import that returns to another session must not write into it.
  int _editSession = 0;

  /// The vehicle's own photos when this edit began. A save deletes those the
  /// vehicle no longer names; nothing else would.
  Set<String> _editStartImages = const {};

  /// Photos copied in during this edit. A save deletes those it does not keep,
  /// a discard deletes all of them.
  final Set<String> _editCopies = {};

  /// Whether a layout save is under way; further save taps are ignored.
  bool _isSaving = false;

  /// Whether the one-off editor hint is up. Decided on entering edit mode,
  /// since the controls it points at only exist then, and cleared with it.
  bool _showEditorHint = false;
  final GlobalKey _viewSwitchKey = GlobalKey();
  final GlobalKey _stageKey = GlobalKey();
  /// The editor's tool stack, for the hint. Renewed on every entry into edit
  /// mode: the scaffold animates the outgoing floating button beside the
  /// incoming one, and a quick re-entry would put one key in both.
  GlobalKey _editorButtonsKey = GlobalKey();

  Vehicle _cloneVehicle(Vehicle vehicle) => Vehicle.fromJson(
      jsonDecode(jsonEncode(vehicle.toJson())) as Map<String, dynamic>);

  VehicleLayoutConfig _cloneLayout(VehicleLayoutConfig? layout) {
    if (layout == null) {
      return VehicleLayoutConfig(
          dataPoints: [], statefulIconPoints: [], tyreDataPoints: [],
          sideDataPoints: [], sideStatefulIconPoints: [], sideTyreDataPoints: []);
    }
    return VehicleLayoutConfig.fromJson(
        jsonDecode(jsonEncode(layout.toJson())) as Map<String, dynamic>);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _provider = context.read<OvmsDataProvider>();
    _syncFromProvider();
  }

  @override
  void initState() {
    super.initState();
    _controllerToggle = _toggleEditMode;
    widget.controller?._bind(_controllerToggle);
    _stageTransform.addListener(_reportZoom);
  }

  /// The stage's pan and zoom, held only for [_reportZoom].
  final TransformationController _stageTransform = TransformationController();

  final ValueNotifier<bool> _stageZoomed = ValueNotifier<bool>(false);

  /// Scale from which the stage keeps a one-finger drag. Not 1.0: a pinch
  /// rarely ends on exactly 1, and an invisible zoom would block the tab swipe.
  static const double _zoomedFrom = 1.1;

  void _reportZoom() {
    final zoomed = _stageTransform.value.getMaxScaleOnAxis() >= _zoomedFrom;
    _stageZoomed.value = zoomed;
    widget.controller?.isZoomed.value = zoomed;
  }

  @override
  void didUpdateWidget(covariant VehicleDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._unbind(_controllerToggle);
      widget.controller?._bind(_controllerToggle);
    }
  }

  @override
  void dispose() {
    widget.controller?._unbind(_controllerToggle);
    // Leaving with an edit open discards it.
    if (_isEditMode) _discardEdit();
    _stageTransform.dispose();
    _stageZoomed.dispose();
    super.dispose();
  }

  // The base image under the overlays, cached because it never depends on a
  // metric: returning the identical widget instance lets the framework skip it,
  // and the RepaintBoundary keeps overlay repaints off the full-size photo.

  String? _carImageCacheKey;
  Widget? _carImageCache;

  Widget _carImage(
    String? path,
    BoxConstraints constraints,
    AppLocalizations l10n,
  ) {
    final key = '${l10n.localeName}|${constraints.maxWidth}x'
        '${constraints.maxHeight}|$path';
    final cached = _carImageCache;
    if (cached != null && key == _carImageCacheKey) return cached;

    final Widget built;
    if (path == null) {
      // Full stage size, like the image branches: drops and the grid snap are
      // measured against this box.
      built = Container(
        key: _imageKey,
        width: constraints.maxWidth,
        height: constraints.maxHeight,
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.textTertiary),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Center(
          child: Text(l10n.vehicleInfo_carImageError,
              style: TextStyle(color: AppColors.textTertiary)),
        ),
      );
    } else {
      built = RepaintBoundary(
        child: p.isAbsolute(path)
            ? Image(
                image: vehicleRenderImage(path),
                key: _imageKey,
                width: constraints.maxWidth,
                height: constraints.maxHeight,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) => Center(
                  child: Text(l10n.vehicleInfo_carImageError,
                      style: TextStyle(color: AppColors.textTertiary)),
                ),
              )
            : Image.asset(
                path,
                key: _imageKey,
                width: constraints.maxWidth,
                height: constraints.maxHeight,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) {
                  appLog("Error loading car image $path: $error");
                  return Center(
                    child: Text(l10n.vehicleInfo_carImageError,
                        style: TextStyle(color: AppColors.textTertiary)),
                  );
                },
              ),
      );
    }

    _carImageCacheKey = key;
    _carImageCache = built;
    return built;
  }

  /// Discards an edit whose vehicle is no longer the active one. Runs on every
  /// dependency change, several per second while driving, so keep it cheap: the
  /// editing copies are made in [_toggleEditMode].
  void _syncFromProvider() {
    if (_isEditMode && _editingVehicle?.id != _provider.activeVehicle?.id) {
      _discardEdit();
    }
    // Post-frame: the shell's pencil listens, and changing it during a build
    // would rebuild an ancestor. A screen disposed in edit mode (a tablet's
    // pane) leaves the flag set for the next one.
    if (widget.controller?.isEditing.value != _isEditMode) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.controller?.isEditing.value = _isEditMode;
      });
    }
  }

  /// Leaves edit mode without saving and deletes the photos copied in for it.
  /// No `setState`: called from [didChangeDependencies] and [dispose].
  void _discardEdit() {
    final vehicleId = _editingVehicle?.id;
    final copies = Set.of(_editCopies);
    _isEditMode = false;
    _showEditorHint = false;
    _editSession++;
    _editingVehicle = null;
    _editingLayout = null;
    _editStartImages = const {};
    _editCopies.clear();
    if (vehicleId != null && copies.isNotEmpty) {
      unawaited(_deleteUnreferencedImages(copies, vehicleId));
    }
  }

  /// Deletes those of [candidates] no saved vehicle names, and evicts their
  /// decodes. Only photos this app wrote for [vehicleId]
  /// (`isOwnVehicleImageFile`), never a bundled render or a file elsewhere.
  Future<void> _deleteUnreferencedImages(
      Set<String> candidates, String vehicleId) async {
    try {
      final documents = await getApplicationDocumentsDirectory();
      final deleted = await deleteUnreferencedVehicleImages(
        candidates,
        vehicleId: vehicleId,
        vehicles: _provider.savedVehicles,
        documentsDir: documents.path,
      );
      for (final path in deleted) {
        unawaited(vehicleRenderImage(path).evict());
      }
    } catch (e) {
      appLog('Could not clean up replaced vehicle images: $e');
    }
  }

  void _ensureLayoutLists() {
    _editingLayout ??= VehicleLayoutConfig(
        dataPoints: [], statefulIconPoints: [], tyreDataPoints: [],
        sideDataPoints: [], sideStatefulIconPoints: [], sideTyreDataPoints: []);
    _editingLayout!.dataPoints ??= [];
    _editingLayout!.statefulIconPoints ??= [];
    _editingLayout!.tyreDataPoints ??= [];
    _editingLayout!.sideDataPoints ??= [];
    _editingLayout!.sideStatefulIconPoints ??= [];
    _editingLayout!.sideTyreDataPoints ??= [];
  }

  VehicleLayoutConfig? _activeLayoutConfig(OvmsDataProvider provider) {
    return _isEditMode ? _editingLayout : provider.activeVehicleLayoutConfig;
  }

  Vehicle? _activeVehicleForView(OvmsDataProvider provider) {
    return _isEditMode ? _editingVehicle : provider.activeVehicle;
  }

  OverlayPoint _copyOverlayPointWithPosition(
    OverlayPoint point,
    double xPercent,
    double yPercent, {
    double? widthPercent,
    double? heightPercent,
  }) {
    return OverlayPoint(
      xPercent: xPercent,
      yPercent: yPercent,
      widthPercent: widthPercent ?? point.widthPercent,
      heightPercent: heightPercent ?? point.heightPercent,
      rotationDegrees: point.rotationDegrees,
      activeStateImagePath: point.activeStateImagePath,
      inactiveStateImagePath: point.inactiveStateImagePath,
      isFullSize: point.isFullSize,
    );
  }

  void _toggleEditMode() {
    final active = _provider.activeVehicle;
    if (active == null) return;

    if (_isEditMode) {
      // A second tap during the save would write the vehicle twice.
      if (_isSaving) return;
      unawaited(_saveLayout());
    } else {
      setState(() {
        _isEditMode = true;
        _editSession++;
        _editorButtonsKey = GlobalKey();
        _editingVehicle = _cloneVehicle(active);
        _editingLayout = _cloneLayout(_provider.activeVehicleLayoutConfig);
        _ensureLayoutLists();
        _isEditingTopView = true;
        _editStartImages = {
          if (active.customTopImagePath != null) active.customTopImagePath!,
          if (active.customSideImagePath != null) active.customSideImagePath!,
        };
        _editCopies.clear();
      });
      _maybeShowEditorHint();
    }
    widget.controller?.isEditing.value = _isEditMode;
  }

  /// Shows the editor hint on the first entry into edit mode. Recorded as seen
  /// when shown, not when dismissed, so killing the app under it does not bring
  /// it back.
  Future<void> _maybeShowEditorHint() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted || !_isEditMode) return;
    if (FeatureHintStore.wasSeen(prefs, FeatureHint.layoutEditor)) return;
    setState(() => _showEditorHint = true);
    await FeatureHintStore.markSeen(prefs, FeatureHint.layoutEditor);
  }

  List<FeatureHintStep> _editorHintSteps(AppLocalizations l10n) => [
        FeatureHintStep(
          target: _viewSwitchKey,
          title: l10n.layoutEditor_editInline,
          text: l10n.layoutEditorHint_viewSwitch,
        ),
        FeatureHintStep(
          target: _stageKey,
          title: l10n.layoutEditor_editInline,
          text: l10n.layoutEditorHint_stage,
        ),
        FeatureHintStep(
          target: _editorButtonsKey,
          title: l10n.layoutEditor_tools,
          text: l10n.layoutEditorHint_buttons,
        ),
      ];

  Future<void> _saveLayout() async {
    final l10n = AppLocalizations.of(context)!;
    final editing = _editingVehicle;
    final layout = _editingLayout;
    final active = _provider.activeVehicle;
    if (_isSaving || editing == null || layout == null) return;
    if (active == null || active.id != editing.id) return;

    // Based on the provider's current vehicle, not the copy made on entering
    // edit mode, so a rename or dashboard edit made elsewhere meanwhile is
    // kept. The editor owns only the layout and the photos.
    final updatedVehicle = _cloneVehicle(active)
      ..customLayoutConfig = _cloneLayout(layout)
      ..customTopImagePath = editing.customTopImagePath
      ..customSideImagePath = editing.customSideImagePath;

    // Photos to delete after the save unless the saved vehicle names them.
    // Before the await: the copies leave the edit, so a discard cannot delete a
    // photo being saved, and the session moves on, so a late pick or import
    // deletes its own copy instead of joining this edit.
    final replaced = {..._editStartImages, ..._editCopies};
    final copies = Set.of(_editCopies);
    _editCopies.clear();
    final session = ++_editSession;
    setState(() => _isSaving = true);
    try {
      await _provider.updateVehicleDetails(updatedVehicle);
    } catch (e) {
      appLog('Saving the vehicle layout failed: $e');
      if (mounted) setState(() => _isSaving = false);
      if (mounted && _isEditMode && session == _editSession) {
        // Still the same edit: hand its copies back.
        _editCopies.addAll(copies);
      } else if (copies.isNotEmpty) {
        // The edit was discarded meanwhile; nothing names the copies.
        unawaited(_deleteUnreferencedImages(copies, updatedVehicle.id));
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(l10n.layoutEditor_saveFailed),
              backgroundColor: AppColors.danger),
        );
      }
      return;
    }
    _isSaving = false;
    // Copies a late pick made despite the session check; none are expected, and
    // no saved vehicle names them.
    final leftover = Set.of(_editCopies);
    _editCopies.clear();
    unawaited(_deleteUnreferencedImages(
        {...replaced, ...leftover}, updatedVehicle.id));
    if (!mounted) return;
    // A vehicle switch during the save has already discarded the edit.
    if (session != _editSession) {
      setState(() {});
      return;
    }
    setState(() {
      _isEditMode = false;
      // The save button sits in the shell's app bar, outside the hint's
      // overlay, so the hint can still be up here.
      _showEditorHint = false;
      _editSession++;
      // Outside edit mode the view reads the provider's vehicle and layout.
      _editingVehicle = null;
      _editingLayout = null;
      _editStartImages = const {};
      _isEditingTopView = true;
    });
    widget.controller?.isEditing.value = false;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text(l10n.layoutEditor_layoutSaved),
          backgroundColor: AppColors.success),
    );
  }

  Future<void> _pickAndSetImage() async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final updatedText = l10n.layoutEditor_imageUpdated;
    final errorText = l10n.layoutEditor_imageError;
    final picker = ImagePicker();
    final session = _editSession;
    XFile? image;
    try {
      // Scaled down by the picker: the file is copied into the app and decoded
      // on every start, and nothing draws it larger.
      image = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: kCustomVehicleImageMaxDimension.toDouble(),
        maxHeight: kCustomVehicleImageMaxDimension.toDouble(),
        imageQuality: 90,
      );
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(
            content: Text(errorText), backgroundColor: AppColors.danger));
      }
      return;
    }
    if (image == null ||
        !mounted ||
        session != _editSession ||
        _editingVehicle == null) {
      return;
    }
    final vehicleId = _editingVehicle!.id;
    final isTop = _isEditingTopView;

    try {
      final directory = await getApplicationDocumentsDirectory();
      final String fileExtension = p.extension(image.path);
      final String suffix = isTop ? 'top' : 'side';
      final String newPath = p.join(directory.path,
          '${vehicleId}_${suffix}_${const Uuid().v4()}$fileExtension');
      final File newImage = await File(image.path).copy(newPath);
      if (!mounted || session != _editSession) {
        // The edit it was picked for is over; nothing will name the copy.
        await newImage.delete();
        return;
      }

      setState(() {
        _editCopies.add(newImage.path);
        if (isTop) {
          _editingVehicle = _editingVehicle!
            ..customTopImagePath = newImage.path;
        } else {
          _editingVehicle = _editingVehicle!
            ..customSideImagePath = newImage.path;
        }
      });

      messenger.showSnackBar(
        SnackBar(
            content: Text(updatedText), backgroundColor: AppColors.success),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
            content: Text(errorText), backgroundColor: AppColors.danger),
      );
    }
  }

  /// The editor's grid. Square cells, so one grid fits both views.
  static const LayoutGrid _grid = LayoutGrid();

  /// Where a drop at [position] (fractions of a stage of [size]) lands: the
  /// nearest grid intersection while snapping is on. Every drop goes through
  /// here so all overlay kinds share the grid.
  Offset _placed(Offset position, Size size) {
    if (!context.read<AppSettingsProvider>().layoutEditorSnapToGrid) {
      return position;
    }
    return _grid.snap(position, size.aspectRatio);
  }

  /// Moves element [id] so its centre is at [center] (stage pixels). All kinds
  /// snap by their centre; a data point stores its top-left corner, so it
  /// passes its [extent] to be converted back after the snap.
  void _updateWidgetPosition(
      String id, Offset center, LayoutWidgetType type,
      {Size extent = Size.zero}) {
    final RenderBox? imageBox =
        _imageKey.currentContext?.findRenderObject() as RenderBox?;
    if (imageBox == null) return;

    final size = imageBox.size;
    if (center.dx < 0 || center.dy < 0 ||
        center.dx > size.width || center.dy > size.height) {
      return;
    }
    final placed = _placed(
        Offset(center.dx / size.width, center.dy / size.height), size);
    final xPercent =
        (placed.dx - extent.width / 2 / size.width).clamp(0.0, 1.0);
    final yPercent =
        (placed.dy - extent.height / 2 / size.height).clamp(0.0, 1.0);

    setState(() {
      switch (type) {
        case LayoutWidgetType.dataPoint:
          final list = _isEditingTopView
              ? _editingLayout?.dataPoints
              : _editingLayout?.sideDataPoints;
          final index = list?.indexWhere((dp) => dp.id == id) ?? -1;
          if (index != -1) {
            list![index] = list[index].copyWith(xPercent: xPercent, yPercent: yPercent);
          }
          break;
        case LayoutWidgetType.statefulIcon:
          final list = _isEditingTopView
              ? _editingLayout?.statefulIconPoints
              : _editingLayout?.sideStatefulIconPoints;
          final index = list?.indexWhere((dp) => dp.id == id) ?? -1;
          if (index != -1) {
            list![index] = list[index].copyWith(xPercent: xPercent, yPercent: yPercent);
          }
          break;
        case LayoutWidgetType.tyreDataPoint:
          final list = _isEditingTopView
              ? _editingLayout?.tyreDataPoints
              : _editingLayout?.sideTyreDataPoints;
          final index = list?.indexWhere((dp) => dp.id == id) ?? -1;
          if (index != -1) {
            list![index] = list[index].copyWith(xPercent: xPercent, yPercent: yPercent);
          }
          break;
      }
    });
  }

  void _updateOverlayPosition(
      List<OverlayPoint>? overlays, int index, Offset newOffset,
      {double? overlayWidth, double? overlayHeight}) {
    final RenderBox? imageBox =
        _imageKey.currentContext?.findRenderObject() as RenderBox?;
    if (imageBox == null ||
        overlays == null ||
        index < 0 ||
        index >= overlays.length) {
      return;
    }
    final size = imageBox.size;
    final adjustedOffset =
        newOffset + Offset((overlayWidth ?? 0) / 2, (overlayHeight ?? 0) / 2);
    if (adjustedOffset.dx < 0 || adjustedOffset.dy < 0 ||
        adjustedOffset.dx > size.width || adjustedOffset.dy > size.height) {
      return;
    }
    final placed = _placed(
        Offset(adjustedOffset.dx / size.width, adjustedOffset.dy / size.height),
        size);
    final xPercent = placed.dx.clamp(0.0, 1.0);
    final yPercent = placed.dy.clamp(0.0, 1.0);
    setState(() {
      overlays[index] = _copyOverlayPointWithPosition(
        overlays[index],
        xPercent,
        yPercent,
        widthPercent: overlayWidth != null ? overlayWidth / size.width : null,
        heightPercent:
            overlayHeight != null ? overlayHeight / size.height : null,
      );
    });
  }

  /// The editor's tools, folded to one button ([FoldingToolStack]) because they
  /// stand over the stage. Re-created on every entry into edit mode, so it
  /// starts folded.
  Widget _editorToolbar(AppLocalizations l10n, AppSettingsProvider settings,
      {required bool canResetToPredefined}) {
    final snap = settings.layoutEditorSnapToGrid;

    Widget tool({
      required String tag,
      required VoidCallback onPressed,
      required Color color,
      required String tooltip,
      required IconData icon,
    }) =>
        FloatingActionButton.small(
          heroTag: tag,
          onPressed: onPressed,
          backgroundColor: color,
          tooltip: tooltip,
          child: Icon(icon),
        );

    final tools = <Widget>[
      tool(
        tag: 'add_widget_fab',
        onPressed: _showAddWidgetDialog,
        color: AppColors.accentPrimary,
        tooltip: l10n.layoutEditor_add,
        icon: Icons.add,
      ),
      tool(
        tag: 'snap_grid_fab',
        onPressed: () => settings.setLayoutEditorSnapToGrid(!snap),
        color: snap ? AppColors.accentPrimary : AppColors.iconDefault,
        tooltip: l10n.layoutEditor_snapToGrid,
        icon: snap ? Icons.grid_on : Icons.grid_off_outlined,
      ),
      tool(
        tag: 'edit_image_fab',
        onPressed: _pickAndSetImage,
        color: AppColors.iconDefault,
        tooltip: l10n.layoutEditor_addImage,
        icon: Icons.add_photo_alternate_outlined,
      ),
      tool(
        tag: 'export_layout_fab',
        onPressed: _exportLayoutBundle,
        color: AppColors.success,
        tooltip: l10n.layoutEditor_export,
        icon: Icons.file_upload_outlined,
      ),
      tool(
        tag: 'import_layout_fab',
        onPressed: _importLayoutBundle,
        color: AppColors.warning,
        tooltip: _isProcessingImport
            ? l10n.layoutEditor_importing
            : l10n.layoutEditor_import,
        icon: Icons.file_download_outlined,
      ),
      if (canResetToPredefined)
        tool(
          tag: 'reset_layout_fab',
          onPressed: _resetToPredefinedLayout,
          color: AppColors.textTertiary,
          tooltip: l10n.layoutEditor_resetToPredefined,
          icon: Icons.restore_outlined,
        ),
    ];

    // In landscape a column of six would run off the top of the screen, so the
    // tools go in rows of three. Uses the screen's orientation: the stack's own
    // box has unbounded height.
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    const gap = 10.0;
    final Widget laidOut = landscape
        ? ConstrainedBox(
            constraints: const BoxConstraints(
                maxWidth: _editorToolsPerRow * _editorToolExtent +
                    (_editorToolsPerRow - 1) * gap),
            child: Wrap(
              spacing: gap,
              runSpacing: gap,
              alignment: WrapAlignment.end,
              children: tools,
            ),
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < tools.length; i++) ...[
                if (i > 0) const SizedBox(height: gap),
                tools[i],
              ],
            ],
          );

    return FoldingToolStack(
      key: _editorButtonsKey,
      icon: Icons.handyman_outlined,
      tooltip: l10n.layoutEditor_tools,
      closeTooltip: l10n.a11y_close,
      toggleColor: AppColors.accentPrimary,
      toggleForegroundColor: AppColors.onAccentPrimary,
      heroTag: 'editor_tools_fab',
      bottomSpacing: 14,
      tools: laidOut,
    );
  }

  /// Tools per row in landscape, and the box of a small floating action button
  /// with its tap target (40 dp padded to 48).
  static const int _editorToolsPerRow = 3;
  static const double _editorToolExtent = 48;

  void _showAddWidgetDialog() {
    final l10n = AppLocalizations.of(context)!;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.layoutEditor_add),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.text_fields_outlined),
              title: Text(l10n.layoutEditor_addDataPoint),
              onTap: () {
                Navigator.of(context).pop();
                _showDataPointEditor();
              },
            ),
            ListTile(
              leading: const Icon(Icons.toggle_on_outlined),
              title: Text(l10n.layoutEditor_addStatefulIcon),
              onTap: () {
                Navigator.of(context).pop();
                _showStatefulIconEditor();
              },
            ),
            ListTile(
              leading: const Icon(Icons.tire_repair_outlined),
              title: Text(l10n.layoutEditor_addTyreData),
              onTap: () {
                Navigator.of(context).pop();
                _showTyreDataEditor();
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showDataPointEditor({DataPoint? existing}) {
    final provider = context.read<OvmsDataProvider>();
    final isTop = _isEditingTopView;
    showDialog(
      context: context,
      builder: (context) => DataPointEditorDialog(
        provider: provider,
        dataPoint: existing,
        onSave: (dp) {
          setState(() {
            final list = isTop
                ? _editingLayout!.dataPoints!
                : _editingLayout!.sideDataPoints!;
            if (existing == null) {
              list.add(dp);
            } else {
              final index = list.indexWhere((element) => element.id == dp.id);
              if (index != -1) list[index] = dp;
            }
          });
        },
        onRemove: (id) {
          setState(() {
            final list = isTop
                ? _editingLayout!.dataPoints!
                : _editingLayout!.sideDataPoints!;
            list.removeWhere((dp) => dp.id == id);
          });
        },
      ),
    );
  }

  void _showStatefulIconEditor({StatefulIconPoint? existing}) {
    final provider = context.read<OvmsDataProvider>();
    final isTop = _isEditingTopView;
    showDialog(
      context: context,
      builder: (context) => StatefulIconEditorDialog(
        provider: provider,
        iconPoint: existing,
        onSave: (icon) {
          setState(() {
            final list = isTop
                ? _editingLayout!.statefulIconPoints!
                : _editingLayout!.sideStatefulIconPoints!;
            if (existing == null) {
              list.add(icon);
            } else {
              final idx = list.indexWhere((e) => e.id == icon.id);
              if (idx != -1) list[idx] = icon;
            }
          });
        },
        onRemove: (id) {
          setState(() {
            final list = isTop
                ? _editingLayout!.statefulIconPoints!
                : _editingLayout!.sideStatefulIconPoints!;
            list.removeWhere((icon) => icon.id == id);
          });
        },
      ),
    );
  }

  void _showTyreDataEditor({TyreDataPoint? existing}) {
    final isTop = _isEditingTopView;
    showDialog(
      context: context,
      builder: (context) => TyreDataEditorDialog(
        tyreDataPoint: existing,
        onSave: (tyre) {
          setState(() {
            final list = isTop
                ? _editingLayout!.tyreDataPoints!
                : _editingLayout!.sideTyreDataPoints!;
            if (existing == null) {
              list.add(tyre);
            } else {
              final idx = list.indexWhere((e) => e.id == tyre.id);
              if (idx != -1) list[idx] = tyre;
            }
          });
        },
        onRemove: (id) {
          setState(() {
            final list = isTop
                ? _editingLayout!.tyreDataPoints!
                : _editingLayout!.sideTyreDataPoints!;
            list.removeWhere((tp) => tp.id == id);
          });
        },
      ),
    );
  }

  void _showPredefinedTyreEditor(int index, OverlayPoint point) {
    final initial = TyreDataPoint(
      id: point.activeStateImagePath ?? 'predef_$index',
      xPercent: point.xPercent,
      yPercent: point.yPercent,
      tyreIndex: index,
      widthPercent: point.widthPercent ?? defaultTyreWidthPercent,
      heightPercent: point.heightPercent ?? defaultTyreHeightPercent,
    );
    showDialog(
      context: context,
      builder: (context) => TyreDataEditorDialog(
        tyreDataPoint: initial,
        allowRemove: true,
        onSave: (tyre) {
          setState(() {
            if (_editingLayout?.tyres != null &&
                index >= 0 &&
                index < _editingLayout!.tyres!.length) {
              _editingLayout!.tyres![index] = _copyOverlayPointWithPosition(
                _editingLayout!.tyres![index],
                tyre.xPercent,
                tyre.yPercent,
                widthPercent: tyre.widthPercent,
                heightPercent: tyre.heightPercent,
              );
            }
          });
        },
        onRemove: (_) {
          setState(() {
            if (_editingLayout?.tyres != null &&
                index >= 0 &&
                index < _editingLayout!.tyres!.length) {
              _editingLayout!.tyres!.removeAt(index);
            }
          });
        },
      ),
    );
  }

  /// Asks before the whole layout is replaced; the buttons doing so sit among
  /// tools that change one thing at a time.
  Future<bool> _confirmReplace(String title, String message) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        scrollable: true,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.common_cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.common_ok),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _resetToPredefinedLayout() async {
    final l10n = AppLocalizations.of(context)!;
    final ovmsProvider = context.read<OvmsDataProvider>();
    final vehicle = ovmsProvider.activeVehicle;
    if (vehicle == null || (vehicle.modelKey ?? 'custom') == 'custom') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(l10n.layoutEditor_resetUnavailable),
            backgroundColor: AppColors.danger),
      );
      return;
    }

    // A save, discard or vehicle switch during the question or the asset load
    // ends this edit; the layout must then not be changed.
    final session = _editSession;
    if (!await _confirmReplace(l10n.layoutEditor_resetToPredefined,
            l10n.layoutEditor_resetConfirmMessage) ||
        !mounted ||
        session != _editSession) {
      return;
    }

    try {
      final jsonString =
          await rootBundle.loadString(vehicle.getLayoutConfigPath());
      final Map<String, dynamic> jsonMap = jsonDecode(jsonString) as Map<String, dynamic>;
      final freshLayout = VehicleLayoutConfig.fromJson(jsonMap);
      if (!mounted ||
          session != _editSession ||
          !_isEditMode ||
          _editingVehicle?.id != vehicle.id) {
        return;
      }
      setState(() {
        _editingLayout = _cloneLayout(freshLayout);
        _ensureLayoutLists();
        _editingVehicle = _editingVehicle
          ?..customTopImagePath = null
          ..customSideImagePath = null
          ..customLayoutConfig = null;
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(l10n.layoutEditor_resetDone),
            backgroundColor: AppColors.success),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(l10n.layoutEditor_resetFailed),
            backgroundColor: AppColors.danger),
      );
    }
  }

  Future<void> _exportLayoutBundle() async {
    final l10n = AppLocalizations.of(context)!;
    if (_editingVehicle == null || _editingLayout == null) return;

    try {
      final archive = Archive();

      archive.addFile(layoutDocumentArchiveFile(_editingLayout!));

      final topPath = _editingVehicle!.customTopImagePath;
      if (topPath != null && await File(topPath).exists()) {
        final topBytes = await File(topPath).readAsBytes();
        final extension = p.extension(topPath);
        archive.addFile(ArchiveFile(
          'top_view$extension',
          topBytes.length,
          topBytes,
        ));
      }

      final sidePath = _editingVehicle!.customSideImagePath;
      if (sidePath != null && await File(sidePath).exists()) {
        final sideBytes = await File(sidePath).readAsBytes();
        final extension = p.extension(sidePath);
        archive.addFile(ArchiveFile(
          'side_view$extension',
          sideBytes.length,
          sideBytes,
        ));
      }

      final zipEncoder = ZipEncoder();
      final zipBytes = zipEncoder.encode(archive);

      final fileName = '${_editingVehicle!.id}_layout.zip';
      String? savePath;
      final bool canShowSaveDialog = !(Platform.isAndroid || Platform.isIOS);
      if (canShowSaveDialog) {
        try {
          final location = await getSaveLocation(
            suggestedName: fileName,
            acceptedTypeGroups: const [
              XTypeGroup(
                label: 'ZIP',
                extensions: ['zip'],
                mimeTypes: ['application/zip'],
              ),
            ],
          );
          savePath = location?.path;
        } catch (_) {
          // Best effort: falls back to the app documents directory below.
        }
      }
      savePath ??=
          p.join((await getApplicationDocumentsDirectory()).path, fileName);

      // file_selector only returns the location; write the bytes ourselves.
      final file = File(savePath);
      await file.writeAsBytes(zipBytes);

      if (!mounted) return;
      if (Platform.isAndroid || Platform.isIOS) {
        try {
          final renderBox = context.findRenderObject() as RenderBox?;
          await SharePlus.instance.share(
            ShareParams(
              files: [XFile(savePath, mimeType: 'application/zip')],
              subject: l10n.layoutEditor_export,
              text: l10n.layoutEditor_exportSaved(p.basename(savePath)),
              sharePositionOrigin: renderBox != null
                  ? renderBox.localToGlobal(Offset.zero) & renderBox.size
                  : const Rect.fromLTWH(0, 0, 0, 0),
            ),
          );
        } catch (e) {
          appLog('Share failed: $e');
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content:
                  Text(l10n.layoutEditor_exportSaved(p.basename(savePath))),
              backgroundColor: AppColors.success,
              duration: const Duration(seconds: 4),
            ),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.layoutEditor_exportSaved(p.basename(savePath))),
            backgroundColor: AppColors.success,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.layoutEditor_imageError),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  /// Imports a layout bundle (`layout_bundle_zip.dart`: bounded, off the UI
  /// isolate, image headers checked) into the edit. Nothing is taken over until
  /// every part is read and written, so a failure leaves the edit untouched.
  Future<void> _importLayoutBundle() async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    if (!_isEditMode || _editingVehicle == null || _isProcessingImport) return;
    final session = _editSession;
    final vehicleId = _editingVehicle!.id;
    if (!await _confirmReplace(l10n.layoutEditor_import,
            l10n.layoutEditor_importConfirmMessage) ||
        !mounted ||
        session != _editSession) {
      return;
    }
    // Files written for this import; deleted on every way out except the one
    // that takes them over.
    final written = <String>[];

    try {
      // All three filters are needed: Android filters by mimeTypes only, and
      // iOS throws on a group without uniform type identifiers.
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'ZIP',
            extensions: ['zip'],
            mimeTypes: ['application/zip'],
            uniformTypeIdentifiers: ['public.zip-archive'],
          ),
        ],
      );

      if (file == null || !mounted || session != _editSession) return;

      setState(() => _isProcessingImport = true);

      if (await file.length() > kLayoutBundleMaxFileBytes) {
        throw const LayoutBundleException('file too large');
      }
      final bundle = await decodeLayoutBundle(await file.readAsBytes());
      final layout = VehicleLayoutConfig.fromJson(bundle.layout);

      final directory = await getApplicationDocumentsDirectory();
      Future<String?> store(LayoutBundleImage? image, String role) async {
        if (image == null) return null;
        final path = p.join(directory.path,
            '${vehicleId}_${role}_${const Uuid().v4()}${image.extension}');
        written.add(path);
        await File(path).writeAsBytes(image.bytes, flush: true);
        return path;
      }

      final newTopPath = await store(bundle.top, 'top');
      final newSidePath = await store(bundle.side, 'side');
      // The edit this import was for is over.
      if (!mounted || session != _editSession) return;

      setState(() {
        _editingLayout = layout;
        _ensureLayoutLists();
        _editingVehicle = _editingVehicle!
          ..customTopImagePath =
              newTopPath ?? _editingVehicle!.customTopImagePath
          ..customSideImagePath =
              newSidePath ?? _editingVehicle!.customSideImagePath;
        _editCopies.addAll(written);
      });
      written.clear();

      messenger.showSnackBar(
        SnackBar(
          content: Text(l10n.layoutEditor_imported),
          backgroundColor: AppColors.success,
        ),
      );
    } catch (e) {
      appLog('Layout import failed: $e');
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(l10n.layoutEditor_importFailed),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      for (final path in written) {
        try {
          await File(path).delete();
        } catch (_) {
          // Never written, or already gone.
        }
      }
      if (mounted) setState(() => _isProcessingImport = false);
    }
  }

  Widget _buildTyreDataOverlay(
    BuildContext context, {
    required TyreDataPoint point,
    required BoxConstraints carImageConstraints,
    bool editable = false,
  }) {
    if (!editable) {
      return TyreDataOverlay(
          point: point, carImageConstraints: carImageConstraints);
    }

    final content = TyreDataCard(
      point: point,
      carImageConstraints: carImageConstraints,
      showPlaceholder: true,
    );
    final double overlayWidth = content.width;
    final double overlayHeight = content.height;
    final double left =
        (point.xPercent * carImageConstraints.maxWidth) - (overlayWidth / 2);
    final double top =
        (point.yPercent * carImageConstraints.maxHeight) - (overlayHeight / 2);

    final RenderBox? imageBox =
        _imageKey.currentContext?.findRenderObject() as RenderBox?;
    return Positioned(
      left: left,
      top: top,
      child: Draggable<Map<String, dynamic>>(
        dragAnchorStrategy: childDragAnchorStrategy,
        data: {'id': point.id, 'type': LayoutWidgetType.tyreDataPoint},
        feedback: Material(
          color: Colors.transparent,
          child: content,
        ),
        childWhenDragging: Opacity(
          opacity: 0.4,
          child: content,
        ),
        onDragEnd: (details) {
          if (imageBox != null) {
            // Add the half-size in stage coordinates, after the transform: a
            // global half-size is wrong under the viewer's zoom.
            final center = imageBox.globalToLocal(details.offset) +
                Offset(overlayWidth / 2, overlayHeight / 2);
            _updateWidgetPosition(
                point.id, center, LayoutWidgetType.tyreDataPoint);
          }
        },
        child: GestureDetector(
          onTap: () => _showTyreDataEditor(existing: point),
          child: content,
        ),
      ),
    );
  }

  Widget _buildOpeningIndicator(
    BuildContext context, {
    required bool isOpen,
    required String type,
    IconData? openIconOverride,
    IconData? closedIconOverride,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    Color indicatorColor = isOpen
        ? AppColors.danger
        : AppColors.success.withValues(alpha: 0.7);
    IconData iconData;
    String label = "";
    switch (type.toLowerCase()) {
      case "hood":
        label = l10n.vehicleInfo_hood;
        iconData = isOpen
            ? (openIconOverride ?? Icons.sensor_door)
            : (closedIconOverride ?? Icons.circle_outlined);
        break;
      case "trunk":
        label = l10n.vehicleInfo_trunk;
        iconData = isOpen
            ? (openIconOverride ?? Icons.sensor_door)
            : (closedIconOverride ?? Icons.circle_outlined);
        break;
      case "charge_port":
        label = l10n.vehicleInfo_port;
        iconData = isOpen
            ? (openIconOverride ?? Icons.power_rounded)
            : (closedIconOverride ?? Icons.power_off_rounded);
        break;
      case "door_fl":
        label = l10n.vehicleInfo_door_fl;
        iconData = isOpen
            ? (openIconOverride ?? Icons.meeting_room_outlined)
            : (closedIconOverride ?? Icons.sensor_door_rounded);
        break;
      case "door_fr":
        label = l10n.vehicleInfo_door_fr;
        iconData = isOpen
            ? (openIconOverride ?? Icons.meeting_room_outlined)
            : (closedIconOverride ?? Icons.sensor_door_rounded);
        break;
      case "door_rl":
        label = l10n.vehicleInfo_door_rl;
        iconData = isOpen
            ? (openIconOverride ?? Icons.meeting_room_outlined)
            : (closedIconOverride ?? Icons.sensor_door_rounded);
        break;
      case "door_rr":
        label = l10n.vehicleInfo_door_rr;
        iconData = isOpen
            ? (openIconOverride ?? Icons.meeting_room_outlined)
            : (closedIconOverride ?? Icons.sensor_door_rounded);
        break;
      default:
        label = type;
        iconData = isOpen
            ? (openIconOverride ?? Icons.circle)
            : (closedIconOverride ?? Icons.circle_outlined);
    }
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: isOpen
          ? indicatorColor
          : AppColors.textTertiary.withValues(alpha: 0.8),
      fontSize: 9,
      fontWeight: isOpen ? FontWeight.bold : FontWeight.normal,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(iconData, color: indicatorColor, size: isOpen ? 18 : 15),
        if (label.isNotEmpty)
          Text(label, style: labelStyle, textAlign: TextAlign.center),
      ],
    );
  }

  Widget _buildOverlayWidget(
    BuildContext context, {
    required OverlayPoint? point,
    required BoxConstraints carImageConstraints,
    required Widget dynamicChild,
    required bool isActiveState,
    bool editable = false,
    void Function(Offset globalOffset)? onDragged,
    VoidCallback? onTap,
  }) {
    if (point == null) return const SizedBox.shrink();

    if (point.isFullSize) {
      if (!isActiveState ||
          point.activeStateImagePath == null ||
          point.activeStateImagePath!.isEmpty) {
        return const SizedBox.shrink();
      }
      final String? fullImagePath =
          Provider.of<OvmsDataProvider>(context, listen: false)
              .activeVehicle
              ?.getFullOverlayImagePath(point.activeStateImagePath!);
      if (fullImagePath == null) return const SizedBox.shrink();
      return Positioned.fill(
        child: Image.asset(
          fullImagePath,
          fit: BoxFit.contain,
          key: ValueKey(fullImagePath),
          errorBuilder: (ctx, err, st) {
            appLog(
                "Error loading FULL SIZE overlay image $fullImagePath: $err.");
            return const SizedBox.shrink();
          },
        ),
      );
    }

    Widget contentToShow;
    if (isActiveState) {
      if (point.activeStateImagePath != null &&
          point.activeStateImagePath!.isNotEmpty) {
        String? fullImagePath =
            Provider.of<OvmsDataProvider>(context, listen: false)
                .activeVehicle
                ?.getFullOverlayImagePath(point.activeStateImagePath!);
        if (fullImagePath != null) {
          contentToShow = Image.asset(
            fullImagePath,
            fit: BoxFit.contain,
            key: ValueKey("${fullImagePath}_active"),
            errorBuilder: (ctx, err, st) {
              appLog(
                  "BuildOverlayWidget - Error loading ACTIVE overlay image $fullImagePath: $err. Falling back to dynamic child.");
              return dynamicChild;
            },
          );
        } else {
          contentToShow = dynamicChild;
        }
      } else {
        contentToShow = dynamicChild;
      }
    } else {
      if (point.inactiveStateImagePath != null &&
          point.inactiveStateImagePath!.isNotEmpty) {
        String? fullImagePath =
            Provider.of<OvmsDataProvider>(context, listen: false)
                .activeVehicle
                ?.getFullOverlayImagePath(point.inactiveStateImagePath!);
        if (fullImagePath != null) {
          contentToShow = Image.asset(
            fullImagePath,
            fit: BoxFit.contain,
            key: ValueKey("${fullImagePath}_inactive"),
            errorBuilder: (ctx, err, st) {
              appLog(
                  "BuildOverlayWidget - Error loading INACTIVE overlay image $fullImagePath: $err. Showing SizedBox.shrink().");
              return const SizedBox.shrink();
            },
          );
        } else {
          contentToShow = const SizedBox.shrink();
        }
      } else {
        contentToShow = const SizedBox.shrink();
      }
    }

    final double refWidth = carImageConstraints.maxWidth;
    final double refHeight = carImageConstraints.maxHeight;
    final double overlayWidth = (point.widthPercent ?? 0.12) * refWidth;
    final double overlayHeight = (point.heightPercent ?? 0.12) * refHeight;
    final double left = (point.xPercent * refWidth) - (overlayWidth / 2);
    final double top = (point.yPercent * refHeight) - (overlayHeight / 2);

    Widget transformedContent = contentToShow;
    if (point.rotationDegrees != null && point.rotationDegrees != 0) {
      transformedContent = Transform.rotate(
        alignment: Alignment.center,
        angle: point.rotationDegrees! * (math.pi / 180),
        child: contentToShow,
      );
    }

    if (!editable || point.isFullSize) {
      return Positioned(
        left: left,
        top: top,
        width: overlayWidth,
        height: overlayHeight,
        child: IgnorePointer(
          child: transformedContent,
        ),
      );
    }

    final RenderBox? imageBox =
        _imageKey.currentContext?.findRenderObject() as RenderBox?;

    return Positioned(
      left: left,
      top: top,
      width: overlayWidth,
      height: overlayHeight,
      child: Draggable<Map<String, dynamic>>(
        dragAnchorStrategy: childDragAnchorStrategy,
        feedback:
            Material(color: Colors.transparent, child: transformedContent),
        childWhenDragging: Opacity(opacity: 0.5, child: transformedContent),
        onDragEnd: (details) {
          if (imageBox != null && onDragged != null) {
            onDragged(imageBox.globalToLocal(details.offset));
          }
        },
        child: GestureDetector(
          onTap: onTap,
          child: transformedContent,
        ),
      ),
    );
  }

  // Aligned by its top-left corner, not centred.
  Widget _buildDataOverlay(
    BuildContext context, {
    required DataPoint point,
    required BoxConstraints carImageConstraints,
    bool editable = false,
  }) {
    if (!editable) {
      return DataPointOverlay(
          point: point, carImageConstraints: carImageConstraints);
    }

    final Widget dataContainer = DataPointCard(
      point: point,
      carImageConstraints: carImageConstraints,
      showPlaceholder: true,
    );
    final double left = point.xPercent * carImageConstraints.maxWidth;
    final double top = point.yPercent * carImageConstraints.maxHeight;

    final RenderBox? imageBox =
        _imageKey.currentContext?.findRenderObject() as RenderBox?;
    return Positioned(
      left: left,
      top: top,
      // The Builder's box is the card as laid out; its size turns the drop's
      // top-left corner into the centre the grid snaps.
      child: Builder(builder: (cardContext) {
        return Draggable<Map<String, dynamic>>(
          dragAnchorStrategy: childDragAnchorStrategy,
          data: {'id': point.id, 'type': LayoutWidgetType.dataPoint},
          feedback: Material(
            color: Colors.transparent,
            child: dataContainer,
          ),
          childWhenDragging: Opacity(opacity: 0.4, child: dataContainer),
          onDragEnd: (details) {
            if (imageBox == null) return;
            final card = cardContext.findRenderObject() as RenderBox?;
            final extent =
                card != null && card.hasSize ? card.size : Size.zero;
            _updateWidgetPosition(
                point.id,
                imageBox.globalToLocal(details.offset) +
                    Offset(extent.width / 2, extent.height / 2),
                LayoutWidgetType.dataPoint,
                extent: extent);
          },
          child: GestureDetector(
            onTap: () => _showDataPointEditor(existing: point),
            child: dataContainer,
          ),
        );
      }),
    );
  }

  Widget _buildStatefulIconOverlay(
    BuildContext context, {
    required StatefulIconPoint point,
    required BoxConstraints carImageConstraints,
    bool editable = false,
  }) {
    if (!editable) {
      return StatefulIconOverlay(
          point: point, carImageConstraints: carImageConstraints);
    }

    final Widget content = StatefulIconBadge(
        point: point, scale: overlayScaleFor(carImageConstraints));
    final double left = point.xPercent * carImageConstraints.maxWidth;
    final double top = point.yPercent * carImageConstraints.maxHeight;

    final RenderBox? imageBox =
        _imageKey.currentContext?.findRenderObject() as RenderBox?;
    return Positioned(
      left: left,
      top: top,
      child: Draggable<Map<String, dynamic>>(
        dragAnchorStrategy: childDragAnchorStrategy,
        data: {'id': point.id, 'type': LayoutWidgetType.statefulIcon},
        feedback: Material(
          color: Colors.transparent,
          child: FractionalTranslation(
            translation: const Offset(-0.5, -0.5),
            child: content,
          ),
        ),
        childWhenDragging: Opacity(
          opacity: 0.4,
          child: FractionalTranslation(
            translation: const Offset(-0.5, -0.5),
            child: content,
          ),
        ),
        onDragEnd: (details) {
          if (imageBox != null) {
            _updateWidgetPosition(
                point.id,
                imageBox.globalToLocal(details.offset),
                LayoutWidgetType.statefulIcon);
          }
        },
        child: GestureDetector(
          onTap: () => _showStatefulIconEditor(existing: point),
          child: FractionalTranslation(
            translation: const Offset(-0.5, -0.5),
            child: content,
          ),
        ),
      ),
    );
  }

  Widget _buildMultiStateOverlay(
    BuildContext context, {
    required MultiStateOverlayPoint point,
    required BoxConstraints carImageConstraints,
    Vehicle? vehicle,
  }) {
    // Called from build with the screen's context, so a watch would subscribe
    // the whole screen; _multiStateTopics already covers these topics.
    final ovmsProvider = context.read<OvmsDataProvider>();

    if (point.visibilityTopics != null && point.visibilityTopics!.isNotEmpty) {
      bool isVisible = point.visibilityTopics!
          .any((topic) => ovmsProvider.getMetric(topic) == true);
      if (!isVisible) return const SizedBox.shrink();
    }

    final rawValue = ovmsProvider.getMetric(point.mqttTopic);
    if (rawValue == null ||
        rawValue.toString().isEmpty ||
        rawValue.toString().toLowerCase() == 'n/a') {
      return const SizedBox.shrink();
    }

    final String currentState = rawValue.toString().toLowerCase();
    final String? imagePath =
        point.imagePathMap[currentState] ?? point.imagePathMap['default'];
    if (imagePath == null) return const SizedBox.shrink();

    final String? fullImagePath = vehicle?.getFullOverlayImagePath(imagePath);
    if (fullImagePath == null) return const SizedBox.shrink();

    Widget imageWidget = Image.asset(
      fullImagePath,
      fit: BoxFit.contain,
      key: ValueKey(fullImagePath),
      errorBuilder: (ctx, err, st) {
        appLog(
            "Error loading multi-state overlay image $fullImagePath: $err.");
        return const SizedBox.shrink();
      },
    );

    if (point.isFullSize) {
      return Positioned.fill(
        child: IgnorePointer(
          child: imageWidget,
        ),
      );
    } else {
      final double refWidth = carImageConstraints.maxWidth;
      final double refHeight = carImageConstraints.maxHeight;
      final double left = point.xPercent * refWidth;
      final double top = point.yPercent * refHeight;
      final double overlaySize = refWidth * 0.15;

      return Positioned(
        left: left - (overlaySize / 2),
        top: top - (overlaySize / 2),
        width: overlaySize,
        height: overlaySize,
        child: IgnorePointer(
          child: imageWidget,
        ),
      );
    }
  }

  /// Metrics this screen renders itself. The overlay widgets
  /// (`vehicle_overlays.dart`) each subscribe to their own topic.
  static const List<String> _fixedMetricTopics = [
    constants.topicVDHood,
    constants.topicVDTrunk,
    constants.topicVDFl,
    constants.topicVDFr,
    constants.topicVDRl,
    constants.topicVDRr,
    constants.topicVDCP,
    constants.topicVEHeadlights,
    constants.topicVTPressure,
    constants.topicVTTemp,
    constants.topicVTAlert,
  ];

  /// Topics behind the charge state/mode images, which
  /// [_buildMultiStateOverlay] resolves here. Layout-dependent, so not const.
  List<String> _multiStateTopics(VehicleLayoutConfig? config) => [
        for (final overlay in [config?.chargeStateOverlay, config?.chargeModeOverlay])
          if (overlay != null) ...[
            overlay.mqttTopic,
            ...?overlay.visibilityTopics,
          ],
      ];

  /// Asks the module for the door, tyre and headlight readings.
  Future<void> _refreshVehicleMetrics(AppLocalizations l10n) async {
    final provider = context.read<OvmsDataProvider>();
    final messenger = ScaffoldMessenger.of(context);
    if (provider.connectionStatus != OvmsMqttState.connected) {
      messenger.showSnackBar(SnackBar(
          content: Text(l10n.homeScreen_snackbar_notConnected),
          backgroundColor: AppColors.warning,
          duration: const Duration(seconds: 2)));
      return;
    }
    await provider.refreshMetricsForScreen(
      specificMetrics: const [constants.topicVEHeadlights],
      patterns: const ['v.d.*', 'v.t.*'],
      refreshAll: false,
    );
    if (!mounted) return;
    messenger.showSnackBar(SnackBar(
        content: Text(l10n.detailScreen_refreshing(l10n.bottomNav_vehicle)),
        backgroundColor: AppColors.info,
        duration: const Duration(seconds: 1)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // Read the layout before subscribing: it decides which topics are covered.
    // A layout swap is part of the digest, so the list is recomputed then.
    final layoutForSubscription =
        _activeLayoutConfig(context.read<OvmsDataProvider>());
    final ovmsProvider = context.watchMetrics([
      ..._fixedMetricTopics,
      ..._multiStateTopics(layoutForSubscription),
    ]);
    final settingsProvider = context.watch<AppSettingsProvider>();
    final bool isEditing = _isEditMode;
    final Vehicle? activeVehicle = _activeVehicleForView(ovmsProvider);
    final bool canResetToPredefined = activeVehicle != null &&
        (activeVehicle.modelKey ?? 'custom') != 'custom';
    final VehicleLayoutConfig? layoutConfig = _activeLayoutConfig(ovmsProvider);
    final String? carTopViewImagePath = _isEditingTopView
        ? activeVehicle?.getTopViewImagePath()
        : activeVehicle?.getSideImagePath();
    if (isEditing) {
      _ensureLayoutLists();
    }

    final bool hoodOpen =
        ovmsProvider.getMetric<bool>(constants.topicVDHood) ?? false;
    final bool trunkOpen =
        ovmsProvider.getMetric<bool>(constants.topicVDTrunk) ?? false;
    final bool flDoorOpen =
        ovmsProvider.getMetric<bool>(constants.topicVDFl) ?? false;
    final bool frDoorOpen =
        ovmsProvider.getMetric<bool>(constants.topicVDFr) ?? false;
    final bool rlDoorOpen =
        ovmsProvider.getMetric<bool>(constants.topicVDRl) ?? false;
    final bool rrDoorOpen =
        ovmsProvider.getMetric<bool>(constants.topicVDRr) ?? false;
    final bool chargePortOpen =
        ovmsProvider.getMetric<bool>(constants.topicVDCP) ?? false;
    final bool headlightsOn =
        ovmsProvider.getMetric<bool>(constants.topicVEHeadlights) ?? false;

    final tyrePressuresList =
        ovmsProvider.getListMetricAsString(constants.topicVTPressure);
    final tyreTempsList =
        ovmsProvider.getListMetricAsString(constants.topicVTTemp);
    final tyreAlertsList =
        ovmsProvider.getListMetricAsString(constants.topicVTAlert);

    int numTyresToDisplay = 0;
    bool vehicleHasTpms = layoutConfig?.capabilities.hasTpms ?? false;
    if (vehicleHasTpms) {
      int numTyresDefinedInLayout = layoutConfig?.tyres?.length ?? 0;
      if (numTyresDefinedInLayout > 0) {
        numTyresToDisplay = numTyresDefinedInLayout;
      } else {
        List<int> lengths = [
          tyrePressuresList.length,
          tyreTempsList.length,
          tyreAlertsList.length
        ];
        lengths.removeWhere((l) => l == 0);
        if (lengths.isNotEmpty) {
          numTyresToDisplay = lengths.reduce((a, b) => a < b ? a : b);
          if (numTyresToDisplay > 4) numTyresToDisplay = 4;
        }
      }
    }

    final bool showTopLayout = _isEditingTopView;
    final bool snapToGrid =
        isEditing && settingsProvider.layoutEditorSnapToGrid;
    // sizeOf, not MediaQuery.of, which would rebuild this screen on every
    // keyboard and text-scale change.
    final screenSize = MediaQuery.sizeOf(context);
    final isTablet = screenSize.shortestSide >= 600;
    final isLandscapeOrTablet = screenSize.width > screenSize.height || isTablet;

    final scaffold = Scaffold(
      body: LayoutBuilder(
        builder: (context, viewportConstraints) {
          // The stage takes what the pane can spare: half its width on a wide
          // layout, and no more height than is on screen. Too narrow a stage
          // piles up the overlays, which keep their size.
          final double stageAspect =
              _isEditingTopView ? _topViewAspect : _sideViewAspect;
          final double widthCap = isLandscapeOrTablet
              ? viewportConstraints.maxWidth / 2
              : 500.0;
          // Leaves room for the view switch while editing, and for the tablet
          // shell's floating chrome.
          final double heightCap =
              (viewportConstraints.maxHeight - (isEditing ? 112 : 64)) *
                  stageAspect;
          // Never narrower than in portrait: in a phone's landscape pane the
          // height cap would shrink the top view to a thumbnail, and the pane
          // scrolls. The value is what the rules above give in portrait.
          final double portraitWidth = isTablet
              ? screenSize.shortestSide / 2
              : math.min(500.0, screenSize.shortestSide - 16);
          final double maxImageWidth = math.max(
              240.0, math.min(widthCap, math.max(heightCap, portraitWidth)));
          // Pull asks the module for doors, tyres and headlights. Off while
          // editing, where a drag moves an overlay.
          return MetricRefreshIndicator(
            onRefresh: () => _refreshVehicleMetrics(l10n),
            notificationPredicate: (notification) =>
                !_isEditMode &&
                defaultScrollNotificationPredicate(notification),
            child: SingleChildScrollView(
            // Always scrollable, so a stage shorter than the pane can be pulled.
            physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics()),
            // SingleChildScrollView does not apply the MediaQuery inset itself,
            // unlike a bare ListView.
            padding: withBottomSystemInset(context, EdgeInsets.zero),
            child: ConstrainedBox(
              constraints:
                  BoxConstraints(minHeight: viewportConstraints.maxHeight),
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: Align(
                  // Centred: on a tablet the floating chrome covers the top of
                  // the pane.
                  alignment: Alignment.center,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isEditing)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16.0),
                          child: SegmentedButton<bool>(
                            key: _viewSwitchKey,
                            segments: [
                              ButtonSegment(
                                value: true,
                                label: Text(l10n.layoutEditor_topView),
                                icon: const Icon(Icons.arrow_upward),
                              ),
                              ButtonSegment(
                                value: false,
                                label: Text(l10n.layoutEditor_sideView),
                                icon: const Icon(Icons.arrow_forward),
                              ),
                            ],
                            selected: {_isEditingTopView},
                            onSelectionChanged: (Set<bool> selection) {
                              setState(() {
                                _isEditingTopView = selection.first;
                              });
                            },
                          ),
                        ),
                      // Unzoomed there is nothing to pan; the drag belongs to
                      // the tab swipe or the scroll view.
                      ValueListenableBuilder<bool>(
                        valueListenable: _stageZoomed,
                        builder: (context, zoomed, _) => UnclaimedPan(
                          unclaimed: !zoomed,
                          builder: (context, restore) => InteractiveViewer(
                        key: widget.hintStageKey,
                        transformationController: _stageTransform,
                        minScale: 0.5,
                        maxScale: 2.5,
                        child: restore(ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: maxImageWidth),
                          child: AspectRatio(
                            key: _stageKey,
                            aspectRatio: stageAspect,
                            child:
                                LayoutBuilder(builder: (context, constraints) {
                              final Widget imageWidget =
                                  _carImage(carTopViewImagePath, constraints, l10n);

                              List<Widget> stackChildren = [
                                // The dashboard's halo, so a dark or white
                                // vehicle keeps its silhouette and the overlay
                                // markers an even backdrop.
                                Positioned.fill(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient:
                                          AppColors.of(context).vehicleStage,
                                    ),
                                  ),
                                ),
                                Center(child: imageWidget),
                                if (snapToGrid)
                                  Positioned.fill(
                                    child: IgnorePointer(
                                      child: CustomPaint(
                                        painter: LayoutGridPainter(
                                          grid: _grid,
                                          color: AppColors.chartGridline,
                                        ),
                                      ),
                                    ),
                                  ),
                              ];

                              if (layoutConfig != null && showTopLayout) {
                                if (layoutConfig.capabilities.hasHood) {
                                  stackChildren.add(_buildOverlayWidget(context,
                                      point: layoutConfig.hood,
                                      carImageConstraints: constraints,
                                      dynamicChild: _buildOpeningIndicator(
                                          context,
                                          isOpen: hoodOpen,
                                          type: "hood"),
                                      isActiveState: hoodOpen));
                                }
                                if (layoutConfig.capabilities.hasTrunk) {
                                  stackChildren.add(_buildOverlayWidget(context,
                                      point: layoutConfig.trunk,
                                      carImageConstraints: constraints,
                                      dynamicChild: _buildOpeningIndicator(
                                          context,
                                          isOpen: trunkOpen,
                                          type: "trunk"),
                                      isActiveState: trunkOpen));
                                }
                                if (layoutConfig.capabilities.hasChargePort) {
                                  stackChildren.add(_buildOverlayWidget(context,
                                      point: layoutConfig.chargePort,
                                      carImageConstraints: constraints,
                                      dynamicChild: _buildOpeningIndicator(
                                          context,
                                          isOpen: chargePortOpen,
                                          type: "charge_port"),
                                      isActiveState: chargePortOpen));
                                }
                                if (layoutConfig.capabilities.hasHeadlights) {
                                  stackChildren.add(_buildOverlayWidget(context,
                                      point: layoutConfig.headlights,
                                      carImageConstraints: constraints,
                                      dynamicChild: Icon(
                                          headlightsOn
                                              ? Icons.lightbulb_rounded
                                              : Icons.lightbulb_outline_rounded,
                                          color: headlightsOn
                                              ? AppColors.warning
                                              : AppColors.iconDefault
                                                  .withValues(alpha: 0.4),
                                          size: (layoutConfig.headlights
                                                      ?.heightPercent ??
                                                  0.05) *
                                              constraints.maxHeight *
                                              0.8),
                                      isActiveState: headlightsOn));
                                }
                                if (layoutConfig.capabilities.hasDoors) {
                                  stackChildren.add(_buildOverlayWidget(context,
                                      point: layoutConfig.doorFL,
                                      carImageConstraints: constraints,
                                      dynamicChild: _buildOpeningIndicator(
                                          context,
                                          isOpen: flDoorOpen,
                                          type: "door_fl"),
                                      isActiveState: flDoorOpen));
                                  stackChildren.add(_buildOverlayWidget(context,
                                      point: layoutConfig.doorFR,
                                      carImageConstraints: constraints,
                                      dynamicChild: _buildOpeningIndicator(
                                          context,
                                          isOpen: frDoorOpen,
                                          type: "door_fr"),
                                      isActiveState: frDoorOpen));
                                  stackChildren.add(_buildOverlayWidget(context,
                                      point: layoutConfig.doorRL,
                                      carImageConstraints: constraints,
                                      dynamicChild: _buildOpeningIndicator(
                                          context,
                                          isOpen: rlDoorOpen,
                                          type: "door_rl"),
                                      isActiveState: rlDoorOpen));
                                  stackChildren.add(_buildOverlayWidget(context,
                                      point: layoutConfig.doorRR,
                                      carImageConstraints: constraints,
                                      dynamicChild: _buildOpeningIndicator(
                                          context,
                                          isOpen: rrDoorOpen,
                                          type: "door_rr"),
                                      isActiveState: rrDoorOpen));
                                }
                                if (vehicleHasTpms &&
                                    layoutConfig.tyres != null) {
                                  for (int i = 0;
                                      i < numTyresToDisplay &&
                                          i < layoutConfig.tyres!.length;
                                      i++) {
                                    final double? pressureKpa =
                                        numericListValue(tyrePressuresList, i);
                                    final String pressureDisplay =
                                        pressureKpa != null
                                            ? settingsProvider.formatPressure(
                                                l10n, pressureKpa)
                                            : l10n.valueNotAvailable;
                                    final double? tempCelsius =
                                        numericListValue(tyreTempsList, i);
                                    final String tempDisplay = tempCelsius !=
                                            null
                                        ? settingsProvider.formatTemperature(
                                            l10n, tempCelsius,
                                            precision: 0)
                                        : l10n.valueNotAvailable;
                                    bool hasDataToShow = pressureDisplay !=
                                            l10n.valueNotAvailable ||
                                        tempDisplay != l10n.valueNotAvailable;

                                    stackChildren.add(_buildOverlayWidget(
                                      context,
                                      point: layoutConfig.tyres![i],
                                      carImageConstraints: constraints,
                                      dynamicChild: TyreDataVisual(
                                          pressureDisplay: pressureDisplay,
                                          temperatureDisplay: tempDisplay,
                                          fontSize: 10.0 *
                                              overlayScaleFor(constraints),
                                          isAlert: isAlertLevel(
                                              listEntry(tyreAlertsList, i))),
                                      isActiveState: hasDataToShow,
                                      editable: isEditing,
                                      onTap: isEditing
                                          ? () => _showPredefinedTyreEditor(
                                              i, layoutConfig.tyres![i])
                                          : null,
                                      onDragged: (offset) =>
                                          _updateOverlayPosition(
                                        _editingLayout?.tyres,
                                        i,
                                        offset,
                                        overlayWidth: (layoutConfig
                                                    .tyres![i].widthPercent ??
                                                0.12) *
                                            constraints.maxWidth,
                                        overlayHeight: (layoutConfig
                                                    .tyres![i].heightPercent ??
                                                0.12) *
                                            constraints.maxHeight,
                                      ),
                                    ));
                                  }
                                }
                                if (layoutConfig.dataPoints != null) {
                                  for (final dataPoint
                                      in layoutConfig.dataPoints!) {
                                    stackChildren.add(_buildDataOverlay(context,
                                        point: dataPoint,
                                        carImageConstraints: constraints,
                                        editable: isEditing));
                                  }
                                }
                                if (layoutConfig.statefulIconPoints != null) {
                                  for (final iconPoint
                                      in layoutConfig.statefulIconPoints!) {
                                    stackChildren.add(_buildStatefulIconOverlay(
                                        context,
                                        point: iconPoint,
                                        carImageConstraints: constraints,
                                        editable: isEditing));
                                  }
                                }
                                if (layoutConfig.tyreDataPoints != null) {
                                  for (final tyrePoint
                                      in layoutConfig.tyreDataPoints!) {
                                    stackChildren.add(
                                      _buildTyreDataOverlay(context,
                                          point: tyrePoint,
                                          carImageConstraints: constraints,
                                          editable: isEditing),
                                    );
                                  }
                                }
                                if (layoutConfig.chargeStateOverlay != null) {
                                  stackChildren.add(
                                    _buildMultiStateOverlay(context,
                                        point: layoutConfig.chargeStateOverlay!,
                                        carImageConstraints: constraints,
                                        vehicle: activeVehicle),
                                  );
                                }
                                if (layoutConfig.chargeModeOverlay != null) {
                                  stackChildren.add(
                                    _buildMultiStateOverlay(context,
                                        point: layoutConfig.chargeModeOverlay!,
                                        carImageConstraints: constraints,
                                        vehicle: activeVehicle),
                                  );
                                }
                              } else if (layoutConfig == null) {
                                appLog(
                                    "VehicleInfoScreen: layoutConfig is NULL, using fallback positioning.");
                                stackChildren.add(Positioned(
                                    top: constraints.maxHeight * 0.1,
                                    child: _buildOpeningIndicator(context,
                                        isOpen: hoodOpen, type: "hood")));
                              } else {
                                if (layoutConfig.sideDataPoints != null) {
                                  for (final dp in layoutConfig.sideDataPoints!) {
                                    stackChildren.add(_buildDataOverlay(context,
                                        point: dp,
                                        carImageConstraints: constraints,
                                        editable: isEditing));
                                  }
                                }
                                if (layoutConfig.sideStatefulIconPoints != null) {
                                  for (final icon in layoutConfig.sideStatefulIconPoints!) {
                                    stackChildren.add(_buildStatefulIconOverlay(context,
                                        point: icon,
                                        carImageConstraints: constraints,
                                        editable: isEditing));
                                  }
                                }
                                if (layoutConfig.sideTyreDataPoints != null) {
                                  for (final tp in layoutConfig.sideTyreDataPoints!) {
                                    stackChildren.add(_buildTyreDataOverlay(context,
                                        point: tp,
                                        carImageConstraints: constraints,
                                        editable: isEditing));
                                  }
                                }
                              }

                              return Stack(
                                clipBehavior: Clip.none,
                                alignment: Alignment.center,
                                children: stackChildren,
                              );
                            }),
                          ),
                        )),
                      ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            ),
          );
        },
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: isEditing
          ? _editorToolbar(l10n, settingsProvider,
              canResetToPredefined: canResetToPredefined)
          : null,
    );

    // Always a child of this stack, with or without a hint: moving it would
    // rebuild the stage and lose the zoom.
    return Stack(
      fit: StackFit.expand,
      children: [
        scaffold,
        if (_showEditorHint)
          FeatureHintOverlay(
            steps: _editorHintSteps(l10n),
            onDismissed: () => setState(() => _showEditorHint = false),
          ),
      ],
    );
  }
}
