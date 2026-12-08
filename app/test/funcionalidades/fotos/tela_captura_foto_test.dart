import 'dart:convert';

import 'package:cota_certa/funcionalidades/fotos/dados/evidencias_repositorio.dart';
import 'package:cota_certa/funcionalidades/fotos/dados/fila_fotos_local.dart';
import 'package:cota_certa/funcionalidades/fotos/dados/modelos.dart';
import 'package:cota_certa/funcionalidades/fotos/dados/origem_captura.dart';
import 'package:cota_certa/funcionalidades/fotos/dados/preparo_foto.dart';
import 'package:cota_certa/funcionalidades/fotos/estado/fotos_providers.dart';
import 'package:cota_certa/funcionalidades/fotos/telas/marcador_area_codigo.dart';
import 'package:cota_certa/funcionalidades/fotos/telas/tela_captura_foto.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:cota_certa/nucleo/tema.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

// PNG válido 1x1 transparente para renderizar em Image.memory nos testes de widget.
final Uint8List _png1x1 = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

class _ImagePickerFalso extends ImagePicker {
  _ImagePickerFalso({this.arquivo, this.erro});

  final XFile? arquivo;
  final Object? erro;

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    if (erro != null) throw erro!;
    return arquivo;
  }
}

class _ConversorFalso implements ConversorImagem {
  _ConversorFalso(this.resposta);

  final Uint8List? resposta;

  @override
  Future<Uint8List?> paraJpeg(Uint8List bytes, {required int maxPixels}) async =>
      resposta;
}

/// Início de um HEIC do iPhone (caixa ftyp, marca heic).
final Uint8List _heic = Uint8List.fromList([
  0, 0, 0, 0x18, ...ascii.encode('ftypheic'), 0, 0, 0, 0, //
  ...ascii.encode('mif1'),
]);

XFile _arquivoHeic(String nome) => XFile.fromData(
  _heic,
  mimeType: 'image/heic',
  name: nome,
  lastModified: DateTime.utc(2026, 12, 31, 12),
);

class _RepositorioFalso implements EvidenciasRepositorio {
  _RepositorioFalso(this.cobertura, {this.onEnviar});

  final Cobertura cobertura;
  final Future<ResultadoEnvio> Function(FotoPendente f)? onEnviar;
  final List<FotoPendente> enviados = [];

  @override
  Future<Cobertura> lerCobertura(String bolaoId) async => cobertura;

  @override
  Future<ResultadoEnvio> enviar(FotoPendente f) async {
    enviados.add(f);
    if (onEnviar != null) return onEnviar!(f);
    return ResultadoEnvio(
      bilheteId: 'bil-1',
      recebidoEm: DateTime.utc(2026, 12, 31, 12, 50),
      classificacao: 'no_prazo',
      duplicado: false,
    );
  }

  @override
  Future<bool> cobrarOrganizador(String bolaoId) async => true;

  @override
  Future<String> urlAssinada(String bucket, String caminho) async =>
      'https://example.test/$bucket/$caminho';
}

Cobertura _cobertura({
  int total = 150,
  int cobertos = 120,
  bool podeEnviar = true,
  List<JogoCobertura>? jogos,
}) => Cobertura(
  jogosTotal: total,
  jogosCobertos: cobertos,
  jogosSemFoto: List.generate(total - cobertos, (i) => i + 1),
  limiteRegistro: DateTime.utc(2026, 12, 31, 20, 0), // 31/12 17:00 -03
  sorteioPrevistoEm: DateTime.utc(2026, 12, 31, 23, 0), // 31/12 20:00 -03
  podeEnviar: podeEnviar,
  podeCobrar: false,
  jogos:
      jogos ??
      List.generate(
        10,
        (i) => JogoCobertura(jogoId: 'jogo-${i + 1}', ordem: i + 1, coberto: false),
      ),
  fotos: const [],
);

Widget _envolver({
  required Cobertura cobertura,
  required DateTime agora,
  required _RepositorioFalso repo,
  ImagePicker? picker,
  ArmazenamentoBinarioLocal? storage,
  List<String>? navegouPara,
  ConversorImagem? conversor,
}) {
  final router = GoRouter(
    initialLocation: '/bolao/b1/fotos/capturar',
    routes: [
      GoRoute(
        path: '/bolao/:id/fotos/capturar',
        builder: (_, state) => TelaCapturaFoto(bolaoId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/bolao/:id/transparencia',
        builder: (_, state) {
          navegouPara?.add('/bolao/${state.pathParameters['id']}/transparencia');
          return const Scaffold(body: Text('Transparência F04'));
        },
      ),
    ],
  );

  return ProviderScope(
    overrides: [
      evidenciasRepositorioProvider.overrideWithValue(repo),
      armazenamentoFotosProvider.overrideWithValue(storage ?? ArmazenamentoMemoria()),
      fotosConexaoProvider.overrideWithValue(const Stream.empty()),
      relogioFotosProvider.overrideWithValue(() => agora),
      if (picker != null) seletorImagemProvider.overrideWithValue(picker),
      if (conversor != null)
        conversorImagemProvider.overrideWithValue(conversor),
    ],
    child: MaterialApp.router(theme: temaCotaCerta(), routerConfig: router),
  );
}

void main() {
  testWidgets('PGX-439: a barra do topo tem botão de voltar', (tester) async {
    final cob = _cobertura(total: 150, cobertos: 120);
    await tester.pumpWidget(_envolver(cobertura: cob, agora: DateTime.utc(2026, 12, 31, 12, 42), repo: _RepositorioFalso(cob)));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Voltar'), findsOneWidget);
  });

  testWidgets('mostra contador 120 de 150 e contagem regressiva 7h18 ate o limite', (tester) async {
    final cob = _cobertura(total: 150, cobertos: 120);
    final repo = _RepositorioFalso(cob);
    // 31/12 09:42 -03 = 12:42 UTC; limite 17:00 -03 = 20:00 UTC -> faltam 7h18
    final agora = DateTime.utc(2026, 12, 31, 12, 42);

    await tester.pumpWidget(_envolver(cobertura: cob, agora: agora, repo: repo));
    await tester.pumpAndSettle();

    expect(find.text('Jogos com foto: 120 de 150'), findsOneWidget);
    expect(find.textContaining('31/12 17:00'), findsOneWidget);
    expect(find.textContaining('faltam 7h18'), findsOneWidget);
    expect(find.text('Enquadre o bilhete inteiro, com o código visível'), findsOneWidget);
  });

  testWidgets('galeria + marcar area + jogos 1 a 5 envia origem galeria e 5 jogoIds; sem area desabilita envio', (
    tester,
  ) async {
    final cob = _cobertura(total: 10, cobertos: 0);
    final repo = _RepositorioFalso(cob);
    final picker = _ImagePickerFalso(
      arquivo: XFile.fromData(
        _png1x1,
        mimeType: 'image/png',
        name: 'bilhete.png',
        lastModified: DateTime.utc(2026, 12, 31, 12, 0),
      ),
    );

    await tester.pumpWidget(
      _envolver(
        cobertura: cob,
        agora: DateTime.utc(2026, 12, 31, 13, 0),
        repo: repo,
        picker: picker,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Escolher da galeria'));
    await tester.pumpAndSettle();

    expect(find.text('Marque o código de controle para borrar'), findsOneWidget);

    // Sem marcar área, o botão de enviar fica desabilitado.
    final btnEnviarAntes = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Enviar foto'),
    );
    expect(btnEnviarAntes.onPressed, isNull);

    // Arrasta sobre o marcador para selecionar a área do código.
    final marcador = find.byType(MarcadorAreaCodigo);
    expect(marcador, findsOneWidget);
    final centro = tester.getCenter(marcador);
    await tester.dragFrom(centro - const Offset(40, 20), const Offset(80, 40));
    await tester.pumpAndSettle();

    // Seleciona faixa 1 a 5.
    await tester.ensureVisible(find.byKey(const Key('faixa_de')));
    await tester.enterText(find.byKey(const Key('faixa_de')), '1');
    await tester.enterText(find.byKey(const Key('faixa_ate')), '5');
    await tester.ensureVisible(find.text('Aplicar faixa'));
    await tester.tap(find.text('Aplicar faixa'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Enviar foto'));
    await tester.tap(find.widgetWithText(FilledButton, 'Enviar foto'));
    await tester.pumpAndSettle();

    expect(repo.enviados.length, 1);
    expect(repo.enviados.first.origem, 'galeria');
    expect(repo.enviados.first.jogoIds, ['jogo-1', 'jogo-2', 'jogo-3', 'jogo-4', 'jogo-5']);
  });

  testWidgets('HEIC que o navegador não abre: orienta antes de enviar', (
    tester,
  ) async {
    final cob = _cobertura(total: 10, cobertos: 0);
    final repo = _RepositorioFalso(cob);

    await tester.pumpWidget(
      _envolver(
        cobertura: cob,
        agora: DateTime.utc(2026, 12, 31, 13, 0),
        repo: repo,
        picker: _ImagePickerFalso(arquivo: _arquivoHeic('IMG_0001.HEIC')),
        conversor: _ConversorFalso(null),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Escolher da galeria'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Mais compatível'), findsOneWidget);
    expect(find.byType(MarcadorAreaCodigo), findsNothing);
    expect(repo.enviados, isEmpty);
  });

  testWidgets('HEIC convertido no navegador vai como JPEG com o hash novo', (
    tester,
  ) async {
    final cob = _cobertura(total: 10, cobertos: 0);
    final repo = _RepositorioFalso(cob);

    await tester.pumpWidget(
      _envolver(
        cobertura: cob,
        agora: DateTime.utc(2026, 12, 31, 13, 0),
        repo: repo,
        picker: _ImagePickerFalso(arquivo: _arquivoHeic('IMG_0002.HEIC')),
        conversor: _ConversorFalso(_png1x1),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Escolher da galeria'));
    await tester.pumpAndSettle();

    final centro = tester.getCenter(find.byType(MarcadorAreaCodigo));
    await tester.dragFrom(centro - const Offset(40, 20), const Offset(80, 40));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('faixa_de')));
    await tester.enterText(find.byKey(const Key('faixa_de')), '1');
    await tester.enterText(find.byKey(const Key('faixa_ate')), '1');
    await tester.ensureVisible(find.text('Aplicar faixa'));
    await tester.tap(find.text('Aplicar faixa'));
    await tester.pumpAndSettle();
    final enviar = find.widgetWithText(FilledButton, 'Enviar foto');
    await tester.ensureVisible(enviar);
    await tester.tap(enviar);
    await tester.pumpAndSettle();

    expect(repo.enviados.single.mime, 'image/jpeg');
    expect(repo.enviados.single.bytes, _png1x1);
    expect(repo.enviados.single.sha256, sha256Hex(_png1x1));
  });

  testWidgets('fila com 1 item mostra aviso de manter aba aberta', (tester) async {
    final cob = _cobertura(total: 10, cobertos: 0);
    final repo = _RepositorioFalso(
      cob,
      onEnviar: (_) => throw const ErroApp('sem_conexao', 'Sem conexão.'),
    );
    final storage = ArmazenamentoMemoria();
    await storage.gravar(
      FotoPendente(
        id: 'p1',
        bolaoId: 'b1',
        bytes: _png1x1,
        mime: 'image/png',
        sha256: 'a' * 64,
        jogoIds: const ['jogo-1'],
        origem: 'galeria',
        area: const AreaCodigo(x: 0.1, y: 0.1, largura: 0.4, altura: 0.2),
        criadaEm: DateTime.utc(2026, 12, 31, 13, 0),
      ),
    );

    await tester.pumpWidget(
      _envolver(
        cobertura: cob,
        agora: DateTime.utc(2026, 12, 31, 13, 5),
        repo: repo,
        storage: storage,
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Mantenha o app aberto até enviar. Vale o horário em que a foto chega ao servidor.'),
      findsOneWidget,
    );
    expect(find.textContaining('1 jogo', findRichText: true), findsOneWidget);
    expect(find.textContaining('jogo(s)'), findsNothing);
  });

  testWidgets('foto recusada pelo servidor mostra o erro e pode ser descartada', (tester) async {
    final cob = _cobertura(total: 10, cobertos: 0);
    final repo = _RepositorioFalso(
      cob,
      onEnviar: (_) => throw const ErroApp('formato_nao_suportado', 'Formato não suportado.'),
    );
    final storage = ArmazenamentoMemoria();
    await storage.gravar(
      FotoPendente(
        id: 'p2',
        bolaoId: 'b1',
        bytes: _png1x1,
        mime: 'image/png',
        sha256: 'e' * 64,
        jogoIds: const ['jogo-1'],
        origem: null,
        area: const AreaCodigo(x: 0.1, y: 0.1, largura: 0.4, altura: 0.2),
        criadaEm: DateTime.utc(2026, 12, 31, 13, 0),
      ),
    );

    await tester.pumpWidget(
      _envolver(cobertura: cob, agora: DateTime.utc(2026, 12, 31, 13, 5), repo: repo, storage: storage),
    );
    await tester.pumpAndSettle();

    expect(find.text('Formato não suportado.'), findsOneWidget);
    expect(find.text('Reenviar'), findsOneWidget, reason: 'PGX-450: item com erro pode ser reenviado');
    await tester.tap(find.text('Descartar'));
    await tester.pumpAndSettle();

    expect(find.text('Formato não suportado.'), findsNothing);
    expect(await storage.listar('b1'), isEmpty);
  });

  testWidgets('apos limite_registro e antes do sorteio mostra aviso do selo amarelo', (tester) async {
    final cob = _cobertura();
    final repo = _RepositorioFalso(cob);
    // 31/12 18:30 -03 = 21:30 UTC (depois de 17:00 -03, antes de 20:00 -03)
    final agora = DateTime.utc(2026, 12, 31, 21, 30);

    await tester.pumpWidget(_envolver(cobertura: cob, agora: agora, repo: repo));
    await tester.pumpAndSettle();

    expect(
      find.text('Fotos enviadas agora recebem selo amarelo: depois do encerramento.'),
      findsOneWidget,
    );
  });

  testWidgets('apos o sorteio mostra aviso do selo vermelho permanente', (tester) async {
    final cob = _cobertura();
    final repo = _RepositorioFalso(cob);
    // 31/12 20:05 -03 = 23:05 UTC
    final agora = DateTime.utc(2026, 12, 31, 23, 5);

    await tester.pumpWidget(_envolver(cobertura: cob, agora: agora, repo: repo));
    await tester.pumpAndSettle();

    expect(
      find.text('Fotos enviadas agora recebem selo vermelho permanente.'),
      findsOneWidget,
    );
  });

  testWidgets('permissao de camera negada mostra orientacao para galeria', (tester) async {
    final cob = _cobertura();
    final repo = _RepositorioFalso(cob);
    final picker = _ImagePickerFalso(
      erro: PlatformException(code: 'camera_access_denied'),
    );

    await tester.pumpWidget(
      _envolver(
        cobertura: cob,
        agora: DateTime.utc(2026, 12, 31, 13, 0),
        repo: repo,
        picker: picker,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tirar foto'));
    await tester.pumpAndSettle();

    expect(
      find.text('Libere a câmera nas configurações do aparelho ou escolha a foto da galeria.'),
      findsOneWidget,
    );
  });

  testWidgets('participante sem permissao de envio e redirecionado para F04', (tester) async {
    final cob = _cobertura(podeEnviar: false);
    final repo = _RepositorioFalso(cob);
    final rotas = <String>[];

    await tester.pumpWidget(
      _envolver(
        cobertura: cob,
        agora: DateTime.utc(2026, 12, 31, 13, 0),
        repo: repo,
        navegouPara: rotas,
      ),
    );
    await tester.pumpAndSettle();

    expect(rotas, ['/bolao/b1/transparencia']);
    expect(find.text('Transparência F04'), findsOneWidget);
  });
}
