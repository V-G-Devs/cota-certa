import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../../../nucleo/erros.dart';
import '../../../nucleo/supabase.dart';
import '../../auth/estado/sessao.dart';
import '../dados/conexao_registro.dart';
import '../dados/fila_registro_local.dart';
import '../dados/folha_cache_local.dart';
import '../dados/modelos.dart';
import '../dados/registro_repositorio.dart';
import '../dados/salvar_pdf.dart';

/// Entrega o PDF da folha: download na Web, folha de compartilhamento no celular (PGX-448).
final salvarPdfProvider = Provider<Future<void> Function(ArquivoFolhaPdf)>((_) => salvarFolhaPdf);

final registroRepositorioProvider = Provider<RegistroRepositorio>((ref) {
  return RegistroRepositorio(
    rpc: (nome, params) => chamarRpc(ref, nome, params, (json) => json),
    urlBase: const String.fromEnvironment('SUPABASE_URL'),
    baixar: (uri) {
      final token = ref.read(supabaseProvider).auth.currentSession?.accessToken;
      if (token == null) {
        throw ErroApp('nao_autenticado', mensagemDoCodigo('nao_autenticado'));
      }
      return http.get(
        uri,
        headers: {
          'Authorization': 'Bearer $token',
          'apikey': const String.fromEnvironment('SUPABASE_ANON_KEY'),
        },
      );
    },
  );
});

final armazenamentoRegistroProvider = Provider<ArmazenamentoLocal>((ref) {
  final conta = ref.watch(sessaoProvider.select((sessao) => sessao?.user.id));
  return ArmazenamentoPreferencias(conta ?? 'anon');
});

final filaRegistroProvider = Provider<FilaRegistroLocal>(
  (ref) => FilaRegistroLocal(ref.watch(armazenamentoRegistroProvider)),
);

final registroConexaoProvider = Provider<Stream<bool>>(
  (ref) => mudancasConexaoRegistro(),
);

final folhaProvider = AsyncNotifierProvider.autoDispose
    .family<FolhaNotifier, FolhaRegistro, String>(
      FolhaNotifier.new,
      retry: (_, _) => null,
    );

class FolhaNotifier extends AsyncNotifier<FolhaRegistro> {
  FolhaNotifier(this.bolaoId);

  final String bolaoId;
  late FilaRegistroLocal _fila;
  late FolhaCacheLocal _cache;
  late RegistroRepositorio _repositorio;
  FolhaRegistro? _confirmada;
  bool _offline = false;
  String? _mensagem;
  Future<void>? _emEnvio;

  @override
  Future<FolhaRegistro> build() async {
    _fila = ref.watch(filaRegistroProvider);
    _cache = FolhaCacheLocal(ref.watch(armazenamentoRegistroProvider));
    _repositorio = ref.watch(registroRepositorioProvider);
    _confirmada = null;
    _mensagem = null;
    _offline = false;

    final rede = ref.watch(registroConexaoProvider).listen((online) {
      if (online) {
        unawaited(sincronizar());
      } else {
        _offline = true;
        unawaited(_publicar());
      }
    });
    final timer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (_confirmada != null &&
          (_offline || (state.value?.pendentes ?? 0) > 0)) {
        unawaited(sincronizar());
      }
    });
    ref.onDispose(rede.cancel);
    ref.onDispose(timer.cancel);

    final folha = await _carregar();
    final itens = await _fila.pendentes(bolaoId);
    _confirmada = folha;
    if (!_offline && itens.isNotEmpty) {
      unawaited(Future<void>.microtask(sincronizar));
    }
    return _projetar(folha, itens);
  }

  Future<FolhaRegistro> _carregar() async {
    try {
      final folha = await _repositorio.lerFolha(bolaoId);
      await _guardar(folha);
      _offline = false;
      return folha;
    } on ErroApp catch (erro) {
      if (erro.codigo == 'sem_permissao' || erro.codigo == 'nao_autenticado') {
        await _cache.limpar(bolaoId);
      }
      if (erro.codigo != 'sem_conexao') rethrow;
      _offline = true;
      final cache = await _cache.ler(bolaoId);
      if (cache != null) return cache;
      throw ErroApp('folha_nao_baixada', mensagemDoCodigo('folha_nao_baixada'));
    }
  }

  Future<void> _guardar(FolhaRegistro folha) async {
    try {
      await _cache.guardar(folha);
    } on Exception {
      // A leitura online continua disponível se o navegador bloquear o armazenamento.
    }
  }

  FolhaRegistro _projetar(FolhaRegistro folha, List<MarcacaoPendente> itens) {
    final aguardando = itens.map((m) => m.jogoId).toSet();
    return folha.comProgresso(
      [
        for (final jogo in folha.jogos)
          if (folha.podeEditar &&
              folha.estado == 'montado' &&
              aguardando.contains(jogo.jogoId) &&
              !jogo.registrado)
            jogo.comStatus('registrado')
          else
            jogo,
      ],
      offline: _offline,
      pendentes: itens.length,
      mensagem: _mensagem,
    );
  }

  Future<void> _publicar() async {
    final itens = await _fila.pendentes(bolaoId);
    final folha = _confirmada;
    if (ref.mounted && folha != null) {
      state = AsyncData(_projetar(folha, itens));
    }
  }

  Future<void> marcar(String jogoId, int volante) async {
    final folha = state.value;
    if (folha == null || !folha.podeEditar || folha.estado != 'montado') {
      throw ErroApp('sem_permissao', mensagemDoCodigo('sem_permissao'));
    }
    if (folha.jogos.any((jogo) => jogo.jogoId == jogoId && jogo.registrado)) {
      return;
    }
    await _fila.enfileirar(
      MarcacaoPendente(
        bolaoId: bolaoId,
        jogoId: jogoId,
        volante: volante,
        chave: const Uuid().v4(),
        criadaEm: DateTime.now(),
      ),
    );
    if (!ref.mounted) return;
    _mensagem = null;
    await _publicar();
    if (ref.mounted && !_offline) unawaited(sincronizar());
  }

  Future<void> sincronizar() async {
    if (!ref.mounted || _confirmada == null) return;
    if (_emEnvio case final envio?) return envio;
    final envio = _enviar();
    _emEnvio = envio;
    try {
      await envio;
    } finally {
      _emEnvio = null;
    }
  }

  Future<void> _enviar() async {
    final fila = _fila;
    var recarregar = _offline;
    try {
      while (ref.mounted) {
        final itens = await fila.pendentes(bolaoId);
        if (!ref.mounted || itens.isEmpty) break;
        final item = itens.first;
        recarregar = true;
        try {
          await _repositorio.marcar(item.jogoId, item.volante, item.chave);
          final folha = _confirmada;
          if (ref.mounted && folha != null) {
            _confirmada = folha.comProgresso([
              for (final jogo in folha.jogos)
                if (jogo.jogoId == item.jogoId && !jogo.registrado)
                  jogo.comStatus('registrado')
                else
                  jogo,
            ]);
            await _guardar(_confirmada!);
          }
        } on ErroApp catch (erro) {
          if (erro.codigo == 'sem_conexao' ||
              erro.codigo == 'erro_inesperado') {
            _offline = erro.codigo == 'sem_conexao';
            _mensagem = _offline ? null : erro.mensagem;
            return;
          }
          _mensagem = erro.codigo == 'prazo_encerrado'
              ? 'O prazo do registro acabou.'
              : erro.mensagem;
        }
        await fila.remover(item.chave);
      }

      if (ref.mounted && recarregar) {
        _confirmada = await _carregar();
      }
    } on ErroApp catch (erro, pilha) {
      if (ref.mounted) {
        _confirmada = null;
        state = AsyncError(erro, pilha);
      }
    } finally {
      if (ref.mounted && _confirmada != null) await _publicar();
    }
  }
}
