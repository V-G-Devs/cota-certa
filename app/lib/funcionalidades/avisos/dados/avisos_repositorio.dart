import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../nucleo/erros.dart';
import '../../../nucleo/supabase.dart';
import '../../conta/dados/conta_repositorio.dart' show RpcBruta;

/// Um item da caixa de avisos devolvido por `listar_avisos` (F14.2).
class Aviso {
  final String id;
  final String tipo;
  final String titulo;
  final String corpo;
  final String link;
  final String? bolaoId;
  final DateTime criadaEm;
  final bool lida;

  const Aviso({
    required this.id,
    required this.tipo,
    required this.titulo,
    required this.corpo,
    required this.link,
    this.bolaoId,
    required this.criadaEm,
    required this.lida,
  });

  Aviso copyWith({bool? lida}) => Aviso(
    id: id,
    tipo: tipo,
    titulo: titulo,
    corpo: corpo,
    link: link,
    bolaoId: bolaoId,
    criadaEm: criadaEm,
    lida: lida ?? this.lida,
  );

  factory Aviso.fromJson(Map<String, dynamic> j) => Aviso(
    id: j['id'] as String,
    tipo: j['tipo'] as String,
    titulo: j['titulo'] as String,
    corpo: j['corpo'] as String,
    link: j['link'] as String,
    bolaoId: j['bolao_id'] as String?,
    criadaEm: DateTime.parse(j['criada_em'] as String).toUtc(),
    lida: j['lida'] == true,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'tipo': tipo,
    'titulo': titulo,
    'corpo': corpo,
    'link': link,
    'bolao_id': bolaoId,
    'criada_em': criadaEm.toUtc().toIso8601String(),
    'lida': lida,
  };
}

/// Repositório de avisos e dispositivos de push (F14.2 e F14.3).
class AvisosRepositorio {
  AvisosRepositorio(Ref ref)
    : _chamar = ((nome, params) => chamarRpc(ref, nome, params, (v) => v)),
      _cliente = (() {
        try {
          return ref.read(supabaseProvider);
        } catch (_) {
          return null;
        }
      });

  AvisosRepositorio.comRpc(RpcBruta rpc, {SupabaseClient? cliente})
    : _chamar = ((nome, params) async {
        try {
          return await rpc(nome, params);
        } on PostgrestException catch (e) {
          throw erroDePostgrest(e);
        } on ErroApp {
          rethrow;
        } catch (_) {
          throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
        }
      }),
      _cliente = (() => cliente);

  final Future<dynamic> Function(String nome, Map<String, dynamic> params) _chamar;
  final SupabaseClient? Function() _cliente;

  Future<({List<Aviso> itens, DateTime? proximoCursor, int naoLidas})> listar({
    DateTime? antes,
    int limite = 30,
  }) async {
    final r = await _chamar('listar_avisos', {
      'p_antes': antes?.toUtc().toIso8601String(),
      'p_limite': limite,
    });
    final mapa = Map<String, dynamic>.from(r as Map);
    final itens = [
      for (final raw in (mapa['itens'] as List? ?? const []))
        Aviso.fromJson(Map<String, dynamic>.from(raw as Map)),
    ];
    final cursorRaw = mapa['proximo_cursor'] as String?;
    final proximoCursor = cursorRaw == null ? null : DateTime.parse(cursorRaw).toUtc();
    final naoLidas = (mapa['nao_lidas'] as num?)?.toInt() ?? 0;
    return (itens: itens, proximoCursor: proximoCursor, naoLidas: naoLidas);
  }

  Future<DateTime> marcarLida(String id) async {
    final r = await _chamar('marcar_notificacao_lida', {'p_notificacao_id': id});
    return DateTime.parse(r as String).toUtc();
  }

  Future<String> registrarDispositivo(Map<String, dynamic> assinatura, {String? userAgent}) async {
    final r = await _chamar('registrar_dispositivo', {
      'p_assinatura': assinatura,
      'p_user_agent': userAgent,
    });
    return r as String;
  }

  Future<void> removerDispositivo(String endpoint) async {
    await _chamar('remover_dispositivo', {'p_endpoint': endpoint});
  }

  /// Assina mudanças em `public.notificacao` do usuário e avisa também ao reconectar.
  Stream<void> mudancas(String perfilId) {
    final cliente = _cliente();
    if (cliente == null) return const Stream<void>.empty();

    late final StreamController<void> controller;
    RealtimeChannel? canal;
    var jaConectou = false;

    controller = StreamController<void>.broadcast(
      onListen: () {
        canal = cliente.channel('avisos:$perfilId');
        canal!
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'notificacao',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'destinatario_id',
                value: perfilId,
              ),
              callback: (_) {
                if (!controller.isClosed) controller.add(null);
              },
            )
            .subscribe((status, [erro]) {
              if (status == RealtimeSubscribeStatus.subscribed) {
                if (jaConectou && !controller.isClosed) {
                  controller.add(null);
                }
                jaConectou = true;
              }
            });
      },
      onCancel: () {
        if (canal != null) {
          cliente.removeChannel(canal!);
          canal = null;
        }
      },
    );
    return controller.stream;
  }
}
