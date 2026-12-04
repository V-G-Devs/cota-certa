// F14.10: mensagens prontas de WhatsApp dos marcos, CardMensagemPronta e integração em A06.
import 'package:cota_certa/funcionalidades/avisos/telas/card_mensagem_pronta.dart';
import 'package:cota_certa/funcionalidades/avisos/textos_whatsapp.dart';
import 'package:cota_certa/funcionalidades/painel/estado/painel_providers.dart';
import 'package:cota_certa/nucleo/relogio.dart';
import 'package:cota_certa/nucleo/tema.dart';
import 'package:cota_certa/nucleo/whatsapp.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../apoio/app_teste.dart';
import '../painel/a06_test.dart';

void main() {
  group('textos_whatsapp (unitário)', () {
    test('texto de aviso de fechamento usa HH:mm no fuso de São Paulo', () {
      expect(
        textoAvisoFechamento(
          nomeBolao: 'Bolão da Firma',
          conciliacaoAte: DateTime.utc(2026, 12, 30, 23, 0), // 20:00 BRT
          link: 'https://cotacerta.app/b/FIRMA26',
        ),
        'O Bolão da Firma fechou! Os jogos já foram montados. Vou confirmar os pagamentos até 20:00; só entra quem estiver confirmado. Acompanhe: https://cotacerta.app/b/FIRMA26.',
      );
    });

    test('texto da lista selada', () {
      expect(
        textoListaSelada(
          nomeBolao: 'Bolão da Firma',
          jogos: 12,
          cotas: 36,
          totalCt: 90000,
          codigoPublico: 'C028-3EBE',
          link: 'https://cotacerta.app/b/FIRMA26',
        ),
        'Lista selada no Bolão da Firma! Montamos 12 jogos com as 36 cotas pagas (R\$ 900,00). Código público: C028-3EBE. Confira os jogos e a semente: https://cotacerta.app/b/FIRMA26.',
      );
    });

    test('dezenas do resultado com dois dígitos', () {
      expect(
        textoResultado(
          nomeBolao: 'Bolão da Firma',
          dezenas: [4, 10, 17, 29, 44, 55],
          jogos: 150,
          resumoFaixas: '1 quina e 3 quadras',
          link: 'L',
        ),
        'Saiu o resultado do Bolão da Firma! Dezenas: 04 10 17 29 44 55. Conferimos os 150 jogos: 1 quina e 3 quadras. Veja todos os detalhes no app: L.',
      );
    });

    test('texto para pedir chave Pix do prêmio', () {
      expect(
        textoPedirChavePremio(
          nomeParticipante: 'Ana',
          nomeBolao: 'Bolão da Firma',
          link: 'https://cotacerta.app/bolao/b1/meu-premio',
        ),
        'Oi Ana, o Bolão da Firma foi premiado e sua parte está pronta para repasse. Cadastre sua chave Pix no Cota Certa para eu fazer o Pix: https://cotacerta.app/bolao/b1/meu-premio.',
      );
    });

    test('marco por estado', () {
      expect(textoDoMarco(const DadosMarco(estado: 'aberto', nomeBolao: 'X', link: 'L')), isNull);
      expect(textoDoMarco(const DadosMarco(estado: 'rascunho', nomeBolao: 'X', link: 'L')), isNull);
      expect(textoDoMarco(const DadosMarco(estado: 'cancelado', nomeBolao: 'X', link: 'L')), isNull);

      expect(
        textoDoMarco(
          DadosMarco(
            estado: 'fechado',
            nomeBolao: 'X',
            link: 'L',
            conciliacaoAte: DateTime.utc(2026, 12, 30, 23),
          ),
        ),
        startsWith('O X fechou!'),
      );

      for (final estado in ['montado', 'registrado']) {
        expect(
          textoDoMarco(
            DadosMarco(
              estado: estado,
              nomeBolao: 'X',
              link: 'L',
              jogos: 10,
              cotasPagas: 20,
              totalPagoCt: 50000,
              codigoPublico: 'ABCD-1234',
            ),
          ),
          startsWith('Lista selada no X!'),
          reason: estado,
        );
      }

      for (final estado in ['sorteado', 'rateado', 'encerrado']) {
        expect(
          textoDoMarco(
            DadosMarco(
              estado: estado,
              nomeBolao: 'X',
              link: 'L',
              jogos: 10,
              dezenasSorteadas: const [1, 2, 3, 4, 5, 6],
              resumoFaixas: '1 quadra',
            ),
          ),
          startsWith('Saiu o resultado do X!'),
          reason: estado,
        );
      }
    });
  });

  group('CardMensagemPronta (widget)', () {
    testWidgets('mostra o texto e aciona WhatsApp (wa.me) e Copiar texto', (t) async {
      Uri? aberto;
      String? copiado;
      const texto = 'O Bolão fechou! Acompanhe: https://cotacerta.app/b/XYZ.';

      await t.pumpWidget(
        MaterialApp(
          theme: temaCotaCerta(),
          home: Scaffold(
            body: CardMensagemPronta(
              texto: texto,
              abrirUrl: (uri) async {
                aberto = uri;
                return true;
              },
              copiarTexto: (valor) async {
                copiado = valor;
              },
            ),
          ),
        ),
      );

      expect(find.text(texto), findsOneWidget);
      await t.tap(find.text('Enviar no WhatsApp'));
      await t.pumpAndSettle();
      expect(aberto, linkWhatsApp(texto));

      await t.tap(find.text('Copiar texto'));
      await t.pumpAndSettle();
      expect(copiado, texto);
    });
  });

  group('A06 com CardMensagemPronta (widget)', () {
    Map<String, dynamic> painelFechado({String papel = 'organizador'}) {
      final json = painelJson(papel: papel, pagas: 20, livres: 20, totalPagoCt: 50000);
      (json['bolao'] as Map<String, dynamic>)['estado'] = 'fechado';
      return json;
    }

    testWidgets('organizador vê o cartão de mensagem pronta quando bolão está fechado', (t) async {
      t.view.physicalSize = const Size(1080, 2400);
      t.view.devicePixelRatio = 2.5;
      addTearDown(t.view.reset);

      await montarApp(
        t,
        overrides: [
          ...overridesDeConta(sessao: sessaoDeTeste(), conta: contaDeTeste()),
          painelRepositorioProvider.overrideWithValue(PainelFalso(painelFechado())),
          agoraProvider.overrideWithValue(() => DateTime.utc(2026, 12, 30, 21, 30)),
        ],
        local: '/bolao/b1',
      );
      await t.pumpAndSettle();

      expect(find.byType(CardMensagemPronta), findsOneWidget);
      expect(find.textContaining('O Bolão da Firma 2026 fechou!'), findsOneWidget);
      expect(find.text('Enviar no WhatsApp'), findsOneWidget);
      expect(find.text('Copiar texto'), findsOneWidget);
    });

    testWidgets('co-organizador não vê o cartão de mensagem pronta', (t) async {
      t.view.physicalSize = const Size(1080, 2400);
      t.view.devicePixelRatio = 2.5;
      addTearDown(t.view.reset);

      await montarApp(
        t,
        overrides: [
          ...overridesDeConta(sessao: sessaoDeTeste(), conta: contaDeTeste()),
          painelRepositorioProvider.overrideWithValue(PainelFalso(painelFechado(papel: 'coorganizador'))),
          agoraProvider.overrideWithValue(() => DateTime.utc(2026, 12, 30, 21, 30)),
        ],
        local: '/bolao/b1',
      );
      await t.pumpAndSettle();

      expect(find.byType(CardMensagemPronta), findsNothing);
    });
  });
}
