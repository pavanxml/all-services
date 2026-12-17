part of 'app.dart';

const ink = Color(0xff102b33);
const teal = Color(0xff00766e);
const muted = Color(0xff596f78);
const canvas = Color(0xfff5f8fa);
const seafoam = Color(0xffdff7f3);
const mint = Color(0xffe1f8eb);
const line = Color(0xffdfe9ed);
const night = Color(0xff003742);
const gold = Color(0xffffc567);
const softShadow = [
  BoxShadow(color: Color(0x09052936), offset: Offset(0, 4), blurRadius: 13),
];
const ocean = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xff002d3a), Color(0xff004752), Color(0xff00736f)],
);
const font = 'packages/onecare_mobile/Manrope';

ThemeData onecareTheme() {
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: font,
    scaffoldBackgroundColor: canvas,
    colorScheme: ColorScheme.fromSeed(
      seedColor: teal,
      primary: teal,
      surface: Colors.white,
      onSurface: ink,
      secondaryContainer: seafoam,
      onSecondaryContainer: teal,
    ),
  );
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: color, width: width),
      );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  const button = TextStyle(
    fontFamily: font,
    fontSize: 14,
    fontWeight: FontWeight.w800,
    letterSpacing: -.15,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: ink, displayColor: ink),
    appBarTheme: const AppBarTheme(
      backgroundColor: canvas,
      foregroundColor: ink,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(
        fontFamily: font,
        fontSize: 18,
        color: ink,
        fontWeight: FontWeight.w800,
        letterSpacing: -.5,
      ),
      centerTitle: true,
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: night,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      indicatorColor: seafoam,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontFamily: font,
          fontSize: 11,
          letterSpacing: 0,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w800
              : FontWeight.w600,
          color: states.contains(WidgetState.selected) ? teal : muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 23,
          color: states.contains(WidgetState.selected) ? teal : muted,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      hintStyle: const TextStyle(
        fontSize: 14,
        color: Color(0xff748890),
        fontWeight: FontWeight.w500,
      ),
      labelStyle: const TextStyle(fontSize: 14, color: muted),
      prefixIconColor: muted,
      suffixIconColor: muted,
      border: border(line),
      enabledBorder: border(const Color(0xffd5e1e5)),
      focusedBorder: border(teal, 1.6),
      errorBorder: border(base.colorScheme.error),
      focusedErrorBorder: border(base.colorScheme.error, 1.5),
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 50),
        textStyle: button,
        shape: shape,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 46),
        backgroundColor: Colors.white,
        side: const BorderSide(color: line),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        textStyle: button,
        shape: shape,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(textStyle: button, shape: shape),
    ),
  );
}

IconData selectedGlyph(IconData icon) => switch (icon) {
  Icons.notifications_none_rounded => Icons.notifications_rounded,
  Icons.person_outline_rounded => Icons.person_rounded,
  Icons.work_outline_rounded => Icons.work_rounded,
  Icons.route_outlined => Icons.route_rounded,
  Icons.verified_user_outlined => Icons.verified_user_rounded,
  Icons.space_dashboard_outlined => Icons.space_dashboard_rounded,
  Icons.calendar_month_outlined => Icons.calendar_month_rounded,
  Icons.fact_check_outlined => Icons.fact_check_rounded,
  Icons.headset_mic_outlined => Icons.headset_mic_rounded,
  _ => icon,
};

class WorkspaceScope extends InheritedWidget {
  const WorkspaceScope({
    super.key,
    required this.workspace,
    required super.child,
  });
  final Workspace workspace;
  @override
  bool updateShouldNotify(WorkspaceScope oldWidget) =>
      oldWidget.workspace != workspace;
}

class Logo extends StatelessWidget {
  const Logo({super.key, this.size = 46});
  final double size;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * .23),
    child: Image.asset(
      'assets/brand.webp',
      package: 'onecare_mobile',
      semanticLabel: 'ONECARE',
      width: size,
      height: size,
      fit: BoxFit.contain,
    ),
  );
}

class Brand extends StatelessWidget {
  const Brand({super.key});
  @override
  Widget build(BuildContext context) {
    final workspace = context
        .dependOnInheritedWidgetOfExactType<WorkspaceScope>()
        ?.workspace;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Logo(),
        const SizedBox(width: 11),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              strong('ONECARE', size: 17),
              Text(
                workspace?.label ?? 'Customer',
                style: const TextStyle(
                  color: teal,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// The service illustrations share one texture and one decoded image cache entry.
class ServiceArt extends StatelessWidget {
  const ServiceArt(this.category, {super.key, this.size = 52, this.service});
  final String category;
  final String? service;
  final double size;
  static const extras = [
    'beauty',
    'salon',
    'fitness',
    'pets',
    'learning',
    'music',
    'photo',
    'events',
    'parcel',
    'tailor',
    'cooking',
    'sports',
    'retail',
    'creative',
    'computers',
    'tyres',
  ];
  static const cells = {
    'cleaning': 0,
    'repairs': 1,
    'plumbing': 2,
    'electrical': 3,
    'carpentry': 4,
    'pest': 5,
    'painting': 6,
    'moving': 7,
    'laundry': 8,
    'auto': 9,
    'tech': 11,
    'workplace': 12,
    'water': 14,
    'care': 15,
  };
  @override
  Widget build(BuildContext context) {
    final extra = extras.indexOf(category);
    final index = extra >= 0
        ? extra
        : service == 'washer-check'
        ? 8
        : cells[category] ?? 15;
    if (category == 'food' || category == 'shop') {
      return squareIcon(
        category == 'food'
            ? Icons.restaurant_rounded
            : Icons.shopping_bag_rounded,
        size: size,
      );
    }
    if (category == 'garden') {
      return squareIcon(Icons.yard_rounded, size: size, background: mint);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * .21),
      child: SizedBox.square(
        dimension: size,
        child: OverflowBox(
          alignment: Alignment(
            (index % 4) * 2 / 3 - 1,
            (index ~/ 4) * 2 / 3 - 1,
          ),
          minWidth: size * 4,
          maxWidth: size * 4,
          minHeight: size * 4,
          maxHeight: size * 4,
          child: Image.asset(
            extra >= 0 ? 'assets/everyday.png' : 'assets/categories.webp',
            package: 'onecare_mobile',
            excludeFromSemantics: true,
            filterQuality: FilterQuality.medium,
          ),
        ),
      ),
    );
  }
}

Widget detailLine(IconData icon, String value, {Color color = muted}) =>
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
