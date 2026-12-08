import 'package:cota_certa/funcionalidades/pagamentos/dados/modelos.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:cota_certa/nucleo/whatsapp.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../apoio/app_teste.dart';
import 'apoio_pagamentos.dart';

void main() {
  testWidgets('D01 mostra recebedor, aviso D-13.28, valor, QR e rodapé obrigatório', (t) async {
    final repo = RepoFalso(pix: pixDeTeste(nome: 'Carlos A. Silva', valorCt: 5000));
    await abrirPagamentos(t, rota: '/bolao/b1/pix/r1', repo: repo);
    await t.pumpAndSettle();

    expect(find.text('Carlos A. Silva'), findsOneWidget);
    expect(find.text('Confira no seu banco se o nome do recebedor é este antes de confirmar'), findsOneWidget);
    expect(find.text('R\$ 50,00'), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.textContaining('O Cota Certa não recebe nem guarda dinheiro'), findsOneWidget);
  });

  testWidgets('Já paguei chama informarPagamento e mostra card de confirmação', (t) async {
    final repo = RepoFalso(pix: pixDeTeste(nome: 'Carlos A. Silva', valorCt: 5000));
    final c = await abrirPagamentos(t, rota: '/bolao/b1/pix/r1', repo: repo);
    await t.pumpAndSettle();

    await t.tap(find.text('Já paguei'));
    await t.pumpAndSettle();

    expect(repo.chamadas, contains('informar:r1'));
    expect(find.textContaining('Você avisou que pagou'), findsOneWidget);
    expect(find.text('Ver meu bilhete'), findsOneWidget);
    // PGX-471: leva para Meus bilhetes, não para o Início.
    await t.tap(find.text('Ver meu bilhete'));
    await t.pumpAndSettle();
    expect(rotaAtual(c), '/bilhetes');
  });

  testWidgets('depois de falha de rede, Já paguei continua tocável e avisa quando a rede volta (PGX-464)', (t) async {
    final repo = RepoFalso(
      pix: pixDeTeste(nome: 'Carlos A. Silva', valorCt: 5000),
      erroInformar: ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao')),
    );
    await abrirPagamentos(t, rota: '/bolao/b1/pix/r1', repo: repo);
    await t.pumpAndSettle();

    await t.tap(find.text('Já paguei'));
    await t.pumpAndSettle();
    expect(find.text(mensagemDoCodigo('sem_conexao')), findsOneWidget);

    repo.erroInformar = null;
    await t.tap(find.text('Já paguei'));
    await t.pumpAndSettle();

    expect(repo.chamadas.where((c) => c == 'informar:r1'), hasLength(2));
    expect(find.textContaining('Você avisou que pagou'), findsOneWidget);
  });

  testWidgets('Já paguei recusado por pagamento na chave antiga explica e não mostra sucesso (PGX-463)', (t) async {
    final repo = RepoFalso(
      pix: pixDeTeste(nome: 'Carlos A. Silva', valorCt: 5000),
      erroInformar: ErroApp('ja_informado_chave_antiga', mensagemDoCodigo('ja_informado_chave_antiga')),
    );
    await abrirPagamentos(t, rota: '/bolao/b1/pix/r1', repo: repo);
    await t.pumpAndSettle();

    await t.tap(find.text('Já paguei'));
    await t.pumpAndSettle();

    expect(
      find.text('Você já avisou o pagamento na chave antiga. O organizador vai conferir.'),
      findsOneWidget,
    );
    expect(find.textContaining('Você avisou que pagou'), findsNothing);
  });

  testWidgets('aviso de chave pendente abre D06 antes do QR', (t) async {
    final repo = RepoFalso(
      pix: pixDeTeste(
        avisoChave: AvisoChavePendente(
          versaoId: 'v2',
          mascaraAnterior: '(11) *****-4321',
          mascaraNova: 'c***@email.com',
          alteradaEm: DateTime.utc(2026, 12, 28, 17, 20),
        ),
      ),
    );
    await abrirPagamentos(t, rota: '/bolao/b1/pix/r1', repo: repo);
    await t.pumpAndSettle();

    expect(find.text('A chave Pix mudou'), findsOneWidget);
    expect(find.byType(QrImageView), findsNothing);
  });

  testWidgets('PGX-469: alerta dentro do Pix tem as mesmas opções antifraude da D06', (t) async {
    final abertos = <Uri>[];
    final repo = RepoFalso(
      pix: pixDeTeste(
        avisoChave: AvisoChavePendente(
          versaoId: 'v2',
          mascaraAnterior: '(11) *****-4321',
          mascaraNova: 'c***@email.com',
          alteradaEm: DateTime.utc(2026, 12, 28, 17, 20),
        ),
      ),
    );
    final c = await abrirPagamentos(
      t,
      rota: '/bolao/b1/pix/r1',
      repo: repo,
      extras: [
        abrirLinkExternoProvider.overrideWithValue((uri) async {
          abertos.add(uri);
          return true;
        }),
      ],
    );
    await t.pumpAndSettle();

    expect(find.text('Troca registrada em 28/12 14:20'), findsOneWidget);
    expect(find.textContaining('Alterada em'), findsNothing);
    await t.tap(find.text('Confirmar com o organizador no WhatsApp'));
    await t.pumpAndSettle();
    expect(abertos.single.host, 'wa.me');
    expect(Uri.decodeComponent(abertos.single.query), contains('c***@email.com'));

    await t.tap(find.text('Algo estranho? Denunciar'));
    await t.pumpAndSettle();
    expect(rotaAtual(c), startsWith('/bolao/b1/denuncia'));
  });

  testWidgets('erro reserva_nao_ativa mostra reserva vencida', (t) async {
    final repo = RepoFalso(
      erroPix: const ErroApp('reserva_nao_ativa', 'Sua reserva de 48h venceu e a cota voltou para o bolão.'),
    );
    await abrirPagamentos(t, rota: '/bolao/b1/pix/r1', repo: repo);
    await t.pumpAndSettle();

    expect(find.textContaining('Sua reserva de 48h venceu'), findsOneWidget);
    expect(find.text('Reservar novamente'), findsOneWidget);
  });
}
