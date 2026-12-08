// C02 convite público (sem login): contagens sem nomes, estados, erro, rota pública e modal.
import 'package:cota_certa/funcionalidades/convite/dados/convite_repositorio.dart';
import 'package:cota_certa/funcionalidades/inicio/telas/entrar_com_codigo.dart';
import 'package:cota_certa/nucleo/relogio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../apoio/app_teste.dart';
import 'apoio_convite.dart';

Future<ProviderContainer> abrirConvite(
  WidgetTester t,
  ConviteFalso repo, {
  String rota = '/b/FIRMA7KQ2',
  bool logado = false,
}) async {
  t.view.physicalSize = const Size(1080, 2400);
  t.view.devicePixelRatio = 2.5;
  addTearDown(t.view.reset);
  final c = await montarApp(
    t,
    overrides: [
      ...overridesDeConta(sessao: logado ? sessaoDeTeste() : null, conta: logado ? contaDeTeste() : null),
      conviteRepositorioProvider.overrideWithValue(repo),
      agoraProvider.overrideWithValue(() => DateTime.utc(2026, 12, 26, 13)),
    ],
    local: rota,
  );
  await t.pumpAndSettle();
  return c;
}

void main() {
  testWidgets('C02 visitante vê contagem e não vê nomes', (t) async {
    final repo = ConviteFalso(resumo: resumoAberto(reservadas: 22));
    final c = await abrirConvite(t, repo);
    expect(rotaAtual(c), '/b/FIRMA7KQ2', reason: 'rota pública: sem login não vai para /entrar');
    expect(repo.chamadas, ['obter:FIRMA7KQ2']);
    expect(find.text('Convite'), findsOneWidget);
    expect(find.text('Bolão da Firma 2026'), findsOneWidget);
    expect(find.text('Já estão dentro: 22 pessoas'), findsOneWidget);
    expect(find.text('Quero participar'), findsOneWidget);
    expect(find.textContaining('R\$ 25,00'), findsWidgets);
    expect(find.textContaining('18 cotas restantes'), findsOneWidget);
    expect(find.textContaining('Carlos A.'), findsOneWidget);
    expect(find.text('celular verificado'), findsOneWidget);
    expect(find.text('O Cota Certa não recebe dinheiro nem registra apostas.'), findsOneWidget);
    expect(find.text('Só participe se conhecer quem organiza.'), findsOneWidget);
    expect(find.textContaining('Fecha em 4 dias'), findsOneWidget);
  });

  testWidgets('C02 vazio convida a ser o primeiro', (t) async {
    await abrirConvite(t, ConviteFalso(resumo: resumoAberto()));
    expect(find.text('Seja o primeiro a reservar'), findsOneWidget);
  });

  testWidgets('C02 Quero participar leva a reservar', (t) async {
    final c = await abrirConvite(t, ConviteFalso(resumo: resumoAberto(reservadas: 2)));
    await t.tap(find.text('Quero participar'));
    await t.pumpAndSettle();
    expect(rotaAtual(c), '/b/FIRMA7KQ2/reservar');
  });

  testWidgets('C02 revogado mostra Link expirado', (t) async {
    await abrirConvite(t, ConviteFalso(resumo: const ResumoConvite(situacao: SituacaoConvite.revogado)));
    expect(find.text('Link expirado — peça o link novo ao organizador.'), findsOneWidget);
    expect(find.text('Quero participar'), findsNothing);
  });

  testWidgets('C02 código inexistente', (t) async {
    await abrirConvite(t, ConviteFalso(resumo: const ResumoConvite(situacao: SituacaoConvite.inexistente)));
    expect(find.text('Código não encontrado.'), findsOneWidget);
    expect(find.text('Quero participar'), findsNothing);
  });

  testWidgets('C02 cancelado mostra o estado sem botão (L-23)', (t) async {
    await abrirConvite(t, ConviteFalso(resumo: resumoNaoAberto('cancelado')));
    expect(find.text('Este bolão foi cancelado.'), findsOneWidget);
    expect(find.text('Quero participar'), findsNothing);
  });

  testWidgets('C02 fechado mostra quando fechou sem botão', (t) async {
    await abrirConvite(t, ConviteFalso(resumo: resumoNaoAberto('fechado')));
    expect(find.text('Reservas fechadas em 30/12 18:00.'), findsOneWidget);
    expect(find.text('Quero participar'), findsNothing);
  });

  testWidgets('C02 sem internet oferece tentar de novo', (t) async {
    final repo = ConviteFalso(erro: erroSemConexao);
    await abrirConvite(t, repo);
    expect(find.text('Sem internet para carregar este convite'), findsOneWidget);
    repo
      ..erro = null
      ..resumo = resumoAberto(reservadas: 3);
    await t.tap(find.text('Tentar novamente'));
    await t.pumpAndSettle();
    expect(find.text('Já estão dentro: 3 pessoas'), findsOneWidget);
  });

  testWidgets('C02 quem já participa vê o banner', (t) async {
    await abrirConvite(
      t,
      ConviteFalso(
        resumo: resumoAberto(reservadas: 5, minha: {
          'papel': 'participante',
          'cotas': 2,
          'reserva_ativa_id': 'r1',
          'fila': null,
          'aceite_versao': 1,
          'reaceite_pendente': false,
        }),
      ),
      logado: true,
    );
    expect(find.text('Você já está neste bolão'), findsOneWidget);
  });

  Map<String, dynamic> minhaCom(int cotas) => {
    'papel': 'participante',
    'cotas': cotas,
    'reserva_ativa_id': 'r1',
    'fila': null,
    'aceite_versao': 1,
    'reaceite_pendente': false,
  };

  testWidgets('PGX-471: quem já participa vê "Ver minha reserva" e "Reservar mais cotas"', (t) async {
    await abrirConvite(t, ConviteFalso(resumo: resumoAberto(reservadas: 5, minha: minhaCom(2))), logado: true);
    expect(find.text('Quero participar'), findsNothing);
    expect(find.text('Reservar mais cotas'), findsOneWidget);
    expect(find.text('Ver minha reserva'), findsOneWidget);
  });

  testWidgets('PGX-471: quem já tem o máximo de cotas não vê botão de reservar', (t) async {
    await abrirConvite(t, ConviteFalso(resumo: resumoAberto(reservadas: 5, minha: minhaCom(4))), logado: true);
    expect(find.text('Quero participar'), findsNothing);
    expect(find.text('Reservar mais cotas'), findsNothing);
    expect(find.text('Ver minha reserva'), findsOneWidget);
  });

  testWidgets('C02 recarrega a cada 30 s', (t) async {
    final repo = ConviteFalso(resumo: resumoAberto(reservadas: 1));
    await abrirConvite(t, repo);
    repo.resumo = resumoAberto(reservadas: 7);
    await t.pump(const Duration(seconds: 31));
    await t.pumpAndSettle();
    expect(find.text('Já estão dentro: 7 pessoas'), findsOneWidget);
  });

  testWidgets('Modal Entrar com código normaliza e navega', (t) async {
    final c = await abrirConvite(t, ConviteFalso(resumo: resumoAberto()), rota: '/inicio', logado: true);
    mostrarEntrarComCodigo(t.element(find.byType(Scaffold).first));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('campo-codigo-convite')), ' firma7kq2 ');
    await t.pump();
    await t.tap(find.widgetWithText(FilledButton, 'Entrar'));
    await t.pumpAndSettle();
    expect(rotaAtual(c), '/b/FIRMA7KQ2');
  });
}
