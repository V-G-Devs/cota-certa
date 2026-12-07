// F16.11: D02 — Pix automático (beta AbacatePay), confirmado em tempo real pelo Broadcast.
import 'package:cota_certa/funcionalidades/pagamentos/dados/modelos.dart';
import 'package:cota_certa/funcionalidades/pagamentos/telas/tela_pix_automatico.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:cota_certa/nucleo/relogio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'apoio_pagamentos.dart';

const _aviso = 'Confira no seu banco se o nome do recebedor é este antes de confirmar';
final _agora = DateTime.utc(2026, 12, 29, 12);

PixCota _auto({String estado = 'aguardando'}) => pixDeTeste(
  modo: 'automatico',
  txid: '',
  mascara: '',
  brCode: '00020101021226ABACATEPAYPIX',
  valorCt: 5000,
  estado: estado,
  expiraEm: _agora.add(const Duration(minutes: 30)),
  avisoRecebedor: _aviso,
);

Future<void> _abrir(WidgetTester t, RepoFalso repo) async {
  await abrirPagamentos(
    t,
    rota: '/bolao/b1/pix/r1',
    repo: repo,
    extras: [agoraProvider.overrideWithValue(() => _agora)],
  );
  await t.pumpAndSettle();
}

void main() {
  testWidgets('D02 abre no lugar da D01 quando o modo é automático', (t) async {
    await _abrir(t, RepoFalso(pix: _auto()));
    expect(find.byType(TelaPixAutomatico), findsOneWidget);
    expect(find.text('Automático'), findsOneWidget);
    expect(find.text('R\$ 50,00'), findsOneWidget);
    expect(find.text('Para: Carlos A. Silva via AbacatePay'), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.text('Copiar Pix copia e cola'), findsOneWidget);
    expect(find.text('Esperando seu Pix…'), findsOneWidget);
    expect(find.textContaining('30:00'), findsOneWidget);
  });

  testWidgets('D02 mostra o aviso do nome do recebedor', (t) async {
    await _abrir(t, RepoFalso(pix: _auto()));
    expect(find.text(_aviso), findsOneWidget);
  });

  testWidgets('D02 não tem botão Já paguei', (t) async {
    await _abrir(t, RepoFalso(pix: _auto()));
    expect(find.text('Já paguei'), findsNothing);
  });

  testWidgets('D02 muda para confirmado quando chega o Broadcast', (t) async {
    final repo = RepoFalso(pix: _auto());
    await _abrir(t, repo);
    expect(find.textContaining('confirmado às'), findsNothing);

    repo.estadoPagamento = EstadoPagamento(estado: 'confirmado', confirmadoEm: DateTime.utc(2026, 12, 29, 15, 7));
    repo.mudancas.add('p1');
    await t.pumpAndSettle();
    expect(find.text('Pix recebido na conta do organizador · confirmado às 12:07'), findsOneWidget);
    expect(find.byType(QrImageView), findsNothing);
  });

  testWidgets('D02 passa a Verificando pagamento depois de 2 min sem confirmação', (t) async {
    final repo = RepoFalso(pix: _auto());
    await _abrir(t, repo);
    await t.pump(const Duration(minutes: 2, seconds: 1));
    expect(find.text('Verificando pagamento…'), findsOneWidget);
    expect(repo.chamadas.where((c) => c == 'estadoPagamento:r1').length, greaterThan(1), reason: 'relê sem Broadcast');
  });

  testWidgets('D02 com Pix fora do prazo não mostra cota confirmada nem bilhete', (t) async {
    final repo = RepoFalso(pix: _auto());
    await _abrir(t, repo);
    repo.estadoPagamento = EstadoPagamento(
      estado: 'confirmado',
      confirmadoEm: DateTime.utc(2026, 12, 29, 15, 7),
      alocado: false,
      devolucaoPendente: true,
    );
    repo.mudancas.add('p1');
    await t.pumpAndSettle();
    expect(find.textContaining('confirmado às'), findsNothing);
    expect(find.text('Ver meu bilhete'), findsNothing);
    expect(
      find.text('Seu Pix chegou depois do prazo e não entrou no jogo. O organizador vai devolver pelo banco.'),
      findsOneWidget,
    );
  });

  for (final codigo in ['conexao_inativa', 'abacatepay_indisponivel']) {
    testWidgets('erro $codigo pede para falar com o organizador', (t) async {
      await _abrir(t, RepoFalso(erroPix: ErroApp(codigo, mensagemDoCodigo(codigo))));
      expect(find.text('Não foi possível gerar o Pix agora. Fale com o organizador.'), findsOneWidget);
    });
  }
}
