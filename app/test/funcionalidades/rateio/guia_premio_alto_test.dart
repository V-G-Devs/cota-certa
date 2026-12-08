import 'package:cota_certa/funcionalidades/rateio/telas/guia_premio_alto.dart';
import 'package:cota_certa/nucleo/tema.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('PGX-424: o guia de prêmio alto tem fundo sólido e sem sombra', (t) async {
    await t.pumpWidget(MaterialApp(
      theme: temaCotaCerta(),
      home: const Scaffold(body: GuiaPremioAlto(resgateAte: '2027-03-31')),
    ));
    final cartao = t.widget<Card>(find.byType(Card));
    expect(cartao.color!.a, 1.0, reason: 'cor translúcida deixa a sombra suja o fundo');
    expect(cartao.elevation, 0);
    expect(find.textContaining('31/03/2027'), findsOneWidget);
  });
}
