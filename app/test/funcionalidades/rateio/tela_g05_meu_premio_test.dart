import 'dart:async';

import 'package:cota_certa/funcionalidades/rateio/dados/rateio_repositorio.dart';
import 'package:cota_certa/funcionalidades/rateio/dados/repasses_repositorio.dart';
import 'package:cota_certa/funcionalidades/rateio/estado/rateio_providers.dart';
import 'package:cota_certa/funcionalidades/rateio/telas/tela_g05_meu_premio.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:cota_certa/nucleo/tema.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _RateioFalso extends RateioRepositorio {
  _RateioFalso(this.dados) : super.falso();
  final RateioBolao dados;
  @override
  Future<RateioBolao> ler(String bolaoId) async => dados;
}

class _RepassesFalso extends RepassesRepositorio {
  _RepassesFalso({this.completerConfirmar}) : super.falso();

  final Completer<void>? completerConfirmar;
  int chamadasConfirmar = 0;
  final List<Map<String, String>> chamadasContestar = [];
  final List<(String, String)> chavesSalvas = [];
  ErroApp? erroAoSalvarChave;

  @override
  Future<String> salvarChave(String bolaoId, String tipo, String chave) async {
    final e = erroAoSalvarChave;
    if (e != null) throw e;
    chavesSalvas.add((tipo, chave));
    return '••••${chave.substring(chave.length - 4)}';
  }

  @override
  Future<void> confirmarRecebimento(String premioId) async {
    chamadasConfirmar += 1;
    if (completerConfirmar != null) {
      await completerConfirmar!.future;
    }
  }

  @override
  Future<void> contestar(String premioId, String motivo) async {
    chamadasContestar.add({'premioId': premioId, 'motivo': motivo});
  }
}

RateioBolao _fixtureMeuPremio({
  String estagio = 'recebido',
  Map<String, dynamic>? meuPremio,
}) {
  return RateioBolao.fromJson({
    'estagio': estagio,
    'bloqueio': null,
    'faixas_premiadas': [],
    'bruto_ct': 120000,
    'ir_ct': 36000,
    'liquido_est_ct': 84000,
    'estimativa_incompleta': false,
    'recebido_ct': estagio == 'recebido' ? 83999 : null,
    'diferenca_ct': estagio == 'recebido' ? -1 : null,
    'justificativa': null,
    'comprovante_id': estagio == 'recebido' ? 'arq-resgate' : null,
    'cotas_elegiveis': 36,
    'regra': 'centavos pelo maior resto, desempate pelo número da cota',
    'por_participante': [],
    'meu_premio': meuPremio,
    'guia_premio_alto': false,
    'resgate_ate': '2027-03-31',
    'confirmado_em': estagio == 'recebido' ? '2027-01-01T12:00:00Z' : null,
    'dias_para_atraso': 5,
    'coorganizador_nome': 'Carlos C.',
  });
}

Map<String, dynamic> _meu({String estado = 'a_pagar', String? chave}) => {
      'premio_participante_id': 'pp-1',
      'valor_ct': 2334,
      'cotas': 1,
      'estado': estado,
      'enviado_em': estado == 'a_pagar' ? null : '2027-01-02T12:00:00Z',
      'recebido_em': null,
      'comprovante_id': null,
      'chave_mascara': chave,
      'atrasado': false,
      'nao_confirmado_pelo_participante': false,
    };

Widget _montar(_RateioFalso rateioRepo, _RepassesFalso repassesRepo) {
  return ProviderScope(
    overrides: [
      rateioRepositorioProvider.overrideWithValue(rateioRepo),
      repassesRepositorioProvider.overrideWithValue(repassesRepo),
    ],
    child: MaterialApp(
      theme: temaCotaCerta(),
      home: const TelaG05MeuPremio(bolaoId: 'b1'),
    ),
  );
}

void main() {
  testWidgets('PGX-416: em 360 px os tipos de chave Pix cabem numa linha cada', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final rateio = _fixtureMeuPremio(
      meuPremio: {
        'premio_participante_id': 'pp-1',
        'valor_ct': 2334,
        'cotas': 1,
        'estado': 'a_pagar',
        'enviado_em': null,
        'recebido_em': null,
        'comprovante_id': null,
        'chave_mascara': null,
        'atrasado': false,
        'nao_confirmado_pelo_participante': false,
      },
    );
    await t.pumpWidget(_montar(_RateioFalso(rateio), _RepassesFalso()));
    await t.pumpAndSettle();
    for (final rotulo in ['CPF', 'Telefone', 'E-mail', 'Aleatória']) {
      expect(t.getSize(find.text(rotulo)).height, lessThan(30), reason: '$rotulo não pode quebrar');
    }
    await t.tap(find.text('Telefone'));
    await t.pumpAndSettle();
  });

  testWidgets(
    '(c) G05 atrasado true mostra Premio pendente ha mais de 5 dias e Denunciar',
    (t) async {
      final rateio = _fixtureMeuPremio(
        meuPremio: {
          'premio_participante_id': 'pp-1',
          'valor_ct': 2334,
          'cotas': 1,
          'estado': 'a_pagar',
          'enviado_em': null,
          'recebido_em': null,
          'comprovante_id': null,
          'chave_mascara': 'a***@exemplo.com',
          'atrasado': true,
          'nao_confirmado_pelo_participante': false,
        },
      );
      await t.pumpWidget(_montar(_RateioFalso(rateio), _RepassesFalso()));
      await t.pumpAndSettle();

      expect(find.text('Prêmio pendente há mais de 5 dias'), findsOneWidget);
      expect(find.text('Denunciar'), findsOneWidget);
      expect(find.text('1 cota de 36'), findsOneWidget);
      expect(
        find.text(
          'O Cota Certa registra tudo, mas não decide disputas entre participantes.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    '(d) G05 Recebi chama confirmarRecebimento uma vez mesmo com dois toques rapidos',
    (t) async {
      final completer = Completer<void>();
      final repassesRepo = _RepassesFalso(completerConfirmar: completer);
      final rateio = _fixtureMeuPremio(
        meuPremio: {
          'premio_participante_id': 'pp-1',
          'valor_ct': 2334,
          'cotas': 1,
          'estado': 'enviado',
          'enviado_em': '2027-01-02T12:00:00Z',
          'recebido_em': null,
          'comprovante_id': 'arq-repasse-1',
          'chave_mascara': 'a***@exemplo.com',
          'atrasado': false,
          'nao_confirmado_pelo_participante': false,
        },
      );

      await t.pumpWidget(_montar(_RateioFalso(rateio), repassesRepo));
      await t.pumpAndSettle();

      final btnRecebi = find.widgetWithText(FilledButton, 'Recebi');
      await t.ensureVisible(btnRecebi);
      await t.tap(btnRecebi);
      await t.pump();
      await t.tap(btnRecebi);
      await t.pump();

      completer.complete();
      await t.pumpAndSettle();

      expect(repassesRepo.chamadasConfirmar, 1);
    },
  );

  testWidgets(
    '(e) G05 sem cota paga mostra So cotas pagas participam do rateio.',
    (t) async {
      final rateio = _fixtureMeuPremio(meuPremio: null);
      await t.pumpWidget(_montar(_RateioFalso(rateio), _RepassesFalso()));
      await t.pumpAndSettle();

      expect(find.text('Só cotas pagas participam do rateio.'), findsOneWidget);
    },
  );

  testWidgets('PGX-419: chave inválida mostra a mensagem certa dentro do cartão do formulário', (t) async {
    final repasses = _RepassesFalso()
      ..erroAoSalvarChave = ErroApp('chave_invalida', mensagemDoCodigo('chave_invalida'));
    await t.pumpWidget(_montar(_RateioFalso(_fixtureMeuPremio(meuPremio: _meu())), repasses));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Chave Pix'), 'invalida');
    await t.tap(find.text('Salvar chave Pix'));
    await t.pumpAndSettle();
    final msg = find.text('Chave Pix inválida para o tipo escolhido.');
    expect(msg, findsOneWidget);
    expect(find.ancestor(of: msg, matching: find.byType(Card)), findsOneWidget, reason: 'junto do campo');
  });

  testWidgets('PGX-420: repasse contestado mostra que a contestação foi registrada', (t) async {
    await t.pumpWidget(_montar(
      _RateioFalso(_fixtureMeuPremio(meuPremio: _meu(estado: 'contestado', chave: '••••.com'))),
      _RepassesFalso(),
    ));
    await t.pumpAndSettle();
    expect(find.text('Contestado, aguardando o organizador'), findsOneWidget);
  });

  testWidgets('PGX-421: com o repasse a pagar, dá para trocar a chave salva', (t) async {
    final repasses = _RepassesFalso();
    await t.pumpWidget(_montar(
      _RateioFalso(_fixtureMeuPremio(meuPremio: _meu(chave: '••••.com'))),
      repasses,
    ));
    await t.pumpAndSettle();
    await t.tap(find.text('Trocar chave'));
    await t.pumpAndSettle();
    await t.tap(find.text('E-mail'));
    await t.enterText(find.widgetWithText(TextField, 'Chave Pix'), 'nova@exemplo.org');
    await t.tap(find.text('Salvar chave Pix'));
    await t.pumpAndSettle();
    expect(repasses.chavesSalvas.single, ('email', 'nova@exemplo.org'));
    expect(find.text('Sua chave Pix cadastrada: ••••.org'), findsOneWidget);
    expect(find.text('Salvar chave Pix'), findsNothing);
  });

  testWidgets('PGX-421: depois do envio do repasse a chave não troca mais', (t) async {
    await t.pumpWidget(_montar(
      _RateioFalso(_fixtureMeuPremio(meuPremio: _meu(estado: 'enviado', chave: '••••.com'))),
      _RepassesFalso(),
    ));
    await t.pumpAndSettle();
    expect(find.text('Trocar chave'), findsNothing);
  });
}
