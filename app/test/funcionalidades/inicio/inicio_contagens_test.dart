// A05 com as contagens da F04.7 e a retomada do rascunho no passo certo.
import 'package:cota_certa/funcionalidades/criar_bolao/estado/criar_bolao_provider.dart';
import 'package:cota_certa/funcionalidades/inicio/dados/inicio_repositorio.dart';
import 'package:cota_certa/nucleo/relogio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../apoio/app_teste.dart';
import '../criar_bolao/apoio.dart';
import 'inicio_tela_test.dart' show RepoInicioFalso;

final _sorteio = DateTime.utc(2027, 1, 1, 14);

Future<ProviderContainer> _abrir(WidgetTester t, List<BolaoResumo> boloes) async {
  final c = await montarApp(
    t,
    overrides: [
      ...overridesDeConta(sessao: sessaoDeTeste(), conta: contaDeTeste()),
      inicioRepositorioProvider.overrideWithValue(RepoInicioFalso([boloes])),
      criarBolaoRepositorioProvider.overrideWithValue(
        RepoFalso(rascunho: rascunhoDeTeste(combinados: ['O prêmio é dividido por cota paga.'])),
      ),
      agoraProvider.overrideWithValue(() => DateTime.utc(2026, 12, 26, 13)),
    ],
    local: '/inicio',
  );
  await t.pumpAndSettle();
  return c;
}

void main() {
  testWidgets('A05: card mostra 3 de 40 cotas pagas vindas de contagens', (t) async {
    await _abrir(t, [
      BolaoResumo.deJson({
        'bolao_id': 'b1',
        'nome': 'Bolão da Firma 2026',
        'estado': 'aberto',
        'papel': 'organizador',
        'concurso_nome': 'Mega da Virada 2026',
        'fecha_em': '2026-12-30T21:00:00+00:00',
        'sorteio_previsto_em': '2027-01-01T14:00:00+00:00',
        'total_cotas': 40,
        'contagens': {'livres': 35, 'reservadas': 2, 'pagas': 3, 'total_pago_ct': 7500},
      }),
    ]);
    expect(find.text('3 de 40 cotas pagas'), findsOneWidget);
  });

  testWidgets('A05: sem contagens, nenhuma linha de cotas', (t) async {
    await _abrir(t, [
      BolaoResumo(
        bolaoId: 'b2',
        nome: 'Bolão do RH',
        estado: 'aberto',
        papel: 'participante',
        concursoNome: 'Mega da Virada 2026',
        sorteioPrevistoEm: _sorteio,
        totalCotas: 40,
      ),
    ]);
    expect(find.textContaining('cotas pagas'), findsNothing);
  });

  testWidgets('A05: rascunho com passo combinados reabre B05', (t) async {
    final c = await _abrir(t, [
      BolaoResumo(
        bolaoId: 'b1',
        nome: 'Bolão da Família',
        estado: 'rascunho',
        papel: 'organizador',
        concursoNome: 'Mega da Virada 2026',
        sorteioPrevistoEm: _sorteio,
        totalCotas: 40,
        cotasPagas: 0,
        cotasReservadas: 0,
        passoRascunho: 'combinados',
      ),
    ]);
    expect(find.textContaining('cotas pagas'), findsNothing);
    await t.tap(find.text('Bolão da Família'));
    await t.pumpAndSettle();
    expect(rotaAtual(c), '/bolao/novo/combinados?rascunho=b1');
    expect(find.text('Passo 4 de 4'), findsOneWidget);
  });
}
