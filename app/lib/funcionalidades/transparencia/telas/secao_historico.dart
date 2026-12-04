import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../dominio/verificacao/encadeamento.dart';
import '../../../nucleo/componentes.dart';
import '../../../nucleo/formatacao.dart';
import '../estado/transparencia_providers.dart';

class SecaoHistorico extends ConsumerStatefulWidget {
  const SecaoHistorico(this.bolaoId, {super.key});
  final String bolaoId;

  @override
  ConsumerState<SecaoHistorico> createState() => _SecaoHistoricoState();
}

class _SecaoHistoricoState extends ConsumerState<SecaoHistorico> {
  final _mais = <Map<String, dynamic>>[];
  int? _cursor;
  bool _paginou = false;
  bool _carregando = false;
  bool _erro = false;

  Future<void> _carregarMais(int cursor) async {
    setState(() {
      _carregando = true;
      _erro = false;
    });
    try {
      final pagina = await ref
          .read(transparenciaRepositorioProvider)
          .historico(widget.bolaoId, antesSeq: cursor);
      if (!mounted) return;
      setState(() {
        _mais.addAll(pagina.eventos);
        _cursor = pagina.proximoAntesSeq;
        _paginou = true;
      });
    } catch (_) {
      if (mounted) setState(() => _erro = true);
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final consulta = historicoTransparenciaProvider(widget.bolaoId);
    final resposta = ref.watch(consulta);
    final pagina = resposta.value;
    final cursor = _paginou ? _cursor : pagina?.proximoAntesSeq;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Histórico completo',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        if (pagina != null) ...[
          if (pagina.eventos.isEmpty) const Text('Ainda não há eventos.'),
          for (final evento in [...pagina.eventos, ..._mais])
            _EventoHistorico(evento),
          if (pagina.eventos.isNotEmpty)
            _Encadeamento([...pagina.eventos, ..._mais]),
          if (_erro)
            const FaixaAviso(
              'Não foi possível carregar mais eventos.',
              tipo: TipoFaixa.erro,
            ),
          if (cursor != null)
            TextButton(
              onPressed: _carregando ? null : () => _carregarMais(cursor),
              child: Text(_carregando ? 'Carregando…' : 'Carregar mais'),
            ),
        ] else if (resposta.hasError)
          TextButton(
            onPressed: () => ref.invalidate(consulta),
            child: const Text('Recarregar histórico'),
          )
        else
          const Padding(
            padding: EdgeInsets.all(12),
            child: CircularProgressIndicator(),
          ),
      ],
    );
  }
}

class _EventoHistorico extends StatelessWidget {
  const _EventoHistorico(this.evento);
  final Map<String, dynamic> evento;

  @override
  Widget build(BuildContext context) {
    final data = DateTime.tryParse(evento['ocorrido_em'] as String? ?? '');
    final tipo = (evento['tipo'] as String).replaceAll('_', ' ');
    final hash = evento['hash_hex'] as String? ?? '';
    final anterior = evento['hash_anterior_hex'] as String? ?? '';
    final papel = switch (evento['papel_ator']) {
      'organizador' => 'Organizador',
      'coorganizador' => 'Co-organizador',
      'participante' => 'Participante',
      'equipe' => 'Equipe',
      _ => 'Sistema',
    };
    return ListTile(
      title: Text('${tipo[0].toUpperCase()}${tipo.substring(1)}'),
      subtitle: Text(
        [papel, if (data != null) formatarDataHora(data)].join(' · '),
      ),
      trailing: Text(hash.length > 8 ? hash.substring(0, 8) : hash),
      onTap: () => showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Evento ${evento['seq']}'),
          content: SingleChildScrollView(
            child: SelectableText('Hash\n$hash\n\nHash anterior\n$anterior'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Fechar'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Encadeamento extends StatelessWidget {
  const _Encadeamento(this.eventos);
  final List<Map<String, dynamic>> eventos;

  @override
  Widget build(BuildContext context) {
    final quebra = primeiroEloQuebrado(eventos);
    if (quebra != null) {
      return FaixaAviso(
        'Não confere: elo quebrado no evento $quebra',
        tipo: TipoFaixa.erro,
      );
    }
    final n = eventos.length;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        n == 1
            ? 'O encadeamento confere no evento carregado'
            : 'O encadeamento confere nos $n eventos carregados',
      ),
    );
  }
}
