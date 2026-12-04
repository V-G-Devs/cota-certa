import 'package:cota_certa/dominio/verificacao/refazer_sorteio.dart';
import 'package:cota_certa/funcionalidades/verificacao/dados/verificacao_repositorio.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../apoio/app_teste.dart';
import '../../dominio/verificacao/refazer_sorteio_test.dart'
    show dadosVetorSelo;

const _hash =
    'c0283ebe86253a58fc48ec3d7e73b1f273268b6291e2fdcc66126eaa2b33e541';
const _outroHash =
    'c0283ebe86253a58fc48ec3d7e73b1f273268b6291e2fdcc66126eaa2b334567';

class _Repositorio implements VerificacaoRepositorio {
  _Repositorio({this.dados, this.ambiguo = false});
  final DadosVerificacao? dados;
  final bool ambiguo;
  final chamadas = <(String, String?)>[];

  @override
  Future<DadosVerificacao> porCota(String codigo) async =>
      dados ??
      (throw const ErroApp(
        'codigo_nao_encontrado',
        'Código não encontrado. Confira se digitou certo.',
      ));

  @override
  Future<RespostaSelo> porSelo(String codigo, {String? hashHex}) async {
    chamadas.add((codigo, hashHex));
    if (ambiguo && hashHex == null) {
      return RespostaSelo(
        opcoes: [
          OpcaoSelo(hashHex: _hash, concurso: 3100),
          OpcaoSelo(hashHex: _outroHash, concurso: 3101),
        ],
      );
    }
    return RespostaSelo(dados: DadosVerificacao.fromJson(dadosVetorSelo()));
  }
}

Future<void> _abrir(
  WidgetTester t,
  _Repositorio repo, {
  String rota = '/v/token',
}) async {
  await montarApp(
    t,
    overrides: [
      ...overridesDeConta(),
      verificacaoRepositorioProvider.overrideWithValue(repo),
    ],
    local: rota,
  );
  await t.pumpAndSettle();
}

void main() {
  testWidgets('sem sessão, cota ausente mostra mensagem de 404', (t) async {
    await _abrir(t, _Repositorio());
    expect(
      find.text('Código não encontrado. Confira se digitou certo.'),
      findsOneWidget,
    );
  });

  testWidgets('cota inativa não tem selo verde', (t) async {
    await _abrir(
      t,
      _Repositorio(
        dados: DadosVerificacao.fromJson({
          'cota': {'situacao': 'inativa'},
        }),
      ),
    );
    expect(find.text('Esta cota não está ativa'), findsOneWidget);
    expect(find.text('Esta cota é verdadeira'), findsNothing);
  });

  testWidgets(
    'cota verificada sem nomes, com alerta e selo recalculado pelo Dart',
    (t) async {
      final dados = DadosVerificacao.fromJson({
        ...dadosVetorSelo(),
        'cota': {
          'numero': 7,
          'total_cotas': 36,
          'situacao': 'paga_incluida',
          'titular': 'Bia Pessoa',
        },
        'bolao': {
          'cotas_pagas': 36,
          'registro_nao_declarado': true,
          'nome': 'Maria Silva',
        },
      });
      await _abrir(t, _Repositorio(dados: dados));
      expect(find.text('Esta cota é verdadeira'), findsOneWidget);
      expect(find.text('Cota 7 de 36'), findsOneWidget);
      expect(find.text('36 cotas pagas'), findsOneWidget);
      expect(find.text('Registro não declarado'), findsOneWidget);
      expect(find.textContaining('Bia Pessoa'), findsNothing);
      expect(find.textContaining('Maria Silva'), findsNothing);
      final refazer = find.text('Refazer sorteio');
      await t.ensureVisible(refazer);
      await t.tap(refazer);
      await t.pumpAndSettle();
      expect(find.text('O selo confere: C028-3EBE'), findsOneWidget);
    },
  );

  testWidgets('ambiguidade mostra os dois hashes e consulta o selecionado', (
    t,
  ) async {
    final repo = _Repositorio(ambiguo: true);
    await _abrir(t, repo, rota: '/verificar');
    await t.enterText(find.byType(TextField), 'C028-3EBE');
    await t.tap(find.text('Verificar'));
    await t.pumpAndSettle();
    expect(find.text(_hash), findsOneWidget);
    expect(find.text(_outroHash), findsOneWidget);
    await t.tap(find.text(_hash));
    await t.pumpAndSettle();
    expect(repo.chamadas, [('C028-3EBE', null), ('C028-3EBE', _hash)]);
  });

  Future<void> refazerNaTela(WidgetTester t, Map<String, dynamic> json) async {
    await _abrir(
      t,
      _Repositorio(
        dados: DadosVerificacao.fromJson({
          ...json,
          'cota': {'numero': 1, 'total_cotas': 2, 'situacao': 'paga_incluida'},
        }),
      ),
    );
    final refazer = find.text('Refazer sorteio');
    await t.ensureVisible(refazer);
    await t.tap(refazer);
    await t.pumpAndSettle();
  }

  testWidgets(
    'foco de revisão: semente revelada que não bate com o compromisso diz que não confere',
    (t) async {
      await refazerNaTela(t, {
        ...dadosVetorSelo(),
        'semente': {'compromisso_hex': '00' * 32, 'revelada_hex': 'ab' * 32},
      });
      expect(find.text('Não confere: compromisso da semente'), findsOneWidget);
    },
  );

  testWidgets('canônica adulterada mostra que o selo não confere', (t) async {
    final dados = dadosVetorSelo();
    final lista = dados['lista'] as Map<String, dynamic>;
    lista['canonica'] = (lista['canonica'] as String).replaceFirst(
      '41,58',
      '41,59',
    );
    await refazerNaTela(t, dados);
    expect(find.text('Não confere: selo da lista'), findsOneWidget);
    expect(find.textContaining('O selo confere'), findsNothing);
  });

  Map<String, dynamic> conferencia(Map<String, int> totais) => {
    ...dadosVetorSelo(),
    'conferencia': {
      'estado_resultado': 'oficial',
      'sorteadas': [10, 17, 29, 44, 51, 60],
      'jogos': [
        {'ordem': 1, 'vale_para_premio': true},
        {'ordem': 2, 'vale_para_premio': true},
      ],
      'totais': totais,
    },
  };

  testWidgets('conferência refeita no navegador mostra os totais', (t) async {
    await refazerNaTela(t, conferencia({'sena': 0, 'quina': 1, 'quadra': 0}));
    expect(
      find.text('A conferência confere: 0 senas, 1 quina e 0 quadras'),
      findsOneWidget,
    );
  });

  testWidgets('conferência divergente aparece como não confere', (t) async {
    await refazerNaTela(t, conferencia({'sena': 1, 'quina': 1, 'quadra': 0}));
    expect(find.text('Não confere: conferência do resultado'), findsOneWidget);
  });
}
