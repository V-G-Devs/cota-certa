import 'dart:async';

import 'package:cota_certa/funcionalidades/registro/dados/fila_registro_local.dart';
import 'package:cota_certa/funcionalidades/registro/dados/folha_cache_local.dart';
import 'package:cota_certa/funcionalidades/registro/estado/registro_providers.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio.dart';

ProviderContainer ambiente(
  MemoriaRegistro memoria,
  RegistroFalso repositorio, {
  Stream<bool>? rede,
}) {
  final container = ProviderContainer(
    overrides: [
      armazenamentoRegistroProvider.overrideWithValue(memoria),
      registroRepositorioProvider.overrideWithValue(repositorio),
      registroConexaoProvider.overrideWithValue(rede ?? const Stream.empty()),
    ],
  );
  addTearDown(container.dispose);
  container.listen(folhaProvider('bolao'), (_, _) {});
  return container;
}

void main() {
  test(
    'reabre cache offline e envia a mesma chave assim que a rede volta',
    () async {
      final memoria = MemoriaRegistro();
      final folha = folhaDeTeste();
      final repositorio = RegistroFalso(folha)..online = false;
      await FolhaCacheLocal(memoria).guardar(folha);
      final rede = StreamController<bool>();
      final container = ambiente(memoria, repositorio, rede: rede.stream);
      addTearDown(rede.close);
      final provider = folhaProvider('bolao');
      expect((await container.read(provider.future)).jogos.length, 150);
      expect(container.read(provider).requireValue.offline, isTrue);

      final notifier = container.read(provider.notifier);
      await notifier.marcar('jogo5', 2);
      expect(
        container.read(provider).requireValue.jogos[4].status,
        'registrado',
      );
      final fila = FilaRegistroLocal(memoria);
      final item = (await fila.pendentes('bolao')).single;
      expect(
        item.chave,
        matches(RegExp(r'^[\da-f]{8}-[\da-f]{4}-4[\da-f]{3}-')),
      );

      repositorio.online = true;
      final sincronizada = Completer<void>();
      container.listen(provider, (_, estado) {
        if (estado.value?.offline == false &&
            estado.value?.pendentes == 0 &&
            !sincronizada.isCompleted) {
          sincronizada.complete();
        }
      });
      rede.add(true);
      await sincronizada.future.timeout(const Duration(seconds: 3));
      expect(repositorio.marcadas, [('jogo5', 2, item.chave)]);
      expect(await fila.pendentes('bolao'), isEmpty);
      expect(container.read(provider).requireValue.registrados, 5);
    },
  );

  test('sem conexão e sem cache informa folha_nao_baixada', () async {
    final container = ambiente(
      MemoriaRegistro(),
      RegistroFalso(folhaDeTeste())..online = false,
    );
    await expectLater(
      container.read(folhaProvider('bolao').future),
      throwsA(
        isA<ErroApp>().having((e) => e.codigo, 'código', 'folha_nao_baixada'),
      ),
    );
  });

  test(
    'sem permissão não expõe cache de folha anteriormente autorizada',
    () async {
      final memoria = MemoriaRegistro();
      await FolhaCacheLocal(memoria).guardar(folhaDeTeste());
      final container = ambiente(
        memoria,
        RegistroFalso(folhaDeTeste())
          ..erroAoLer = const ErroApp('sem_permissao', 'Sem permissão.'),
      );
      await expectLater(
        container.read(folhaProvider('bolao').future),
        throwsA(
          isA<ErroApp>().having((e) => e.codigo, 'código', 'sem_permissao'),
        ),
      );
    },
  );

  test(
    'erro definitivo retira marca, restaura o jogo e informa o motivo',
    () async {
      final memoria = MemoriaRegistro();
      final repositorio = RegistroFalso(folhaDeTeste())
        ..erroAoMarcar = const ErroApp(
          'prazo_encerrado',
          'O prazo do registro acabou.',
        );
      final container = ambiente(memoria, repositorio);
      final provider = folhaProvider('bolao');
      await container.read(provider.future);
      final notifier = container.read(provider.notifier);
      await notifier.marcar('jogo5', 2);
      await notifier.sincronizar();
      expect((await FilaRegistroLocal(memoria).pendentes('bolao')), isEmpty);
      expect(container.read(provider).requireValue.jogos[4].status, 'pendente');
      expect(
        container.read(provider).requireValue.mensagem,
        'O prazo do registro acabou.',
      );
    },
  );
}
