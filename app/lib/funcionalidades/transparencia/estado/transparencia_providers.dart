import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../dados/transparencia_repositorio.dart';

final transparenciaRepositorioProvider = Provider<TransparenciaRepositorio>(
  TransparenciaRepositorio.new,
);

final transparenciaProvider = FutureProvider.autoDispose
    .family<Transparencia, String>(
      (ref, id) => ref.watch(transparenciaRepositorioProvider).ler(id),
    );

final fotoTransparenciaProvider = FutureProvider.autoDispose
    .family<String, String>(
      (ref, caminho) =>
          ref.watch(transparenciaRepositorioProvider).urlFoto(caminho),
    );

final historicoTransparenciaProvider = FutureProvider.autoDispose
    .family<Historico, String>(
      (ref, id) => ref.watch(transparenciaRepositorioProvider).historico(id),
    );
