// Convite "adicionar à tela inicial" (D-13.6, D-04): some quando instalado ou dispensado.
import 'package:cota_certa/nucleo/tema.dart';
import 'package:cota_certa/nucleo/web/convite_tela_inicial.dart';
import 'package:cota_certa/nucleo/web/instalacao_web.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'instalacao_falsa.dart';

Future<void> _montar(WidgetTester t, InstalacaoFalsa i) => t.pumpWidget(
      ProviderScope(
        overrides: [instalacaoWebProvider.overrideWithValue(i)],
        child: MaterialApp(theme: temaCotaCerta(), home: const Scaffold(body: ConviteTelaInicial())),
      ),
    );

void main() {
  testWidgets('convite some quando já instalado ou dispensado', (t) async {
    await _montar(t, InstalacaoFalsa(jaInstalado: true, ehIosSafari: true));
    expect(find.byType(Card), findsNothing);
    await _montar(t, InstalacaoFalsa(dispensado: true, temPromptNativo: true));
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('sem como instalar (app nativo ou navegador sem prompt) não aparece', (t) async {
    await _montar(t, InstalacaoFalsa());
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('iPhone mostra o passo a passo', (t) async {
    await _montar(t, InstalacaoFalsa(ehIosSafari: true));
    expect(
      find.text('Toque em Compartilhar e depois em Adicionar à Tela de Início. Assim os avisos do bolão chegam no seu iPhone.'),
      findsOneWidget,
    );
  });

  testWidgets('Android pede a instalação nativa', (t) async {
    final i = InstalacaoFalsa(temPromptNativo: true);
    await _montar(t, i);
    await t.tap(find.text('Adicionar à tela inicial'));
    await t.pumpAndSettle();
    expect(i.pedidos, 1);
    expect(find.byType(Card), findsNothing, reason: 'aceitou: some');
  });

  testWidgets('Agora não dispensa e some', (t) async {
    final i = InstalacaoFalsa(temPromptNativo: true);
    await _montar(t, i);
    await t.tap(find.text('Agora não'));
    await t.pump();
    expect(i.dispensado, isTrue);
    expect(find.byType(Card), findsNothing);
  });
}
