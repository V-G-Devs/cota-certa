import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../funcionalidades/auth/estado/sessao.dart';
import '../../nucleo/supabase.dart';
import 'painel_ocorrencias_repositorio.dart';

final painelOcorrenciasRepositorioProvider =
    Provider<PainelOcorrenciasRepositorio>(
      (ref) => PainelOcorrenciasRepositorio(ref.watch(supabaseProvider)),
    );

final filaOcorrenciasProvider = FutureProvider.autoDispose
    .family<List<ItemFila>, String?>((ref, estado) {
      ref.watch(sessaoProvider.select((sessao) => sessao?.user.id));
      return ref
          .watch(painelOcorrenciasRepositorioProvider)
          .fila(estado: estado);
    }, retry: (_, _) => null);

const estadosOcorrencia = {
  'recebida': 'Recebida',
  'em_triagem': 'Em triagem',
  'em_analise': 'Em análise',
  'encerrada': 'Encerrada',
  'arquivada': 'Arquivada',
};

const prioridadesOcorrencia = {
  'critica': 'Crítica',
  'alta': 'Alta',
  'normal': 'Normal',
};

String rotuloTipoOcorrencia(String tipo) => switch (tipo) {
  'denuncia_troca_pix' => 'Troca de chave Pix',
  'denuncia_organizador' => 'Denúncia sobre organizador',
  'denuncia_pagamento' => 'Denúncia sobre pagamento',
  'denuncia_premio' => 'Denúncia sobre prêmio',
  'denuncia_outro' => 'Outra denúncia',
  'registro_nao_declarado' => 'Registro não declarado',
  'contestacao_repasse' => 'Contestação de repasse',
  'privacidade_exportacao' => 'Exportação de dados',
  'privacidade_exclusao' => 'Exclusão de conta',
  _ => 'Ocorrência',
};

List<String> transicoesOcorrencia(String estado) => switch (estado) {
  'recebida' => const ['em_triagem', 'arquivada'],
  'em_triagem' => const ['em_analise', 'encerrada', 'arquivada'],
  'em_analise' => const ['encerrada', 'em_triagem'],
  _ => const [],
};
