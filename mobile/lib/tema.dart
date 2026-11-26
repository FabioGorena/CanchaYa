import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Colores de la marca: los mismos del panel web.
class Cy {
  static const verde = Color(0xFF15803D);
  static const verdeOsc = Color(0xFF166534);
  static const verdeClaro = Color(0xFFDCFCE7);
  static const tinta = Color(0xFF0E1A13);
  static const suave = Color(0xFF5B6B61);
  // Fondo cálido tipo papel (no el gris-verde de plantilla) y bordes casi invisibles
  static const fondo = Color(0xFFF4F3EE);
  static const borde = Color(0xFFE4E2D9);
  static const papel = Color(0xFFFBFAF7);
  static const ambar = Color(0xFFB45309);
  static const ambarClaro = Color(0xFFFEF3C7);
  static const rojo = Color(0xFFB91C1C);
  static const rojoClaro = Color(0xFFFDECEC);
  static const azul = Color(0xFF2563EB);
  /// Acento de la marca (la pelota del logo y el "Ya").
  static const lima = Color(0xFFB8F04A);
  static const noche = Color(0xFF07130C);

  /// Curva fuerte de salida para entradas y cambios de estado.
  static const salida = Cubic(0.23, 1, 0.32, 1);
  static const rapido = Duration(milliseconds: 200);

  static const superficie = {
    'cesped_sintetico': Color(0xFF2F8A4C), 'cesped_natural': Color(0xFF3D8F3A), 'parquet': Color(0xFFC9793E),
    'cemento': Color(0xFF7C8A91), 'arcilla': Color(0xFFB8563A), 'arena': Color(0xFFC9A35A), 'goma': Color(0xFF3F6FB0),
  };

  static Color hex(String h) => Color(int.parse('FF${h.replaceFirst('#', '')}', radix: 16));
}

ThemeData temaCanchaYa() {
  final esquema = ColorScheme.fromSeed(seedColor: Cy.verde, primary: Cy.verde, surface: Colors.white, secondary: Cy.tinta);
  final base = ThemeData(colorScheme: esquema, useMaterial3: true, scaffoldBackgroundColor: Cy.fondo, splashFactory: InkSparkle.splashFactory);
  final grotesk = GoogleFonts.spaceGrotesk().fontFamily;
  final boton = TextStyle(fontFamily: grotesk, fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: .2);
  final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  return base.copyWith(
    // Mismas letras que el panel web: Inter para el texto y Space Grotesk para títulos
    textTheme: _texto(base.textTheme),
    appBarTheme: AppBarTheme(backgroundColor: Cy.fondo, foregroundColor: Cy.tinta, elevation: 0, scrolledUnderElevation: 0, centerTitle: false,
        titleTextStyle: TextStyle(fontFamily: grotesk, fontSize: 22, fontWeight: FontWeight.w700, color: Cy.tinta)),
    // Botón principal: tinta oscura (el verde queda para la marca y los estados "libre")
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Cy.tinta, foregroundColor: Colors.white,
        disabledBackgroundColor: const Color(0xFFDDDBD2), disabledForegroundColor: const Color(0xFF8E978F),
        minimumSize: const Size.fromHeight(54), shape: forma, textStyle: boton, elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Cy.tinta, minimumSize: const Size.fromHeight(50), shape: forma,
        side: const BorderSide(color: Color(0x260E1A13), width: 1.3), textStyle: boton.copyWith(fontSize: 15), backgroundColor: Colors.white,
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: Cy.tinta, textStyle: boton.copyWith(fontSize: 14))),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: Cy.tinta)),
    inputDecorationTheme: InputDecorationTheme(
      filled: true, fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Cy.borde)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Cy.borde)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Cy.tinta, width: 1.6)),
      floatingLabelStyle: const TextStyle(color: Cy.tinta, fontWeight: FontWeight.w600),
    ),
    cardTheme: CardThemeData(color: Colors.white, elevation: 0, margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: Cy.borde))),
    // Chips: elegido = tinta con texto blanco, no el verde pálido de siempre
    chipTheme: base.chipTheme.copyWith(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
      side: const BorderSide(color: Cy.borde),
      color: WidgetStateProperty.resolveWith((e) => e.contains(WidgetState.selected) ? Cy.tinta : Colors.white),
      labelStyle: WidgetStateTextStyle.resolveWith((e) => TextStyle(
          fontWeight: FontWeight.w600, fontSize: 13, color: e.contains(WidgetState.selected) ? Colors.white : Cy.tinta)),
      checkmarkColor: Cy.lima,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    ),
    sliderTheme: const SliderThemeData(
      activeTrackColor: Cy.tinta, inactiveTrackColor: Cy.borde, thumbColor: Cy.tinta, overlayColor: Color(0x22B8F04A),
      trackHeight: 6, valueIndicatorColor: Cy.tinta,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(style: SegmentedButton.styleFrom(
      selectedBackgroundColor: Cy.tinta, selectedForegroundColor: Colors.white, side: const BorderSide(color: Cy.borde),
    )),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((e) => e.contains(WidgetState.selected) ? Cy.lima : null),
      trackColor: WidgetStateProperty.resolveWith((e) => e.contains(WidgetState.selected) ? Cy.tinta : null),
    ),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: Cy.papel, showDragHandle: true, dragHandleColor: Color(0xFFCFCCC1),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28)))),
    navigationBarTheme: const NavigationBarThemeData(backgroundColor: Colors.white, indicatorColor: Cy.verdeClaro),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: Cy.tinta, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
    // En iOS se deja la transición nativa del sistema (deslizar desde la derecha)
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
    }),
  );
}

TextTheme _texto(TextTheme t) {
  // Solo se toma el nombre de la fuente: así no se mezclan los tipos de tema del paquete y de Flutter
  final inter = GoogleFonts.inter().fontFamily;
  final grotesk = GoogleFonts.spaceGrotesk().fontFamily;
  final cuerpo = t.apply(fontFamily: inter, bodyColor: Cy.tinta, displayColor: Cy.tinta);
  TextStyle? d(TextStyle? x) => x?.copyWith(fontFamily: grotesk, fontWeight: FontWeight.w700);
  return cuerpo.copyWith(
    displayLarge: d(cuerpo.displayLarge), displayMedium: d(cuerpo.displayMedium), displaySmall: d(cuerpo.displaySmall),
    headlineLarge: d(cuerpo.headlineLarge), headlineMedium: d(cuerpo.headlineMedium), headlineSmall: d(cuerpo.headlineSmall),
    titleLarge: d(cuerpo.titleLarge),
  );
}

/// Títulos con la letra de marca (Space Grotesk), para usar fuera del tema.
TextStyle titulo(double tam, {Color color = Cy.tinta, FontWeight peso = FontWeight.w700}) =>
    GoogleFonts.spaceGrotesk(fontSize: tam, fontWeight: peso, color: color, height: 1.12);
