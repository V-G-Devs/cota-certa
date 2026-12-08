import 'package:cota_certa/funcionalidades/transparencia/dados/transparencia_repositorio.dart';
import 'package:cota_certa/funcionalidades/transparencia/estado/transparencia_providers.dart';
import 'package:cota_certa/funcionalidades/transparencia/telas/tela_f04_transparencia.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../apoio/app_teste.dart';

class _Repositorio implements TransparenciaRepositorio {
  _Repositorio({this.comFoto = false, this.eloQuebrado = false});
  final bool comFoto;
  final bool eloQuebrado;
  final cursores = <int?>[];

  @override
  Future<Transparencia> ler(String bolaoId) async => Transparencia.fromJson({
    'estado_bolao': 'montado',
    'alertas': {
      'registro_nao_declarado': true,
      'rateio_atrasado': true,
      'repasses_atrasados': 2,
    },
    'caixa': {'entradas_ct': 90000, 'linhas': []},
    'linha_do_tempo': [
      {'marco': 'fechamento', 'em': '2026-12-30T21:00:00Z'},
    ],
    'fotos': [
      if (comFoto)
        {
          'bilhete_id': 'foto1',
          'caminho': 'bolao/foto.jpg',
          'redigido': true,
          'classificacao': 'apos_limite',
          'recebido_em': '2026-12-31T21:00:00Z',
        },
    ],
  });

  @override
  Future<Historico> historico(String bolaoId, {int? antesSeq}) async {
    cursores.add(antesSeq);
    return Historico.fromJson({
      'eventos': [
        if (antesSeq == null)
          {
            'seq': 2,
            'tipo': 'lista_selada',
            'hash_hex': 'b' * 64,
            'hash_anterior_hex': (eloQuebrado ? 'f' : 'a') * 64,
          }
        else
          {
            'seq': 1,
            'tipo': 'bolao_publicado',
            'hash_hex': 'a' * 64,
            'hash_anterior_hex': '0' * 64,
          },
      ],
      'proximo_antes_seq': antesSeq == null ? 2 : null,
    });
  }

  @override
  Future<String> urlFoto(String caminho) async => throw StateError('sem URL');

  @override
  Future<bool> cobrarOrganizador(String bolaoId) async => true;
}

Future<void> _abrir(WidgetTester t, _Repositorio repo, String secao) async {
  await montarApp(
    t,
    overrides: [
      ...overridesDeConta(sessao: sessaoDeTeste(), conta: contaDeTeste()),
      transparenciaRepositorioProvider.overrideWithValue(repo),
    ],
    local: '/bolao/b1/$secao',
  );
  await t.pumpAndSettle();
}

void main() {
  testWidgets('transparência mostra alertas de registro e atraso', (t) async {
    await _abrir(t, _Repositorio(), 'transparencia');
    expect(find.byType(TelaF04Transparencia), findsOneWidget);
    expect(find.text('Registro não declarado'), findsOneWidget);
    expect(find.text('Rateio atrasado'), findsOneWidget);
    expect(find.text('2 repasses atrasados'), findsOneWidget);
  });

  testWidgets('a rota de caixa abre F04 com a seção e formata centavos', (
    t,
  ) async {
    await _abrir(t, _Repositorio(), 'caixa');
    final tela = t.widget<TelaF04Transparencia>(
      find.byType(TelaF04Transparencia),
    );
    expect(tela.secao, SecaoF04.caixa);
    expect(find.text('Caixa do bolão').hitTestable(), findsOneWidget);
    expect(find.text(r'R$ 900,00').hitTestable(), findsOneWidget);
  });

  testWidgets('Carregar mais usa o cursor recebido no histórico', (t) async {
    final repo = _Repositorio();
    await _abrir(t, repo, 'historico');
    final botao = find.text('Carregar mais');
    await t.ensureVisible(botao);
    await t.tap(botao);
    await t.pumpAndSettle();
    expect(repo.cursores, [null, 2]);
    expect(find.text('Carregar mais'), findsNothing);
    expect(find.text('Bolão publicado'), findsOneWidget); // PGX-433: com acento
    expect(find.text('Bolao publicado'), findsNothing);
  });

  testWidgets('falha ao obter URL permite recarregar a foto', (t) async {
    await _abrir(t, _Repositorio(comFoto: true), 'transparencia');
    expect(find.text('Recarregar foto'), findsOneWidget);
    expect(find.text('Foto atrasada'), findsOneWidget);
  });

  Future<void> carregarTudo(WidgetTester t, _Repositorio repo) async {
    await _abrir(t, repo, 'historico');
    final botao = find.text('Carregar mais');
    await t.ensureVisible(botao);
    await t.tap(botao);
    await t.pumpAndSettle();
  }

  testWidgets('histórico confere o encadeamento dos eventos carregados', (
    t,
  ) async {
    await carregarTudo(t, _Repositorio());
    expect(
      find.text('O encadeamento confere nos 2 eventos carregados'),
      findsOneWidget,
    );
  });

  testWidgets('elo quebrado no histórico aparece como não confere', (t) async {
    await carregarTudo(t, _Repositorio(eloQuebrado: true));
    expect(find.text('Não confere: elo quebrado no evento 2'), findsOneWidget);
    expect(find.textContaining('O encadeamento confere'), findsNothing);
  });
}
