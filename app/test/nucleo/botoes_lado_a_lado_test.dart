// PGX-456: com fonte grande em tela estreita, dois botões lado a lado quebravam a palavra no meio.
import 'package:cota_certa/funcionalidades/transparencia/telas/secao_caixa.dart';
import 'package:cota_certa/nucleo/componentes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _montar(WidgetTester t, Widget filho, {required double escala}) async {
  t.view.physicalSize = const Size(720, 1280);
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: const Size(360, 640), textScaler: TextScaler.linear(escala)),
        child: Scaffold(body: Padding(padding: const EdgeInsets.all(20), child: filho)),
      ),
    ),
  );
}

const _botoes = BotoesLadoALado(
  primeiro: FilledButton(onPressed: null, child: Text('Tirar foto')),
  segundo: OutlinedButton(onPressed: null, child: Text('Escolher da galeria')),
);

void main() {
  testWidgets('fonte normal: lado a lado', (t) async {
    await _montar(t, _botoes, escala: 1);
    expect(t.getCenter(find.byType(FilledButton)).dy, t.getCenter(find.byType(OutlinedButton)).dy);
  });

  testWidgets('fonte 1.5 em tela estreita: empilha, sem quebrar a palavra', (t) async {
    await _montar(t, _botoes, escala: 1.5);
    final cima = t.getRect(find.byType(FilledButton));
    final baixo = t.getRect(find.byType(OutlinedButton));
    expect(baixo.top, greaterThanOrEqualTo(cima.bottom));
    // A fonte dos testes tem letras largas: quebrar entre palavras é aceitável, letra a letra não.
    final linha = t.getSize(find.text('Tirar foto')).height;
    expect(t.getSize(find.text('Escolher da galeria')).height, lessThanOrEqualTo(2 * linha));
  });

  testWidgets('caixa da transparência: rótulo não quebra letra a letra com fonte 1.5', (t) async {
    await _montar(
      t,
      const SingleChildScrollView(
        child: SecaoCaixa({'custo_planejado_ct': 123456789, 'custo_registrado_ct': 123456789}),
      ),
      escala: 1.5,
    );
    expect(t.takeException(), isNull);
    // Antes: 504 px (uma letra por linha). Agora no máximo duas linhas com a fonte de teste.
    expect(t.getSize(find.text('Custo planejado')).height, lessThanOrEqualTo(60));
    expect(t.getSize(find.text('Custo registrado')).height, lessThanOrEqualTo(60));
  });
}
