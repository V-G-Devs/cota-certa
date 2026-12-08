import 'package:cota_certa/funcionalidades/denuncia/dados/denuncia_repositorio.dart';
import 'package:cota_certa/funcionalidades/denuncia/estado/denuncia_providers.dart';
import 'package:cota_certa/funcionalidades/denuncia/telas/tela_denuncia.dart';
import 'package:cota_certa/funcionalidades/pagamentos/dados/modelos.dart';
import 'package:cota_certa/funcionalidades/pagamentos/estado/pagamentos_providers.dart';
import 'package:cota_certa/funcionalidades/rateio/dados/rateio_repositorio.dart';
import 'package:cota_certa/funcionalidades/rateio/estado/rateio_providers.dart';
import 'package:cota_certa/funcionalidades/transparencia/dados/transparencia_repositorio.dart';
import 'package:cota_certa/funcionalidades/transparencia/estado/transparencia_providers.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:cota_certa/nucleo/tema.dart';
import 'package:cota_certa/funcionalidades/auth/estado/sessao.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../apoio/app_teste.dart';
import '../pagamentos/apoio_pagamentos.dart' as pag_apoio;

class _RepositorioFalso implements DenunciaRepositorio {
  _RepositorioFalso({
    this.protocolo = 'OC-7K2M-Q9TA',
    this.erroAbrir,
    List<ProtocoloDenuncia>? iniciais,
  }) : _protocolos = List.of(iniciais ?? const []);

  final String protocolo;
  final ErroApp? erroAbrir;
  final List<ProtocoloDenuncia> _protocolos;

  String? ultimoBolaoId;
  String? ultimoTipo;
  String? ultimoRelato;
  String? ultimaChave;
  int chamadasAbrir = 0;

  @override
  Future<ProtocoloDenuncia> abrir({
    required String bolaoId,
    required String tipo,
    required String relato,
    required String chave,
  }) async {
    chamadasAbrir += 1;
    ultimoBolaoId = bolaoId;
    ultimoTipo = tipo;
    ultimoRelato = relato;
    ultimaChave = chave;
    if (erroAbrir != null) throw erroAbrir!;
    final novo = ProtocoloDenuncia(
      protocolo: protocolo,
      tipo: tipo,
      estadoPublico: 'Recebida',
      criadaEm: DateTime.utc(2026, 12, 20, 15, 0),
    );
    _protocolos.insert(0, novo);
    return novo;
  }

  @override
  Future<List<ProtocoloDenuncia>> meusProtocolos(String bolaoId) async =>
      List.unmodifiable(_protocolos);
}

class _TransparenciaFalsa implements TransparenciaRepositorio {
  @override
  Future<Transparencia> ler(String bolaoId) async => Transparencia.fromJson({
    'estado_bolao': 'montado',
    'alertas': <String, dynamic>{},
    'caixa': {'entradas_ct': 0, 'linhas': <dynamic>[]},
    'linha_do_tempo': <dynamic>[],
    'fotos': <dynamic>[],
  });

  @override
  Future<Historico> historico(String bolaoId, {int? antesSeq}) async =>
      Historico.fromJson({'eventos': <dynamic>[], 'proximo_antes_seq': null});

  @override
  Future<String> urlFoto(String caminho) async => '';

  @override
  Future<bool> cobrarOrganizador(String bolaoId) async => true;
}

class _RateioFalso extends RateioRepositorio {
  _RateioFalso() : super.falso();

  @override
  Future<RateioBolao> ler(String bolaoId) async => RateioBolao.fromJson({
    'estagio': 'recebido',
    'bloqueio': null,
    'faixas_premiadas': <dynamic>[],
    'bruto_ct': 120000,
    'ir_ct': 36000,
    'liquido_est_ct': 84000,
    'estimativa_incompleta': false,
    'recebido_ct': 84000,
    'diferenca_ct': 0,
    'justificativa': null,
    'comprovante_id': null,
    'cotas_elegiveis': 10,
    'regra': 'centavos pelo maior resto, desempate pelo número da cota',
    'por_participante': <dynamic>[],
    'meu_premio': {
      'premio_participante_id': 'pp-1',
      'valor_ct': 8400,
      'cotas': 1,
      'estado': 'a_pagar',
      'enviado_em': null,
      'recebido_em': null,
      'comprovante_id': null,
      'chave_mascara': 'b***@email.com',
      'atrasado': true,
      'nao_confirmado_pelo_participante': false,
    },
    'guia_premio_alto': false,
    'resgate_ate': '2027-03-31',
    'confirmado_em': '2027-01-01T12:00:00Z',
    'dias_para_atraso': 5,
    'coorganizador_nome': null,
  });
}

Widget _appDeTeste({required List<Override> overrides, required Widget child}) {
  return ProviderScope(
    overrides: [sessaoProvider.overrideWith(() => SessaoFixa(sessaoDeTeste())), ...overrides],
    child: MaterialApp(
      theme: temaCotaCerta(),
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: child,
    ),
  );
}

void main() {
  group('DenunciaRepositorio e erros (unitário)', () {
    test(
      'abrir envia p_bolao_id, p_tipo, p_relato e p_chave e converte resposta',
      () async {
        String? nomeChamado;
        Map<String, dynamic>? paramsChamados;
        final repo = DenunciaRepositorio.comRpc((nome, params) async {
          nomeChamado = nome;
          paramsChamados = params;
          return [
            {'protocolo': 'OC-7K2M-Q9TA', 'estado': 'recebida'},
          ];
        });

        final resultado = await repo.abrir(
          bolaoId: 'b1',
          tipo: 'denuncia_troca_pix',
          relato: 'A chave mudou e o nome não bate.',
          chave: 'chave-uuid-1',
        );

        expect(nomeChamado, 'abrir_ocorrencia');
        expect(paramsChamados, {
          'p_bolao_id': 'b1',
          'p_tipo': 'denuncia_troca_pix',
          'p_relato': 'A chave mudou e o nome não bate.',
          'p_chave': 'chave-uuid-1',
        });
        expect(resultado.protocolo, 'OC-7K2M-Q9TA');
        expect(resultado.tipo, 'denuncia_troca_pix');
        expect(resultado.estadoPublico, 'Recebida');
      },
    );

    test(
      'meusProtocolos chama listar_meus_protocolos e converte lista',
      () async {
        final repo = DenunciaRepositorio.comRpc((nome, params) async {
          expect(nome, 'listar_meus_protocolos');
          expect(params, {'p_bolao_id': 'b1'});
          return [
            {
              'protocolo': 'OC-1111-2222',
              'tipo': 'denuncia_premio',
              'estado_publico': 'Em análise',
              'criada_em': '2026-12-20T15:00:00Z',
            },
          ];
        });

        final lista = await repo.meusProtocolos('b1');
        expect(lista, hasLength(1));
        expect(lista.first.protocolo, 'OC-1111-2222');
        expect(lista.first.tipo, 'denuncia_premio');
        expect(lista.first.estadoPublico, 'Em análise');
      },
    );

    test('erro P0001 da RPC vira ErroApp traduzido', () async {
      final repo = DenunciaRepositorio.comRpc((nome, params) async {
        throw const PostgrestException(
          message: 'limite_denuncias',
          code: 'P0001',
        );
      });

      await expectLater(
        () => repo.abrir(
          bolaoId: 'b1',
          tipo: 'denuncia_outro',
          relato: 'Relato de tamanho suficiente.',
          chave: 'k1',
        ),
        throwsA(
          isA<ErroApp>()
              .having((e) => e.codigo, 'codigo', 'limite_denuncias')
              .having(
                (e) => e.mensagem,
                'mensagem',
                'Você já enviou muitas denúncias agora. Tente mais tarde.',
              ),
        ),
      );
    });

    test('catálogo de erros tem mensagens da F15.4', () {
      expect(
        mensagemDoCodigo('relato_curto'),
        'Conte em pelo menos 10 letras.',
      );
      expect(
        mensagemDoCodigo('relato_longo'),
        'O relato pode ter até 2000 letras.',
      );
      expect(
        mensagemDoCodigo('limite_denuncias'),
        'Você já enviou muitas denúncias agora. Tente mais tarde.',
      );
      expect(
        mensagemDoCodigo('tipo_invalido'),
        'Escolha o motivo da denúncia.',
      );
    });
  });

  group('TelaDenuncia (widget)', () {
    testWidgets('envia denúncia e mostra o protocolo', (tester) async {
      final repo = _RepositorioFalso(protocolo: 'OC-7K2M-Q9TA');
      await tester.pumpWidget(
        _appDeTeste(
          overrides: [denunciaRepositorioProvider.overrideWithValue(repo)],
          child: const TelaDenuncia(
            bolaoId: 'b1',
            tipoInicial: 'denuncia_troca_pix',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Vai direto para a equipe do Cota Certa. O organizador não é avisado.',
        ),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const Key('relato')),
        'A chave mudou e o nome não bate.',
      );
      await tester.pump();
      await tester.tap(find.text('Enviar denúncia'));
      await tester.pumpAndSettle();

      expect(find.text('Protocolo OC-7K2M-Q9TA'), findsOneWidget);
      expect(find.text('Recebida'), findsWidgets);
      expect(find.text('Enviar denúncia'), findsNothing);
      expect(repo.ultimaChave, isNotEmpty);
      expect(repo.ultimoTipo, 'denuncia_troca_pix');
      expect(repo.ultimoBolaoId, 'b1');
    });

    testWidgets('relato curto bloqueia o envio', (tester) async {
      final repo = _RepositorioFalso();
      await tester.pumpWidget(
        _appDeTeste(
          overrides: [denunciaRepositorioProvider.overrideWithValue(repo)],
          child: const TelaDenuncia(bolaoId: 'b1'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('relato')), 'curto');
      await tester.pump();

      expect(find.text('Conte em pelo menos 10 letras.'), findsOneWidget);
      final botao = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Enviar denúncia'),
      );
      expect(botao.onPressed, isNull);
      expect(repo.chamadasAbrir, 0);
    });

    testWidgets('limite_denuncias mostra a mensagem do código', (tester) async {
      final repo = _RepositorioFalso(
        erroAbrir: ErroApp(
          'limite_denuncias',
          mensagemDoCodigo('limite_denuncias'),
        ),
      );
      await tester.pumpWidget(
        _appDeTeste(
          overrides: [denunciaRepositorioProvider.overrideWithValue(repo)],
          child: const TelaDenuncia(bolaoId: 'b1'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('relato')),
        'Relato com mais de dez letras aqui.',
      );
      await tester.pump();
      await tester.tap(find.text('Enviar denúncia'));
      await tester.pumpAndSettle();

      expect(
        find.text('Você já enviou muitas denúncias agora. Tente mais tarde.'),
        findsOneWidget,
      );
    });

    testWidgets('lista seus protocolos neste bolão e não tem campo de anexo', (
      tester,
    ) async {
      final repo = _RepositorioFalso(
        iniciais: [
          ProtocoloDenuncia(
            protocolo: 'OC-2B3C-4D5E',
            tipo: 'denuncia_pagamento',
            estadoPublico: 'Em análise',
            criadaEm: DateTime.utc(2026, 12, 19, 18, 30),
          ),
        ],
      );
      await tester.pumpWidget(
        _appDeTeste(
          overrides: [denunciaRepositorioProvider.overrideWithValue(repo)],
          child: const TelaDenuncia(bolaoId: 'b1'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Seus protocolos neste bolão'), findsOneWidget);
      expect(find.text('OC-2B3C-4D5E'), findsOneWidget);
      expect(find.text('Em análise'), findsOneWidget);
      expect(find.textContaining('Anexar'), findsNothing);
    });
  });

  group('Entradas da rota /bolao/:id/denuncia (integração)', () {
    testWidgets('D06 abre X20 com tipoInicial denuncia_troca_pix', (t) async {
      final repoDenuncia = _RepositorioFalso();
      final repoPag = pag_apoio.RepoFalso(
        pix: pag_apoio.pixDeTeste(
          avisoChave: AvisoChavePendente(
            versaoId: 'v2',
            mascaraAnterior: '(11) *****-4321',
            mascaraNova: 'c***@email.com',
            alteradaEm: DateTime.utc(2026, 12, 20, 15),
          ),
        ),
      );
      await montarApp(
        t,
        overrides: [
          ...overridesDeConta(sessao: sessaoDeTeste(), conta: contaDeTeste()),
          pagamentosRepositorioProvider.overrideWithValue(repoPag),
          denunciaRepositorioProvider.overrideWithValue(repoDenuncia),
        ],
        local: '/bolao/b1/alerta-chave?reservaId=r1',
      );
      await t.pumpAndSettle();

      final botao = find.text('Algo estranho? Denunciar');
      await t.ensureVisible(botao);
      await t.tap(botao);
      await t.pumpAndSettle();

      final tela = t.widget<TelaDenuncia>(find.byType(TelaDenuncia));
      expect(tela.bolaoId, 'b1');
      expect(tela.tipoInicial, 'denuncia_troca_pix');
    });

    testWidgets('F04 abre X20 pelo botão Algo não bate? Avisar', (t) async {
      await montarApp(
        t,
        overrides: [
          ...overridesDeConta(sessao: sessaoDeTeste(), conta: contaDeTeste()),
          transparenciaRepositorioProvider.overrideWithValue(
            _TransparenciaFalsa(),
          ),
          denunciaRepositorioProvider.overrideWithValue(_RepositorioFalso()),
        ],
        local: '/bolao/b1/transparencia',
      );
      await t.pumpAndSettle();

      final botao = find.text('Algo não bate? Avisar');
      await t.ensureVisible(botao);
      await t.tap(botao);
      await t.pumpAndSettle();

      expect(find.byType(TelaDenuncia), findsOneWidget);
    });

    testWidgets('G05 abre X20 pelo botão Denunciar', (t) async {
      await montarApp(
        t,
        overrides: [
          ...overridesDeConta(sessao: sessaoDeTeste(), conta: contaDeTeste()),
          rateioRepositorioProvider.overrideWithValue(_RateioFalso()),
          denunciaRepositorioProvider.overrideWithValue(_RepositorioFalso()),
        ],
        local: '/bolao/b1/meu-premio',
      );
      await t.pumpAndSettle();

      final botao = find.text('Denunciar');
      await t.ensureVisible(botao);
      await t.tap(botao);
      await t.pumpAndSettle();

      expect(find.byType(TelaDenuncia), findsOneWidget);
    });
  });
}
