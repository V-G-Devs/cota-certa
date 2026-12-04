import 'package:cota_certa/funcionalidades/devolucoes/telas/tela_devolucoes.dart';
import 'package:cota_certa/funcionalidades/fechamento/dados/devolucoes_repositorio.dart';
import 'package:cota_certa/funcionalidades/fechamento/dados/modelos.dart';
import 'package:cota_certa/funcionalidades/fechamento/estado/fechamento_providers.dart';
import 'package:cota_certa/funcionalidades/inicio/estado/meus_boloes.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:cota_certa/nucleo/tema.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../apoio/app_teste.dart';

class _RepoDevolucoesFalso implements DevolucoesRepositorio {
  _RepoDevolucoesFalso({required this.lista, this.erroRegistrar});

  List<Devolucao> lista;
  Object? erroRegistrar;
  int? ultimoValorRegistrado;
  String? ultimoAjusteRegistrado;
  final List<String> chaves = [];
  int falhasDeRede = 0;

  @override
  Future<List<Devolucao>> ler(String bolaoId) async => lista;

  @override
  Future<void> registrar(String ajusteId, int valorCt, String chave) async {
    ultimoAjusteRegistrado = ajusteId;
    ultimoValorRegistrado = valorCt;
    chaves.add(chave);
    if (falhasDeRede > 0) {
      falhasDeRede--;
      throw const ErroApp('sem_conexao', 'Sem conexão.');
    }
    if (erroRegistrar != null) throw erroRegistrar!;
  }
}

Widget _appX15(_RepoDevolucoesFalso repo) {
  return ProviderScope(
    overrides: [
      ...overridesDeConta(sessao: sessaoDeTeste(), conta: contaDeTeste()),
      meusBoloesProvider.overrideWith((_) async => [
        BolaoResumo(
          bolaoId: 'b1',
          nome: 'Bolão da Firma',
          estado: 'fechado',
          papel: 'organizador',
          concursoNome: 'Mega da Virada 2026',
          sorteioPrevistoEm: DateTime.utc(2026, 12, 31),
        ),
      ]),
      devolucoesRepositorioProvider.overrideWithValue(repo),
      fechamentoConectadoProvider.overrideWithValue(true),
    ],
    child: MaterialApp(
      theme: temaCotaCerta(),
      home: const TelaDevolucoes(bolaoId: 'b1'),
    ),
  );
}

void main() {
  group('TelaDevolucoes (X15 mínima)', () {
    testWidgets('lista vazia mostra Nenhuma devolução pendente', (t) async {
      final repo = _RepoDevolucoesFalso(lista: const []);
      await t.pumpWidget(_appX15(repo));
      await t.pumpAndSettle();

      expect(find.text('Nenhuma devolução pendente'), findsOneWidget);
    });

    testWidgets('valor acima do devido mostra erro traduzido de valor_acima_do_devido', (t) async {
      final repo = _RepoDevolucoesFalso(
        lista: const [
          Devolucao(
            ajusteId: 'aj-1',
            cotaNumero: 7,
            titularNomeCurto: 'Ana Silva',
            tipo: 'devolucao_fora_do_jogo',
            valorDevidoCt: 2500,
            valorDevolvidoCt: 0,
            estado: 'pendente',
          ),
        ],
        erroRegistrar: ErroApp('valor_acima_do_devido', mensagemDoCodigo('valor_acima_do_devido')),
      );

      await t.pumpWidget(_appX15(repo));
      await t.pumpAndSettle();

      expect(find.text('Ana Silva'), findsOneWidget);
      expect(find.textContaining('R\$ 25,00'), findsWidgets);

      await t.enterText(find.byType(TextField).first, '30,00');
      await t.tap(find.widgetWithText(FilledButton, 'Registrar devolução'));
      await t.pumpAndSettle();

      expect(repo.ultimoAjusteRegistrado, 'aj-1');
      expect(repo.ultimoValorRegistrado, 3000);
      expect(find.text(mensagemDoCodigo('valor_acima_do_devido')), findsOneWidget);
    });
  
    testWidgets('repetir a devolução depois de falha de rede reenvia a mesma chave', (t) async {
      final repo = _RepoDevolucoesFalso(
        lista: const [
          Devolucao(
            ajusteId: 'aj-1',
            cotaNumero: 7,
            titularNomeCurto: 'Ana Silva',
            tipo: 'devolucao_cancelamento',
            valorDevidoCt: 2500,
            valorDevolvidoCt: 0,
            estado: 'pendente',
          ),
        ],
      )..falhasDeRede = 1;
      await t.pumpWidget(_appX15(repo));
      await t.pumpAndSettle();

      await t.enterText(find.byType(TextField).first, '25,00');
      await t.tap(find.widgetWithText(FilledButton, 'Registrar devolução'));
      await t.pumpAndSettle();
      expect(find.text('Sem conexão.'), findsOneWidget);
      await t.tap(find.widgetWithText(FilledButton, 'Registrar devolução'));
      await t.pumpAndSettle();

      expect(repo.chaves, hasLength(2));
      expect(repo.chaves[1], repo.chaves[0], reason: 'o servidor deduplica pela chave');
    });
});
}
