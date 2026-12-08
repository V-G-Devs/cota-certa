import 'package:cota_certa/nucleo/componentes.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:cota_certa/nucleo/tema.dart';
import 'package:cota_certa/painel/resultado/painel_resultado_repositorio.dart';
import 'package:cota_certa/painel/resultado/tela_x09_resultado.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _RepositorioFalso extends PainelResultadoRepositorio {
  _RepositorioFalso({
    required this.versoes,
    this.aoConfirmar,
    this.aoPropor,
  }) : super.paraTeste();

  List<VersaoResultado> versoes;
  final Future<VersaoResultado> Function(
    String resultadoId,
    List<int> dezenas,
    Map<String, dynamic> faixas,
    String? chave,
  )? aoConfirmar;
  final Future<VersaoResultado> Function(
    String concursoId,
    List<int> dezenas,
    Map<String, dynamic> faixas,
    String? motivoDivergencia,
  )? aoPropor;

  @override
  Future<List<VersaoResultado>> listar(String concursoId) async => versoes;

  @override
  Future<VersaoResultado> propor(
    String concursoId,
    List<int> dezenas,
    Map<String, dynamic> faixas, {
    String? motivoDivergencia,
  }) async {
    if (aoPropor != null) {
      return aoPropor!(concursoId, dezenas, faixas, motivoDivergencia);
    }
    return VersaoResultado(
      id: 'r-novo',
      versao: versoes.length + 1,
      estado: 'provisorio',
      origem: 'manual',
      faixas: faixas,
      criadoEm: DateTime.utc(2026, 12, 31, 23, 5),
      confirmacoes: 1,
      confirmadoPeloOperador: true,
      dezenas: dezenas,
    );
  }

  @override
  Future<VersaoResultado> confirmar(
    String resultadoId,
    List<int> dezenas,
    Map<String, dynamic> faixas, {
    String? chave,
  }) async {
    if (aoConfirmar != null) {
      return aoConfirmar!(resultadoId, dezenas, faixas, chave);
    }
    return VersaoResultado(
      id: resultadoId,
      versao: 1,
      estado: 'oficial',
      origem: 'manual',
      faixas: faixas,
      criadoEm: DateTime.utc(2026, 12, 31, 23, 5),
      confirmadoEm: DateTime.utc(2026, 12, 31, 23, 6),
      confirmacoes: 2,
      confirmadoPeloOperador: true,
      dezenas: dezenas,
    );
  }
}

Widget _montar(_RepositorioFalso repo) {
  return ProviderScope(
    overrides: [
      painelResultadoRepositorioProvider.overrideWithValue(repo),
    ],
    child: MaterialApp(
      theme: temaCotaCerta(),
      home: const TelaX09Resultado(concursoId: 'concurso-0'),
    ),
  );
}

final _versaoPendente = VersaoResultado(
  id: 'r1',
  versao: 1,
  estado: 'provisorio',
  origem: 'manual',
  faixas: const {
    'quina': {'ganhadores': 10, 'valor_ct': 5123456, 'base': 'bruto'},
  },
  criadoEm: DateTime.utc(2026, 12, 31, 23, 5),
  confirmacoes: 1,
  confirmadoPeloOperador: false,
  dezenas: null,
);

void main() {
  testWidgets('PGX-417: em 360 px as dezenas e "Ganhadores" têm largura para os rótulos', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(_montar(_RepositorioFalso(versoes: const [])));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Propor resultado'));
    await t.pumpAndSettle();

    for (var i = 1; i <= 6; i++) {
      final campo = find.ancestor(of: find.text('D$i'), matching: find.byType(TextField));
      expect(t.getSize(campo).width, greaterThanOrEqualTo(80), reason: 'D$i precisa caber');
    }
    final ganhadores = find.ancestor(of: find.text('Ganhadores').first, matching: find.byType(TextField));
    expect(t.getSize(ganhadores).width, greaterThanOrEqualTo(150));
  });

  testWidgets('passo 1 da confirmacao oculta dezenas propostas e desabilita Continuar com repetida',
      (t) async {
    final repo = _RepositorioFalso(versoes: [_versaoPendente]);
    await t.pumpWidget(_montar(repo));
    await t.pumpAndSettle();

    await t.tap(find.widgetWithText(FilledButton, 'Confirmar'));
    await t.pumpAndSettle();

    expect(find.text('Digite as dezenas como estão na fonte oficial.'), findsOneWidget);
    // Nenhuma dezena proposta aparece na árvore antes de digitar
    expect(find.textContaining('04 10 17 29 44 55'), findsNothing);

    final campos = find.byType(TextField);
    expect(campos, findsNWidgets(6));

    // Dezena repetida desabilita Continuar
    final repetidas = ['04', '04', '10', '17', '29', '44'];
    for (var i = 0; i < 6; i++) {
      await t.enterText(campos.at(i), repetidas[i]);
    }
    await t.pump();

    final btnContinuar = t.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Continuar'),
    );
    expect(btnContinuar.onPressed, isNull);
  });

  testWidgets('erro conteudo_diferente exibe mensagem traduzida', (t) async {
    final repo = _RepositorioFalso(
      versoes: [_versaoPendente],
      aoConfirmar: (_, _, _, _) async {
        throw ErroApp('conteudo_diferente', mensagemDoCodigo('conteudo_diferente'));
      },
    );
    await t.pumpWidget(_montar(repo));
    await t.pumpAndSettle();

    await t.tap(find.widgetWithText(FilledButton, 'Confirmar'));
    await t.pumpAndSettle();

    final campos = find.byType(TextField);
    final digitadas = ['04', '10', '17', '29', '44', '56'];
    for (var i = 0; i < 6; i++) {
      await t.enterText(campos.at(i), digitadas[i]);
    }
    await t.pump();

    await t.tap(find.widgetWithText(FilledButton, 'Continuar'));
    await t.pumpAndSettle();

    await t.tap(find.widgetWithText(FilledButton, 'Confirmar resultado'));
    await t.pumpAndSettle();

    expect(
      find.text('As dezenas não batem com a proposta. Confira a fonte.'),
      findsOneWidget,
    );
    // PGX-424: faixa sólida do kit, sem Card translúcido.
    expect(
      find.ancestor(
        of: find.text('As dezenas não batem com a proposta. Confira a fonte.'),
        matching: find.byWidgetPredicate((w) => w is FaixaAviso && w.tipo == TipoFaixa.erro),
      ),
      findsOneWidget,
    );
  });

  testWidgets('sucesso com estado oficial mostra mensagem de resultado oficial', (t) async {
    final repo = _RepositorioFalso(versoes: [_versaoPendente]);
    await t.pumpWidget(_montar(repo));
    await t.pumpAndSettle();

    await t.tap(find.widgetWithText(FilledButton, 'Confirmar'));
    await t.pumpAndSettle();

    final campos = find.byType(TextField);
    final digitadas = ['04', '10', '17', '29', '44', '55'];
    for (var i = 0; i < 6; i++) {
      await t.enterText(campos.at(i), digitadas[i]);
    }
    await t.pump();

    await t.tap(find.widgetWithText(FilledButton, 'Continuar'));
    await t.pumpAndSettle();

    expect(find.textContaining('R\$ 51.234,56'), findsOneWidget);

    await t.tap(find.widgetWithText(FilledButton, 'Confirmar resultado'));
    await t.pumpAndSettle();

    expect(
      find.text('Resultado oficial. Os bolões estão sendo conferidos.'),
      findsOneWidget,
    );
    expect(
      find.ancestor(
        of: find.text('Resultado oficial. Os bolões estão sendo conferidos.'),
        matching: find.byWidgetPredicate((w) => w is FaixaAviso && w.tipo == TipoFaixa.sucesso),
      ),
      findsOneWidget,
    );
  });

  testWidgets('propor resultado valido pede confirmacao de outra pessoa da equipe', (t) async {
    List<int>? dezenasEnviadas;
    final repo = _RepositorioFalso(
      versoes: const [],
      aoPropor: (concursoId, dezenas, faixas, motivo) async {
        dezenasEnviadas = dezenas;
        return VersaoResultado(
          id: 'r2',
          versao: 1,
          estado: 'provisorio',
          origem: 'manual',
          faixas: faixas,
          criadoEm: DateTime.utc(2026, 12, 31, 23, 5),
          confirmacoes: 1,
          confirmadoPeloOperador: true,
          dezenas: dezenas,
        );
      },
    );
    await t.pumpWidget(_montar(repo));
    await t.pumpAndSettle();

    await t.tap(find.widgetWithText(FilledButton, 'Propor resultado'));
    await t.pumpAndSettle();

    final campos = find.byType(TextField);
    final digitadas = ['55', '04', '10', '17', '29', '44'];
    for (var i = 0; i < 6; i++) {
      await t.enterText(campos.at(i), digitadas[i]);
    }
    await t.pump();

    await t.tap(find.widgetWithText(FilledButton, 'Propor resultado'));
    await t.pumpAndSettle();

    expect(dezenasEnviadas, [4, 10, 17, 29, 44, 55]);
    expect(find.text('Outra pessoa da equipe precisa confirmar.'), findsOneWidget);
  });

  testWidgets('repetir Confirmar depois de falha de rede reenvia a mesma chave; nova abertura, nova chave', (t) async {
    final chaves = <String?>[];
    final repo = _RepositorioFalso(
      versoes: [_versaoPendente],
      aoConfirmar: (resultadoId, dezenas, faixas, chave) async {
        chaves.add(chave);
        if (chaves.length == 1) {
          throw ErroApp('rede', 'Sem conexão. Tente de novo.');
        }
        return VersaoResultado(
          id: resultadoId,
          versao: 1,
          estado: 'provisorio',
          origem: 'api_caixa',
          faixas: faixas,
          criadoEm: DateTime.utc(2026, 12, 31, 23, 5),
          confirmacoes: 1,
          confirmadoPeloOperador: true,
          dezenas: dezenas,
        );
      },
    );
    await t.pumpWidget(_montar(repo));
    await t.pumpAndSettle();

    Future<void> abrirEDigitar() async {
      await t.tap(find.widgetWithText(FilledButton, 'Confirmar'));
      await t.pumpAndSettle();
      final campos = find.byType(TextField);
      final digitadas = ['04', '10', '17', '29', '44', '55'];
      for (var i = 0; i < 6; i++) {
        await t.enterText(campos.at(i), digitadas[i]);
      }
      await t.pump();
      await t.tap(find.widgetWithText(FilledButton, 'Continuar'));
      await t.pumpAndSettle();
    }

    await abrirEDigitar();
    await t.tap(find.widgetWithText(FilledButton, 'Confirmar resultado'));
    await t.pumpAndSettle();
    expect(find.text('Sem conexão. Tente de novo.'), findsOneWidget);

    await t.tap(find.widgetWithText(FilledButton, 'Confirmar resultado'));
    await t.pumpAndSettle();
    expect(find.text('Outra pessoa da equipe precisa confirmar.'), findsOneWidget);

    await abrirEDigitar();
    await t.tap(find.widgetWithText(FilledButton, 'Confirmar resultado'));
    await t.pumpAndSettle();

    expect(chaves, hasLength(3));
    expect(chaves[0], isNotNull);
    expect(chaves[0]!.length, greaterThanOrEqualTo(8));
    expect(chaves[1], chaves[0], reason: 'o reenvio da mesma ação usa a mesma chave');
    expect(chaves[2], isNot(chaves[0]), reason: 'outra abertura da confirmação é outra ação');
  });
}
