import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../nucleo/erros.dart';
import '../../registro/dados/conexao_registro.dart';
import '../dados/evidencias_repositorio.dart';
import '../dados/fila_fotos_local.dart';
import '../dados/modelos.dart';
import '../dados/preparo_foto.dart';

final seletorImagemProvider = Provider<ImagePicker>((_) => ImagePicker());

/// Converte HEIC e reduz fotos grandes no navegador antes do envio (F10).
final conversorImagemProvider = Provider<ConversorImagem>(
  (_) => ConversorImagemNavegador(),
);

final relogioFotosProvider = Provider<DateTime Function()>((_) => DateTime.now);

final evidenciasRepositorioProvider = Provider<EvidenciasRepositorio>(
  EvidenciasRepositorio.new,
);

final armazenamentoFotosProvider = Provider<ArmazenamentoBinarioLocal>(
  (_) => ArmazenamentoIndexedDb(),
);

final filaFotosProvider = Provider<FilaFotosLocal>(
  (ref) => FilaFotosLocal(ref.watch(armazenamentoFotosProvider)),
);

final fotosConexaoProvider = Provider<Stream<bool>>(
  (_) => mudancasConexaoRegistro(),
);

final coberturaProvider = FutureProvider.autoDispose.family<Cobertura, String>(
  (ref, bolaoId) => ref.watch(evidenciasRepositorioProvider).lerCobertura(bolaoId),
);

final envioFotosProvider = NotifierProvider.autoDispose
    .family<EnvioFotosNotifier, List<FotoPendente>, String>(
      EnvioFotosNotifier.new,
    );

class EnvioFotosNotifier extends Notifier<List<FotoPendente>> {
  EnvioFotosNotifier(this.bolaoId);

  final String bolaoId;
  Future<void>? _emEnvio;

  FilaFotosLocal get _fila => ref.read(filaFotosProvider);
  EvidenciasRepositorio get _repositorio => ref.read(evidenciasRepositorioProvider);

  @override
  List<FotoPendente> build() {
    final sub = ref.watch(fotosConexaoProvider).listen((online) {
      if (online) {
        // PGX-450: a conexão voltou; tenta de novo também as que deram erro (cada minuto conta).
        _voltarParaFila((f) => f.estado == 'erro');
        unawaited(enviarPendentes());
      }
    });
    ref.onDispose(sub.cancel);
    unawaited(_carregarDaFila());
    return const [];
  }

  Future<void> _carregarDaFila() async {
    try {
      final salvas = await _fila.pendentes(bolaoId);
      if (!ref.mounted) return;
      if (salvas.isNotEmpty) {
        // Mescla com itens já adicionados na sessão atual sem duplicar por id.
        final idsAtuais = state.map((f) => f.id).toSet();
        final combinada = [
          ...salvas.where((f) => !idsAtuais.contains(f.id)),
          ...state,
        ];
        state = combinada;
        unawaited(enviarPendentes());
      }
    } on Exception {
      // Navegação privada ou IndexedDB indisponível: mantém o envio direto em memória.
    }
  }

  Future<void> adicionar(FotoPendente foto) async {
    final item = foto.copyWith(estado: 'na_fila', limparErro: true);
    try {
      await _fila.enfileirar(item);
    } on Exception {
      // Fallback sem persistência se IndexedDB falhar (navegação privada).
    }
    if (!ref.mounted) return;
    state = [...state.where((f) => f.id != item.id), item];
    await enviarPendentes();
  }

  /// Tira da tela e da fila local uma foto que falhou de vez (ex.: formato ou hash recusado
  /// pelo servidor); sem isso ela voltaria a cada visita, presa no IndexedDB.
  Future<void> descartar(String id) async {
    try {
      await _fila.concluir(id);
    } on Exception {
      // Sem IndexedDB a foto só existe na memória da aba.
    }
    if (!ref.mounted) return;
    state = state.where((f) => f.id != id).toList();
  }

  /// Põe de volta na fila uma foto que deu erro e tenta enviar já (PGX-450).
  Future<void> reenviar(String id) {
    _voltarParaFila((f) => f.id == id && f.estado == 'erro');
    return enviarPendentes();
  }

  void _voltarParaFila(bool Function(FotoPendente) escolher) {
    if (!ref.mounted) return;
    state = [
      for (final f in state)
        if (escolher(f)) f.copyWith(estado: 'na_fila', limparErro: true) else f,
    ];
  }

  Future<void> enviarPendentes() {
    if (_emEnvio case final emCurso?) return emCurso;
    final futuro = _processarFila();
    _emEnvio = futuro;
    return futuro.whenComplete(() => _emEnvio = null);
  }

  Future<void> _processarFila() async {
    while (ref.mounted) {
      final proximoIndex = state.indexWhere((f) => f.estado == 'na_fila');
      if (proximoIndex == -1) break;

      final atual = state[proximoIndex];
      _atualizarItem(atual.copyWith(estado: 'enviando', limparErro: true));

      try {
        await _repositorio.enviar(atual);
        try {
          await _fila.concluir(atual.id);
        } on Exception {
          // Ignora falha de limpeza no armazenamento local após envio concluído.
        }
        if (!ref.mounted) return;
        state = state.where((f) => f.id != atual.id).toList();
        ref.invalidate(coberturaProvider(bolaoId));
      } on ErroApp catch (erro) {
        if (!ref.mounted) return;
        if (erro.codigo == 'sem_conexao') {
          final retomavel = atual.copyWith(estado: 'na_fila', limparErro: true);
          _atualizarItem(retomavel);
          try {
            await _fila.enfileirar(retomavel);
          } on Exception {
            // Segue na memória da aba aberta.
          }
          return;
        }
        final falhou = atual.copyWith(estado: 'erro', erro: erro.mensagem);
        _atualizarItem(falhou);
        try {
          await _fila.enfileirar(falhou);
        } on Exception {
          // Segue na memória da aba aberta.
        }
      }
    }
  }

  void _atualizarItem(FotoPendente atualizado) {
    if (!ref.mounted) return;
    state = [
      for (final item in state)
        if (item.id == atualizado.id) atualizado else item,
    ];
  }
}
