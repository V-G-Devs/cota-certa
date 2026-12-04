import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../nucleo/erros.dart';
import '../../auth/estado/sessao.dart';
import '../dados/avisos_repositorio.dart';
import '../navegador/notificacao_navegador.dart';

const _prefixoCache = 'avisos_cache_v1_';

final avisosRepositorioProvider = Provider<AvisosRepositorio>(AvisosRepositorio.new);

/// Apaga o cache offline dos avisos de todas as contas deste navegador (ao sair da conta).
/// Os avisos trazem nome curto e valores de outros participantes (D-14.3).
Future<void> limparCacheAvisos() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    for (final chave in prefs.getKeys().where((k) => k.startsWith(_prefixoCache)).toList()) {
      await prefs.remove(chave);
    }
  } catch (_) {
    // Melhor esforço: nunca impede sair da conta.
  }
}

/// Com a permissão já concedida, registra de novo a assinatura deste navegador na conta logada.
/// Sair da conta desativa o dispositivo (F03); sem isto, quem entra de novo (ou outra conta no
/// mesmo navegador) vê "Notificações ativadas" e não recebe nada. O upsert é idempotente.
final sincronizarDispositivoProvider = FutureProvider<void>((ref) async {
  final sessao = ref.watch(sessaoProvider);
  if (sessao == null) return;
  final nav = ref.watch(notificacaoNavegadorProvider);
  if (!nav.suportado || (nav.ehIos && !nav.naTelaInicial)) return;
  try {
    if (await nav.permissao() != 'granted') return;
    final assinatura = await nav.pedirEAssinar(ref.read(vapidChavePublicaProvider));
    if (assinatura == null) return;
    await ref.read(avisosRepositorioProvider).registrarDispositivo(assinatura);
  } catch (_) {
    // Melhor esforço: a caixa Avisos continua sendo o canal garantido (D-04).
  }
});

class _MetaAvisos {
  final int naoLidas;
  final bool semConexao;
  final bool temMais;
  final bool carregandoMais;

  const _MetaAvisos({
    this.naoLidas = 0,
    this.semConexao = false,
    this.temMais = false,
    this.carregandoMais = false,
  });

  _MetaAvisos copyWith({int? naoLidas, bool? semConexao, bool? temMais, bool? carregandoMais}) => _MetaAvisos(
    naoLidas: naoLidas ?? this.naoLidas,
    semConexao: semConexao ?? this.semConexao,
    temMais: temMais ?? this.temMais,
    carregandoMais: carregandoMais ?? this.carregandoMais,
  );
}

class _MetaAvisosNotifier extends Notifier<_MetaAvisos> {
  @override
  _MetaAvisos build() => const _MetaAvisos();

  void atualizar(_MetaAvisos novo) => state = novo;
}

final _metaAvisosProvider = NotifierProvider<_MetaAvisosNotifier, _MetaAvisos>(_MetaAvisosNotifier.new);

/// Lista de avisos paginada, com cache offline e assinatura Realtime.
class AvisosNotifier extends AsyncNotifier<List<Aviso>> {
  DateTime? _proximoCursor;
  StreamSubscription<void>? _sub;
  String? _perfilAtual;

  void _definirMeta(_MetaAvisos meta) {
    if (ref.mounted) {
      ref.read(_metaAvisosProvider.notifier).atualizar(meta);
    }
  }

  _MetaAvisos get _meta => ref.read(_metaAvisosProvider);

  Future<List<Aviso>> _lerCache(String perfilId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final bruto = prefs.getString('$_prefixoCache$perfilId');
      if (bruto == null || bruto.isEmpty) return const [];
      final decoded = jsonDecode(bruto) as List;
      return [for (final item in decoded) Aviso.fromJson(Map<String, dynamic>.from(item as Map))];
    } catch (_) {
      return const [];
    }
  }

  Future<void> _salvarCache(String perfilId, List<Aviso> itens) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = jsonEncode([for (final a in itens.take(60)) a.toJson()]);
      await prefs.setString('$_prefixoCache$perfilId', payload);
    } catch (_) {
      // Cache local é melhor esforço; nunca impede a leitura da tela.
    }
  }

  @override
  Future<List<Aviso>> build() async {
    final sessao = ref.watch(sessaoProvider);
    _sub?.cancel();
    _sub = null;
    _proximoCursor = null;

    if (sessao == null) {
      _perfilAtual = null;
      _definirMeta(const _MetaAvisos());
      return const [];
    }

    final perfilId = sessao.user.id;
    _perfilAtual = perfilId;
    ref.listen(sincronizarDispositivoProvider, (_, _) {});
    final repo = ref.watch(avisosRepositorioProvider);

    _sub = repo.mudancas(perfilId).listen((_) {
      unawaited(recarregar());
    });
    ref.onDispose(() {
      _sub?.cancel();
      _sub = null;
    });

    try {
      final pagina = await repo.listar(limite: 30);
      _proximoCursor = pagina.proximoCursor;
      _definirMeta(
        _MetaAvisos(
          naoLidas: pagina.naoLidas,
          semConexao: false,
          temMais: pagina.proximoCursor != null,
        ),
      );
      unawaited(_salvarCache(perfilId, pagina.itens));
      return pagina.itens;
    } on ErroApp catch (e) {
      if (e.codigo == 'sem_conexao') {
        final cache = await _lerCache(perfilId);
        if (cache.isNotEmpty) {
          _definirMeta(
            _MetaAvisos(
              naoLidas: cache.where((a) => !a.lida).length,
              semConexao: true,
              temMais: false,
            ),
          );
          return cache;
        }
      }
      _definirMeta(const _MetaAvisos());
      rethrow;
    }
  }

  Future<void> recarregar() async {
    final perfilId = _perfilAtual;
    if (perfilId == null) return;
    final repo = ref.read(avisosRepositorioProvider);
    try {
      final pagina = await repo.listar(limite: 30);
      _proximoCursor = pagina.proximoCursor;
      _definirMeta(
        _MetaAvisos(
          naoLidas: pagina.naoLidas,
          semConexao: false,
          temMais: pagina.proximoCursor != null,
        ),
      );
      state = AsyncData(pagina.itens);
      unawaited(_salvarCache(perfilId, pagina.itens));
    } on ErroApp catch (e) {
      final atuais = state.value;
      if (e.codigo == 'sem_conexao' && atuais != null) {
        _definirMeta(_meta.copyWith(semConexao: true, carregandoMais: false));
        return;
      }
      if (atuais == null) {
        state = AsyncError(e, StackTrace.current);
      }
    }
  }

  Future<void> carregarMais() async {
    final cursor = _proximoCursor;
    final atuais = state.value;
    if (cursor == null || atuais == null || _meta.carregandoMais) return;
    _definirMeta(_meta.copyWith(carregandoMais: true));
    final repo = ref.read(avisosRepositorioProvider);
    try {
      final pagina = await repo.listar(antes: cursor, limite: 30);
      _proximoCursor = pagina.proximoCursor;
      final ids = {for (final a in atuais) a.id};
      final combinados = [
        ...atuais,
        for (final novo in pagina.itens)
          if (!ids.contains(novo.id)) novo,
      ];
      _definirMeta(
        _MetaAvisos(
          naoLidas: pagina.naoLidas,
          semConexao: false,
          temMais: pagina.proximoCursor != null,
          carregandoMais: false,
        ),
      );
      state = AsyncData(combinados);
    } on ErroApp catch (e) {
      _definirMeta(
        _meta.copyWith(
          semConexao: e.codigo == 'sem_conexao' ? true : _meta.semConexao,
          carregandoMais: false,
        ),
      );
    }
  }

  Future<void> marcarComoLida(String id) async {
    final atuais = state.value;
    final jaLida = atuais?.any((a) => a.id == id && a.lida) ?? false;
    if (atuais != null && !jaLida) {
      final atualizados = [
        for (final a in atuais) a.id == id ? a.copyWith(lida: true) : a,
      ];
      state = AsyncData(atualizados);
      final novoContador = _meta.naoLidas > 0 ? _meta.naoLidas - 1 : 0;
      _definirMeta(_meta.copyWith(naoLidas: novoContador));
      if (_perfilAtual != null) {
        unawaited(_salvarCache(_perfilAtual!, atualizados));
      }
    }
    try {
      await ref.read(avisosRepositorioProvider).marcarLida(id);
    } on ErroApp catch (e) {
      if (e.codigo == 'sem_conexao') {
        _definirMeta(_meta.copyWith(semConexao: true));
      }
    }
  }
}

final avisosProvider = AsyncNotifierProvider<AvisosNotifier, List<Aviso>>(
  AvisosNotifier.new,
  retry: (_, _) => null,
);

/// Quantidade de avisos não lidos do usuário logado (contador da aba Avisos).
final naoLidasProvider = Provider<int>((ref) {
  ref.watch(avisosProvider);
  return ref.watch(_metaAvisosProvider).naoLidas;
});

/// Indica que a lista exibida veio do cache por falta de conexão.
final avisosSemConexaoProvider = Provider<bool>((ref) => ref.watch(_metaAvisosProvider).semConexao);

/// Indica se o carregamento da próxima página está em andamento.
final avisosCarregandoMaisProvider = Provider<bool>((ref) => ref.watch(_metaAvisosProvider).carregandoMais);
