import 'dart:io';

import 'package:cota_certa/funcionalidades/convite/textos_convite.dart';
import 'package:cota_certa/funcionalidades/fechamento/dados/fechamento_repositorio.dart';
import 'package:cota_certa/funcionalidades/fechamento/dados/modelos.dart';
import 'package:cota_certa/funcionalidades/fechamento/estado/fechamento_providers.dart';
import 'package:cota_certa/funcionalidades/fechamento/telas/tela_lista_selada.dart';
import 'package:cota_certa/funcionalidades/numeros/dados/numeros_repositorio.dart';
import 'package:cota_certa/funcionalidades/numeros/estado/numeros_providers.dart';
import 'package:cota_certa/funcionalidades/numeros/telas/tela_sugerir.dart';
import 'package:cota_certa/funcionalidades/painel/estado/painel_providers.dart';
import 'package:cota_certa/funcionalidades/painel/telas/a06_painel_tela.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:cota_certa/nucleo/tema.dart';
import 'package:cota_certa/funcionalidades/auth/estado/sessao.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../apoio/app_teste.dart';

class _RepoSeladaFalso extends FechamentoRepositorio {
  _RepoSeladaFalso(this.selada) : super((_, _) async => <String, dynamic>{});

  final ListaSelada selada;

  @override
  Future<ListaSelada> lerListaSelada(String bolaoId) async => selada;
}

ListaSelada _selada({
  String origem = 'automatico',
  DateTime? seladaEm,
}) =>
    ListaSelada(
      listaId: 'l1',
      nomeBolao: 'Firma 26',
      codigoPublico: 'A3F9-77C2',
      hash: 'a3f977c200000000000000000000000000000000000000000000000000000000',
      // 22:00 BRT = 01:00 UTC do dia 31/12
      seladaEm: seladaEm ?? DateTime.utc(2026, 12, 31, 1, 0),
      origem: origem,
      sementeHex: '000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f',
      jogos: const [
        JogoSelado(ordem: 1, dezenas: [6, 10, 17, 23, 41, 58], custoCt: 600, origem: 'ranking'),
        JogoSelado(ordem: 2, dezenas: [3, 10, 17, 29, 44, 51], custoCt: 600, origem: 'ranking'),
      ],
      custoCt: 1200,
      sobraCt: 0,
    );

void main() {
  group('TelaListaSelada (E03)', () {
    test('textoAvisoSelo produz a mensagem exata do contrato', () {
      expect(
        textoAvisoSelo('Firma 26', 'A3F9-77C2', 150),
        'Os jogos do bolão Firma 26 estão selados: 150 jogos, código A3F9-77C2. Confira no Cota Certa.',
      );
    });

    testWidgets('origem automatico mostra Selado automaticamente às 22:00 e avisa no WhatsApp', (t) async {
      String? textoCompartilhado;
      final router = GoRouter(
        initialLocation: '/bolao/b1/selado',
        routes: [
          GoRoute(
            path: '/bolao/:id/selado',
            builder: (_, st) => TelaListaSelada(bolaoId: st.pathParameters['id']!),
          ),
          GoRoute(
            path: '/bolao/:id/registro/volante',
            builder: (_, _) => const Scaffold(body: Text('FOLHA_E04')),
          ),
          GoRoute(
            path: '/bolao/:id/transparencia',
            builder: (_, _) => const Scaffold(body: Text('TRANSPARENCIA_F04')),
          ),
          GoRoute(
            path: '/bolao/:id',
            builder: (_, _) => const Scaffold(body: Text('PAINEL')),
          ),
        ],
      );

      await t.pumpWidget(
        ProviderScope(
          overrides: [
            sessaoProvider.overrideWith(() => SessaoFixa(sessaoDeTeste())),
            
            fechamentoRepositorioProvider.overrideWithValue(_RepoSeladaFalso(_selada())),
            compartilharWhatsAppProvider.overrideWithValue((texto) async {
              textoCompartilhado = texto;
            }),
          ],
          child: MaterialApp.router(theme: temaCotaCerta(), routerConfig: router),
        ),
      );
      await t.pumpAndSettle();

      expect(find.text('A3F9-77C2'), findsOneWidget);
      expect(find.text('Selado automaticamente às 22:00'), findsOneWidget);
      expect(
        find.text('Ninguém, nem o organizador, troca um jogo sem que todos vejam.'),
        findsOneWidget,
      );

      await t.tap(find.widgetWithText(FilledButton, 'Avisar o grupo no WhatsApp'));
      await t.pumpAndSettle();
      expect(
        textoCompartilhado,
        'Os jogos do bolão Firma 26 estão selados: 2 jogos, código A3F9-77C2. Confira no Cota Certa.',
      );
    });

    testWidgets('origem manual mostra Selado por você às 20:04', (t) async {
      final router = GoRouter(
        initialLocation: '/bolao/b1/selado',
        routes: [
          GoRoute(
            path: '/bolao/:id/selado',
            builder: (_, st) => TelaListaSelada(bolaoId: st.pathParameters['id']!),
          ),
        ],
      );

      await t.pumpWidget(
        ProviderScope(
          overrides: [
            sessaoProvider.overrideWith(() => SessaoFixa(sessaoDeTeste())),
            
            fechamentoRepositorioProvider.overrideWithValue(
              _RepoSeladaFalso(
                _selada(origem: 'manual', seladaEm: DateTime.utc(2026, 12, 30, 23, 4)),
              ),
            ),
          ],
          child: MaterialApp.router(theme: temaCotaCerta(), routerConfig: router),
        ),
      );
      await t.pumpAndSettle();

      expect(find.text('Selado por você às 20:04'), findsOneWidget);
    });

    testWidgets('E01 em estado fechado mostra O bolão já fechou sem botões de salvar', (t) async {
      final repo = NumerosRepositorio((_, _) async => {
        'pessoas_que_sugeriram': 5,
        'total_dezenas': 25,
        'pode_alterar_ate': '2026-12-30T21:00:00Z',
        'modo': 'sugestoes',
        'minha': null,
        'posso_sugerir': false,
        'ranking': [
          {'dezena': 10, 'votos': 4},
        ],
      });
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            sessaoProvider.overrideWith(() => SessaoFixa(sessaoDeTeste())),
            numerosRepositorioProvider.overrideWithValue(repo)],
          child: MaterialApp(theme: temaCotaCerta(), home: const TelaSugerir(bolaoId: 'b1')),
        ),
      );
      await t.pumpAndSettle();

      expect(find.text('O bolão já fechou'), findsOneWidget);
      expect(find.text('Salvar minhas dezenas'), findsNothing);
    });

    testWidgets('A06 mostra Fechar e montar jogos a partir de fecha_em', (t) async {
      final fechaEm = DateTime.utc(2026, 12, 30, 21, 0);
      final painel = PainelBolao(
        id: 'b1',
        nome: 'Firma 26',
        estado: 'aberto',
        codigo: 'FIRMA26',
        cotaCt: 2500,
        totalCotas: 40,
        maxPorPessoa: 4,
        fechaEm: fechaEm,
        concursoNome: 'Mega da Virada 2026',
        sorteioPrevistoEm: DateTime.utc(2026, 12, 31, 23, 0),
        papel: 'organizador',
        pagas: 36,
        reservadas: 2,
        livres: 2,
        totalPagoCt: 90000,
        etapas: const [],
        pendencias: const [],
      );
      final router = GoRouter(
        initialLocation: '/bolao/b1',
        routes: [
          GoRoute(
            path: '/bolao/:id',
            builder: (_, st) => A06PainelTela(bolaoId: st.pathParameters['id']!),
          ),
          GoRoute(
            path: '/bolao/:id/fechamento',
            builder: (_, _) => const Scaffold(body: Text('TELA_FECHAMENTO')),
          ),
        ],
      );

      await t.pumpWidget(
        ProviderScope(
          overrides: [
            sessaoProvider.overrideWith(() => SessaoFixa(sessaoDeTeste())),
            
            painelProvider('b1').overrideWith((_) async => painel),
            painelAgoraProvider.overrideWithValue(fechaEm),
            fechamentoRepositorioProvider.overrideWithValue(_RepoSeladaFalso(_selada())),
          ],
          child: MaterialApp.router(theme: temaCotaCerta(), routerConfig: router),
        ),
      );
      await t.pumpAndSettle();

      expect(find.widgetWithText(FilledButton, 'Fechar e montar jogos'), findsOneWidget);
    });

    test('todo código lançado pelas migrations da F08 está no catálogo de erros', () {
      final arquivos = Directory('../supabase/migrations')
          .listSync()
          .whereType<File>()
          .where((f) => RegExp(r'^08\d\d_.*\.sql$').hasMatch(f.uri.pathSegments.last));
      expect(arquivos, isNotEmpty);
      final codigos = {
        for (final f in arquivos)
          for (final m in RegExp(r"falhar\('([a-z0-9_]+)'").allMatches(f.readAsStringSync()))
            m.group(1)!,
      };
      for (final c in codigos) {
        expect(codigoConhecido(c), isTrue, reason: 'falta no catálogo: $c');
      }
    });
  });
}
