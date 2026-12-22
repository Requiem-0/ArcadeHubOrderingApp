// lib/features/home/venue_map/venue_map.dart
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/brandkit/app_theme_colors.dart';
import '../../../shared/widgets/app_logo.dart';
import 'mini_hub_slide.dart';
import 'venue_floor_plan.dart';

part 'venue_map_data.dart';
part 'mini_hub_map_data.dart';

const double _kVenueLat = 28.2210429;
const double _kVenueLon = 83.9869353;

/// Text size for individual place names; anything not listed is 12. Bhat-
/// Bhateni is the landmark everyone in Pokhara knows, so it reads largest;
/// the venue's immediate neighbours sit close to the pin and stay small so
/// they don't crowd it.
const Map<String, double> _kLandmarkTextSize = {
  'Bhat-Bhateni': 14,
  'Mantra Thakali': 9,
  'Kaski Model Hospital': 9,
  'Bro Bakery': 9,
  // Mini Arcade Hub map
  'Meerkat Park': 11,
  'Lakeside': 14,
};

/// Opens the same block map the home screen shows, for entry points that
/// aren't on the home screen (the drawer, for one).
Future<void> showVenueMap(BuildContext context) {
  final colors = context.appColors;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: colors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: SizedBox(
          // Most of the screen, so the block is worth pinching around.
          height: MediaQuery.sizeOf(context).height * 0.72,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Find us',
                style: GoogleFonts.outfit(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              // The sheet is where the map gets room: full width, the place
              // names, and the turn and recentre controls.
              const Expanded(child: _VenueMapCanvas(detailed: true)),
              const SizedBox(height: 12),
              const _VenueAddress(),
            ],
          ),
        ),
      ),
    ),
  );
}

/// "Find us" card: two slides. The first is an isometric miniature of the
/// block around the venue with a directions action underneath; the second is
/// the Mini Arcade Hub in Meerkat Park.
class VenueMapCard extends StatefulWidget {
  const VenueMapCard({super.key});

  @override
  State<VenueMapCard> createState() => _VenueMapCardState();
}

class _VenueMapCardState extends State<VenueMapCard> {
  final PageController _pages = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Widget _tab(AppThemeColors colors, int i, String label) {
    final active = _page == i;
    return GestureDetector(
      onTap: () => _pages.animateToPage(
        i,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? colors.primaryRed : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: active ? colors.primaryRed : colors.border),
        ),
        child: Text(
          label,
          style: GoogleFonts.dmSans(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: active ? Colors.white : colors.textSecondary,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.borderSubtle),
        boxShadow: colors.cardShadow,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Both slides are a map the width of the card at a fixed ratio with
          // the address row under it.
          final pageHeight =
              (constraints.maxWidth - 16) * 0.72 + 120 + (_page == 1 ? 185 : 0);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _tab(colors, 0, 'Arcade Hub'),
                    _tab(colors, 1, 'Mini Arcade Hub'),
                  ],
                ),
              ),
              SizedBox(
                height: pageHeight,
                child: PageView(
                  controller: _pages,
                  // Swiping fought the map's own drag and pinch, so the slides
                  // change from the tabs above and the map keeps every gesture.
                  physics: const NeverScrollableScrollPhysics(),
                  onPageChanged: (i) => setState(() => _page = i),
                  children: [
                    SingleChildScrollView(
                      physics: const NeverScrollableScrollPhysics(),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(18),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: colors.isDark
                                      ? const Color(0xFF141416)
                                      : const Color(0xFFE2E7EE),
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: colors.border,
                                    width: 1,
                                  ),
                                ),
                                child: const _VenueMapCanvas(),
                              ),
                            ),
                          ),
                          const Padding(
                            padding: EdgeInsets.fromLTRB(18, 12, 14, 16),
                            child: _VenueAddress(),
                          ),
                        ],
                      ),
                    ),
                    const SingleChildScrollView(
                      physics: NeverScrollableScrollPhysics(),
                      child: MiniHubSlide(
                        map: _VenueMapCanvas(data: _kMiniMap),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Where the venue is and how to get there. Shared by the home card and the
/// full-screen sheet, so the two cannot drift apart.
class _VenueAddress extends StatelessWidget {
  const _VenueAddress();

  Future<void> _openDirections() async {
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$_kVenueLat,$_kVenueLon',
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'New Road, Pokhara',
                    style: GoogleFonts.outfit(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '4th floor',
                    style: GoogleFonts.dmSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: colors.primaryRed,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            _DirectionsButton(onTap: _openDirections, colors: colors),
          ],
        ),
        const SizedBox(height: 8),
        // Full width, so it stays on one line instead of breaking
        // "New / Road" beside the button.
        Text(
          'Corner of Pragati Marg',
          style: GoogleFonts.dmSans(fontSize: 12, color: colors.textMuted),
        ),
      ],
    );
  }
}

/// A small control on the map: turn the block, or put it back on the venue
/// after a pinch has wandered off.
class _MapChip extends StatelessWidget {
  final IconData icon;

  /// Dropped on the card, where there is room for the icon and nothing else.
  final String? label;

  /// What the icon means, for the card, where the word is not written beside
  /// it: a press and hold says it, and a screen reader reads it.
  final String tooltip;

  final VoidCallback onTap;

  const _MapChip({
    required this.icon,
    this.label,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: const Color(0xFF1A1A1E).withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: label == null ? 7 : 10,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: const Color(0xFF2E2E34)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: label == null ? 15 : 13, color: Colors.white),
                if (label != null) ...[
                  const SizedBox(width: 5),
                  Text(
                    label!,
                    style: GoogleFonts.dmSans(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DirectionsButton extends StatelessWidget {
  final VoidCallback onTap;
  final AppThemeColors colors;

  const _DirectionsButton({required this.onTap, required this.colors});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: colors.primaryRed,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.near_me_rounded, size: 16, color: Colors.white),
              const SizedBox(width: 6),
              // The arrow already says "get": the word earns nothing, and the
              // address beside it needs the width more than this button does.
              Text(
                'Directions',
                style: GoogleFonts.dmSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// How many names the map writes. The card and the sheet both open far
/// enough back to carry every place and street name, so the map is the same
/// labelled block wherever it is shown and however it is pinched.
@visibleForTesting
({int landmarks, int roads}) venueMapNames({
  required bool detailed,
  required bool wide,
}) => (landmarks: _kLandmarks.length, roads: _kRoadLabels.length);

class _VenueMapCanvas extends StatefulWidget {
  /// How much the map says. The card is close in on the venue and carries the
  /// two names people steer by; the full sheet, which has the room, shows
  /// every name, the street names, and the controls that go with them.
  final bool detailed;

  /// What to draw; the Arcade Hub block unless told otherwise.
  final _MapData data;

  const _VenueMapCanvas({this.detailed = false, this.data = _kArcadeMap});

  @override
  State<_VenueMapCanvas> createState() => _VenueMapCanvasState();
}

class _VenueMapCanvasState extends State<_VenueMapCanvas>
        // Two controllers now: the block rising, and the block turning.
        with
        TickerProviderStateMixin {
  /// How close in the block is drawn, against a frame that would fit the whole
  /// tile. This belongs to the drawing, not to the viewer: magnifying the
  /// finished map blew the pin and the place names up with it, which is what
  /// made the card look like a poster. Drawn at this scale instead, the
  /// buildings come closer while the labels stay the size they were.
  double get _frameZoom => widget.detailed ? 2.2 : 2.25;

  final TransformationController _zoom = TransformationController();
  bool _framed = false;

  /// Whether the map has been pinched out far enough to take in more than the
  /// block around the venue. Names are set at a fixed size, so at the distance
  /// the card opens at only the near ones fit; pulling back makes room for the
  /// rest, which is also the point at which somewhere further off is any use
  /// for finding your way.
  bool _wide = false;

  /// Below this the window holds appreciably more ground than it opened with.
  static const double _wideBelow = 0.8;

  void _onZoomed() {
    final wide = _zoom.value.entry(0, 0) < _wideBelow;
    if (wide != _wide) setState(() => _wide = wide);
  }

  ({int landmarks, int roads}) get _names => (
    landmarks: widget.data.landmarks.length,
    roads: widget.data.roadLabels.length,
  );

  /// A quarter turn at a time, so each tap brings a different side of the
  /// buildings — and the parking — toward the camera.
  static const double _quarter = math.pi / 2;
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: Duration.zero,
  );
  double _turnFrom = 0;
  double _turnTo = 0;

  double get _turn =>
      _turnFrom +
      (_turnTo - _turnFrom) * Curves.easeInOut.transform(_spin.value);

  void _turnBlock() {
    _turnFrom = _turn;
    _turnTo = _turnFrom + _quarter;
    _spin
      ..value = 0
      ..forward();
  }

  /// Slides the drawing so the venue sits in the middle of the window, at the
  /// scale it was drawn. The map is bigger than the window, so this is a pan,
  /// not a zoom — and panning leaves the labels alone. Everything else on the
  /// map arranges itself around the venue; the venue does not move aside for
  /// it.
  void _frameOnVenue(_Frame frame, Size viewport) {
    final middle = frame.venueMiddle();
    _zoom.value = Matrix4.identity()
      ..translateByDouble(
        viewport.width / 2 - middle.dx,
        viewport.height / 2 - middle.dy,
        0,
        1,
      );
  }

  // The block rises once, when the card first scrolls into view. It sits far
  // below the fold, so starting on mount would finish before anyone sees it.
  late final AnimationController _rise = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  ScrollPosition? _position;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _zoom.addListener(_onZoomed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;

    // Drawn fully built from the start: no rise-in animation.
    _started = true;
    _rise.value = 1;
  }

  void _maybeStart() {
    if (_started || !mounted) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return;

    final top = box.localToGlobal(Offset.zero).dy;
    if (top < MediaQuery.sizeOf(context).height * 0.85) {
      _started = true;
      _position?.removeListener(_maybeStart);
      _rise.forward();
    }
  }

  @override
  void dispose() {
    _position?.removeListener(_maybeStart);
    _zoom.removeListener(_onZoomed);
    _rise.dispose();
    _spin.dispose();
    _zoom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    const palette = _MapPalette.dark;

    return LayoutBuilder(
      builder: (context, constraints) => AnimatedBuilder(
        animation: _spin,
        builder: (context, _) =>
            _buildMap(context, constraints, colors, palette),
      ),
    );
  }

  Widget _buildMap(
    BuildContext context,
    BoxConstraints constraints,
    AppThemeColors colors,
    _MapPalette palette,
  ) {
    final frame = _Frame.fit(
      widget.data,
      constraints.maxWidth,
      turn: _turn,
      zoom: _frameZoom,
    );
    // The window the drawing is seen through: the sheet hands the canvas a
    // height, while on the card it keeps the proportions it used to have.
    final viewport = Size(
      constraints.maxWidth,
      constraints.maxHeight.isFinite
          ? constraints.maxHeight
          : constraints.maxWidth * 0.72,
    );
    if (!_framed) {
      _framed = true;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _frameOnVenue(frame, viewport),
      );
    }

    final map = GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTapUp: (details) {
        if (widget.data.opensFloorPlan &&
            frame.hitsVenue(details.localPosition)) {
          showVenueFloorPlan(context);
        }
      },
      child: SizedBox(
        width: frame.width,
        height: frame.height,
        child: AnimatedBuilder(
          animation: _rise,
          builder: (context, _) {
            final t = _rise.value;
            final pin = frame.venuePin(t);
            // The label lands last, once the venue has finished rising.
            final pinIn = Curves.easeOutBack.transform(
              ((t - 0.62) / 0.38).clamp(0.0, 1.0),
            );

            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _VenueMapPainter(
                      frame: frame,
                      palette: palette,
                      progress: t,
                      landmarkCount: _names.landmarks,
                      roadNameCount: _names.roads,
                    ),
                  ),
                ),
                Positioned(
                  left: pin.dx,
                  top: pin.dy,
                  child: FractionalTranslation(
                    // Set left of the stem: the card is close in now, and
                    // hung to the right the pill sits straight over Mantra
                    // Thakali on the far side of the parking.
                    translation: const Offset(-1.0, -1.0),
                    child: Opacity(
                      opacity: pinIn.clamp(0.0, 1.0),
                      child: Transform.scale(
                        scale: 0.7 + 0.3 * pinIn,
                        alignment: Alignment.bottomCenter,
                        child: Semantics(
                          button: widget.data.opensFloorPlan,
                          label: widget.data.opensFloorPlan
                              ? 'Show the Arcade Hub floor plan'
                              : widget.data.pinTitle,
                          child: GestureDetector(
                            onTap: widget.data.opensFloorPlan
                                ? () => showVenueFloorPlan(context)
                                : null,
                            child: _VenuePin(
                              colors: colors,
                              title: widget.data.pinTitle,
                              subtitle: widget.data.pinSubtitle,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );

    return SizedBox(
      height: viewport.height,
      child: Stack(
        children: [
          ClipRect(
            child: InteractiveViewer(
              transformationController: _zoom,
              // The drawing is bigger than the window and is panned around
              // inside it, so it must keep its own size rather than be squeezed
              // into the viewport.
              constrained: false,
              // Out far enough to take in the whole tile, even turned on its
              // corner; in far enough to read the parking bays. The map is
              // already drawn close in, so pinching out has further to go.
              minScale: 0.8 / _frameZoom,
              maxScale: 8,
              // Room to drag the far corners of the block into view.
              boundaryMargin: const EdgeInsets.all(80),
              child: map,
            ),
          ),
          // Both controls on the card as well — it is the only way to see the
          // parking from the other side, and to get back after a pinch — but
          // the card has room for the icons alone.
          Positioned(
            right: 6,
            bottom: 6,
            child: Row(
              children: [
                _MapChip(
                  icon: Icons.rotate_right_rounded,
                  label: widget.detailed ? 'Rotate' : null,
                  tooltip: 'Rotate the map',
                  onTap: _turnBlock,
                ),
                const SizedBox(width: 6),
                _MapChip(
                  icon: Icons.my_location_rounded,
                  label: widget.detailed ? 'Recentre' : null,
                  tooltip: 'Back to Arcade Hub',
                  onTap: () => _frameOnVenue(frame, viewport),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _VenuePin extends StatelessWidget {
  final AppThemeColors colors;
  final String title;
  final String subtitle;

  const _VenuePin({
    required this.colors,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(3, 3, 6, 3),
      decoration: BoxDecoration(
        color: const Color(0xFF18181C),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: const Color(0xFF2E2E34)),
        boxShadow: const [
          BoxShadow(
            color: Colors.black54,
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AppLogoPlate(size: 24, glow: false),
          const SizedBox(width: 6),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.outfit(
                  fontSize: 12,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              Text(
                subtitle,
                style: GoogleFonts.dmSans(
                  fontSize: 10,
                  height: 1.2,
                  fontWeight: FontWeight.w600,
                  color: colors.primaryRed,
                ),
              ),
            ],
          ),
          const SizedBox(width: 2),
          const Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: Color(0xFFA2A2AA),
          ),
        ],
      ),
    );
  }
}

// ── Geometry ─────────────────────────────────────────────────────────────

class _Block {
  final double height;
  final List<double> pts;
  const _Block(this.height, this.pts);
}

class _Road {
  final int kind; // 0 primary, 1 secondary, 2 residential, 3 service
  final double width;
  final List<double> pts;
  const _Road(this.kind, this.width, this.pts);
}

/// Flat ground that is not a road: the parking apron beside the venue. Not
/// from OpenStreetMap — the venue told us it is there.
class _Ground {
  final int kind; // 0 parking
  final List<double> pts;
  const _Ground(this.kind, this.pts);
}

class _Label {
  final String text;
  final double x;
  final double y;

  /// -1 text ends at the anchor, 0 centred on it, 1 starts at it. Landmarks
  /// work this out as they are painted; road names keep what they are given.
  final int align;

  /// Height to float the name at. A landmark sits on its building's roof; at
  /// ground level the dot appears at the base of the block, which reads as
  /// the gap beside it.
  final double z;

  const _Label(this.text, this.x, this.y, this.align, [this.z = 0]);
}

/// Everything one map is drawn from. The Arcade Hub block and the Mini Arcade
/// Hub's park neighbourhood use the same drawing code with different data.
class _MapData {
  final double tileHalf;
  final double gridRotationDeg;
  final List<double> venueFootprint;
  final double venueHeight;
  final int venueLevels;
  final int venueFloor;
  final List<_Block> blocks;
  final List<_Road> roads;
  final List<_Label> roadLabels;
  final List<_Ground> groundAreas;
  final List<_Label> landmarks;

  /// Park trees as flat x, y pairs, drawn over the ground.
  final List<double> trees;

  /// North is only known for the real-world Arcade Hub map.
  final bool showCompass;

  /// The pin that floats over the venue.
  final String pinTitle;
  final String pinSubtitle;

  /// Whether tapping the venue opens the floor plan sheet.
  final bool opensFloorPlan;

  const _MapData({
    required this.tileHalf,
    required this.gridRotationDeg,
    required this.venueFootprint,
    required this.venueHeight,
    required this.venueLevels,
    required this.venueFloor,
    required this.blocks,
    required this.roads,
    required this.roadLabels,
    required this.groundAreas,
    required this.landmarks,
    this.trees = const [],
    this.showCompass = true,
    required this.pinTitle,
    required this.pinSubtitle,
    required this.opensFloorPlan,
  });
}

const _MapData _kArcadeMap = _MapData(
  tileHalf: _kTileHalf,
  gridRotationDeg: _kGridRotationDeg,
  venueFootprint: _kVenueFootprint,
  venueHeight: _kVenueHeight,
  venueLevels: _kVenueLevels,
  venueFloor: _kVenueFloor,
  blocks: _kBlocks,
  roads: _kRoads,
  roadLabels: _kRoadLabels,
  groundAreas: _kGroundAreas,
  landmarks: _kLandmarks,
  pinTitle: 'Arcade Hub',
  pinSubtitle: '4th floor',
  opensFloorPlan: true,
);

/// Screen placement of the diorama for a given card width.
///
/// World units are metres. The camera sits north-east of the block, looking
/// south-west, so the venue's New Road and Pragati Marg frontages face the
/// viewer. Projection is 2:1 isometric with slightly compressed heights.
class _Frame {
  static const double _k = math.sqrt1_2;
  static const double _zScale = 0.82;
  static const double _slab = 5.0;
  static const double _stem = 17.0;

  final double scale;
  final Offset origin;
  final double width;
  final double height;

  /// How far the block is turned on its stand, in radians. Everything is
  /// rotated in plan before the isometric projection, so walls stay upright
  /// and the far sides of buildings come into view as it turns.
  final double turn;

  final _MapData data;

  const _Frame(
    this.scale,
    this.origin,
    this.width,
    this.height,
    this.turn,
    this.data,
  );

  /// Plan coordinates turned on the stand.
  Offset spin(double x, double y) {
    if (turn == 0) return Offset(x, y);
    final c = math.cos(turn), s = math.sin(turn);
    return Offset(x * c - y * s, x * s + y * c);
  }

  /// [zoom] draws the block larger than a fit to [width] would: the canvas
  /// grows with it and is seen through a window of [width], so the map comes
  /// closer without the labels drawn over it changing size.
  factory _Frame.fit(
    _MapData data,
    double width, {
    double turn = 0,
    double zoom = 1,
  }) {
    // The tile is square, so a turned tile reaches its own diagonal. Sizing
    // to that keeps the corners on screen at every angle instead of the
    // layout jumping as it turns.
    final h = data.tileHalf * math.sqrt2;
    final tallest = data.blocks.fold<double>(
      data.venueHeight,
      (m, b) => math.max(m, b.height),
    );

    final minX = -2 * h * _k;
    final maxX = 2 * h * _k;
    final minY = math.min(
      -h * _k - tallest * _zScale,
      _venueRoofScreenY(data) - _stem * _zScale - 16,
    );
    final maxY = h * _k + _slab * _zScale;

    const pad = 3.0;
    final s = width * zoom / (maxX - minX + 2 * pad);
    final height = (maxY - minY + 2 * pad) * s;
    return _Frame(
      s,
      Offset((-minX + pad) * s, (-minY + pad) * s),
      width * zoom,
      height,
      turn,
      data,
    );
  }

  static double _venueRoofScreenY(_MapData data) {
    final c = _centroid(data.venueFootprint);
    return (c.dx + c.dy) * _k * 0.5 - data.venueHeight * _zScale;
  }

  Offset project(double x, double y, [double z = 0]) {
    final p = spin(x, y);
    return Offset(
      origin.dx + (p.dy - p.dx) * _k * scale,
      origin.dy + ((p.dx + p.dy) * _k * 0.5 - z * _zScale) * scale,
    );
  }

  /// Whether a tap lands on the venue building, walls or roof.
  bool hitsVenue(Offset point) {
    final outline = <Offset>[];
    for (var i = 0; i + 1 < data.venueFootprint.length; i += 2) {
      final x = data.venueFootprint[i], y = data.venueFootprint[i + 1];
      outline
        ..add(project(x, y))
        ..add(project(x, y, data.venueHeight));
    }
    return (Path()..addPolygon(_hull(outline), true)).contains(point);
  }

  /// The middle of the venue's roof on screen.
  Offset venueRoof() {
    final c = _centroid(data.venueFootprint);
    return project(c.dx, c.dy, data.venueHeight);
  }

  /// The middle of the venue as it is drawn — walls and roof together, not the
  /// roof alone. Framing on the roof hangs the building low in the window,
  /// because everything under the roof is still to come.
  Offset venueMiddle() {
    var minX = double.infinity, maxX = -double.infinity;
    var minY = double.infinity, maxY = -double.infinity;
    for (var i = 0; i + 1 < data.venueFootprint.length; i += 2) {
      for (final z in [0.0, data.venueHeight]) {
        final p = project(
          data.venueFootprint[i],
          data.venueFootprint[i + 1],
          z,
        );
        minX = math.min(minX, p.dx);
        maxX = math.max(maxX, p.dx);
        minY = math.min(minY, p.dy);
        maxY = math.max(maxY, p.dy);
      }
    }
    return Offset((minX + maxX) / 2, (minY + maxY) / 2);
  }

  /// Where the label's bottom edge sits: above the roof, at the top of the stem.
  Offset venuePin(double t) {
    final c = _centroid(data.venueFootprint);
    final h = data.venueHeight * _riseAt(t, 0);
    return project(c.dx, c.dy, h + _stem);
  }
}

Offset _centroid(List<double> pts) {
  var x = 0.0, y = 0.0;
  final n = pts.length ~/ 2;
  for (var i = 0; i < n; i++) {
    x += pts[i * 2];
    y += pts[i * 2 + 1];
  }
  return Offset(x / n, y / n);
}

/// Per-building rise: blocks near the venue lift first and the wave rolls
/// outward, which pulls the eye to the venue before the rest settles.
double _riseAt(double t, double distance) {
  final delay = (distance / 90.0).clamp(0.0, 1.0) * 0.4;
  return Curves.easeOutCubic.transform(((t - delay) / 0.6).clamp(0.0, 1.0));
}

// ── Palette ──────────────────────────────────────────────────────────────

class _MapPalette {
  final Color slabLit, slabShade, slabRim;
  final Color ground, kerb, road, laneDash;
  final Color top, topEdge, wallLit, wallShade, shadow;
  final Color venueTop,
      venueRoof,
      venueWallLit,
      venueWallShade,
      venueGlass,
      venueFloorLine,
      glow;
  final Color label, labelHalo;

  const _MapPalette({
    required this.slabLit,
    required this.slabShade,
    required this.slabRim,
    required this.ground,
    required this.kerb,
    required this.road,
    required this.laneDash,
    required this.top,
    required this.topEdge,
    required this.wallLit,
    required this.wallShade,
    required this.shadow,
    required this.venueTop,
    required this.venueRoof,
    required this.venueWallLit,
    required this.venueWallShade,
    required this.venueGlass,
    required this.venueFloorLine,
    required this.glow,
    required this.label,
    required this.labelHalo,
  });

  // Neighbours stay in the card's own greys so the venue red is the only
  // saturated colour on the tile.
  static const dark = _MapPalette(
    slabLit: Color(0xFF2A2D34),
    slabShade: Color(0xFF1A1C20),
    slabRim: Color(0xFF454852),
    ground: Color(0xFF23252B),
    kerb: Color(0xFF383A42),
    road: Color(0xFF131316),
    laneDash: Color(0xFF8E95A5),
    top: Color(0xFF949BAA),
    topEdge: Color(0xFFA6ADBC),
    wallLit: Color(0xFF6B7280),
    wallShade: Color(0xFF474E5B),
    shadow: Color(0x75000000),
    venueTop: Color(0xFFE11D48),
    venueRoof: Color(0xFFBE123C),
    venueWallLit: Color(0xFFE11D48),
    venueWallShade: Color(0xFF9F1239),
    venueGlass: Color(0xFFFFD9D2),
    venueFloorLine: Color(0x33000000),
    glow: Color(0x55DC2626),
    label: Color(0xFFE2E8F0),
    labelHalo: Color(0xFF1A1C22),
  );
}

// ── Painter ──────────────────────────────────────────────────────────────

class _VenueMapPainter extends CustomPainter {
  _MapData get data => frame.data;

  final _Frame frame;
  final _MapPalette palette;
  final double progress;

  /// How many place names to draw. They are listed in order of how useful
  /// they are for giving directions, so a small card can take the first few
  /// and still name what people steer by.
  final int landmarkCount;

  /// How many street names to write, in the same order: the venue's own
  /// street first.
  final int roadNameCount;

  _VenueMapPainter({
    required this.frame,
    required this.palette,
    required this.progress,
    required this.landmarkCount,
    required this.roadNameCount,
  });

  // Camera and light directions on the ground plane.
  static const _camera = Offset(math.sqrt1_2, math.sqrt1_2);
  static final _light = _unit(const Offset(1.0, 0.35));

  static Offset _unit(Offset o) => o / o.distance;

  @override
  void paint(Canvas canvas, Size size) {
    _paintSlab(canvas);

    final ground = _tilePath();
    canvas.save();
    canvas.clipPath(ground);
    canvas.drawPath(ground, Paint()..color = palette.ground);
    _paintRoads(canvas);
    _paintGroundAreas(canvas);
    _paintVenueGlow(canvas);
    _paintShadows(canvas);
    canvas.restore();

    _paintPrisms(canvas);
    _paintTrees(canvas);
    _paintLabels(canvas);
    _paintPinStem(canvas);
    if (data.showCompass) _paintCompass(canvas, size);
    // The hand-drawn park layout is not OpenStreetMap data.
    if (data.showCompass) _paintAttribution(canvas, size);
  }

  // Tile -------------------------------------------------------------------

  Path _tilePath() {
    final h = data.tileHalf;
    return Path()..addPolygon([
      frame.project(-h, -h),
      frame.project(h, -h),
      frame.project(h, h),
      frame.project(-h, h),
    ], true);
  }

  void _paintSlab(Canvas canvas) {
    final h = data.tileHalf;
    const d = -_Frame._slab;

    // Soft contact shadow under the whole tile.
    canvas.drawPath(
      _tilePath().shift(Offset(0, (-d * _Frame._zScale + 3) * frame.scale)),
      Paint()
        ..color = Colors.black.withValues(
          alpha: palette == _MapPalette.dark ? 0.45 : 0.12,
        )
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 5 * frame.scale),
    );

    // The two faces the camera sees: +x (lit) and +y (in shade).
    canvas.drawPath(
      Path()..addPolygon([
        frame.project(h, -h),
        frame.project(h, h),
        frame.project(h, h, d),
        frame.project(h, -h, d),
      ], true),
      Paint()..color = palette.slabLit,
    );
    canvas.drawPath(
      Path()..addPolygon([
        frame.project(h, h),
        frame.project(-h, h),
        frame.project(-h, h, d),
        frame.project(h, h, d),
      ], true),
      Paint()..color = palette.slabShade,
    );

    // Hairline where the ground meets the cut edge, like a milled board.
    canvas.drawPath(
      Path()..addPolygon([
        frame.project(h, -h),
        frame.project(h, h),
        frame.project(-h, h),
      ], false),
      Paint()
        ..color = palette.slabRim
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  // Ground layer -------------------------------------------------------------

  /// The parking apron: asphalt with bays marked out, laid on the ground so
  /// the buildings either side stand over its edges.
  void _paintGroundAreas(Canvas canvas) {
    for (final g in data.groundAreas) {
      final pts = [
        for (var i = 0; i < g.pts.length; i += 2)
          frame.project(g.pts[i], g.pts[i + 1]),
      ];
      final path = Path()..addPolygon(pts, true);

      if (g.kind == 1 || g.kind == 2) {
        // Park lawn, and the footpath across it.
        final lawn = g.kind == 1;
        canvas.drawPath(
          path,
          Paint()
            ..color = lawn ? const Color(0xFF2F5E3B) : const Color(0xFF7C776C),
        );
        canvas.drawPath(
          path,
          Paint()
            ..color = lawn ? const Color(0xFF45805A) : const Color(0xFF9A9486)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0 * frame.scale,
        );
        continue;
      }

      canvas.drawPath(path, Paint()..color = palette.road);
      canvas.drawPath(
        path,
        Paint()
          ..color = palette.kerb
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2 * frame.scale,
      );

      // Bays down the long side, so it reads as parking rather than a yard.
      final xs = [for (var i = 0; i < g.pts.length; i += 2) g.pts[i]];
      final ys = [for (var i = 1; i < g.pts.length; i += 2) g.pts[i]];
      final x0 = xs.reduce(math.min), x1 = xs.reduce(math.max);
      final y0 = ys.reduce(math.min), y1 = ys.reduce(math.max);
      final bay = Paint()
        ..color = palette.laneDash
        ..strokeWidth = 1.1 * frame.scale
        ..strokeCap = StrokeCap.round;
      for (var y = y0 + 2.6; y < y1 - 0.5; y += 2.6) {
        canvas.drawLine(
          frame.project(x0 + 0.6, y),
          frame.project(x1 - 0.6, y),
          bay,
        );
      }
    }
  }

  /// Trees standing in the park: a trunk and a two-lobed crown.
  void _paintTrees(Canvas canvas) {
    final t = data.trees;
    for (var i = 0; i + 1 < t.length; i += 2) {
      final foot = frame.project(t[i], t[i + 1]);
      final s = frame.scale;
      canvas.drawOval(
        Rect.fromCenter(center: foot, width: 9 * s, height: 4.5 * s),
        Paint()..color = palette.shadow,
      );
      canvas.drawLine(
        foot,
        frame.project(t[i], t[i + 1], 4),
        Paint()
          ..color = const Color(0xFF5A4332)
          ..strokeWidth = 1.4 * s
          ..strokeCap = StrokeCap.round,
      );
      final crown = frame.project(t[i], t[i + 1], 6.5);
      canvas.drawCircle(
        crown.translate(0, 1.2 * s),
        4.6 * s,
        Paint()..color = const Color(0xFF2A6B3F),
      );
      canvas.drawCircle(
        crown.translate(-1.2 * s, -1.0 * s),
        3.7 * s,
        Paint()..color = const Color(0xFF3E8F55),
      );
    }
  }

  void _paintRoads(Canvas canvas) {
    final kerb = Paint()..color = palette.kerb;
    final asphalt = Paint()..color = palette.road;

    for (final pass in const [true, false]) {
      for (final r in data.roads) {
        final w = r.width + (pass ? 1.8 : 0);
        _ribbon(canvas, r.pts, w, pass ? kerb : asphalt);
      }
    }

    final dash = Paint()
      ..color = palette.laneDash
      ..strokeWidth = math.max(1, 0.35 * frame.scale)
      ..strokeCap = StrokeCap.round;
    for (final r in data.roads.where((r) => r.kind == 0)) {
      _dashes(canvas, r.pts, dash);
    }
  }

  void _ribbon(Canvas canvas, List<double> pts, double width, Paint paint) {
    final half = width / 2;
    for (var i = 0; i + 3 < pts.length; i += 2) {
      final a = Offset(pts[i], pts[i + 1]);
      final b = Offset(pts[i + 2], pts[i + 3]);
      final dir = b - a;
      if (dir.distance == 0) continue;
      final n = Offset(-dir.dy, dir.dx) / dir.distance * half;
      canvas.drawPath(
        Path()..addPolygon([
          frame.project(a.dx + n.dx, a.dy + n.dy),
          frame.project(b.dx + n.dx, b.dy + n.dy),
          frame.project(b.dx - n.dx, b.dy - n.dy),
          frame.project(a.dx - n.dx, a.dy - n.dy),
        ], true),
        paint,
      );
    }
    // Round the joints so bends don't show notches.
    for (var i = 0; i + 1 < pts.length; i += 2) {
      canvas.drawPath(_groundDisc(pts[i], pts[i + 1], half), paint);
    }
  }

  Path _groundDisc(double x, double y, double r) {
    const steps = 12;
    return Path()..addPolygon([
      for (var s = 0; s < steps; s++)
        frame.project(
          x + r * math.cos(s * 2 * math.pi / steps),
          y + r * math.sin(s * 2 * math.pi / steps),
        ),
    ], true);
  }

  void _dashes(Canvas canvas, List<double> pts, Paint paint) {
    const on = 2.2, period = 5.0;
    var carry = 0.0;
    for (var i = 0; i + 3 < pts.length; i += 2) {
      final a = Offset(pts[i], pts[i + 1]);
      final b = Offset(pts[i + 2], pts[i + 3]);
      final len = (b - a).distance;
      if (len == 0) continue;
      final u = (b - a) / len;
      for (var s = carry; s < len; s += period) {
        final p0 = a + u * s;
        final p1 = a + u * math.min(s + on, len);
        canvas.drawLine(
          frame.project(p0.dx, p0.dy),
          frame.project(p1.dx, p1.dy),
          paint,
        );
      }
      carry = (carry - len) % period;
      if (carry < 0) carry += period;
    }
  }

  void _paintVenueGlow(Canvas canvas) {
    final c = _centroid(data.venueFootprint);
    final centre = frame.project(c.dx, c.dy);
    final r = 30 * frame.scale;
    final strength = _riseAt(progress, 0);

    // A ground-plane circle projects to a 2:1 ellipse; squash the canvas to match.
    canvas.save();
    canvas.translate(centre.dx, centre.dy);
    canvas.scale(1, 0.5);
    canvas.drawCircle(
      Offset.zero,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [
            palette.glow.withValues(alpha: palette.glow.a * strength),
            palette.glow.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: r)),
    );
    canvas.restore();
  }

  void _paintShadows(Canvas canvas) {
    final paint = Paint()..color = palette.shadow;
    final cast = -_light * 0.6;
    final venueCentre = _centroid(data.venueFootprint);

    void shadowOf(List<double> pts, double height) {
      final ring = <Offset>[];
      final lift =
          height * _riseAt(progress, (_centroid(pts) - venueCentre).distance);
      if (lift <= 0) return;
      for (var i = 0; i + 1 < pts.length; i += 2) {
        final p = Offset(pts[i], pts[i + 1]);
        ring
          ..add(p)
          ..add(p + cast * lift);
      }
      canvas.drawPath(
        Path()..addPolygon(
          _hull(ring).map((p) => frame.project(p.dx, p.dy)).toList(),
          true,
        ),
        paint,
      );
    }

    for (final b in data.blocks) {
      shadowOf(b.pts, b.height);
    }
    shadowOf(data.venueFootprint, data.venueHeight);
  }

  // Buildings ----------------------------------------------------------------

  void _paintPrisms(Canvas canvas) {
    final venueCentre = _centroid(data.venueFootprint);
    final order =
        <({List<double> pts, double height, bool venue, double depth})>[
          for (final b in data.blocks)
            (pts: b.pts, height: b.height, venue: false, depth: _depth(b.pts)),
          (
            pts: data.venueFootprint,
            height: data.venueHeight,
            venue: true,
            depth: _depth(data.venueFootprint),
          ),
        ]..sort((a, b) => a.depth.compareTo(b.depth));

    for (final p in order) {
      final rise = _riseAt(progress, (_centroid(p.pts) - venueCentre).distance);
      final h = p.height * rise;
      if (h <= 0.05) continue;
      if (p.venue) {
        _paintVenue(canvas, h, rise);
      } else {
        _paintPrism(
          canvas,
          p.pts,
          h,
          top: palette.top,
          lit: palette.wallLit,
          shade: palette.wallShade,
          edge: palette.topEdge,
        );
      }
    }
  }

  double _depth(List<double> pts) {
    final c = frame.spin(_centroid(pts).dx, _centroid(pts).dy);
    return c.dx + c.dy;
  }

  /// Visible walls of a counter-clockwise footprint, far wall first.
  List<({Offset a, Offset b, Offset normal})> _visibleWalls(List<double> pts) {
    final n = pts.length ~/ 2;
    final walls = <({Offset a, Offset b, Offset normal})>[];
    for (var i = 0; i < n; i++) {
      final a = Offset(pts[i * 2], pts[i * 2 + 1]);
      final j = (i + 1) % n;
      final b = Offset(pts[j * 2], pts[j * 2 + 1]);
      // Which walls face the camera depends on how far the block is turned,
      // so the edge is measured after the turn. The corners themselves stay
      // in plan coordinates for projecting.
      final e = frame.spin(b.dx, b.dy) - frame.spin(a.dx, a.dy);
      if (e.distance == 0) continue;
      final normal = Offset(e.dy, -e.dx) / e.distance;
      if (normal.dx * _camera.dx + normal.dy * _camera.dy > 0.001) {
        walls.add((a: a, b: b, normal: normal));
      }
    }
    double depth(Offset p, Offset q) {
      final a = frame.spin(p.dx, p.dy), b = frame.spin(q.dx, q.dy);
      return a.dx + a.dy + b.dx + b.dy;
    }

    walls.sort((w1, w2) => depth(w1.a, w1.b).compareTo(depth(w2.a, w2.b)));
    return walls;
  }

  Color _wallTone(Offset normal, Color lit, Color shade) {
    final t = ((normal.dx * _light.dx + normal.dy * _light.dy) + 1) / 2;
    return Color.lerp(shade, lit, t)!;
  }

  Path _quad(Offset a, Offset b, double z0, double z1) => Path()
    ..addPolygon([
      frame.project(a.dx, a.dy, z0),
      frame.project(b.dx, b.dy, z0),
      frame.project(b.dx, b.dy, z1),
      frame.project(a.dx, a.dy, z1),
    ], true);

  Path _cap(List<double> pts, double z) => Path()
    ..addPolygon([
      for (var i = 0; i + 1 < pts.length; i += 2)
        frame.project(pts[i], pts[i + 1], z),
    ], true);

  void _paintPrism(
    Canvas canvas,
    List<double> pts,
    double h, {
    required Color top,
    required Color lit,
    required Color shade,
    required Color edge,
  }) {
    for (final w in _visibleWalls(pts)) {
      canvas.drawPath(
        _quad(w.a, w.b, 0, h),
        Paint()..color = _wallTone(w.normal, lit, shade),
      );
    }
    final cap = _cap(pts, h);
    canvas.drawPath(cap, Paint()..color = top);
    canvas.drawPath(
      cap,
      Paint()
        ..color = edge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.5
        ..strokeJoin = StrokeJoin.round,
    );
  }

  /// The venue gets the detail the neighbours don't: floor lines, Arcade
  /// Hub's own floor lit up with window mullions, a parapet roof, and a
  /// rooftop plant box.
  void _paintVenue(Canvas canvas, double h, double rise) {
    final pts = data.venueFootprint;
    final walls = _visibleWalls(pts);

    for (final w in walls) {
      canvas.drawPath(
        _quad(w.a, w.b, 0, h),
        Paint()
          ..color = _wallTone(
            w.normal,
            palette.venueWallLit,
            palette.venueWallShade,
          ),
      );

      // Floor slabs, only once they've risen past each level.
      final line = Paint()
        ..color = palette.venueFloorLine
        ..strokeWidth = 1;
      for (var level = 1; level < data.venueLevels; level++) {
        final z = data.venueHeight / data.venueLevels * level;
        if (z >= h - 0.4) break;
        canvas.drawLine(
          frame.project(w.a.dx, w.a.dy, z),
          frame.project(w.b.dx, w.b.dy, z),
          line,
        );
      }

      // Arcade Hub's floor glows; it lights once the building has risen past it.
      final levelH = data.venueHeight / data.venueLevels;
      final z0 = levelH * data.venueFloor + 0.55;
      final z1 = levelH * (data.venueFloor + 1) - 0.55;
      if (h >= z1) {
        final e = w.b - w.a;
        final g0 = w.a + e * 0.05;
        final g1 = w.a + e * 0.95;
        canvas.drawPath(
          _quad(g0, g1, z0, z1),
          Paint()..color = palette.venueGlass.withValues(alpha: 0.95 * rise),
        );

        // Mullions roughly every 3 m, so the band reads as windows.
        final mullion = Paint()
          ..color = palette.venueWallShade.withValues(alpha: 0.45)
          ..strokeWidth = 1;
        final panes = math.max(2, ((g1 - g0).distance / 3).round());
        for (var i = 1; i < panes; i++) {
          final m = g0 + (g1 - g0) * (i / panes);
          canvas.drawLine(
            frame.project(m.dx, m.dy, z0),
            frame.project(m.dx, m.dy, z1),
            mullion,
          );
        }
      }
    }

    // Roof: slab, then a recessed deck inside the parapet.
    canvas.drawPath(_cap(pts, h), Paint()..color = palette.venueTop);
    final inset = _inset(pts, 1.4);
    canvas.drawPath(_cap(inset, h), Paint()..color = palette.venueRoof);

    // Rooftop plant box, set back toward the rear corner.
    if (rise > 0.85) {
      final c = _centroid(pts);
      final box = [
        c.dx - 6.5,
        c.dy - 6.5,
        c.dx - 1.5,
        c.dy - 6.5,
        c.dx - 1.5,
        c.dy - 2.5,
        c.dx - 6.5,
        c.dy - 2.5,
      ];
      final boxH = 2.6 * ((rise - 0.85) / 0.15);
      for (final w in _visibleWalls(box)) {
        canvas.drawPath(
          _quad(w.a, w.b, h, h + boxH),
          Paint()
            ..color = _wallTone(
              w.normal,
              palette.venueWallLit,
              palette.venueWallShade,
            ),
        );
      }
      canvas.drawPath(_cap(box, h + boxH), Paint()..color = palette.venueTop);
    }
  }

  List<double> _inset(List<double> pts, double d) {
    final c = _centroid(pts);
    final out = <double>[];
    for (var i = 0; i + 1 < pts.length; i += 2) {
      final p = Offset(pts[i], pts[i + 1]);
      final v = p - c;
      final len = v.distance;
      final q = len <= d ? c : c + v / len * (len - d * 1.3);
      out
        ..add(q.dx)
        ..add(q.dy);
    }
    return out;
  }

  // Overlays -----------------------------------------------------------------

  void _paintPinStem(Canvas canvas) {
    final t = ((progress - 0.62) / 0.38).clamp(0.0, 1.0);
    if (t == 0) return;
    final c = _centroid(data.venueFootprint);
    final h = data.venueHeight * _riseAt(progress, 0);
    final base = frame.project(c.dx, c.dy, h);
    final tip = frame.project(c.dx, c.dy, h + _Frame._stem * t);

    canvas.drawLine(
      base,
      tip,
      Paint()
        ..color = palette.venueTop
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round,
    );
    canvas.save();
    canvas.translate(base.dx, base.dy);
    canvas.scale(1, 0.5);
    canvas.drawCircle(
      Offset.zero,
      3.2,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.9 * t)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    canvas.restore();
  }

  void _paintLabels(Canvas canvas) {
    final t = ((progress - 0.5) / 0.5).clamp(0.0, 1.0);
    if (t == 0) return;
    // Everything a name must keep off: the building, the pin card above it,
    // street names, every dot, and names already placed. Filled as we go, so
    // names earlier in the list (the more useful ones) keep their spot.
    final taken = <List<Offset>>[_venueOutline(), _corners(_pinCardRect())];

    // Street names are laid along their road, so each one reads as written
    // on the carriageway rather than on the buildings beside it.
    for (final l in data.roadLabels.take(roadNameCount)) {
      final at = frame.project(l.x, l.y);
      final along = _roadDirectionAt(l.x, l.y);
      final ahead = frame.project(l.x + along.dx, l.y + along.dy);
      var angle = math.atan2(ahead.dy - at.dy, ahead.dx - at.dx);
      // Keep the words the right way up whichever way the block is turned.
      if (angle > math.pi / 2) angle -= math.pi;
      if (angle < -math.pi / 2) angle += math.pi;

      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.rotate(angle);
      final local = _text(
        canvas,
        l.text,
        Offset.zero,
        t,
        weight: FontWeight.w600,
        align: l.align,
      );
      canvas.restore();

      // The same box, turned onto the screen, for the names to keep off.
      final c = math.cos(angle), s = math.sin(angle);
      taken.add([
        for (final p in _corners(local.inflate(1)))
          at + Offset(p.dx * c - p.dy * s, p.dx * s + p.dy * c),
      ]);
    }

    // Each name sits centred over its own dot, which is the one position that
    // survives the block turning: nothing has to decide which side it reads
    // on, and nothing ends up written across the building next door.
    final landmarks = data.landmarks.take(landmarkCount).toList();
    final dots = [for (final l in landmarks) frame.project(l.x, l.y, l.z)];
    for (var i = 0; i < landmarks.length; i++) {
      final l = landmarks[i];
      final p = dots[i];
      canvas.drawCircle(
        p,
        2.2,
        Paint()..color = palette.label.withValues(alpha: t),
      );
      final placed = _text(
        canvas,
        l.text,
        p,
        t,
        weight: FontWeight.w500,
        above: true,
        // Set over the dot, a name is as wide as the space it needs on both
        // sides of it, so it cannot be as large as one hung off to one side.
        size: _kLandmarkTextSize[l.text] ?? 12,
        avoid: [
          ...taken,
          // Other dots, but not this name's own.
          for (var j = 0; j < dots.length; j++)
            if (j != i) _corners(Rect.fromCircle(center: dots[j], radius: 3.5)),
        ],
      );
      taken.add(_corners(placed.inflate(1)));
    }
  }

  static List<Offset> _corners(Rect r) => [
    r.topLeft,
    r.topRight,
    r.bottomRight,
    r.bottomLeft,
  ];

  /// Roughly where the "Arcade Hub / 4th floor" card hangs: it is a widget
  /// laid over the painting, set up and to the left of the top of the stem.
  Rect _pinCardRect() {
    final tip = frame.venuePin(progress);
    return Rect.fromLTRB(tip.dx - 132, tip.dy - 34, tip.dx + 2, tip.dy + 2);
  }

  /// The Arcade Hub building as drawn on screen right now, walls and roof,
  /// so names can keep off it.
  List<Offset> _venueOutline() {
    final h = data.venueHeight * _riseAt(progress, 0);
    final pts = <Offset>[];
    for (var i = 0; i + 1 < data.venueFootprint.length; i += 2) {
      final x = data.venueFootprint[i], y = data.venueFootprint[i + 1];
      pts
        ..add(frame.project(x, y))
        ..add(frame.project(x, y, h));
    }
    return _hull(pts);
  }

  /// Whether a convex outline and a rectangle overlap. Sampling the edges of
  /// the rectangle, plus the outline's corners, is plenty at label sizes.
  static bool _touches(List<Offset> hull, Rect r) {
    if (hull.length < 3) return false;
    var l = double.infinity, t = double.infinity;
    var rr = -double.infinity, b = -double.infinity;
    for (final p in hull) {
      l = math.min(l, p.dx);
      t = math.min(t, p.dy);
      rr = math.max(rr, p.dx);
      b = math.max(b, p.dy);
    }
    if (!r.overlaps(Rect.fromLTRB(l, t, rr, b))) return false;
    bool inside(Offset p) {
      var sign = 0;
      for (var i = 0; i < hull.length; i++) {
        final a = hull[i], b = hull[(i + 1) % hull.length];
        final cross =
            (b.dx - a.dx) * (p.dy - a.dy) - (b.dy - a.dy) * (p.dx - a.dx);
        final s = cross > 0 ? 1 : (cross < 0 ? -1 : 0);
        if (s == 0) continue;
        if (sign == 0) {
          sign = s;
        } else if (s != sign) {
          return false;
        }
      }
      return true;
    }

    if (hull.any(r.contains)) return true;
    for (var x = r.left; x <= r.right; x += 3) {
      if (inside(Offset(x, r.top)) || inside(Offset(x, r.bottom))) return true;
    }
    for (var y = r.top; y <= r.bottom; y += 3) {
      if (inside(Offset(r.left, y)) || inside(Offset(r.right, y))) return true;
    }
    return false;
  }

  /// Unit direction, in plan, of the road segment nearest a point.
  Offset _roadDirectionAt(double x, double y) {
    final p = Offset(x, y);
    var best = double.infinity;
    var dir = const Offset(0, 1);
    for (final r in data.roads) {
      for (var i = 0; i + 3 < r.pts.length; i += 2) {
        final a = Offset(r.pts[i], r.pts[i + 1]);
        final b = Offset(r.pts[i + 2], r.pts[i + 3]);
        final ab = b - a;
        final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
        if (len2 == 0) continue;
        final ap = p - a;
        final s = ((ap.dx * ab.dx + ap.dy * ab.dy) / len2).clamp(0.0, 1.0);
        final d = (p - (a + ab * s)).distance;
        if (d < best) {
          best = d;
          dir = ab / math.sqrt(len2);
        }
      }
    }
    return dir;
  }

  /// Paints a name and returns the box it took up, in the canvas's current
  /// coordinates.
  Rect _text(
    Canvas canvas,
    String text,
    Offset at,
    double opacity, {
    required FontWeight weight,
    int align = 0,
    double size = 10,
    bool above = false,
    List<List<Offset>> avoid = const [],
  }) {
    TextPainter build(Paint? stroke, Color? fill) => TextPainter(
      text: TextSpan(
        text: text,
        style: GoogleFonts.dmSans(
          fontSize: size,
          fontWeight: weight,
          letterSpacing: 0.2,
          foreground: stroke,
          color: fill,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final halo = build(
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round
        ..color = palette.labelHalo.withValues(alpha: 0.9 * opacity),
      null,
    );
    final ink = build(null, palette.label.withValues(alpha: opacity));
    final dx = switch (align) {
      < 0 => ink.width,
      0 => ink.width / 2,
      _ => 0.0,
    };
    // A name over its dot reads as belonging to that dot whichever way the
    // block is turned; beside it, it always looked like it belonged to the
    // building it was written across.
    var origin = above
        ? Offset(at.dx - ink.width / 2, at.dy - ink.height - 6)
        : at - Offset(dx, ink.height / 2);

    // Keep off everything in [avoid]: slide sideways by the least that clears
    // it — never so far that the dot stops sitting under the name — and if
    // sideways is not enough, lift the name a step higher and try again.
    var lift = 0.0;
    if (above && avoid.isNotEmpty) {
      bool clear(Offset o) {
        final r = (o & ink.size).inflate(3.5);
        return !avoid.any((poly) => _touches(poly, r));
      }

      if (!clear(origin)) {
        final limit = math.max(ink.width * 0.8, 30.0);
        Offset? found;
        search:
        for (var up = 0.0; up <= 36; up += 3) {
          for (var s = 0.0; s <= limit; s += 3) {
            for (final side in s == 0 ? const [1.0] : const [1.0, -1.0]) {
              final o = origin + Offset(side * s, -up);
              if (clear(o)) {
                found = o;
                lift = up;
                break search;
              }
            }
          }
        }
        if (found == null) {
          for (var down = 6.0; down <= 24; down += 3) {
            for (var s = 0.0; s <= limit; s += 3) {
              for (final side in s == 0 ? const [1.0] : const [1.0, -1.0]) {
                final o = origin + Offset(side * s, down + ink.height);
                if (clear(o)) {
                  found = o;
                  lift = down;
                  break;
                }
              }
              if (found != null) break;
            }
            if (found != null) break;
          }
        }
        if (found != null) origin = found;
      }
    }

    // Lifted clear of a neighbour, a faint tick keeps the name tied to its dot.
    if (lift > 0) {
      canvas.drawLine(
        at - const Offset(0, 3),
        Offset(at.dx, origin.dy + ink.height + 1),
        Paint()
          ..color = palette.label.withValues(alpha: 0.5 * opacity)
          ..strokeWidth = 1,
      );
    }
    halo.paint(canvas, origin);
    ink.paint(canvas, origin);
    return origin & ink.size;
  }

  /// True north, since the grid is rotated to square up the streets.
  void _paintCompass(Canvas canvas, Size size) {
    final r = math.pi * data.gridRotationDeg / 180 - frame.turn;
    final north = Offset(-math.sin(r), math.cos(r)); // (0, 1) in grid space
    final screen = Offset(
      (north.dy - north.dx) * math.sqrt1_2,
      (north.dx + north.dy) * math.sqrt1_2 * 0.5,
    );
    final dir = screen / screen.distance;

    final centre = Offset(size.width - 34, size.height - 26);
    final tip = centre + dir * 9;
    final tail = centre - dir * 6;
    final side = Offset(-dir.dy, dir.dx) * 3.6;

    canvas.drawCircle(centre, 13, Paint()..color = palette.labelHalo);
    canvas.drawPath(
      Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(tail.dx + side.dx, tail.dy + side.dy)
        ..lineTo(centre.dx, centre.dy)
        ..close(),
      Paint()..color = palette.venueTop,
    );
    canvas.drawPath(
      Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(centre.dx, centre.dy)
        ..lineTo(tail.dx - side.dx, tail.dy - side.dy)
        ..close(),
      Paint()..color = palette.label,
    );

    final n = TextPainter(
      text: TextSpan(
        text: 'N',
        style: GoogleFonts.dmSans(
          fontSize: 8,
          fontWeight: FontWeight.w700,
          color: palette.label,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final at = centre + dir * 19;
    n.paint(canvas, at - Offset(n.width / 2, n.height / 2));
  }

  void _paintAttribution(Canvas canvas, Size size) {
    final tp = TextPainter(
      text: TextSpan(
        text: '© OpenStreetMap contributors',
        style: GoogleFonts.dmSans(
          fontSize: 8.5,
          color: palette.label.withValues(alpha: 0.8),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(12, size.height - tp.height - 8));
  }

  @override
  bool shouldRepaint(_VenueMapPainter old) =>
      old.progress != progress ||
      old.palette != palette ||
      old.frame.width != frame.width ||
      old.frame.turn != frame.turn ||
      old.landmarkCount != landmarkCount ||
      old.roadNameCount != roadNameCount;
}

/// Andrew's monotone chain.
List<Offset> _hull(List<Offset> points) {
  final p = [
    ...points,
  ]..sort((a, b) => a.dx != b.dx ? a.dx.compareTo(b.dx) : a.dy.compareTo(b.dy));
  if (p.length < 3) return p;
  double cross(Offset o, Offset a, Offset b) =>
      (a.dx - o.dx) * (b.dy - o.dy) - (a.dy - o.dy) * (b.dx - o.dx);
  final lower = <Offset>[];
  for (final q in p) {
    while (lower.length >= 2 &&
        cross(lower[lower.length - 2], lower.last, q) <= 0) {
      lower.removeLast();
    }
    lower.add(q);
  }
  final upper = <Offset>[];
  for (final q in p.reversed) {
    while (upper.length >= 2 &&
        cross(upper[upper.length - 2], upper.last, q) <= 0) {
      upper.removeLast();
    }
    upper.add(q);
  }
  return [...lower..removeLast(), ...upper..removeLast()];
}
