import 'package:cota_certa/funcionalidades/auth/estado/sessao.dart';
import 'package:cota_certa/nucleo/componentes.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:cota_certa/painel/ocorrencias/ocorrencias_providers.dart';
import 'package:cota_certa/painel/ocorrencias/painel_ocorrencias_repositorio.dart';
import 'package:cota_certa/painel/ocorrencias/tela_x06_fila.dart';
import 'package:cota_certa/painel/ocorrencias/tela_x06_ocorrencia.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../apoio/app_teste.dart';

final _item = ItemFila(
  id: 'oc1',
  protocolo: 'OC-7K2M-Q9TA',
  tipo: 'registro_nao_declarado',
  origem: 'sistema',
  estado: 'recebida',
  prioridade: 'critica',
  versao: 1,
  criadaEm: DateTime.utc(2026, 12, 2),
);

class _PainelFalso implements PainelOcorrenciasRepositorio {
  int leituras = 0;

  @override
  Future<List<ItemFila>> fila({String? estado, DateTime? antesDe}) async => [
    _item,
    ItemFila(
      id: 'oc2',
      protocolo: 'OC-2B3C-4D5E',
      tipo: 'denuncia_outro',
      origem: 'membro',
      estado: 'recebida',
      prioridade: 'normal',
      versao: 1,
      criadaEm: DateTime.utc(2026, 12, 1),
    ),
  ];

  @override
  Future<Map<String, dynamic>> ler(String id, String motivo) async {
    leituras++;
    expect(id, 'oc1');
    expect(motivo, 'Analisar registro');
    return {
      'protocolo': _item.protocolo,
      'tipo': _item.tipo,
      'estado': 'recebida',
      'versao': leituras,
      'responsavel_id': 'operador-atual',
      'relato': 'Relato privado de teste. Pix: teste@example.invalid, 123.456.789-00 e (11) 99999-9999.',
      'decisoes': [
        {
          'versao': 1,
          'estado_novo': 'em_triagem',
          'motivo': 'Conferir com o organizador',
          'nota_interna': 'Ligar amanhã',
          'decidido_em': '2026-12-03T15:30:00Z',
        },
      ],
    };
  }

  @override
  Future<int> triar({
    required String id,
    required int versao,
    required String estado,
    String? responsavelId,
    required String prioridade,
    String? notaInterna,
    required String motivo,
  }) async {
    expect(versao, 1);
    expect(responsavelId, 'operador-atual');
    expect(estado, 'em_triagem');
    expect(motivo, 'Encaminhar');
    throw const ErroApp('versao_desatualizada', 'Desatualizada');
  }
}

Future<void> _montar(WidgetTester t, _PainelFalso repo, Widget child) async {
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        sessaoProvider.overrideWith(() => SessaoFixa(sessaoDeTeste())),
        painelOcorrenciasRepositorioProvider.overrideWithValue(repo),
      ],
      child: MaterialApp(home: child),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  test('transições da triagem preservam estados finais', () {
    expect(transicoesOcorrencia('recebida'), ['em_triagem', 'arquivada']);
    expect(transicoesOcorrencia('em_triagem'), [
      'em_analise',
      'encerrada',
      'arquivada',
    ]);
    expect(transicoesOcorrencia('em_analise'), ['encerrada', 'em_triagem']);
    expect(transicoesOcorrencia('arquivada'), isEmpty);
    expect(transicoesOcorrencia('encerrada'), isEmpty);
  });

  testWidgets('fila mostra protocolo, tipo e prioridade sem relato', (t) async {
    final repo = _PainelFalso();
    await _montar(t, repo, const TelaX06Fila());
    final primeira = find.text('OC-7K2M-Q9TA');
    final segunda = find.text('OC-2B3C-4D5E');
    expect(t.getTopLeft(primeira).dy, lessThan(t.getTopLeft(segunda).dy));
    expect(find.textContaining('Registro não declarado'), findsOneWidget);
    expect(find.textContaining('Crítica'), findsOneWidget);
    expect(find.textContaining('Relato privado'), findsNothing);
    expect(repo.leituras, 0);
  });

  testWidgets('abrir ocorrência pede motivo antes de ler', (t) async {
    final repo = _PainelFalso();
    await _montar(t, repo, const TelaX06Ocorrencia(id: 'oc1'));
    expect(find.text('Por que você está abrindo?'), findsOneWidget);
    final abrir = find.widgetWithText(FilledButton, 'Abrir');
    expect(t.widget<FilledButton>(abrir).onPressed, isNull);
    expect(repo.leituras, 0);
    await t.enterText(find.byType(TextField), 'Analisar registro');
    await t.pump();
    await t.tap(abrir);
    await t.pumpAndSettle();
    expect(find.textContaining('Relato privado de teste'), findsOneWidget);
    expect(find.textContaining('teste@example.invalid'), findsNothing);
    expect(find.textContaining('123.456.789-00'), findsNothing);
    expect(find.textContaining('99999-9999'), findsNothing);
  });

  testWidgets('versao_desatualizada recarrega e avisa', (t) async {
    final repo = _PainelFalso();
    await _montar(t, repo, const TelaX06Ocorrencia(id: 'oc1'));
    await t.enterText(find.byType(TextField), 'Analisar registro');
    await t.pump();
    await t.tap(find.text('Abrir'));
    await t.pumpAndSettle();
    final motivo = find.widgetWithText(TextField, 'Motivo da decisão');
    await t.scrollUntilVisible(motivo, 200, scrollable: find.byType(Scrollable).first);
    await t.enterText(motivo, 'Encaminhar');
    await t.pump();
    final salvar = find.text('Salvar triagem');
    await t.scrollUntilVisible(salvar, 200, scrollable: find.byType(Scrollable).first);
    await t.tap(salvar);
    await t.pumpAndSettle();
    // o aviso fica no topo da lista
    await t.scrollUntilVisible(
      find.text('Outra pessoa mudou esta denúncia. Recarregamos.'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.text('Outra pessoa mudou esta denúncia. Recarregamos.'),
      findsOneWidget,
    );
    // PGX-428: aviso em faixa colorida, não texto solto.
    expect(
      find.ancestor(
        of: find.text('Outra pessoa mudou esta denúncia. Recarregamos.'),
        matching: find.byWidgetPredicate((w) => w is FaixaAviso && w.tipo == TipoFaixa.alerta),
      ),
      findsOneWidget,
    );
    expect(repo.leituras, 2);
  });

  testWidgets('PGX-429: o detalhe mostra as decisões anteriores', (t) async {
    final repo = _PainelFalso();
    await _montar(t, repo, const TelaX06Ocorrencia(id: 'oc1'));
    await t.enterText(find.byType(TextField), 'Analisar registro');
    await t.pump();
    await t.tap(find.text('Abrir'));
    await t.pumpAndSettle();
    expect(find.text('Decisões anteriores'), findsOneWidget);
    expect(find.textContaining('Conferir com o organizador'), findsOneWidget);
    expect(find.textContaining('Ligar amanhã'), findsOneWidget);
    expect(find.textContaining('03/12/2026'), findsOneWidget);
  });
}
