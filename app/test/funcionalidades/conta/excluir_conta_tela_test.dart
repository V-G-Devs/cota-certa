// X04 Excluir conta: explicação pública, impedimentos, confirmação EXCLUIR com chave única,
// reautenticação, recibo, pedido ativo e consulta por protocolo e recibo.
import 'dart:io';

import 'package:cota_certa/funcionalidades/auth/estado/sessao.dart';
import 'package:cota_certa/funcionalidades/conta/dados/conta_repositorio.dart';
import 'package:cota_certa/funcionalidades/conta/estado/minha_conta.dart';
import 'package:cota_certa/rotas.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../apoio/app_teste.dart';
import '../../apoio/auth_falsos.dart';

const _rota = '/privacidade/excluir-conta';

/// Banco falso das RPCs de exclusão.
class _BancoExclusao {
  List<Map<String, dynamic>> impedimentos = [
    {
      'bolao_id': 'b1',
      'bolao_nome': 'Bolão da Firma 2026',
      'motivo': 'organiza_bolao_em_andamento',
      'liberacao_prevista': '2027-03-31T23:00:00Z',
    },
  ];
  Map<String, dynamic>? pedidoAtivo;
  final chavesDeExclusao = <String>[];
  bool reciboNaResposta = true;
  int reemissoes = 0;
  final consultas = <(String, String)>[];
  final erros = <String, Object>{};

  ContaRepositorio get repositorio => ContaRepositorio((rpc, params) async {
        final e = erros.remove(rpc);
        switch (rpc) {
          case 'consultar_impedimentos_exclusao':
            if (e != null) throw e;
            return {'impedimentos': impedimentos, 'pedido_ativo': pedidoAtivo};
          case 'solicitar_exclusao':
            chavesDeExclusao.add(params['p_chave'] as String);
            expect(params['p_confirmacao'], 'EXCLUIR');
            await Future<void>.delayed(const Duration(milliseconds: 50));
            if (e != null) throw e;
            return {
              'protocolo': 'PRV-7K2M-9QXA',
              'recibo': reciboNaResposta ? 'RCB-AAAA-BBBB-CCCC' : null,
              'estado': 'agendado',
              'prazo_em': '2027-01-01T13:00:00Z',
              'liberacao_prevista': '2027-03-31T23:00:00Z',
            };
          case 'reemitir_recibo_exclusao':
            reemissoes++;
            if (e != null) throw e;
            return {
              'protocolo': 'PRV-7K2M-9QXA',
              'recibo': 'RCB-NOVO-NOVO-NOVO',
              'estado': 'agendado',
              'prazo_em': '2027-01-01T13:00:00Z',
            };
          case 'consultar_pedido_privacidade':
            consultas.add((params['p_protocolo'] as String, params['p_recibo'] as String));
            if (params['p_recibo'] != 'RCB-AAAA-BBBB-CCCC') return {'erro': 'pedido_nao_encontrado'};
            return {
              'protocolo': params['p_protocolo'],
              'estado': 'agendado',
              'prazo_em': '2027-01-01T13:00:00Z',
              'liberacao_prevista': '2027-03-31T23:00:00Z',
            };
        }
        throw StateError('RPC inesperada no teste: $rpc');
      });
}

Future<(ProviderContainer, _BancoExclusao, RepoAuthFalso)> _abrir(WidgetTester t, {bool logado = true, _BancoExclusao? banco}) async {
  final b = banco ?? _BancoExclusao();
  final auth = RepoAuthFalso();
  final c = await montarApp(
    t,
    overrides: [
      ...overridesDeConta(sessao: logado ? sessaoDeTeste() : null, conta: contaDeTeste()),
      contaRepositorioProvider.overrideWithValue(b.repositorio),
      autenticacaoRepositorioProvider.overrideWithValue(auth),
    ],
    local: _rota,
  );
  await t.pumpAndSettle();
  return (c, b, auth);
}

Future<void> _tocar(WidgetTester t, String texto) async {
  await t.ensureVisible(find.text(texto).last);
  await t.pump();
  await t.tap(find.text(texto).last);
  await t.pumpAndSettle();
}

Future<void> _confirmar(WidgetTester t) async {
  await t.ensureVisible(find.byKey(const Key('campo-confirmacao')));
  await t.enterText(find.byKey(const Key('campo-confirmacao')), 'EXCLUIR');
  await t.pump();
}

void main() {
  testWidgets('X04 sem sessão explica e manda entrar com retorno', (t) async {
    final (c, _, _) = await _abrir(t, logado: false);
    expect(rotaAtual(c), _rota);
    expect(find.textContaining('não são alcançados por este pedido'), findsOneWidget);
    expect(find.textContaining('em até 30 dias'), findsWidgets);
    expect(find.textContaining('Participante removido'), findsOneWidget);
    await _tocar(t, 'Entrar para pedir a exclusão');
    expect(rotaAtual(c), '/entrar?redirectTo=%2Fprivacidade%2Fexcluir-conta');
  });

  testWidgets('X04 com impedimento mostra a data e pede EXCLUIR', (t) async {
    await _abrir(t);
    expect(find.text('Bolão da Firma 2026'), findsOneWidget);
    expect(find.text('Você organiza este bolão em andamento'), findsOneWidget);
    expect(find.text('Liberação prevista em 31/03/2027'), findsOneWidget);
    expect(find.textContaining('Seu pedido nunca é recusado.'), findsOneWidget);
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Pedir exclusão')).onPressed, isNull);
    await t.enterText(find.byKey(const Key('campo-confirmacao')), 'excluir');
    await t.pump();
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Pedir exclusão')).onPressed, isNull);
    await _confirmar(t);
    await _tocar(t, 'Pedir exclusão');
    expect(find.text('PRV-7K2M-9QXA'), findsOneWidget);
    expect(find.text('RCB-AAAA-BBBB-CCCC'), findsOneWidget);
    expect(find.textContaining('Guarde este recibo'), findsOneWidget);
  });

  testWidgets('X04 copia o recibo', (t) async {
    String? copiado;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copiado = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await _abrir(t);
    await _confirmar(t);
    await _tocar(t, 'Pedir exclusão');
    await _tocar(t, 'Copiar');
    expect(copiado, contains('RCB-AAAA-BBBB-CCCC'));
    expect(copiado, contains('PRV-7K2M-9QXA'));
  });

  testWidgets('X04 duplo toque e nova tentativa usam a mesma chave', (t) async {
    final banco = _BancoExclusao()..erros['solicitar_exclusao'] = const SocketException('sem rede');
    await _abrir(t, banco: banco);
    await _confirmar(t);
    await t.ensureVisible(find.text('Pedir exclusão'));
    await t.pump();
    await t.tap(find.text('Pedir exclusão'));
    await t.tap(find.text('Pedir exclusão'), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(banco.chavesDeExclusao, hasLength(1), reason: 'o segundo toque não dispara outra chamada');
    expect(find.textContaining('Sem conexão'), findsOneWidget);
    await _tocar(t, 'Pedir exclusão');
    expect(banco.chavesDeExclusao, hasLength(2));
    expect(banco.chavesDeExclusao.toSet(), hasLength(1));
    expect(find.text('PRV-7K2M-9QXA'), findsOneWidget);
  });

  testWidgets('X04 login antigo pede reautenticação', (t) async {
    final banco = _BancoExclusao()
      ..erros['solicitar_exclusao'] = const PostgrestException(message: 'reautenticacao_necessaria', code: 'P0001');
    final (c, _, _) = await _abrir(t, banco: banco);
    await _confirmar(t);
    await _tocar(t, 'Pedir exclusão');
    expect(rotaAtual(c), '/entrar?reautenticar=1&redirectTo=%2Fprivacidade%2Fexcluir-conta');
  });

  testWidgets('X04 depois do pedido, Sair encerra a sessão e volta ao início', (t) async {
    final (c, _, auth) = await _abrir(t);
    await _confirmar(t);
    await _tocar(t, 'Pedir exclusão');
    await _tocar(t, 'Sair');
    expect(auth.saidas, 1);
    expect(c.read(sessaoProvider), isNull);
    // vai para `/` (A01); a splash, sem sessão e com onboarding visto, segue para /entrar
    expect(rotaAtual(c), '/entrar');
  });

  testWidgets('X04 com pedido ativo mostra o pedido em vez do formulário', (t) async {
    final banco = _BancoExclusao()
      ..pedidoAtivo = {'protocolo': 'PRV-7K2M-9QXA', 'estado': 'solicitado', 'prazo_em': '2027-01-01T13:00:00Z'};
    await _abrir(t, banco: banco);
    expect(find.text('PRV-7K2M-9QXA'), findsOneWidget);
    expect(find.text('Solicitado'), findsWidgets);
    expect(find.byKey(const Key('campo-confirmacao')), findsNothing);
    expect(find.text('Pedir exclusão'), findsNothing);
  });

  testWidgets('X04 resposta sem recibo (outra aba) oferece um recibo novo', (t) async {
    final banco = _BancoExclusao()..reciboNaResposta = false;
    await _abrir(t, banco: banco);
    await _confirmar(t);
    await _tocar(t, 'Pedir exclusão');
    expect(find.text('PRV-7K2M-9QXA'), findsOneWidget);
    expect(find.textContaining('não recebeu o recibo'), findsOneWidget);
    await _tocar(t, 'Gerar novo recibo');
    expect(banco.reemissoes, 1);
    expect(find.text('RCB-NOVO-NOVO-NOVO'), findsOneWidget);
    expect(find.textContaining('Guarde este recibo'), findsOneWidget);
  });

  testWidgets('X04 pedido ativo também gera recibo novo', (t) async {
    final banco = _BancoExclusao()
      ..pedidoAtivo = {'protocolo': 'PRV-7K2M-9QXA', 'estado': 'solicitado', 'prazo_em': '2027-01-01T13:00:00Z'};
    await _abrir(t, banco: banco);
    await _tocar(t, 'Gerar novo recibo');
    expect(find.text('RCB-NOVO-NOVO-NOVO'), findsOneWidget);
  });

  testWidgets('X04 recibo novo com login antigo pede reautenticação', (t) async {
    final banco = _BancoExclusao()
      ..pedidoAtivo = {'protocolo': 'PRV-7K2M-9QXA', 'estado': 'solicitado'}
      ..erros['reemitir_recibo_exclusao'] = const PostgrestException(message: 'reautenticacao_necessaria', code: 'P0001');
    final (c, _, _) = await _abrir(t, banco: banco);
    await _tocar(t, 'Gerar novo recibo');
    expect(rotaAtual(c), '/entrar?reautenticar=1&redirectTo=%2Fprivacidade%2Fexcluir-conta');
  });

  testWidgets('X04 consulta por protocolo e recibo', (t) async {
    final (_, banco, _) = await _abrir(t, logado: false);
    await t.ensureVisible(find.byKey(const Key('campo-protocolo')));
    await t.enterText(find.byKey(const Key('campo-protocolo')), ' prv-7k2m-9qxa ');
    await t.enterText(find.byKey(const Key('campo-recibo')), 'RCB-AAAA-BBBB-CCCC');
    await _tocar(t, 'Consultar');
    expect(banco.consultas.single, ('PRV-7K2M-9QXA', 'RCB-AAAA-BBBB-CCCC'));
    expect(find.text('Agendado'), findsOneWidget);
    expect(find.textContaining('31/03/2027'), findsWidgets);
  });

  testWidgets('X04 consulta com recibo errado avisa', (t) async {
    await _abrir(t, logado: false);
    await t.ensureVisible(find.byKey(const Key('campo-protocolo')));
    await t.enterText(find.byKey(const Key('campo-protocolo')), 'PRV-7K2M-9QXA');
    await t.enterText(find.byKey(const Key('campo-recibo')), 'RCB-ERRADO');
    await _tocar(t, 'Consultar');
    expect(find.text('Protocolo ou recibo não confere.'), findsOneWidget);
  });

  testWidgets('tela estreita (320 px) sem estouro', (t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await _abrir(t);
    expect(t.takeException(), isNull);
  });

  testWidgets('PGX-441: na reautenticação, Voltar volta para Excluir conta com EXCLUIR digitado', (t) async {
    final banco = _BancoExclusao()
      ..erros['solicitar_exclusao'] = const PostgrestException(message: 'reautenticacao_necessaria', code: 'P0001');
    final (c, _, _) = await _abrir(t, banco: banco);
    await _confirmar(t);
    await _tocar(t, 'Pedir exclusão');
    expect(find.text('Confirme seu celular'), findsOneWidget);
    await t.tap(find.byTooltip('Voltar'));
    await t.pumpAndSettle();
    expect(rotaAtual(c), _rota);
    expect(t.widget<TextField>(find.byKey(const Key('campo-confirmacao'))).controller!.text, 'EXCLUIR');
    expect(banco.chavesDeExclusao, hasLength(1), reason: 'voltar não pede de novo sozinho');
  });

  testWidgets('PGX-441: depois de reautenticar, o pedido segue sozinho', (t) async {
    final banco = _BancoExclusao()
      ..erros['solicitar_exclusao'] = const PostgrestException(message: 'reautenticacao_necessaria', code: 'P0001');
    final (c, _, _) = await _abrir(t, banco: banco);
    await _confirmar(t);
    await _tocar(t, 'Pedir exclusão');
    // o código confirmado registra a reautenticação e leva ao redirectTo com go (como a CodigoTela)
    c.read(reautenticacoesProvider.notifier).registrar();
    c.read(rotasProvider).go(_rota);
    await t.pumpAndSettle();
    expect(banco.chavesDeExclusao, hasLength(2));
    expect(find.text('PRV-7K2M-9QXA'), findsOneWidget);
  });

  testWidgets('PGX-441: link direto para a tela não dispara pedido sozinho', (t) async {
    final (_, banco, _) = await _abrir(t);
    expect(banco.chavesDeExclusao, isEmpty);
  });
}
