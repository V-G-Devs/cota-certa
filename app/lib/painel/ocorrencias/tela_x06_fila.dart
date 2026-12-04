import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../nucleo/erros.dart';
import '../../nucleo/formatacao.dart';
import 'ocorrencias_providers.dart';

class TelaX06Fila extends ConsumerStatefulWidget {
  const TelaX06Fila({super.key});

  @override
  ConsumerState<TelaX06Fila> createState() => _TelaX06FilaState();
}

class _TelaX06FilaState extends ConsumerState<TelaX06Fila> {
  String? _estado;

  @override
  Widget build(BuildContext context) {
    final fila = ref.watch(filaOcorrenciasProvider(_estado));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ocorrências'),
        actions: [
          TextButton(
            onPressed: () => context.go('/resultado'),
            child: const Text('Resultado'),
          ),
          IconButton(
            tooltip: 'Atualizar fila',
            onPressed: () => ref.invalidate(filaOcorrenciasProvider(_estado)),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: DropdownButton<String>(
              value: _estado ?? '',
              onChanged: (valor) =>
                  setState(() => _estado = valor == '' ? null : valor),
              items: [
                const DropdownMenuItem(
                  value: '',
                  child: Text('Todos os estados'),
                ),
                for (final estado in estadosOcorrencia.entries)
                  DropdownMenuItem(
                    value: estado.key,
                    child: Text(estado.value),
                  ),
              ],
            ),
          ),
          Expanded(
            child: fila.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(
                child: Text(
                  e is ErroApp
                      ? e.mensagem
                      : 'Não foi possível carregar a fila.',
                ),
              ),
              data: (itens) => itens.isEmpty
                  ? const Center(child: Text('Nenhuma ocorrência.'))
                  : ListView.builder(
                      itemCount: itens.length,
                      itemBuilder: (context, i) {
                        final item = itens[i];
                        return ListTile(
                          title: Text(item.protocolo),
                          subtitle: Text(
                            [
                              rotuloTipoOcorrencia(item.tipo),
                              prioridadesOcorrencia[item.prioridade] ??
                                  'Prioridade desconhecida',
                              estadosOcorrencia[item.estado] ??
                                  'Estado desconhecido',
                              ?item.bolaoNome,
                              ?item.responsavel,
                              formatarDataHora(item.criadaEm),
                            ].join(' · '),
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => context.push(
                            '/ocorrencias/${item.id}',
                            extra: item,
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
