import 'package:cota_certa/nucleo/tema.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final tema = temaCotaCerta();
  test('cores da paleta 2026', () {
    expect(tema.colorScheme.primary, const Color(0xFF0E7A57));
    expect(tema.colorScheme.onPrimary, const Color(0xFFFFFFFF));
    expect(tema.colorScheme.secondary, const Color(0xFF3DDC97));
    expect(tema.colorScheme.onSecondary, const Color(0xFF0A1F1A));
    expect(tema.colorScheme.tertiary, const Color(0xFFF5B83D));
    expect(tema.colorScheme.onTertiary, const Color(0xFF0A1F1A));
    expect(tema.colorScheme.onSurface, const Color(0xFF0A1F1A));
    expect(tema.colorScheme.error, const Color(0xFFB42318));
    expect(tema.scaffoldBackgroundColor, const Color(0xFFF4F1EA));
  });
  test('títulos em Clash Display e texto em Satoshi', () {
    expect(tema.textTheme.headlineMedium!.fontFamily, 'ClashDisplay');
    expect(tema.textTheme.bodyMedium!.fontFamily, 'Satoshi');
  });
  test('botão principal com 52 de altura e raio 16', () {
    final estilo = tema.filledButtonTheme.style!;
    expect(estilo.minimumSize!.resolve({})!.height, 52);
    final forma = estilo.shape!.resolve({})! as RoundedRectangleBorder;
    expect(forma.borderRadius, BorderRadius.circular(16));
  });
  test('botão principal desabilitado não parece habilitado', () {
    final estilo = tema.filledButtonTheme.style!;
    const desabilitado = {WidgetState.disabled};
    expect(estilo.backgroundColor!.resolve(desabilitado), isNot(estilo.backgroundColor!.resolve({})));
    expect(estilo.foregroundColor!.resolve(desabilitado), isNot(estilo.foregroundColor!.resolve({})));
  });
}
