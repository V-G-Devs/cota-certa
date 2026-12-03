import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../nucleo/erros.dart';
import '../../../nucleo/supabase.dart';
import '../dados/rateio_repositorio.dart';
import '../dados/repasses_repositorio.dart';

typedef AnexadorComprovante = Future<String?> Function(
  String bolaoId,
  String categoria,
);

final rateioRepositorioProvider = Provider<RateioRepositorio>((ref) {
  final cliente = ref.watch(supabaseProvider);
  return RateioRepositorio(
    (nome, params) => cliente.rpc(nome, params: params),
    (funcao, corpo) async {
      final resp = await cliente.functions.invoke(funcao, body: corpo);
      final data = resp.data;
      if (data is Map<String, dynamic>) return data;
      if (data is String && data.isNotEmpty) {
        return jsonDecode(data) as Map<String, dynamic>;
      }
      return const {};
    },
  );
});

final anexarComprovanteProvider = Provider<AnexadorComprovante>((ref) {
  return (bolaoId, categoria) async {
    final picker = ImagePicker();
    final arquivo = await picker.pickImage(source: ImageSource.gallery);
    if (arquivo == null) return null;
    final bytes = await arquivo.readAsBytes();
    final mime = arquivo.mimeType ?? 'image/jpeg';
    final cliente = ref.read(supabaseProvider);
    final pedido = {
      'bolao_id': bolaoId,
      'categoria': categoria,
      'mime': mime,
      'bytes': bytes.length,
    };
    try {
      final resp = await cliente.functions
          .invoke('autorizar_upload', body: pedido)
          .timeout(const Duration(seconds: 20));
      final data = (resp.data as Map).cast<String, dynamic>();
      final arquivoId = data['arquivo_id'] as String;
      await cliente.storage
          .from(data['bucket'] as String)
          .uploadBinaryToSignedUrl(
            data['path'] as String,
            data['token'] as String,
            bytes,
            FileOptions(contentType: mime),
          )
          .timeout(const Duration(seconds: 45));
      await cliente.functions
          .invoke(
            'autorizar_upload',
            body: {...pedido, 'arquivo_id': arquivoId},
          )
          .timeout(const Duration(seconds: 30));
      return arquivoId;
    } on FunctionException catch (e) {
      final detalhes = e.details;
      final codigo = detalhes is Map && detalhes['codigo'] is String
          ? detalhes['codigo'] as String
          : 'erro_inesperado';
      throw ErroApp(codigo, mensagemDoCodigo(codigo));
    }
  };
});

void _assinarBroadcastRateio(Ref ref, String bolaoId) {
  SupabaseClient cliente;
  try {
    cliente = ref.read(supabaseProvider);
  } catch (_) {
    return;
  }
  final canal = cliente.channel(
    'bolao:$bolaoId',
    opts: const RealtimeChannelConfig(private: true),
  );
  canal
      .onBroadcast(
        event: 'rateio',
        callback: (_) => ref.invalidate(rateioProvider(bolaoId)),
      )
      .subscribe();
  ref.onDispose(() {
    cliente.removeChannel(canal);
  });
}

final rateioProvider = FutureProvider.autoDispose.family<RateioBolao, String>((
  ref,
  bolaoId,
) {
  _assinarBroadcastRateio(ref, bolaoId);
  return ref.read(rateioRepositorioProvider).ler(bolaoId);
});

// A consulta e a URL assinada são feitas como a sessão atual, sob as políticas de RLS.
final abrirComprovanteProvider = Provider<Future<void> Function(String)>((ref) {
  return (id) async {
    final cliente = ref.read(supabaseProvider);
    final dados = await cliente
        .from('arquivo')
        .select('bucket, storage_key')
        .eq('id', id)
        .single()
        .timeout(const Duration(seconds: 15));
    final url = await cliente.storage
        .from(dados['bucket'] as String)
        .createSignedUrl(dados['storage_key'] as String, 300)
        .timeout(const Duration(seconds: 15));
    if (!await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    )) {
      throw ErroApp('erro_inesperado', mensagemDoCodigo('erro_inesperado'));
    }
  };
});

final repassesRepositorioProvider = Provider<RepassesRepositorio>((ref) {
  final cliente = ref.watch(supabaseProvider);
  return RepassesRepositorio(
    (nome, params) => cliente.rpc(nome, params: params),
  );
});

final repassesProvider = FutureProvider.autoDispose.family<Repasses, String>((
  ref,
  bolaoId,
) {
  ref.listen(rateioProvider(bolaoId), (anterior, atual) {
    if (anterior?.hasValue == true && atual.hasValue) ref.invalidateSelf();
  });
  return ref.read(repassesRepositorioProvider).ler(bolaoId);
});
