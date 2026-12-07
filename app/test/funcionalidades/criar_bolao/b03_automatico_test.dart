// B03 com o beta do AbacatePay (F16.10): opção Automático só para quem está no beta.
import 'package:cota_certa/funcionalidades/abacatepay/telas/tela_conectar_abacatepay.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../apoio/app_teste.dart';
import '../abacatepay/apoio.dart';
import 'apoio.dart';

const _chave = {'tipo': 'cpf', 'mascara': '***.982.247-**', 'nome_recebedor': 'Carlos A. Silva'};
const _rota = '/bolao/novo/pagamento?rascunho=b1';

Future<void> _tocar(WidgetTester t, String chave) async {
  await t.ensureVisible(find.byKey(Key(chave)));
  await t.tap(find.byKey(Key(chave)));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('sem beta B03 não mostra Automático', (t) async {
    await abrirAssistente(t, rota: _rota, repo: RepoFalso(), overrides: overridesAbacatePay(AbacatePayFalso(beta: false)));
    expect(find.textContaining('Automático'), findsNothing);
  });

  testWidgets('no beta sem conexão ativa: Automático pede para conectar e não avança', (t) async {
    final c = await abrirAssistente(t,
        rota: _rota, repo: RepoFalso(rascunho: rascunhoDeTeste(chavePix: _chave)), overrides: overridesAbacatePay(AbacatePayFalso()));
    expect(find.text('Automático · Beta'), findsOneWidget);
    await _tocar(t, 'b03-modo-automatico');
    expect(find.byKey(const Key('b03-conectar-abacatepay')), findsOneWidget);
    await _tocar(t, 'b03-continuar');
    expect(rotaAtual(c), _rota);
    // push: o Voltar da B04 retorna ao assistente.
    await _tocar(t, 'b03-conectar-abacatepay');
    expect(find.byType(TelaConectarAbacatePay), findsOneWidget);
  });

  testWidgets('no beta com conexão ativa: salva modo automático e mostra a taxa', (t) async {
    final repo = RepoFalso(rascunho: rascunhoDeTeste(chavePix: _chave));
    final c = await abrirAssistente(t,
        rota: _rota, repo: repo, overrides: overridesAbacatePay(AbacatePayFalso(conexaoAtual: conexao('ativa', taxa: 'orcamento'))));
    await _tocar(t, 'b03-modo-automatico');
    expect(find.text('Taxa do AbacatePay: desconta do orçamento dos jogos'), findsOneWidget);
    await _tocar(t, 'b03-continuar');
    expect(repo.camposEditados.single['modo_pix'], 'automatico');
    expect(rotaAtual(c), '/bolao/novo/combinados?rascunho=b1');
  });
}
