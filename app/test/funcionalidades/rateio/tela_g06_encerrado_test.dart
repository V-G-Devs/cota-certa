import 'package:cota_certa/funcionalidades/rateio/dados/rateio_repositorio.dart';
import 'package:cota_certa/funcionalidades/rateio/estado/rateio_providers.dart';
import 'package:cota_certa/funcionalidades/rateio/telas/tela_g06_encerrado.dart';
import 'package:cota_certa/funcionalidades/resultado/dados/resultado_repositorio.dart';
import 'package:cota_certa/funcionalidades/resultado/estado/resultado_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _montar({required bool premiado}) {
  final rateio = RateioBolao.fromJson({
    'estagio': premiado ? 'recebido' : 'estimado',
    'estado_bolao': 'encerrado',
    'custo_registrado_ct': 48000,
    'recebido_ct': premiado ? 83999 : null,
    if (premiado)
      'por_participante': [
        {'nome_curto': 'Ana P.', 'cotas': 1, 'valor_ct': 2334},
      ],
    if (premiado)
      'resumo_repasses': {'confirmados': 35, 'total': 36, 'nao_confirmados': 1},
  });
  final resultado = ResultadoBolao.fromJson({
    'estado_bolao': 'encerrado',
    'registro_nao_declarado': false,
    'premiado': premiado,
    'contagem': {
      'sorteio_previsto_em': '2026-12-31T23:00:00Z',
      'jogos_registrados': 80,
      'jogos_nao_registrados': 0,
      'codigo_publico': 'ABCD-1234',
      'fotos_com_hash': 4,
      'cotas_pagas': 36,
      'total_pago_ct': 50000,
    },
    'resultado': {
      'versao': 1,
      'estado': 'oficial',
      'origem': 'api_caixa',
      'dezenas': [4, 10, 17, 29, 44, 55],
    },
    'resumo': {'sena': 0, 'quina': 0, 'quadra': premiado ? 1 : 0},
  });
  return ProviderScope(
    overrides: [
      rateioProvider('b1').overrideWith((_) async => rateio),
      resultadoBolaoProvider('b1').overrideWith((_) async => resultado),
    ],
    child: const MaterialApp(home: TelaG06Encerrado(bolaoId: 'b1')),
  );
}

void main() {
  testWidgets('G06 sem prêmio omite a divisão e mostra o resultado e o selo', (
    t,
  ) async {
    await t.pumpWidget(_montar(premiado: false));
    await t.pumpAndSettle();
    expect(find.text('Divisão do prêmio'), findsNothing);
    expect(find.text('Sem prêmio'), findsOneWidget);
    for (final d in ['04', '10', '17', '29', '44', '55']) {
      expect(find.text(d), findsOneWidget);
    }
    expect(find.text('Código do selo'), findsOneWidget);
    expect(find.text('ABCD-1234'), findsOneWidget);
    expect(find.textContaining('480,00'), findsOneWidget);
  });

  testWidgets('G06 mostra a divisão e o repasse encerrado sem Recebi', (
    t,
  ) async {
    await t.pumpWidget(_montar(premiado: true));
    await t.pumpAndSettle();
    expect(find.text('Divisão do prêmio'), findsOneWidget);
    expect(find.textContaining('35 de 36 confirmaram'), findsOneWidget);
    expect(
      find.textContaining('1 não confirmado pelo participante'),
      findsOneWidget,
    );
  });

  testWidgets('G06 oferece voltar ao início', (t) async {
    await t.pumpWidget(_montar(premiado: true));
    await t.pumpAndSettle();
    expect(find.text('Voltar ao início'), findsOneWidget);
    expect(find.text('Repetir este bolão'), findsNothing);
    expect(find.text('Baixar dossiê'), findsNothing);
  });

  testWidgets('PGX-426: resumo, dezenas e divisão ficam em cartões separados', (t) async {
    await t.pumpWidget(_montar(premiado: true));
    await t.pumpAndSettle();
    Card cartaoDe(String texto) => t.widget<Card>(
          find.ancestor(of: find.text(texto), matching: find.byType(Card)).first,
        );
    final resumo = cartaoDe('Cotas pagas');
    final dezenas = cartaoDe('Dezenas sorteadas');
    final divisao = cartaoDe('Divisão do prêmio');
    expect(identical(resumo, dezenas), isFalse);
    expect(identical(dezenas, divisao), isFalse);
    expect(identical(resumo, divisao), isFalse);
    // valor alinhado à direita, como no G03
    final nome = t.getRect(find.text('Ana P. · 1 cota'));
    final valor = t.getRect(find.textContaining('23,34'));
    expect(valor.top, closeTo(nome.top, 4));
    expect(valor.right, greaterThan(t.getRect(find.text('Divisão do prêmio')).right));
  });
}
