import 'dart:async';
import 'dart:typed_data';

import 'package:cota_certa/funcionalidades/fotos/dados/evidencias_repositorio.dart';
import 'package:cota_certa/funcionalidades/fotos/dados/fila_fotos_local.dart';
import 'package:cota_certa/funcionalidades/fotos/dados/modelos.dart';
import 'package:cota_certa/funcionalidades/fotos/estado/fotos_providers.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _RepositorioFalso implements EvidenciasRepositorio {
  _RepositorioFalso(this.onEnviar);

  final Future<ResultadoEnvio> Function(FotoPendente f) onEnviar;
  final List<String> hashesEnviados = [];

  @override
  Future<Cobertura> lerCobertura(String bolaoId) async => Cobertura(
    jogosTotal: 10,
    jogosCobertos: 0,
    jogosSemFoto: const [1, 2, 3, 4, 5, 6, 7, 8, 9, 10],
    limiteRegistro: DateTime.utc(2026, 12, 31, 20, 0),
    sorteioPrevistoEm: DateTime.utc(2026, 12, 31, 23, 0),
    podeEnviar: true,
    podeCobrar: false,
    jogos: const [],
    fotos: const [],
  );

  @override
  Future<ResultadoEnvio> enviar(FotoPendente f) async {
    hashesEnviados.add(f.sha256);
    return onEnviar(f);
  }

  @override
  Future<bool> cobrarOrganizador(String bolaoId) async => true;

  @override
  Future<String> urlAssinada(String bucket, String caminho) async =>
      'https://example.test/$bucket/$caminho';
}

FotoPendente _foto(String id, String sha) => FotoPendente(
  id: id,
  bolaoId: 'b1',
  bytes: Uint8List.fromList([0xff, 0xd8, 0xff]),
  mime: 'image/jpeg',
  sha256: sha,
  jogoIds: const ['j1'],
  origem: 'camera',
  area: const AreaCodigo(x: 0.1, y: 0.1, largura: 0.3, altura: 0.2),
  criadaEm: DateTime.utc(2026, 12, 31, 14, 0),
);

void main() {
  test('Review Focus 1: falha de rede na 1a tentativa e sucesso na 2a esvazia fila com mesmo sha256', () async {
    var tentativa = 0;
    final repo = _RepositorioFalso((f) async {
      tentativa++;
      if (tentativa == 1) {
        throw const ErroApp('sem_conexao', 'Sem conexão.');
      }
      return ResultadoEnvio(
        bilheteId: 'bil-1',
        recebidoEm: DateTime.utc(2026, 12, 31, 14, 5),
        classificacao: 'no_prazo',
        duplicado: false,
      );
    });
    final fila = FilaFotosLocal(ArmazenamentoMemoria());
    final conexao = StreamController<bool>.broadcast();
    addTearDown(conexao.close);

    final container = ProviderContainer(
      overrides: [
        evidenciasRepositorioProvider.overrideWithValue(repo),
        filaFotosProvider.overrideWithValue(fila),
        fotosConexaoProvider.overrideWithValue(conexao.stream),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(envioFotosProvider('b1').notifier);
    final sha = 'b' * 64;
    await notifier.adicionar(_foto('f1', sha));

    // Após 1ª falha de rede: segue na_fila e preservado no armazenamento.
    expect(container.read(envioFotosProvider('b1')).length, 1);
    expect(container.read(envioFotosProvider('b1')).first.estado, 'na_fila');

    // 2ª tentativa conclui e limpa a fila.
    await notifier.enviarPendentes();
    expect(container.read(envioFotosProvider('b1')), isEmpty);
    expect(await fila.pendentes('b1'), isEmpty);
    expect(repo.hashesEnviados, [sha, sha]);
  });

  test('erro de dominio hash_divergente deixa a foto em estado erro', () async {
    final repo = _RepositorioFalso(
      (_) => throw const ErroApp('hash_divergente', 'Foto corrompida no envio.'),
    );
    final fila = FilaFotosLocal(ArmazenamentoMemoria());

    final container = ProviderContainer(
      overrides: [
        evidenciasRepositorioProvider.overrideWithValue(repo),
        filaFotosProvider.overrideWithValue(fila),
        fotosConexaoProvider.overrideWithValue(const Stream.empty()),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(envioFotosProvider('b1').notifier);
    await notifier.adicionar(_foto('f2', 'c' * 64));

    final estado = container.read(envioFotosProvider('b1'));
    expect(estado.length, 1);
    expect(estado.first.estado, 'erro');
    expect(estado.first.erro, isNotNull);
  });

  ResultadoEnvio ok() => ResultadoEnvio(
    bilheteId: 'bil-1',
    recebidoEm: DateTime.utc(2026, 12, 31, 14, 5),
    classificacao: 'no_prazo',
    duplicado: false,
  );

  test('PGX-450: foto em erro pode ser reenviada à mão', () async {
    var tentativa = 0;
    final repo = _RepositorioFalso((_) async {
      if (++tentativa == 1) throw const ErroApp('erro_inesperado', 'Algo deu errado. Tente de novo.');
      return ok();
    });
    final fila = FilaFotosLocal(ArmazenamentoMemoria());
    final container = ProviderContainer(
      overrides: [
        evidenciasRepositorioProvider.overrideWithValue(repo),
        filaFotosProvider.overrideWithValue(fila),
        fotosConexaoProvider.overrideWithValue(const Stream.empty()),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(envioFotosProvider('b1').notifier);
    await notifier.adicionar(_foto('f4', 'e' * 64));
    expect(container.read(envioFotosProvider('b1')).single.estado, 'erro');

    await notifier.reenviar('f4');
    expect(container.read(envioFotosProvider('b1')), isEmpty);
    expect(await fila.pendentes('b1'), isEmpty);
  });

  test('PGX-450: foto em erro é reenviada sozinha quando a conexão volta', () async {
    var tentativa = 0;
    final repo = _RepositorioFalso((_) async {
      if (++tentativa == 1) throw const ErroApp('erro_inesperado', 'Algo deu errado. Tente de novo.');
      return ok();
    });
    final conexao = StreamController<bool>.broadcast();
    addTearDown(conexao.close);
    final container = ProviderContainer(
      overrides: [
        evidenciasRepositorioProvider.overrideWithValue(repo),
        filaFotosProvider.overrideWithValue(FilaFotosLocal(ArmazenamentoMemoria())),
        fotosConexaoProvider.overrideWithValue(conexao.stream),
      ],
    );
    addTearDown(container.dispose);
    final assinatura = container.listen(envioFotosProvider('b1'), (_, _) {});
    addTearDown(assinatura.close);

    await container.read(envioFotosProvider('b1').notifier).adicionar(_foto('f5', 'f' * 64));
    expect(container.read(envioFotosProvider('b1')).single.estado, 'erro');

    conexao.add(true);
    await pumpEventQueue();
    expect(container.read(envioFotosProvider('b1')), isEmpty);
  });

  test('foto com erro definitivo pode ser descartada da tela e da fila local', () async {
    final repo = _RepositorioFalso(
      (_) => throw const ErroApp('formato_nao_suportado', 'Formato não suportado.'),
    );
    final fila = FilaFotosLocal(ArmazenamentoMemoria());

    final container = ProviderContainer(
      overrides: [
        evidenciasRepositorioProvider.overrideWithValue(repo),
        filaFotosProvider.overrideWithValue(fila),
        fotosConexaoProvider.overrideWithValue(const Stream.empty()),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(envioFotosProvider('b1').notifier);
    await notifier.adicionar(_foto('f3', 'd' * 64));
    expect(container.read(envioFotosProvider('b1')).single.estado, 'erro');
    expect(await fila.pendentes('b1'), hasLength(1));

    await notifier.descartar('f3');

    expect(container.read(envioFotosProvider('b1')), isEmpty);
    expect(await fila.pendentes('b1'), isEmpty);
  });
}
