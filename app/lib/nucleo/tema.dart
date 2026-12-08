import 'package:material_ui/material_ui.dart';

/// Paleta 2026 do canvas (design/canvas/kit/cc-kit.css).
abstract final class CoresCotaCerta {
  static const tinta = Color(0xFF0A1F1A);
  static const tintaElevada = Color(0xFF123029);
  static const esmeralda = Color(0xFF0E7A57);
  static const esmeraldaPressionada = Color(0xFF0A5E43);

  /// Menta só como fundo ou destaque; nunca texto sobre fundo claro (contraste).
  static const menta = Color(0xFF3DDC97);
  static const ouro = Color(0xFFF5B83D);

  /// Texto sobre fundo ouro claro (contraste AA).
  static const ouroTexto = Color(0xFF6B4A00);
  static const nuvem = Color(0xFFF4F1EA);
  static const papel = Color(0xFFFFFFFF);
  static const linha = Color(0xFFE2DDD2);
  static const textoSecundario = Color(0xFF56655F);
  static const vermelho = Color(0xFFB42318);
  static const azul = Color(0xFF1D5FA8);
}

const _titulo = 'ClashDisplay';
const _texto = 'Satoshi';

ThemeData temaCotaCerta() {
  const esquema = ColorScheme(
    brightness: Brightness.light,
    primary: CoresCotaCerta.esmeralda,
    onPrimary: CoresCotaCerta.papel,
    secondary: CoresCotaCerta.menta,
    onSecondary: CoresCotaCerta.tinta,
    tertiary: CoresCotaCerta.ouro,
    onTertiary: CoresCotaCerta.tinta,
    error: CoresCotaCerta.vermelho,
    onError: CoresCotaCerta.papel,
    surface: CoresCotaCerta.papel,
    onSurface: CoresCotaCerta.tinta,
    onSurfaceVariant: CoresCotaCerta.textoSecundario,
    outline: CoresCotaCerta.linha,
    outlineVariant: CoresCotaCerta.linha,
  );

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: esquema,
    fontFamily: _texto,
    scaffoldBackgroundColor: CoresCotaCerta.nuvem,
    materialTapTargetSize: MaterialTapTargetSize.padded,
  );

  TextStyle? titulo(TextStyle? s) =>
      s?.copyWith(fontFamily: _titulo, fontWeight: FontWeight.w600);

  final textos = base.textTheme;
  return base.copyWith(
    textTheme: textos.copyWith(
      displayLarge: titulo(textos.displayLarge),
      displayMedium: titulo(textos.displayMedium),
      displaySmall: titulo(textos.displaySmall),
      headlineLarge: titulo(textos.headlineLarge),
      headlineMedium: titulo(textos.headlineMedium),
      headlineSmall: titulo(textos.headlineSmall),
      titleLarge: titulo(textos.titleLarge),
      titleMedium: titulo(textos.titleMedium),
      titleSmall: titulo(textos.titleSmall),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size.fromHeight(52)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        backgroundColor: WidgetStateProperty.resolveWith(
          (estados) => estados.contains(WidgetState.disabled)
              ? CoresCotaCerta.linha
              : estados.contains(WidgetState.pressed)
                  ? CoresCotaCerta.esmeraldaPressionada
                  : CoresCotaCerta.esmeralda,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (estados) =>
              estados.contains(WidgetState.disabled) ? CoresCotaCerta.textoSecundario : CoresCotaCerta.papel,
        ),
      ),
    ),
  );
}
