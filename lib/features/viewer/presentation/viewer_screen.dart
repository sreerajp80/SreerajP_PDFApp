import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show DisplayFeatureType;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
// Hide pdfrx's PdfDocumentRef — this app has its own domain type of that name.
import 'package:pdfrx/pdfrx.dart' hide PdfDocumentRef;
import 'package:pdfapp/app/config/providers.dart';
import 'package:pdfapp/core/errors/app_exception.dart';
import 'package:pdfapp/core/format/display_format.dart';
import 'package:pdfapp/core/platform/screen_awake_channel.dart';
import 'package:pdfapp/core/widgets/screen_snack_bars.dart';
import 'package:pdfapp/app/routing/app_router.dart';
import 'package:pdfapp/features/annotation/presentation/annotation_controller.dart';
import 'package:pdfapp/features/annotation/presentation/annotation_painter.dart';
import 'package:pdfapp/features/annotation/presentation/providers.dart';
import 'package:pdfapp/features/annotation/presentation/widgets/annotation_overlay_notice.dart';
import 'package:pdfapp/features/annotation/presentation/widgets/annotation_toolbar.dart';
import 'package:pdfapp/features/annotation/presentation/widgets/bookmarks_panel.dart';
import 'package:pdfapp/features/annotation/presentation/widgets/page_annotation_layer.dart';
import 'package:pdfapp/features/extraction/data/share_service.dart';
import 'package:pdfapp/features/extraction/presentation/widgets/extraction_dialog.dart';
import 'package:pdfapp/features/page_ops/presentation/page_ops_sheet.dart';
import 'package:pdfapp/features/printer/presentation/widgets/print_sheet.dart';
import 'package:pdfapp/features/reading/data/pdf_text_source.dart';
import 'package:pdfapp/features/reading/data/reading_velocity_service.dart';
import 'package:pdfapp/features/reading/data/tts_service.dart';
import 'package:pdfapp/features/reading/domain/search_hit.dart';
import 'package:pdfapp/features/reading/domain/text_quality.dart';
import 'package:pdfapp/features/reading/domain/tts_state.dart';
import 'package:pdfapp/features/reading/domain/tts_speed.dart';
import 'package:pdfapp/features/nearby_transfer/domain/send_item.dart';
import 'package:pdfapp/features/reading/presentation/pdf_search_controller.dart';
import 'package:pdfapp/features/reading/presentation/providers.dart';
import 'package:pdfapp/features/reading/presentation/widgets/metadata_sheet.dart';
import 'package:pdfapp/features/reading/presentation/widgets/reader_search_bar.dart';
import 'package:pdfapp/features/reading/presentation/widgets/search_highlight_painter.dart';
import 'package:pdfapp/features/reading/presentation/widgets/search_match_ruler.dart';
import 'package:pdfapp/features/reading/presentation/widgets/text_quality_notice.dart';
import 'package:pdfapp/features/sign_document/presentation/sign_flow.dart';
import 'package:pdfapp/features/signature/domain/pdf_signature.dart';
import 'package:pdfapp/features/signature/domain/signature_status.dart';
import 'package:pdfapp/features/signature/presentation/providers.dart';
import 'package:pdfapp/features/signature/presentation/widgets/signature_detail_sheet.dart';
import 'package:pdfapp/features/viewer/data/pdf_repository.dart';
import 'package:pdfapp/features/viewer/domain/default_page_layout.dart';
import 'package:pdfapp/features/viewer/domain/double_tap_zoom.dart';
import 'package:pdfapp/features/viewer/domain/pdf_document_ref.dart';
import 'package:pdfapp/features/viewer/domain/view_mode.dart';
import 'package:pdfapp/features/viewer/presentation/auto_scroll_controller.dart';
import 'package:pdfapp/features/viewer/presentation/providers.dart';
import 'package:pdfapp/features/viewer/presentation/two_finger_tap_action.dart';
import 'package:pdfapp/features/viewer/presentation/viewer_back.dart';
import 'package:pdfapp/features/viewer/presentation/widgets/auto_scroll_strip.dart';
import 'package:pdfapp/features/viewer/presentation/widgets/outline_drawer.dart';
import 'package:pdfapp/features/viewer/presentation/widgets/page_jump_sheet.dart';
import 'package:pdfapp/features/viewer/presentation/widgets/page_layouts.dart';
import 'package:pdfapp/features/viewer/presentation/widgets/page_number_pill.dart';
import 'package:pdfapp/features/viewer/presentation/widgets/password_prompt.dart';
import 'package:pdfapp/features/viewer/presentation/widgets/pinch_zoom_wrapper.dart';
import 'package:pdfapp/features/viewer/presentation/widgets/thumbnail_grid.dart';
import 'package:pdfapp/features/viewer/presentation/widgets/viewer_error_view.dart';
import 'package:pdfapp/l10n/app_localizations.dart';

/// Inverts page colors for night reading (project rule: comfortable dark read).
const ColorFilter _invertFilter = ColorFilter.matrix(<double>[
  -1, 0, 0, 0, 255, //
  0, -1, 0, 0, 255, //
  0, 0, -1, 0, 255, //
  0, 0, 0, 1, 0, //
]);

/// Identity color matrix (does nothing, keeps colors original).
const ColorFilter _identityFilter = ColorFilter.matrix(<double>[
  1, 0, 0, 0, 0, //
  0, 1, 0, 0, 0, //
  0, 0, 1, 0, 0, //
  0, 0, 0, 1, 0, //
]);

/// The PDF reader. Opens a [PdfDocumentRef] with `pdfrx`, restores the last-read
/// page, and offers view modes, zoom/fit, night colors, contents, thumbnails,
/// and page jump. Broken / empty / encrypted files show a friendly state and
/// never crash.
class ViewerScreen extends ConsumerStatefulWidget {
  const ViewerScreen({
    super.key,
    required this.docRef,
    this.startListening = false,
  });

  final PdfDocumentRef docRef;

  /// Start read aloud as soon as the document's text has been checked (Home's
  /// Listen button). If the PDF has no usable text, the reader explains why
  /// instead, as its own read-aloud button does.
  final bool startListening;

  /// The viewer route's query parameter that sets [startListening] (`=1`).
  static const String listenParam = 'listen';

  @override
  ConsumerState<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends ConsumerState<ViewerScreen>
    with ScreenSnackBars<ViewerScreen>, TickerProviderStateMixin {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _controller = PdfViewerController();
  final _viewerKey = GlobalKey();

  // Captured once so dispose() can save without touching a disposed ref.
  late final PdfRepository _repo = ref.read(pdfRepositoryProvider);

  // Set in initState: Riverpod 3 throws if dispose() touches ref, and then
  // read aloud would never stop when the reader leaves.
  late final TtsService _tts;

  // Set in initState for the same reason: dispose() saves the last page and
  // then asks Home's list to reload, so Home shows that page.
  late final RecentFilesNotifier _recents;

  late PdfViewMode _viewMode;
  ScreenOrientationMode _screenOrientation = ScreenOrientationMode.auto;
  bool _invert = false;
  bool _positionLoaded = false;
  int _initialPage = 1;

  PdfDocument? _document;
  int _currentPage = 1;
  int _pageCount = 0;

  ViewerErrorKind? _error;
  int _reloadKey = 0; // bump to force a fresh PdfViewer (retry).
  Timer? _saveTimer;
  bool _largeWarningShown = false;

  // --- Zoom Preservation ---
  Matrix4? _lastMatrix;
  Size? _lastMatrixViewSize;
  bool _restoringMatrix = false;

  // --- Reading (Phase 2) ---

  /// Built once the document opens; owns text extraction for search and copy.
  PdfTextSource? _textSource;
  PdfSearchController? _search;

  /// Whether this PDF has usable text. Null until the check has run — the
  /// reading controls stay quiet rather than guessing.
  TextQuality? _textQuality;
  bool _noticeDismissed = false;
  bool _searching = false;
  bool _ttsActive = false;

  /// The page read aloud last, so the screen turns only when it changes.
  int? _lastSpokenPage;

  /// The match the view last moved to, so streaming results do not keep
  /// pulling the view back to the same match.
  SearchHit? _jumpedHit;

  /// Tracks reading velocity (WPM, seconds per page) and chapter remaining time.
  ReadingVelocityService? _velocityService;

  // --- Annotation (Phase 5) ---

  /// Overlay-annotation state for this file. Built once the document opens.
  AnnotationController? _annotate;

  /// Whether the annotation toolbar is showing. Separate from the active tool
  /// so the strip can be open before a tool is picked.
  bool _annotateMode = false;

  /// Dismissed for this session once the "in-app only" banner is closed.
  bool _annotationNoticeDismissed = false;

  /// Cached signature verdicts (Phase 7).
  List<SignatureVerdict>? _currentVerdicts;

  /// Set once a password was asked for. A thumbnail is never made for such a
  /// file, so a picture of decrypted content is never written to disk.
  bool _usedPassword = false;

  /// Whether [ViewerScreen.startListening] has been acted on already.
  bool _autoListenHandled = false;

  // --- Full screen and auto-scroll ---

  /// Whether the reader shows only the pages (bars hidden).
  bool _fullScreen = false;

  /// Moves the pages up by themselves while playing. Full screen only.
  late final AutoScrollController _autoScroll;

  /// Whether the floating control strip is showing.
  bool _stripVisible = true;
  Timer? _stripTimer;

  /// Whether the "Speed N" label is showing after a double tap.
  bool _speedToastVisible = false;
  Timer? _speedToastTimer;

  /// When the last two-finger tap happened. pdfrx may also report one of its
  /// fingers as a single tap; that one is ignored.
  DateTime? _lastTwoFingerTap;

  final _screenAwake = ScreenAwakeChannel();
  bool _keptAwake = false;

  /// Pauses auto-scroll when the app goes to the background.
  late final AppLifecycleListener _lifecycle;

  /// The zoom before the last double-tap zoom, so the next double tap can go
  /// back to it.
  double? _zoomBeforeDoubleTap;

  /// The Reader setting "Remember position", read when the file opens. When
  /// off, the last page is neither restored nor saved.
  late final bool _rememberPosition;

  /// Whether the full-screen "Page x of y" pill is showing.
  bool _pagePillVisible = false;
  Timer? _pagePillTimer;

  /// True when search / copy can honestly be offered.
  bool get _textUsable => _textQuality?.isUsable ?? false;

  @override
  void initState() {
    super.initState();
    _tts = ref.read(ttsServiceProvider);
    _recents = ref.read(recentFilesProvider.notifier);
    _autoScroll = AutoScrollController(
      vsync: this,
      scrollBy: _scrollViewBy,
      level: ref.read(autoScrollSpeedProvider),
    )..addListener(_onAutoScrollChanged);
    _lifecycle = AppLifecycleListener(onHide: _autoScroll.pause);
    _rememberPosition = ref.read(rememberReadingPositionProvider);
    // Night colours from Settings; the menu switch changes this file only.
    _invert = ref.read(pdfInvertColorsProvider);
    // A zero-byte file has nothing to render.
    if (widget.docRef.sizeBytes == 0) {
      _viewMode = PdfViewMode.continuous;
      _positionLoaded = true;
      _error = ViewerErrorKind.empty;
      return;
    }
    _loadPosition();
    _controller.addListener(_onMatrixChanged);
  }

  Future<void> _loadPosition() async {
    // With "Remember position" off, saved pages are kept (turning it back on
    // brings them back) but not used.
    final saved = _rememberPosition
        ? await _repo.positionFor(widget.docRef.fingerprint)
        : null;
    if (!mounted) return;
    final defaultMode = defaultViewModeFor(ref.read(defaultPageLayoutProvider));
    setState(() {
      // Large files open one page at a time unless the user chose otherwise.
      _viewMode =
          saved?.viewMode ??
          (widget.docRef.isLarge ? PdfViewMode.single : defaultMode);
      _initialPage = saved?.lastPage ?? 1;
      _currentPage = _initialPage;
      _positionLoaded = true;
    });
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    if (_fullScreen) {
      unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    }
    _stripTimer?.cancel();
    _speedToastTimer?.cancel();
    _pagePillTimer?.cancel();
    _lifecycle.dispose();
    _autoScroll
      ..removeListener(_onAutoScrollChanged)
      ..dispose();
    if (_keptAwake) unawaited(_screenAwake.keepOn(false));
    _saveTimer?.cancel();
    // Home refreshes its list as soon as this route is popped, which is
    // before dispose() runs. Reload it again once the last page is stored.
    _flushSave(thenReloadHome: true);
    _velocityService?.dispose();
    _search
      ?..removeListener(_onSearchChanged)
      ..dispose();
    _annotate
      ?..removeListener(_onAnnotationsChanged)
      ..dispose();
    _controller.removeListener(_onMatrixChanged);
    // Stop speaking when leaving the viewer screen.
    unawaited(_tts.stop());
    super.dispose();
  }

  // --- Saving the reading position ---

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 1), _flushSave);
  }

  void _flushSave({bool thenReloadHome = false}) {
    if (!_rememberPosition) return;
    if (!_positionLoaded || _error != null || _pageCount == 0) return;
    // Fire-and-forget: leaving the screen must not block on the DB.
    unawaited(() async {
      await _repo.savePosition(
        fingerprint: widget.docRef.fingerprint,
        lastPage: _currentPage,
        viewMode: _viewMode,
      );
      if (thenReloadHome) await _recents.reloadQuietly();
    }());
  }

  // --- pdfrx callbacks ---

  Future<String?> _passwordProvider() {
    _usedPassword = true;
    return showPasswordPrompt(context);
  }

  void _onViewerReady(PdfDocument document, PdfViewerController controller) {
    _pageCount = document.pages.length;
    if (_pageCount == 0) {
      setState(() => _error = ViewerErrorKind.empty);
      return;
    }
    final source = PdfTextSource(document);
    final search = PdfSearchController(source: source)
      ..addListener(_onSearchChanged);
    final annotate = AnnotationController(
      repository: ref.read(annotationRepositoryProvider),
      fingerprint: widget.docRef.fingerprint,
      sourcePath: widget.docRef.cachePath,
    )..addListener(_onAnnotationsChanged);

    final velocity = ReadingVelocityService(textSource: source);
    velocity.addListener(() {
      if (mounted) setState(() {});
    });

    setState(() {
      _document = document;
      _textSource = source;
      _search = search;
      _annotate = annotate;
      _velocityService = velocity;
    });
    unawaited(annotate.load());
    unawaited(_repo.recordPageCount(widget.docRef.fingerprint, _pageCount));
    unawaited(_checkTextQuality(source));
    _scheduleThumbnail(document);
    unawaited(
      document.loadOutline().then((outline) {
        if (mounted && outline.isNotEmpty) {
          _velocityService?.setOutline(outline, _pageCount);
        }
      }),
    );
    if (widget.docRef.isLarge && !_largeWarningShown) {
      _largeWarningShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _showLargeWarning());
    }
  }

  /// Saves a small picture of page 1 for Home, once the reader has had time
  /// to draw the first page, so opening is not slowed down. Skipped for
  /// password-protected files. Any failure only means "no thumbnail".
  void _scheduleThumbnail(PdfDocument document) {
    if (_usedPassword) return;
    final cache = ref.read(thumbnailCacheProvider);
    final fingerprint = widget.docRef.fingerprint;
    Future<void>.delayed(const Duration(milliseconds: 800), () async {
      if (!mounted || _usedPassword || !identical(_document, document)) return;
      await cache.saveFirstPage(fingerprint, document);
    });
  }

  /// Works out whether this PDF has usable text, which decides whether search
  /// and copy are offered at all.
  Future<void> _checkTextQuality(PdfTextSource source) async {
    final quality = await source.quality();
    // The reader may have left, or reloaded onto a different document.
    if (!mounted || !identical(_textSource, source)) return;
    setState(() => _textQuality = quality);
    _maybeStartListening();
  }

  /// Acts on Home's Listen button once, when the text check is done: starts
  /// reading the saved page aloud, or says why it cannot.
  void _maybeStartListening() {
    if (!widget.startListening || _autoListenHandled) return;
    _autoListenHandled = true;
    if (!_textUsable) {
      _explainNoTts();
      return;
    }
    setState(() => _ttsActive = true);
    unawaited(_speakCurrentPage());
  }

  void _onPageChanged(int? pageNumber) {
    if (pageNumber == null) return;
    // While auto-scroll plays, the pill shows only when the page changes.
    if (pageNumber != _currentPage && _autoScroll.playing) _showPagePill();
    _currentPage = pageNumber;
    _velocityService?.onPageChanged(pageNumber, _pageCount);
    _scheduleSave();
    setState(() {}); // refresh the page indicator
  }

  // 4th param is pdfrx's PdfDocumentRef (hidden here); typed as Object so we
  // don't need to name it. Contravariance makes this assignable to the typedef.
  Widget _errorBanner(
    BuildContext context,
    Object error,
    StackTrace? stackTrace,
    Object documentRef,
  ) {
    final kind = _kindFor(error);
    return ViewerErrorView(kind: kind, onRetry: _retry);
  }

  ViewerErrorKind _kindFor(Object error) {
    if (error is PdfPasswordException) return ViewerErrorKind.password;
    final message = error.toString().toLowerCase();
    if (message.contains('empty') || message.contains('no page')) {
      return ViewerErrorKind.empty;
    }
    return ViewerErrorKind.corrupt;
  }

  // --- Actions ---

  void _retry() => setState(() => _reloadKey++);

  void _setViewMode(PdfViewMode mode) {
    setState(() => _viewMode = mode);
    _scheduleSave();
  }

  void _toggleInvert() {
    setState(() => _invert = !_invert);
    // Search highlights pick their colours from the night-mode flag, so the
    // pages must repaint to match.
    if (_controller.isReady) _controller.invalidate();
  }

  void _fitWidth() {
    if (_controller.isReady) {
      _controller.setZoom(_controller.centerPosition, _controller.coverScale);
    }
  }

  void _fitPage() {
    if (_controller.isReady) {
      _controller.setZoom(
        _controller.centerPosition,
        _controller.alternativeFitScale ?? _controller.coverScale,
      );
    }
  }

  void _resetZoom() {
    if (_controller.isReady) {
      _controller.setZoom(_controller.centerPosition, 1.0);
    }
  }

  Future<void> _jumpToPage() async {
    if (_document == null) return;
    final target = await showPageJumpSheet(
      context,
      pageCount: _pageCount,
      currentPage: _currentPage,
    );
    if (target != null) await _controller.goToPage(pageNumber: target);
  }

  void _showThumbnails() {
    final document = _document;
    if (document == null) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => FractionallySizedBox(
        heightFactor: 0.85,
        child: ThumbnailGrid(
          document: document,
          currentPage: _currentPage,
          onSelect: (page) {
            Navigator.of(context).pop();
            _controller.goToPage(pageNumber: page);
          },
        ),
      ),
    );
  }

  void _showDetails() => unawaited(showMetadataSheet(context, widget.docRef));

  void _showExtractionDialog() {
    showDialog<void>(
      context: context,
      builder: (context) => ExtractionDialog(
        path: widget.docRef.cachePath,
        currentPage: _currentPage,
        totalPages: _pageCount,
      ),
    );
  }

  void _showPageOps() {
    final document = _document;
    if (document == null) return;
    unawaited(
      showPageOpsSheet(
        context,
        path: widget.docRef.cachePath,
        displayName: widget.docRef.displayName,
        document: document,
        showMessage: showScreenSnackBar,
      ),
    );
  }

  /// "Sign": put a drawn or imported signature picture on the PDF. Writes a
  /// new signed copy; the open file is never changed.
  void _startSign() {
    final document = _document;
    if (document == null) return;
    unawaited(
      startSignFlow(
        context,
        ref,
        path: widget.docRef.cachePath,
        displayName: widget.docRef.displayName,
        document: document,
        currentPage: _currentPage,
      ),
    );
  }

  /// Signature check for the open document (Phase 7).
  void _showSignatures() {
    if (_document == null) return;
    context.pushNamed(AppRoute.signatures.name, extra: widget.docRef.cachePath);
  }

  /// Shares this PDF with another app (WhatsApp, mail, Files …) through the
  /// system share sheet. The file goes as it is stored: the app's own overlay
  /// notes are not added. It uses the viewer's cache copy, so it still works
  /// after a short "Open with" access has ended.
  Future<void> _sharePdf() async {
    final l10n = AppLocalizations.of(context);
    try {
      await ref
          .read(shareServiceProvider)
          .sharePdf(
            displayName: widget.docRef.displayName,
            cachePath: widget.docRef.cachePath,
            sheetTitle: l10n.actionShare,
          );
    } on AppException {
      if (!mounted) return;
      showScreenSnackBar(SnackBar(content: Text(l10n.errorShareFailed)));
    }
  }

  /// Sends this PDF to a nearby phone over the local WiFi (Device sync).
  void _sendNearby() {
    context.pushNamed(
      AppRoute.sendFiles.name,
      extra: [
        SendItem(
          name: widget.docRef.displayName,
          cachePath: widget.docRef.cachePath,
        ),
      ],
    );
  }

  /// Print options for the open document (Phase 6).
  void _showPrint() {
    if (_document == null) return;
    unawaited(
      showPrintSheet(
        context,
        path: widget.docRef.cachePath,
        jobName: widget.docRef.displayName,
        pageCount: _pageCount,
      ),
    );
  }

  // --- Search (Phase 2) ---

  /// Repaints the pages when the results change.
  ///
  /// The highlights are drawn by a paint callback inside pdfrx, so a Flutter
  /// rebuild alone does not redraw them — the viewer has to be told the pages
  /// are out of date. This is how pdfrx's own text searcher does it too.
  void _onSearchChanged() {
    if (!_controller.isReady) return;
    _controller.invalidate();

    // Move to the current match when it changes: the first match as soon as
    // it is found, and each match the reader steps to with up / down.
    final current = _search?.state.current;
    if (current == null) {
      _jumpedHit = null;
    } else if (!identical(current, _jumpedHit)) {
      _goToHit(current);
    }
  }

  /// Brings [hit] into view without changing the zoom.
  ///
  /// `goToPage` would fit the whole page to the screen (losing the reader's
  /// zoom) and show only the top of the page, not the match. Instead the view
  /// is moved so the match sits in the middle of the part of the screen the
  /// keyboard does not cover — and not moved at all if it is already there.
  void _goToHit(SearchHit hit) {
    _jumpedHit = hit;
    if (hit.rects.isEmpty) {
      // Same reason as below: record the start so it is not taken for a resize.
      _lastMatrix = _controller.value;
      _lastMatrixViewSize = _controller.viewSize;
      unawaited(_controller.goToPage(pageNumber: hit.pageNumber));
      return;
    }
    final area = _controller.calcRectForRectInsidePage(
      pageNumber: hit.pageNumber,
      rect: hit.rects.first,
    );

    // The viewer does not shrink for the keyboard, so take the keyboard's
    // height off the bottom of the visible area (in document units).
    final zoom = _controller.currentZoom;
    final keyboard = zoom > 0
        ? MediaQuery.viewInsetsOf(context).bottom / zoom
        : 0.0;
    final visible = _controller.visibleRect;
    final shown = Rect.fromLTRB(
      visible.left,
      visible.top,
      visible.right,
      math.max(visible.top, visible.bottom - keyboard),
    );
    if (shown.contains(area.topLeft) && shown.contains(area.bottomRight)) {
      return;
    }

    // Centre the match in the uncovered part: the view centre sits half a
    // keyboard below the centre of that part.
    final target = area.center.translate(0, keyboard / 2);

    // This move starts from where the view is now, at its size now. Record
    // that first: the view may have changed size since the last move (the
    // search bar is taller than the app bar), and _onMatrixChanged would
    // otherwise take the first frame of this move for a resize and put the
    // old position back, cancelling the jump.
    _lastMatrix = _controller.value;
    _lastMatrixViewSize = _controller.viewSize;
    unawaited(_controller.goTo(_controller.calcMatrixFor(target)));
  }

  void _onMatrixChanged() {
    if (!_controller.isReady) return;
    if (_restoringMatrix) return;

    final currentSize = _controller.viewSize;
    if (_lastMatrix != null &&
        _lastMatrixViewSize != null &&
        _lastMatrixViewSize != currentSize) {
      _restoringMatrix = true;
      _controller.goTo(_lastMatrix!, duration: Duration.zero);
      _restoringMatrix = false;
      _lastMatrixViewSize = currentSize;
      return;
    }

    _lastMatrix = _controller.value;
    _lastMatrixViewSize = currentSize;
    // Moved by hand: show the page number while it moves.
    if (!_autoScroll.playing || _autoScroll.held) _showPagePill();
  }

  /// Shows the full-screen "Page x of y" pill, and fades it 1.5 seconds after
  /// the last call. Only in full screen, and only when the Reader setting
  /// "Page indicator" is on.
  void _showPagePill() {
    if (!_fullScreen || !mounted || _pageCount == 0) return;
    if (!ref.read(showPageIndicatorProvider)) return;
    _pagePillTimer?.cancel();
    _pagePillTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _pagePillVisible = false);
    });
    if (_pagePillVisible) return;
    // pdfrx can report a move while it lays out; setState must wait then.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _fullScreen) setState(() => _pagePillVisible = true);
      });
    } else {
      setState(() => _pagePillVisible = true);
    }
  }

  // --- Annotation (Phase 5) ---

  /// Repaints the pages when marks change and, the first time a mark is added,
  /// shows the "these marks live only in this app" notice.
  void _onAnnotationsChanged() {
    if (_controller.isReady) _controller.invalidate();
    final annotate = _annotate;
    if (annotate != null &&
        annotate.hasAnnotations &&
        !annotate.noticeShown &&
        !_annotationNoticeDismissed) {
      annotate.markNoticeShown();
    }
    setState(() {});
  }

  /// Back was held by this screen: close the open mode first (search, then
  /// annotate), so Back steps out one level at a time instead of leaving the
  /// PDF while the user is in the middle of something.
  ViewerBackStep get _backStep => viewerBackStep(
    fullScreen: _fullScreen,
    searching: _searching,
    annotating: _annotateMode,
  );

  void _onBackBlocked() {
    switch (_backStep) {
      case ViewerBackStep.leaveFullScreen:
        _exitFullScreen();
      case ViewerBackStep.closeSearch:
        unawaited(_closeSearch());
      case ViewerBackStep.leaveAnnotateMode:
        _toggleAnnotateMode();
      case ViewerBackStep.leave:
        break;
    }
  }

  // --- Full screen and auto-scroll ---

  /// Full screen is offered only when no other mode (search, annotate, read
  /// aloud) is open, so their controls and gestures never clash.
  bool get _canEnterFullScreen =>
      _document != null && !_searching && !_annotateMode && !_ttsActive;

  void _enterFullScreen() {
    if (!_canEnterFullScreen) return;
    setState(() {
      _fullScreen = true;
      _stripVisible = true;
    });
    // Sticky: a swipe from the edge shows the system bars for a moment.
    unawaited(
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky),
    );
  }

  void _exitFullScreen() {
    _autoScroll
      ..pause()
      ..releaseAll();
    _stripTimer?.cancel();
    _speedToastTimer?.cancel();
    _pagePillTimer?.cancel();
    setState(() {
      _fullScreen = false;
      _speedToastVisible = false;
      _pagePillVisible = false;
    });
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    _updateScreenAwake();
  }

  /// Moves the view down by [dy] screen pixels. pdfrx clamps the matrix at
  /// the end of the document, so "did not move" means the end was reached.
  bool _scrollViewBy(double dy) {
    if (!_controller.isReady) return false;
    final current = _controller.value;
    final before = current.storage[13];
    final next = current.clone()..setEntry(1, 3, before - dy);
    _controller.value = next;
    return (before - _controller.value.storage[13]).abs() > 0.01;
  }

  void _onAutoScrollChanged() {
    if (!mounted) return;
    // When it stops by itself (end of document), show the controls again.
    if (!_autoScroll.playing && _fullScreen) {
      _stripTimer?.cancel();
      _stripVisible = true;
    }
    _updateScreenAwake();
    setState(() {});
  }

  /// Keeps the screen on only while auto-scroll is playing in full screen.
  void _updateScreenAwake() {
    final wanted = _fullScreen && _autoScroll.playing;
    if (wanted == _keptAwake) return;
    _keptAwake = wanted;
    unawaited(_screenAwake.keepOn(wanted));
  }

  void _toggleAutoScroll() {
    if (!_fullScreen) return;
    if (!_autoScroll.playing && _viewMode == PdfViewMode.single) {
      // Pages move side to side here; smooth sideways scrolling is hard to
      // read. Say why instead of doing nothing.
      showScreenSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).errorAutoScrollSingleView),
        ),
      );
      return;
    }
    _autoScroll.toggle();
    if (_autoScroll.playing) {
      _scheduleStripHide();
    }
  }

  void _onTwoFingerTap() {
    // Noted first, so the double tap pdfrx reports for the same two fingers
    // is skipped (it would zoom, or change the speed).
    _lastTwoFingerTap = DateTime.now();
    switch (twoFingerTapAction(
      fullScreen: _fullScreen,
      canEnterFullScreen: _canEnterFullScreen,
      singlePageView: _viewMode == PdfViewMode.single,
    )) {
      case TwoFingerTapAction.toggle:
        _toggleAutoScroll();
      case TwoFingerTapAction.enterAndPlay:
        _enterFullScreen();
        _toggleAutoScroll();
      case TwoFingerTapAction.explainSinglePage:
        showScreenSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context).errorAutoScrollSingleView,
            ),
          ),
        );
      case TwoFingerTapAction.ignore:
        break;
    }
  }

  /// True for a tap or double tap pdfrx reports from the fingers of a
  /// two-finger tap.
  bool get _justTwoFingerTapped {
    final last = _lastTwoFingerTap;
    return last != null &&
        DateTime.now().difference(last) < const Duration(milliseconds: 600);
  }

  /// Hides the control strip a few seconds after the last touch, while
  /// playing, so it does not cover the text.
  void _scheduleStripHide() {
    _stripTimer?.cancel();
    if (!_autoScroll.playing) return;
    _stripTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _autoScroll.playing) {
        setState(() => _stripVisible = false);
      }
    });
  }

  /// A finger on the page stops the movement until it lifts.
  void _onPointerCountChanged(int count) {
    if (count > 0) {
      if (!_autoScroll.held) _autoScroll.hold();
    } else {
      _autoScroll.releaseAll();
      if (_stripVisible) _scheduleStripHide();
    }
  }

  void _changeAutoScrollSpeed({required bool faster}) {
    if (faster) {
      _autoScroll.faster();
    } else {
      _autoScroll.slower();
    }
    unawaited(
      ref.read(autoScrollSpeedProvider.notifier).set(_autoScroll.level),
    );
    _speedToastTimer?.cancel();
    setState(() => _speedToastVisible = true);
    _speedToastTimer = Timer(const Duration(seconds: 1), () {
      if (mounted) setState(() => _speedToastVisible = false);
    });
    if (_stripVisible) _scheduleStripHide();
  }

  /// In full screen, a single tap shows or hides the controls, and a double
  /// tap changes the speed: top half faster, bottom half slower. In the
  /// normal reader, a double tap zooms as the "Double-tap zoom" setting says.
  bool _onGeneralTap(
    BuildContext context,
    PdfViewerController controller,
    PdfViewerGeneralTapHandlerDetails details,
  ) {
    final justTwoFingerTapped = _justTwoFingerTapped;
    if (!_fullScreen) {
      if (details.type != PdfViewerGeneralTapType.doubleTap) return false;
      // Two fingers reach pdfrx as a double tap: never zoom for them.
      if (!justTwoFingerTapped) {
        _doubleTapZoom(controller, details.documentPosition);
      }
      return true;
    }
    switch (details.type) {
      case PdfViewerGeneralTapType.tap:
        if (justTwoFingerTapped) return true;
        setState(() => _stripVisible = !_stripVisible);
        if (_stripVisible) _scheduleStripHide();
        return true;
      case PdfViewerGeneralTapType.doubleTap:
        if (justTwoFingerTapped) return true;
        final height = controller.isReady ? controller.viewSize.height : 0.0;
        _changeAutoScrollSpeed(faster: details.localPosition.dy < height / 2);
        return true;
      case PdfViewerGeneralTapType.longPress:
      case PdfViewerGeneralTapType.secondaryTap:
        return false;
    }
  }

  /// Zooms to the setting's target, or back to the zoom before the last
  /// double tap. Off in annotate mode, so a double tap with a pen tool does
  /// not jump the page. The setting is read now, so a change in Settings
  /// works without reopening the file.
  void _doubleTapZoom(PdfViewerController controller, Offset position) {
    if (_annotateMode || !controller.isReady) return;
    final step = doubleTapZoomStep(
      mode: DoubleTapZoomMode.fromStorage(ref.read(doubleTapZoomProvider)),
      currentZoom: controller.currentZoom,
      fitWidthZoom: controller.coverScale,
      savedZoom: _zoomBeforeDoubleTap,
    );
    _zoomBeforeDoubleTap = step.savedZoom;
    unawaited(controller.setZoom(position, step.zoom));
  }

  /// The pages with the floating controls on top, for full screen.
  Widget _buildFullScreenBody(ThemeData theme) {
    return Stack(
      children: [
        Positioned.fill(child: _buildBody(theme)),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Center(
                child: PageNumberPill(
                  visible: _pagePillVisible,
                  text: AppLocalizations.of(context)
                      .descPageOfPages(_currentPage, _pageCount),
                ),
              ),
            ),
          ),
        ),
        Center(
          child: AutoScrollSpeedToast(
            visible: _speedToastVisible,
            level: _autoScroll.level,
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Center(
                child: IgnorePointer(
                  ignoring: !_stripVisible,
                  child: AnimatedOpacity(
                    opacity: _stripVisible ? 1 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: AutoScrollStrip(
                      playing: _autoScroll.playing,
                      level: _autoScroll.level,
                      onPlayPause: _toggleAutoScroll,
                      onSlower: () => _changeAutoScrollSpeed(faster: false),
                      onFaster: () => _changeAutoScrollSpeed(faster: true),
                      onExit: _exitFullScreen,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _toggleAnnotateMode() {
    setState(() {
      _annotateMode = !_annotateMode;
      if (!_annotateMode) {
        _annotate?.setTool(AnnotationTool.none);
      }
    });
  }

  void _explainNoTextMarkup() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          AppLocalizations.of(context).errorAnnotationTextMarkupUnavailable,
        ),
      ),
    );
  }

  void _showBookmarks() {
    final annotate = _annotate;
    if (annotate == null) return;
    unawaited(
      showBookmarksPanel(
        context,
        controller: annotate,
        currentPage: _currentPage,
        onJump: (page) => _controller.goToPage(pageNumber: page),
      ),
    );
  }

  Future<void> _confirmClearAll() async {
    final annotate = _annotate;
    if (annotate == null) return;
    final l10n = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.titleAnnotationClearAll),
        content: Text(l10n.bodyAnnotationClearAll),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.actionCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.labelAnnotationClearAll),
          ),
        ],
      ),
    );
    if (ok == true) await annotate.clearAll();
  }

  Future<void> _exportAnnotations() async {
    final annotate = _annotate;
    if (annotate == null) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (!annotate.hasAnnotations) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.descAnnotationNothingToExport)),
      );
      return;
    }
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.descAnnotationExporting)),
    );
    try {
      final outPath = await annotate.exportCopy(
        displayName: widget.docRef.displayName,
      );
      // The new file is already named after the original (see OutputFileName).
      final saved = await annotate.saveToDevice(
        outPath,
        outPath.split('/').last,
      );
      if (!mounted) return;
      if (saved != null) {
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.bodySavedFile(saved))),
        );
      }
    } catch (_) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.errorAnnotationExportFailed)),
      );
    }
  }

  /// Draws the stored overlay annotations over the page pdfrx is painting.
  void _paintAnnotations(Canvas canvas, Rect pageRect, PdfPage page) {
    final annotate = _annotate;
    if (annotate == null || annotate.annotations.isEmpty) return;
    AnnotationPainter(annotations: annotate.annotations)
        .paint(canvas, pageRect, page);
  }

  /// Draws validation overlays on top of signature fields to override their static
  /// pre-signed status appearances.
  void _paintSignatureOverlays(Canvas canvas, Rect pageRect, PdfPage page) {
    final list = _currentVerdicts;
    if (list == null || list.isEmpty) return;

    for (final verdict in list) {
      final pos = verdict.signature.position;
      if (pos == null) continue;
      // SignaturePosition holds 0-indexed page indices.
      // PdfPage pageNumber is 1-indexed.
      if (pos.pageIndex != page.pageNumber - 1) continue;

      _drawSignatureOverlay(canvas, pageRect, page, verdict, pos);
    }
  }

  void _drawSignatureOverlay(
    Canvas canvas,
    Rect pageRect,
    PdfPage page,
    SignatureVerdict verdict,
    SignaturePosition pos,
  ) {
    final rect = PdfRect(pos.x, pos.y + pos.height, pos.x + pos.width, pos.y)
        .toRect(page: page, scaledPageSize: pageRect.size)
        .translate(pageRect.left, pageRect.top);

    // 1. Resolve visual state. The overlay is drawn on screen only (never
    //    written into the PDF), so it uses the app language like every other
    //    label — the same status words as the signature panel.
    final l10n = AppLocalizations.of(context);
    final String statusText;
    final Color tickColor;
    final bool isTrusted;
    final bool isInvalid;

    switch (verdict.status) {
      case SignatureStatus.trusted:
        statusText = l10n.labelSignatureStatusTrusted;
        tickColor = const Color(0xFF00C853)
            .withValues(alpha: 0.65); // Softer green
        isTrusted = true;
        isInvalid = false;
        break;
      case SignatureStatus.validNotTrusted:
        statusText = l10n.descSignatureStatusValidNotTrusted;
        tickColor = const Color(0xFFFF9100)
            .withValues(alpha: 0.65); // Softer orange
        isTrusted = false;
        isInvalid = false;
        break;
      case SignatureStatus.invalid:
        statusText = l10n.descSignatureStatusInvalid;
        tickColor = const Color(0xFFFF1744)
            .withValues(alpha: 0.65); // Softer red
        isTrusted = false;
        isInvalid = true;
        break;
      case SignatureStatus.unknown:
        statusText = l10n.descSignatureStatusUnknown;
        tickColor = const Color(0xFF757575)
            .withValues(alpha: 0.65); // Softer grey
        isTrusted = false;
        isInvalid = false;
        break;
    }

    // 2. Draw solid white background to cover the static "Signature Not Verified" and yellow "?"
    final bgPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    canvas.drawRect(rect, bgPaint);

    // 3. Draw a large, high-fidelity checkmark or cross in the background
    final checkWidth = rect.width;
    final checkHeight = rect.height;
    final minDimension = checkWidth < checkHeight ? checkWidth : checkHeight;

    if (isTrusted ||
        verdict.status == SignatureStatus.validNotTrusted ||
        verdict.status == SignatureStatus.unknown) {
      // Large checkmark in the background
      final path = Path()
        ..moveTo(rect.left + checkWidth * 0.35, rect.top + checkHeight * 0.55)
        ..lineTo(rect.left + checkWidth * 0.48, rect.top + checkHeight * 0.75)
        ..lineTo(rect.left + checkWidth * 0.78, rect.top + checkHeight * 0.25);

      final strokeWidth = (minDimension * 0.08).clamp(2.0, 6.0);

      // Black outline/shadow for high visibility
      final outlinePaint = Paint()
        ..color = Colors.black.withValues(alpha: 0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth + 1.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(path, outlinePaint);

      // Colored tick
      final checkPaint = Paint()
        ..color = tickColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(path, checkPaint);
    } else if (isInvalid) {
      // Large red cross in the background
      final strokeWidth = (minDimension * 0.08).clamp(2.0, 6.0);
      final size = checkHeight * 0.25;
      final cx = rect.center.dx;
      final cy = rect.center.dy;

      final outlinePaint = Paint()
        ..color = Colors.black.withValues(alpha: 0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth + 1.5
        ..strokeCap = StrokeCap.round;

      canvas.drawLine(
        Offset(cx - size, cy - size),
        Offset(cx + size, cy + size),
        outlinePaint,
      );
      canvas.drawLine(
        Offset(cx - size, cy + size),
        Offset(cx + size, cy - size),
        outlinePaint,
      );

      final crossPaint = Paint()
        ..color = tickColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;

      canvas.drawLine(
        Offset(cx - size, cy - size),
        Offset(cx + size, cy + size),
        crossPaint,
      );
      canvas.drawLine(
        Offset(cx - size, cy + size),
        Offset(cx + size, cy - size),
        crossPaint,
      );
    }

    // 4. Draw validation text on top
    const padding = 4.0;
    final textLeft = rect.left + padding;
    final maxTextWidth = rect.width - 2 * padding;

    if (maxTextWidth <= 10.0) return;

    final signerName = verdict.signature.name?.trim().isNotEmpty == true
        ? verdict.signature.name!
        : (verdict.signature.signerCertificate?.commonName ??
              l10n.labelSignatureSignerUnknown);

    final signedAt = verdict.signature.bestSignedAt;

    // Direct Acrobat-style date formatting (e.g. 2026.07.08 20:04:40 IST)
    String formatPdfDate(DateTime dt) {
      final y = dt.year;
      final m = dt.month.toString().padLeft(2, '0');
      final d = dt.day.toString().padLeft(2, '0');
      final h = dt.hour.toString().padLeft(2, '0');
      final min = dt.minute.toString().padLeft(2, '0');
      final sec = dt.second.toString().padLeft(2, '0');
      var tzName = dt.timeZoneName;
      if (tzName == 'Coordinated Universal Time') tzName = 'UTC';
      return '$y.$m.$d $h:$min:$sec $tzName';
    }

    final dateStr = signedAt != null ? formatPdfDate(signedAt.toLocal()) : null;

    // Scale font sizes based on minDimension to fit narrow signature cards perfectly
    final titleSize = (minDimension * 0.11).clamp(5.0, 10.0);
    final bodySize = (minDimension * 0.085).clamp(4.0, 8.0);

    // Title status line
    final line1Painter = TextPainter(
      text: TextSpan(
        text: statusText,
        style: TextStyle(
          color: Colors.black,
          fontSize: titleSize,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxTextWidth);

    // Signer name line (supports natural word wrapping)
    final line2Painter = TextPainter(
      text: TextSpan(
        text: 'Digitally signed by $signerName',
        style: TextStyle(
          color: Colors.black,
          fontSize: bodySize,
          fontWeight: FontWeight.w400,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxTextWidth);

    // Signing date line (supports natural word wrapping)
    TextPainter? line3Painter;
    if (dateStr != null) {
      line3Painter = TextPainter(
        text: TextSpan(
          text: 'Date: $dateStr',
          style: TextStyle(
            color: Colors.black,
            fontSize: bodySize,
            fontWeight: FontWeight.w400,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: maxTextWidth);
    }

    final totalTextHeight =
        line1Painter.height +
        line2Painter.height +
        (line3Painter?.height ?? 0.0) +
        (line3Painter != null ? 4.0 : 2.0);
    var currentY = rect.top + (rect.height - totalTextHeight) / 2;

    line1Painter.paint(canvas, Offset(textLeft, currentY));
    currentY += line1Painter.height + 1.0;

    line2Painter.paint(canvas, Offset(textLeft, currentY));
    if (line3Painter != null) {
      currentY += line2Painter.height + 2.0;
      line3Painter.paint(canvas, Offset(textLeft, currentY));
    }
  }

  /// The per-page interactive layer (ink capture, note markers, text markup, visual signature stamp inspection).
  List<Widget> _buildPageOverlays(
    BuildContext context,
    Rect pageRect,
    PdfPage page,
  ) {
    final overlays = <Widget>[];

    // Annotation overlay layer
    final annotate = _annotate;
    if (annotate != null) {
      overlays.add(
        PageAnnotationLayer(
          controller: annotate,
          page: page,
          pageRect: pageRect,
        ),
      );
    }

    // Interactive visual signature stamps (Feature 3.6: Visual Stamp Inspection)
    final verdicts = _currentVerdicts;
    if (verdicts != null && verdicts.isNotEmpty && !_annotateMode) {
      for (final verdict in verdicts) {
        final pos = verdict.signature.position;
        if (pos == null || pos.pageIndex != page.pageNumber - 1) continue;

        final targetRect = PdfRect(
          pos.x,
          pos.y + pos.height,
          pos.x + pos.width,
          pos.y,
        ).toRect(page: page, scaledPageSize: pageRect.size);

        overlays.add(
          Positioned.fromRect(
            rect: targetRect,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(4),
                splashColor: Theme.of(context).colorScheme.primary
                    .withValues(alpha: 0.2),
                highlightColor: Theme.of(context).colorScheme.primary
                    .withValues(alpha: 0.1),
                onTap: () => showSignatureDetailSheet(
                  context,
                  verdict: verdict,
                  documentPath: widget.docRef.cachePath,
                ),
              ),
            ),
          ),
        );
      }
    }

    return overlays;
  }

  void _openSearch() {
    // Never a dead button: if there is no usable text, say why instead of
    // opening a search that could not work.
    if (!_textUsable) {
      _explainNoSearch();
      return;
    }
    setState(() => _searching = true);
  }

  void _explainNoSearch() {
    final l10n = AppLocalizations.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _textQuality == TextQuality.garbled
              ? l10n.descSearchUnavailableGarbled
              : l10n.descSearchUnavailableNoText,
        ),
      ),
    );
  }

  Future<void> _closeSearch() async {
    setState(() => _searching = false);
    _jumpedHit = null;
    await _search?.clear();
  }

  void _onQueryChanged(String query) {
    // Start from the page in front of the reader, so the nearest match is found
    // first.
    unawaited(_search?.search(query, startPage: _currentPage));
  }

  // Stepping changes the current match; _onSearchChanged moves the view.
  void _nextMatch() => _search?.next();

  void _previousMatch() => _search?.previous();

  /// A tap on the match ruler makes the first match on [page] the current one,
  /// so the counter and up / down follow the jump. _onSearchChanged then moves
  /// the view to it, keeping the reader's zoom.
  void _selectRulerPage(int page) {
    final search = _search;
    if (search == null) return;
    final before = search.state.current;
    if (!search.selectFirstMatchOnPage(page)) {
      // The ruler only offers pages with matches; never leave the tap dead.
      unawaited(_controller.goToPage(pageNumber: page));
      return;
    }
    // Same match as before: no change was announced, so nothing moved the
    // view. The reader may have scrolled away from it, so bring it back.
    final current = search.state.current;
    if (current != null && identical(current, before) && _controller.isReady) {
      _goToHit(current);
    }
  }

  void _showLargeWarning() {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(l10n.descLargeFileWarning)));
  }

  // --- Build ---

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    final hasSignatures =
        ref.watch(hasSignaturesProvider(widget.docRef.cachePath)).value ??
        false;

    ref.listen<TtsService>(ttsServiceProvider, (previous, next) {
      if (next.takeVoiceLostNotice()) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n.descTtsVoiceLostNotice)));
      }
      if (next.takeDocumentFinished() &&
          ref.read(ttsReadWholeDocumentProvider)) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.descTtsDocumentFinished)));
      }
      final problem = next.takeStopProblem();
      if (problem != TtsVoiceProblem.none) _explainVoiceProblem(problem);
      _followSpokenPage(next.status);
    });

    return PopScope(
      canPop: _backStep == ViewerBackStep.leave,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBackBlocked();
      },
      child: Scaffold(
        key: _scaffoldKey,
        resizeToAvoidBottomInset: false,
        // While searching, the search bar sits at the top of the body instead
        // (see _buildSearchHeader), so it can be as tall as it needs.
        appBar: _searching || _fullScreen
            ? null
            : AppBar(
                title: Text(
                  widget.docRef.displayName,
                  overflow: TextOverflow.ellipsis,
                ),
                actions: _error != null
                    ? null
                    : _buildActions(context, l10n, hasSignatures),
              ),
        endDrawer: _document == null
            ? null
            : OutlineDrawer(
                document: _document!,
                controller: _controller,
                onNavigate: () => Navigator.of(context).pop(),
              ),
        bottomNavigationBar: _error != null || _fullScreen
            ? null
            : _buildBottomBar(l10n),
        body: _fullScreen
            ? _buildFullScreenBody(theme)
            : Column(
                children: [
                  if (_searching && _search != null) _buildSearchHeader(theme),
                  if (_showNotice)
                    TextQualityNotice(
                      quality: _textQuality!,
                      onDismiss: () => setState(() => _noticeDismissed = true),
                    ),
                  if (_showAnnotationNotice)
                    AnnotationOverlayNotice(
                      onDismiss: () =>
                          setState(() => _annotationNoticeDismissed = true),
                    ),
                  if (_annotateMode && _annotate != null)
                    AnnotationToolbar(
                      controller: _annotate!,
                      textMarkupEnabled: _textUsable,
                      onExport: () => unawaited(_exportAnnotations()),
                      onClearAll: () => unawaited(_confirmClearAll()),
                      onTextMarkupBlocked: _explainNoTextMarkup,
                    ),
                  Expanded(child: _buildBody(theme)),
                  if (_searching && _search != null)
                    ListenableBuilder(
                      listenable: _search!,
                      builder: (context, _) => SearchMatchRuler(
                        state: _search!.state,
                        pageCount: _pageCount,
                        currentPage: _currentPage,
                        onPageSelected: _selectRulerPage,
                      ),
                    ),
                ],
              ),
      ),
    );
  }

  /// The notice only appears once there is something honest to say, and only
  /// while the reader is not busy searching.
  bool get _showNotice =>
      _error == null &&
      !_noticeDismissed &&
      !_searching &&
      _textQuality != null &&
      _textQuality != TextQuality.good;

  /// The overlay-only annotation banner appears once the file has a mark and
  /// until the reader dismisses it for the session.
  bool get _showAnnotationNotice =>
      _error == null &&
      !_searching &&
      !_annotationNoticeDismissed &&
      (_annotate?.hasAnnotations ?? false);

  /// The search bar takes the app bar's place, the way find-in-page normally
  /// does.
  ///
  /// It is not put inside an `AppBar`: an app bar has a fixed height, and the
  /// search bar grows when the Malayalam typing helper opens and with taller
  /// scripts and larger text sizes. In a fixed height its top row was clipped,
  /// cutting off the vowel signs and the chandrakkala that Malayalam draws
  /// above the letters (so കര്മ്മണി looked like കരമ്മണ।). Here it takes the
  /// height it needs, below the status bar, in the app bar's colour.
  Widget _buildSearchHeader(ThemeData theme) {
    final search = _search!;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: theme.brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Material(
        color:
            AppBarTheme.of(context).backgroundColor ??
            theme.colorScheme.surface,
        child: SafeArea(
          bottom: false,
          child: ListenableBuilder(
            // Rebuilds as results stream in, so the counter keeps up.
            listenable: search,
            builder: (context, _) => ReaderSearchBar(
              state: search.state,
              options: search.options,
              onQueryChanged: _onQueryChanged,
              onNext: _nextMatch,
              onPrevious: _previousMatch,
              onClose: () => unawaited(_closeSearch()),
              unreliableText: _textQuality == TextQuality.unreliable,
              onOptionsChanged: (options) => unawaited(
                search.setOptions(options, startPage: _currentPage),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(ThemeData theme) {
    if (_error != null) {
      // For an up-front error (empty file) offer no retry; corrupt via banner does.
      return ViewerErrorView(kind: _error!);
    }
    if (!_positionLoaded) {
      return const Center(child: CircularProgressIndicator());
    }

    final verdictsVal = ref.watch(
      signatureVerdictsProvider(widget.docRef.cachePath),
    );
    _currentVerdicts = verdictsVal.value;

    final search = _search;
    final mediaQuery = MediaQuery.of(context);
    final isWideOrFoldable =
        mediaQuery.size.width >= 600 ||
        mediaQuery.displayFeatures.any(
          (f) =>
              f.type == DisplayFeatureType.hinge ||
              f.type == DisplayFeatureType.fold,
        );
    final hingeGap = mediaQuery.displayFeatures
        .where((f) => f.type == DisplayFeatureType.hinge)
        .fold(0.0, (sum, f) => sum + f.bounds.width);

    final viewer = PdfViewer.file(
      widget.docRef.cachePath,
      key: ValueKey(_reloadKey),
      controller: _controller,
      initialPageNumber: _initialPage,
      passwordProvider: _passwordProvider,
      params: PdfViewerParams(
        backgroundColor: theme.scaffoldBackgroundColor,
        layoutStrategy: layoutFor(
          _viewMode,
          isWideOrFoldable: isWideOrFoldable,
          hingeGap: hingeGap,
        ),
        onViewerReady: _onViewerReady,
        onPageChanged: _onPageChanged,
        onGeneralTap: _onGeneralTap,
        errorBannerBuilder: _errorBanner,
        // Disable pdfrx's built-in scale gesture. PinchZoomWrapper handles
        // all pinch-to-zoom using raw pointer events instead — this avoids
        // the Flutter gesture-arena issue where pinching with fingers that
        // start far apart is not detected.
        scaleEnabled: false,
        // Select-and-copy, but only where there is real text to select.
        // Turned off while drawing so a markup drag is not eaten by selection.
        textSelectionParams: PdfTextSelectionParams(
          enabled: _textUsable && !_annotateMode,
        ),
        pagePaintCallbacks: [
          if (search != null) _paintMatches,
          if (_annotate != null) _paintAnnotations,
          _paintSignatureOverlays,
        ],
        pageOverlaysBuilder: _buildPageOverlays,
      ),
    );

    // PinchZoomWrapper intercepts two-finger gestures via raw Listener events
    // (outside the gesture arena) and applies zoom directly to the controller's
    // transformation matrix. Single-finger pan/fling still handled by pdfrx.
    final wrapped = PinchZoomWrapper(
      key: _viewerKey,
      controller: _controller,
      // Also in the normal reader: there it starts full-screen auto-scroll.
      onTwoFingerTap: _onTwoFingerTap,
      onPointerCountChanged: _fullScreen ? _onPointerCountChanged : null,
      child: viewer,
    );

    return ColorFiltered(
      colorFilter: _invert ? _invertFilter : _identityFilter,
      child: wrapped,
    );
  }

  /// Draws the search matches over the page pdfrx is painting.
  void _paintMatches(Canvas canvas, Rect pageRect, PdfPage page) {
    final state = _search?.state;
    if (state == null || state.hits.isEmpty) return;

    final scheme = Theme.of(context).colorScheme;
    SearchHighlightPainter(
      hits: state.hits,
      current: state.current,
      matchColor: scheme.tertiary,
      currentMatchColor: scheme.primary,
      nightMode: _invert,
    ).paint(canvas, pageRect, page);
  }

  List<Widget> _buildActions(
    BuildContext context,
    AppLocalizations l10n,
    bool hasSignatures,
  ) {
    return [
      IconButton(
        icon: const Icon(Icons.search),
        tooltip: l10n.actionSearch,
        // Waits for the text check rather than guessing: pressing it before we
        // know would wrongly claim the PDF has no text. Once known, it either
        // searches or says why it cannot — never a silently dead button.
        onPressed: _document == null || _textQuality == null
            ? null
            : _openSearch,
      ),
      IconButton(
        icon: const Icon(Icons.volume_up),
        tooltip: l10n.labelTtsReadAloud,
        onPressed: _document == null || _textQuality == null
            ? null
            : () {
                if (!_textUsable) {
                  _explainNoTts();
                } else {
                  // Hiding the bar must not leave the voice running with no
                  // control on screen.
                  if (_ttsActive) unawaited(_tts.stop());
                  setState(() => _ttsActive = !_ttsActive);
                }
              },
      ),
      IconButton(
        icon: const Icon(Icons.visibility_outlined),
        tooltip: l10n.tooltipViewMode,
        onPressed: _showViewModeDialog,
      ),
      PopupMenuButton<_ViewerMenu>(
        tooltip: l10n.tooltipMenu,
        onSelected: (item) => switch (item) {
          _ViewerMenu.annotate => _toggleAnnotateMode(),
          _ViewerMenu.invertColors => _toggleInvert(),
          _ViewerMenu.pageFit => _showPageFitDialog(),
          _ViewerMenu.screenOrientation => _showScreenOrientationDialog(),
          _ViewerMenu.thumbnails => _showThumbnails(),
          _ViewerMenu.contents => _scaffoldKey.currentState?.openEndDrawer(),
          _ViewerMenu.bookmarks => _showBookmarks(),
          _ViewerMenu.details => _showDetails(),
          _ViewerMenu.extract => _showExtractionDialog(),
          _ViewerMenu.pageOps => _showPageOps(),
          _ViewerMenu.print => _showPrint(),
          _ViewerMenu.share => _sharePdf(),
          _ViewerMenu.sendNearby => _sendNearby(),
          _ViewerMenu.sign => _startSign(),
          _ViewerMenu.signatures => _showSignatures(),
          _ViewerMenu.settings => context.pushNamed(AppRoute.settings.name),
        },
        itemBuilder: (context) => [
          // The icon shows the state: filled while annotate mode is on.
          PopupMenuItem(
            value: _ViewerMenu.annotate,
            enabled: _document != null,
            child: Row(
              children: [
                Icon(
                  _annotateMode ? Icons.edit : Icons.edit_outlined,
                  size: 18,
                ),
                const SizedBox(width: 12),
                Text(l10n.actionAnnotate),
              ],
            ),
          ),
          PopupMenuItem(
            value: _ViewerMenu.invertColors,
            child: Row(
              children: [
                Icon(
                  _invert ? Icons.brightness_5 : Icons.brightness_4_outlined,
                  size: 18,
                ),
                const SizedBox(width: 12),
                Text(l10n.labelInvertColors),
              ],
            ),
          ),
          PopupMenuItem(
            value: _ViewerMenu.pageFit,
            child: Row(
              children: [
                const Icon(Icons.fit_screen_outlined, size: 18),
                const SizedBox(width: 12),
                Text(l10n.labelPageFit),
              ],
            ),
          ),
          PopupMenuItem(
            value: _ViewerMenu.screenOrientation,
            child: Row(
              children: [
                const Icon(Icons.screen_rotation_outlined, size: 18),
                const SizedBox(width: 12),
                Text(l10n.titleScreenOrientation),
              ],
            ),
          ),
          const PopupMenuDivider(),
          PopupMenuItem(
            value: _ViewerMenu.thumbnails,
            child: Row(
              children: [
                const Icon(Icons.grid_view_outlined, size: 18),
                const SizedBox(width: 12),
                Text(l10n.titleThumbnails),
              ],
            ),
          ),
          PopupMenuItem(
            value: _ViewerMenu.contents,
            child: Row(
              children: [
                const Icon(Icons.list_alt_outlined, size: 18),
                const SizedBox(width: 12),
                Text(l10n.titleContents),
              ],
            ),
          ),
          PopupMenuItem(
            value: _ViewerMenu.bookmarks,
            child: Row(
              children: [
                const Icon(Icons.bookmarks_outlined, size: 18),
                const SizedBox(width: 12),
                Text(l10n.actionBookmarks),
              ],
            ),
          ),
          PopupMenuItem(
            value: _ViewerMenu.details,
            child: Row(
              children: [
                const Icon(Icons.info_outline, size: 18),
                const SizedBox(width: 12),
                Text(l10n.actionMetadata),
              ],
            ),
          ),
          const PopupMenuDivider(),
          PopupMenuItem(
            value: _ViewerMenu.extract,
            child: Row(
              children: [
                const Icon(Icons.transform_outlined, size: 18),
                const SizedBox(width: 12),
                Text(l10n.labelExtractAndConvert),
              ],
            ),
          ),
          PopupMenuItem(
            value: _ViewerMenu.pageOps,
            child: Row(
              children: [
                const Icon(Icons.auto_stories_outlined, size: 18),
                const SizedBox(width: 12),
                Text(l10n.titlePageTools),
              ],
            ),
          ),
          PopupMenuItem(
            value: _ViewerMenu.sign,
            child: Row(
              children: [
                const Icon(Icons.draw_outlined, size: 18),
                const SizedBox(width: 12),
                Text(l10n.actionSign),
              ],
            ),
          ),
          PopupMenuItem(
            value: _ViewerMenu.print,
            child: Row(
              children: [
                const Icon(Icons.print_outlined, size: 18),
                const SizedBox(width: 12),
                Text(l10n.actionPrint),
              ],
            ),
          ),
          PopupMenuItem(
            value: _ViewerMenu.share,
            child: Row(
              children: [
                const Icon(Icons.share_outlined, size: 18),
                const SizedBox(width: 12),
                Text(l10n.actionShare),
              ],
            ),
          ),
          PopupMenuItem(
            value: _ViewerMenu.sendNearby,
            child: Row(
              children: [
                const Icon(Icons.send_to_mobile_outlined, size: 18),
                const SizedBox(width: 12),
                Text(l10n.actionSendNearby),
              ],
            ),
          ),
          if (hasSignatures)
            PopupMenuItem(
              value: _ViewerMenu.signatures,
              child: Row(
                children: [
                  const Icon(Icons.draw_outlined, size: 18),
                  const SizedBox(width: 12),
                  Text(l10n.actionSignatures),
                ],
              ),
            ),
          const PopupMenuDivider(),
          PopupMenuItem(
            value: _ViewerMenu.settings,
            child: Row(
              children: [
                const Icon(Icons.settings_outlined, size: 18),
                const SizedBox(width: 12),
                Text(l10n.titleSettings),
              ],
            ),
          ),
        ],
      ),
    ];
  }

  Future<void> _showViewModeDialog() async {
    final l10n = AppLocalizations.of(context);
    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(l10n.tooltipViewMode),
          content: RadioGroup<PdfViewMode>(
            groupValue: _viewMode,
            onChanged: (value) {
              if (value != null) {
                _setViewMode(value);
                Navigator.of(context).pop();
              }
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                RadioListTile<PdfViewMode>(
                  title: Text(l10n.descViewModeAuto),
                  subtitle: Text(l10n.descViewModeAutoSubtitle),
                  value: PdfViewMode.auto,
                ),
                RadioListTile<PdfViewMode>(
                  title: Text(l10n.labelViewModeContinuous),
                  value: PdfViewMode.continuous,
                ),
                RadioListTile<PdfViewMode>(
                  title: Text(l10n.labelViewModeSingle),
                  value: PdfViewMode.single,
                ),
                RadioListTile<PdfViewMode>(
                  title: Text(l10n.labelViewModeBook),
                  value: PdfViewMode.book,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.actionCancel),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showPageFitDialog() async {
    final l10n = AppLocalizations.of(context);
    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(l10n.labelPageFit),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.swap_horiz_outlined),
                title: Text(l10n.labelFitWidth),
                onTap: () {
                  _fitWidth();
                  Navigator.of(context).pop();
                },
              ),
              ListTile(
                leading: const Icon(Icons.fit_screen_outlined),
                title: Text(l10n.labelFitPage),
                onTap: () {
                  _fitPage();
                  Navigator.of(context).pop();
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.actionCancel),
            ),
          ],
        );
      },
    );
  }

  void _setScreenOrientation(ScreenOrientationMode mode) {
    setState(() => _screenOrientation = mode);
    switch (mode) {
      case ScreenOrientationMode.auto:
        SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      case ScreenOrientationMode.portrait:
        SystemChrome.setPreferredOrientations([
          DeviceOrientation.portraitUp,
          DeviceOrientation.portraitDown,
        ]);
      case ScreenOrientationMode.landscape:
        SystemChrome.setPreferredOrientations([
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
    }
  }

  void _toggleScreenOrientation() {
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    _setScreenOrientation(
      isLandscape
          ? ScreenOrientationMode.portrait
          : ScreenOrientationMode.landscape,
    );
  }

  Future<void> _showScreenOrientationDialog() async {
    final l10n = AppLocalizations.of(context);
    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(l10n.titleScreenOrientation),
          content: RadioGroup<ScreenOrientationMode>(
            groupValue: _screenOrientation,
            onChanged: (value) {
              if (value != null) {
                _setScreenOrientation(value);
                Navigator.of(context).pop();
              }
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                RadioListTile<ScreenOrientationMode>(
                  title: Text(l10n.labelOrientationAuto),
                  value: ScreenOrientationMode.auto,
                ),
                RadioListTile<ScreenOrientationMode>(
                  title: Text(l10n.labelOrientationPortrait),
                  value: ScreenOrientationMode.portrait,
                ),
                RadioListTile<ScreenOrientationMode>(
                  title: Text(l10n.labelOrientationLandscape),
                  value: ScreenOrientationMode.landscape,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.actionCancel),
            ),
          ],
        );
      },
    );
  }

  Widget _buildBottomBar(AppLocalizations l10n) {
    if (_ttsActive) {
      return _buildTtsBottomBar(l10n);
    }

    final showEstimates = ref.watch(showReadingEstimatesProvider);
    final velocity = _velocityService?.velocity;
    String? estimateText;
    if (showEstimates && velocity != null && _pageCount > 0) {
      final chMins = velocity.estimateChapterMinutesLeft(
        _currentPage,
        _pageCount,
      );
      if (chMins > 0) {
        estimateText = l10n.descReadingTimeLeftChapter(chMins);
      } else {
        final docMins = velocity.estimateTotalMinutesLeft(
          _currentPage,
          _pageCount,
        );
        if (docMins > 0) {
          estimateText = l10n.labelReadingTimeLeftDoc(docMins);
        }
      }
    }

    final indicator = _pageCount == 0
        ? ''
        : l10n.descPageOfPages(_currentPage, _pageCount);

    return BottomAppBar(
      height: 56.0,
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.zoom_out_map),
            tooltip: l10n.labelResetZoom,
            onPressed: _document == null ? null : _resetZoom,
          ),
          IconButton(
            icon: const Icon(Icons.fullscreen),
            tooltip: l10n.actionFullScreen,
            onPressed: _canEnterFullScreen ? _enterFullScreen : null,
          ),
          Expanded(
            child: Center(
              child: TextButton(
                onPressed: _document == null ? null : _jumpToPage,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(indicator),
                    if (estimateText != null)
                      Text(
                        estimateText,
                        style: TextStyle(
                          fontSize: 10,
                          color: Theme.of(context).colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.screen_rotation_outlined),
            tooltip: l10n.tooltipRotateScreen,
            onPressed: _toggleScreenOrientation,
          ),
        ],
      ),
    );
  }

  void _explainNoTts() {
    final l10n = AppLocalizations.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _textQuality == TextQuality.garbled
              ? l10n.descTtsUnavailableGarbled
              : l10n.descTtsUnavailableNoText,
        ),
      ),
    );
  }

  Future<void> _speakCurrentPage() async {
    final source = _textSource;
    if (source == null) return;

    final tts = ref.read(ttsServiceProvider);

    if (tts.status.isSpeaking) {
      await tts.pause();
      return;
    }
    // Carry on from where it was paused, not from the top of the page.
    if (tts.status.isPaused) {
      unawaited(tts.resume());
      return;
    }

    final pageData = await source.page(_currentPage);
    final text = pageData.text;
    if (text.trim().isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).descTtsNothingToRead),
          ),
        );
      }
      return;
    }

    final speechRate = ref.read(ttsSpeechRateProvider);
    final pitch = ref.read(ttsPitchProvider);
    final sentencePause = ref.read(ttsSentencePauseProvider);

    final problem = await tts.speak(
      text,
      page: _currentPage,
      documentTitle: widget.docRef.displayName,
      speechRate: speechRate,
      pitch: pitch,
      sentencePauseSeconds: sentencePause,
      nextPage: _nextPageToRead,
    );
    if (problem != TtsVoiceProblem.none && mounted) {
      _explainVoiceProblem(problem);
    }
  }

  /// The next page with text after [finishedPage], for whole-document
  /// reading. Blank and image-only pages are skipped. Null when the switch is
  /// off or the document has ended. The switch is read here, so turning it on
  /// or off while reading takes effect at the end of the page.
  Future<TtsPageText?> _nextPageToRead(int finishedPage) async {
    final source = _textSource;
    if (source == null || !mounted) return null;
    if (!ref.read(ttsReadWholeDocumentProvider)) return null;
    for (var page = finishedPage + 1; page <= source.pageCount; page++) {
      final data = await source.page(page);
      if (!mounted || !identical(_textSource, source)) return null;
      if (data.text.trim().isNotEmpty) {
        return TtsPageText(page: page, text: data.text);
      }
    }
    return null;
  }

  /// Turns to the page being read aloud, when "Scroll with speech" is on.
  void _followSpokenPage(TtsStatus status) {
    final page = status.speakingPage;
    if (page == null || status.isIdle) {
      _lastSpokenPage = null;
      return;
    }
    if (page == _lastSpokenPage) return;
    _lastSpokenPage = page;
    if (!ref.read(ttsAutoScrollProvider) || page == _currentPage) return;
    unawaited(_controller.goToPage(pageNumber: page));
  }

  /// Switches between reading this page only and the whole document.
  Widget _buildWholeDocumentButton(AppLocalizations l10n) {
    final wholeDocument = ref.watch(ttsReadWholeDocumentProvider);
    return IconButton(
      icon: Icon(wholeDocument ? Icons.auto_stories : Icons.description),
      isSelected: wholeDocument,
      tooltip: wholeDocument
          ? l10n.tooltipTtsReadThisPage
          : l10n.tooltipTtsReadWholeDocument,
      onPressed: () =>
          ref.read(ttsReadWholeDocumentProvider.notifier).set(!wholeDocument),
    );
  }

  /// Says why this page cannot be read, instead of reading it with the wrong
  /// language's voice. Malayalam problems offer the Read aloud settings, where
  /// the switch and the voice installer are.
  ///
  /// The message belongs to this screen: it hides by itself after a while and
  /// is removed when the reader closes, so it never shows on Home with a
  /// Settings button that cannot work there.
  void _explainVoiceProblem(TtsVoiceProblem problem) {
    final l10n = AppLocalizations.of(context);
    final message = switch (problem) {
      TtsVoiceProblem.malayalamOff => l10n.descTtsMalayalamVoiceOff,
      TtsVoiceProblem.malayalamNotInstalled =>
        l10n.descTtsMalayalamVoiceMissing,
      TtsVoiceProblem.noSanskritVoice => l10n.descTtsNoSanskritVoice,
      TtsVoiceProblem.noVoice ||
      TtsVoiceProblem.none => l10n.descTtsUnavailableNoVoice,
    };
    final offerSettings =
        problem == TtsVoiceProblem.malayalamOff ||
        problem == TtsVoiceProblem.malayalamNotInstalled;
    showScreenSnackBar(
      SnackBar(
        content: Text(message),
        // A snackbar with an action stays until tapped unless told otherwise.
        // This is only a hint; tapping Listen again shows it again. With
        // TalkBack on, Flutter still keeps it until it is tapped.
        persist: false,
        duration: const Duration(seconds: 8),
        action: offerSettings
            ? SnackBarAction(
                label: l10n.actionTtsOpenSettings,
                onPressed: () {
                  if (!mounted) return;
                  context.pushNamed(AppRoute.ttsSettings.name);
                },
              )
            : null,
      ),
    );
  }

  /// Tap to step through the speeds. Saved, and used from the next sentence.
  Widget _buildSpeedButton(AppLocalizations l10n) {
    final rate = ref.watch(ttsSpeechRateProvider);
    final value = DisplayFormat.decimal(
      rate,
      l10n.localeName,
      fractionDigits: speechRateFractionDigits(rate),
    );
    return Tooltip(
      message: l10n.tooltipTtsSpeed,
      child: TextButton(
        onPressed: () async {
          final next = nextSpeechRate(rate);
          await ref.read(ttsSpeechRateProvider.notifier).set(next);
          await _tts.setSpeechRate(next);
        },
        child: Text(l10n.labelTtsSpeedValue(value)),
      ),
    );
  }

  Widget _buildTtsBottomBar(AppLocalizations l10n) {
    final tts = ref.watch(ttsServiceProvider);
    final status = tts.status;
    final isSpeaking = status.isSpeaking;
    final isPaused = status.isPaused;
    final speakingPage = status.speakingPage;

    return BottomAppBar(
      height: 56.0,
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.close),
            tooltip: l10n.actionCancel,
            onPressed: () {
              unawaited(tts.stop());
              setState(() => _ttsActive = false);
            },
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              isSpeaking
                  ? l10n.descTtsReadingPage(speakingPage ?? _currentPage)
                  : (isPaused
                        ? l10n.labelTtsPaused
                        : l10n.descTtsReadyToRead(_currentPage)),
              style: Theme.of(context).textTheme.bodyMedium,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          _buildWholeDocumentButton(l10n),
          _buildSpeedButton(l10n),
          IconButton(
            icon: Icon(isSpeaking ? Icons.pause : Icons.play_arrow),
            tooltip: isSpeaking ? l10n.labelTtsPause : l10n.labelTtsReadAloud,
            onPressed: _speakCurrentPage,
          ),
          IconButton(
            icon: const Icon(Icons.stop),
            tooltip: l10n.labelTtsStop,
            onPressed: () => unawaited(tts.stop()),
          ),
        ],
      ),
    );
  }
}

enum _ViewerMenu {
  annotate,
  invertColors,
  pageFit,
  screenOrientation,
  thumbnails,
  contents,
  bookmarks,
  details,
  extract,
  pageOps,
  print,
  share,
  sendNearby,
  sign,
  signatures,
  settings,
}

enum ScreenOrientationMode { auto, portrait, landscape }
