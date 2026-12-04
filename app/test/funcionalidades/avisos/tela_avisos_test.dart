// F14.7: tela Avisos, leitura/paginação, marcação, offline em cache e contador na barra inferior.
import 'dart:async';

import 'package:cota_certa/funcionalidades/avisos/dados/avisos_repositorio.dart';
import 'package:cota_certa/funcionalidades/avisos/estado/avisos_providers.dart';
import 'package:cota_certa/funcionalidades/avisos/telas/tela_avisos.dart';
import 'package:cota_certa/nucleo/barra_inferior.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:cota_certa/nucleo/tela_nao_encontrada.dart';
import 'package:cota_certa/rotas.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../apoio/app_teste.dart';

Aviso avisoDeTeste({
  required String id,
  String tipo = 'cota_confirmada',
  String titulo = 'Cota confirmada no Bolão da Firma',
  String corpo = 'Seu bilhete já está atualizado como pago.',
  String link = '/inicio',
  String? bolaoId = 'b1',
  DateTime? criadaEm,
  bool lida = false,
}) => Aviso(
  id: id,
  tipo: tipo,
  titulo: titulo,
  corpo: corpo,
  link: link,
  bolaoId: bolaoId,
  criadaEm: criadaEm ?? DateTime.utc(2026, 12, 29, 18, 30),
  lida: lida,
);

class RepoAvisosFalso implements AvisosRepositorio {
  RepoAvisosFalso({
    List<Aviso> itens = const [],
    this.proximoCursor,
    int? naoLidas,
    this.proximaPagina = const [],
    this.erroListar,
  }) : _itens = List<Aviso>.from(itens),
       _naoLidas = naoLidas ?? itens.where((a) => !a.lida).length;

  final List<Aviso> _itens;
  final DateTime? proximoCursor;
  final List<Aviso> proximaPagina;
  int _naoLidas;
  ErroApp? erroListar;

  final List<String> marcadas = [];
  final List<Map<String, dynamic>> dispositivos = [];
  final List<String> removidos = [];
  final List<DateTime?> cursoresChamados = [];
  final StreamController<void> _mudancas = StreamController<void>.broadcast();

  void emitirMudanca() => _mudancas.add(null);

  @override
  Future<({List<Aviso> itens, DateTime? proximoCursor, int naoLidas})> listar({
    DateTime? antes,
    int limite = 30,
  }) async {
    cursoresChamados.add(antes);
    if (erroListar != null) throw erroListar!;
    if (antes != null) {
      return (itens: List<Aviso>.from(proximaPagina), proximoCursor: null, naoLidas: _naoLidas);
    }
    return (itens: List<Aviso>.from(_itens), proximoCursor: proximoCursor, naoLidas: _naoLidas);
  }

  @override
  Future<DateTime> marcarLida(String id) async {
    marcadas.add(id);
    final idx = _itens.indexWhere((a) => a.id == id);
    if (idx >= 0 && !_itens[idx].lida) {
      _itens[idx] = _itens[idx].copyWith(lida: true);
      if (_naoLidas > 0) _naoLidas--;
    }
    return DateTime.utc(2026, 12, 29, 19);
  }

  @override
  Future<String> registrarDispositivo(Map<String, dynamic> assinatura, {String? userAgent}) async {
    dispositivos.add(Map<String, dynamic>.from(assinatura));
    return 'disp-1';
  }

  @override
  Future<void> removerDispositivo(String endpoint) async {
    removidos.add(endpoint);
  }

  @override
  Stream<void> mudancas(String perfilId) => _mudancas.stream;
}

Future<ProviderContainer> _abrirAvisos(
  WidgetTester t, {
  required RepoAvisosFalso repo,
  String local = '/avisos',
  Map<String, Object> preferencias = const {'onboarding_visto': true},
}) async {
  final c = await montarApp(
    t,
    overrides: [
      ...overridesDeConta(sessao: sessaoDeTeste(), conta: contaDeTeste()),
      avisosRepositorioProvider.overrideWithValue(repo),
    ],
    local: local,
    preferencias: preferencias,
  );
  await t.pumpAndSettle();
  return c;
}

void main() {
  group('AvisosRepositorio (unitário)', () {
    test('listar, marcarLida, registrarDispositivo e removerDispositivo chamam as RPCs certas', () async {
      final chamadas = <(String, Map<String, dynamic>)>[];
      final repo = AvisosRepositorio.comRpc((nome, params) async {
        chamadas.add((nome, params));
        return switch (nome) {
          'listar_avisos' => {
            'itens': [
              {
                'id': 'a1',
                'tipo': 'cota_confirmada',
                'titulo': 'Cota confirmada no Bolão da Firma',
                'corpo': 'Seu bilhete já está atualizado como pago.',
                'link': '/bilhetes',
                'bolao_id': 'b1',
                'criada_em': '2026-12-29T18:30:00Z',
                'lida': false,
              },
            ],
            'proximo_cursor': '2026-12-29T18:30:00Z',
            'nao_lidas': 2,
          },
          'marcar_notificacao_lida' => '2026-12-29T19:00:00Z',
          'registrar_dispositivo' => 'd1',
          'remover_dispositivo' => null,
          _ => throw StateError('RPC inesperada: $nome'),
        };
      });

      final res = await repo.listar(limite: 20);
      expect(res.itens, hasLength(1));
      expect(res.itens.single.titulo, 'Cota confirmada no Bolão da Firma');
      expect(res.itens.single.lida, isFalse);
      expect(res.proximoCursor, DateTime.utc(2026, 12, 29, 18, 30));
      expect(res.naoLidas, 2);

      final lidaEm = await repo.marcarLida('a1');
      expect(lidaEm, DateTime.utc(2026, 12, 29, 19));

      final dispId = await repo.registrarDispositivo(
        {'endpoint': 'https://push.exemplo/1', 'keys': {'p256dh': 'k', 'auth': 'a'}},
        userAgent: 'Chrome',
      );
      expect(dispId, 'd1');

      await repo.removerDispositivo('https://push.exemplo/1');

      expect(chamadas.map((c) => c.$1).toList(), [
        'listar_avisos',
        'marcar_notificacao_lida',
        'registrar_dispositivo',
        'remover_dispositivo',
      ]);
      expect(chamadas[0].$2['p_limite'], 20);
      expect(chamadas[1].$2, {'p_notificacao_id': 'a1'});
      expect(chamadas[2].$2['p_user_agent'], 'Chrome');
      expect(chamadas[3].$2, {'p_endpoint': 'https://push.exemplo/1'});
    });

    test('erro P0001 aviso_inexistente vira ErroApp traduzido', () async {
      final repo = AvisosRepositorio.comRpc(
        (_, _) async => throw const PostgrestException(message: 'aviso_inexistente', code: 'P0001'),
      );
      await expectLater(
        repo.marcarLida('outro'),
        throwsA(isA<ErroApp>().having((e) => e.codigo, 'codigo', 'aviso_inexistente')),
      );
    });
  });

  group('TelaAvisos (widget)', () {
    testWidgets('tocar no aviso marca como lido e abre o link', (t) async {
      final repo = RepoAvisosFalso(
        itens: [
          avisoDeTeste(
            id: 'a1',
            titulo: 'Cota confirmada no Bolão da Firma',
            link: '/perfil',
            lida: false,
          ),
        ],
      );
      final c = await _abrirAvisos(t, repo: repo);
      expect(find.byType(TelaAvisos), findsOneWidget);
      await t.tap(find.text('Cota confirmada no Bolão da Firma'));
      await t.pumpAndSettle();
      expect(repo.marcadas, ['a1']);
      expect(rotaAtual(c), '/perfil');
      expect(c.read(naoLidasProvider), 0);
    });

    testWidgets('revisão: link /bilhetes dos modelos de aviso não cai em página não encontrada', (t) async {
      final repo = RepoAvisosFalso(
        itens: [avisoDeTeste(id: 'a1', titulo: 'Cota confirmada no Bolão da Firma', link: '/bilhetes')],
      );
      final c = await _abrirAvisos(t, repo: repo);
      await t.tap(find.text('Cota confirmada no Bolão da Firma'));
      await t.pumpAndSettle();
      expect(repo.marcadas, ['a1']);
      expect(find.byType(TelaNaoEncontrada), findsNothing);
      expect(rotaAtual(c), '/bilhetes');
      expect(find.text('Carteira de bilhetes'), findsOneWidget);
    });

    testWidgets('contador de não lidas aparece no Badge da aba Avisos', (t) async {
      final repo = RepoAvisosFalso(
        itens: [
          avisoDeTeste(id: 'a1', lida: false),
          avisoDeTeste(id: 'a2', lida: false),
          avisoDeTeste(id: 'a3', lida: false),
        ],
        naoLidas: 3,
      );
      await _abrirAvisos(t, repo: repo);
      expect(find.byType(BarraInferior), findsOneWidget);
      expect(find.byType(Badge), findsOneWidget);
      expect(find.descendant(of: find.byType(Badge), matching: find.text('3')), findsOneWidget);
    });

    testWidgets('lista vazia mostra Nenhum aviso por aqui', (t) async {
      final repo = RepoAvisosFalso(itens: const []);
      await _abrirAvisos(t, repo: repo);
      expect(find.text('Nenhum aviso por aqui'), findsOneWidget);
    });

    testWidgets('sem conexão mantém lista em cache com faixa Sem conexão', (t) async {
      final repo = RepoAvisosFalso(
        itens: [avisoDeTeste(id: 'a1', titulo: 'Aviso em cache', lida: false)],
      );
      final c = await _abrirAvisos(t, repo: repo);
      expect(find.text('Aviso em cache'), findsOneWidget);

      repo.erroListar = const ErroApp('sem_conexao', 'Sem conexão. Confira a internet e tente de novo.');
      await c.read(avisosProvider.notifier).recarregar();
      await t.pumpAndSettle();

      expect(find.text('Sem conexão'), findsOneWidget);
      expect(find.text('Aviso em cache'), findsOneWidget);
    });

    testWidgets('carrega mais avisos ao rolar até o fim', (t) async {
      final primeiraPagina = [
        for (var i = 1; i <= 15; i++)
          avisoDeTeste(id: 'a$i', titulo: 'Aviso número $i', lida: true),
      ];
      final repo = RepoAvisosFalso(
        itens: primeiraPagina,
        proximoCursor: DateTime.utc(2026, 12, 28, 12),
        proximaPagina: [avisoDeTeste(id: 'a16', titulo: 'Aviso da segunda página', lida: true)],
      );
      await _abrirAvisos(t, repo: repo);
      expect(find.text('Aviso da segunda página'), findsNothing);

      await t.drag(find.byType(ListView), const Offset(0, -3000));
      await t.pumpAndSettle();

      expect(repo.cursoresChamados.last, DateTime.utc(2026, 12, 28, 12));
      expect(find.text('Aviso da segunda página'), findsOneWidget);
    });

    testWidgets('rota /avisos exige login e redireciona para /entrar', (t) async {
      final c = await montarApp(
        t,
        overrides: [
          ...overridesDeConta(sessao: null, conta: null),
          avisosRepositorioProvider.overrideWithValue(RepoAvisosFalso()),
        ],
        local: '/avisos',
      );
      await t.pumpAndSettle();
      expect(rotaAtual(c), '/entrar?redirectTo=%2Favisos');
      expect(c.read(rotasProvider), isNotNull);
    });
  });
}
