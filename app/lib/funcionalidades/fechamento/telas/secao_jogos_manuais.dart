import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/tema.dart';
import '../estado/fechamento_providers.dart';

/// Jogos em texto, um por linha, dezenas com dois dígitos.
String textoDosJogos(List<List<int>> jogos) =>
    jogos.map((j) => j.map((d) => d.toString().padLeft(2, '0')).join(' ')).join('\n');

/// Lê um jogo por linha (dezenas separadas por espaço, vírgula ou ponto). Linhas vazias são
/// ignoradas. Devolve a mensagem de erro da primeira linha inválida em [erro].
({List<List<int>> jogos, String? erro}) lerJogos(String texto) {
  final jogos = <List<int>>[];
  for (final linha in texto.split('\n')) {
    final partes = linha.trim().split(RegExp(r'[\s,;.]+')).where((p) => p.isNotEmpty).toList();
    if (partes.isEmpty) continue;
    final dezenas = partes.map(int.tryParse).toList();
    if (dezenas.any((d) => d == null || d < 1 || d > 60)) {
      return (jogos: jogos, erro: 'Jogo ${jogos.length + 1}: use só números de 01 a 60.');
    }
    jogos.add(dezenas.cast<int>());
  }
  return (jogos: jogos, erro: null);
}

/// Aba Manual da E02, só no modo "Eu escolho os números" (D-13.1). O organizador informa os
/// jogos; a montagem usa esses jogos e completa a sobra com surpresinha. Salvar exige conexão.
class SecaoJogosManuais extends ConsumerStatefulWidget {
  const SecaoJogosManuais({
    super.key,
    required this.bolaoId,
    required this.jogos,
    required this.conectado,
  });

  final String bolaoId;
  final List<List<int>> jogos;
  final bool conectado;

  @override
  ConsumerState<SecaoJogosManuais> createState() => _SecaoJogosManuaisState();
}

class _SecaoJogosManuaisState extends ConsumerState<SecaoJogosManuais> {
  late final TextEditingController _texto = TextEditingController(text: textoDosJogos(widget.jogos));
  bool _salvando = false;
  String? _erro;
  String? _sucesso;

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    final lidos = lerJogos(_texto.text);
    if (lidos.erro != null) {
      setState(() {
        _erro = lidos.erro;
        _sucesso = null;
      });
      return;
    }
    setState(() {
      _salvando = true;
      _erro = null;
      _sucesso = null;
    });
    try {
      await ref.read(fechamentoRepositorioProvider).salvarJogosManuais(widget.bolaoId, lidos.jogos);
      if (!mounted) return;
      setState(() => _sucesso = 'Jogos salvos. A lista será montada de novo.');
      ref.invalidate(fechamentoProvider(widget.bolaoId));
    } on ErroApp catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = e.codigo == 'dezenas_invalidas'
            ? 'Cada jogo precisa de 6 a 15 dezenas diferentes, de 01 a 60.'
            : e.mensagem;
      });
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: const Text('Manual', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
        ),
        const SizedBox(height: 4),
        const Text(
          'Seus jogos, um por linha, de 6 a 15 dezenas. O que sobrar do dinheiro vira jogos de 6 da surpresinha.',
          style: TextStyle(color: CoresCotaCerta.textoSecundario),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const Key('campo_jogos_manuais'),
          controller: _texto,
          minLines: 3,
          maxLines: 10,
          keyboardType: TextInputType.multiline,
          decoration: const InputDecoration(hintText: '01 02 03 04 05 06'),
        ),
        if (_erro != null) ...[
          const SizedBox(height: 8),
          FaixaAviso(_erro!, tipo: TipoFaixa.erro),
        ],
        if (_sucesso != null) ...[
          const SizedBox(height: 8),
          FaixaAviso(_sucesso!, tipo: TipoFaixa.info),
        ],
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _salvando || !widget.conectado ? null : _salvar,
          child: Text(_salvando ? 'Salvando...' : 'Salvar jogos'),
        ),
      ],
    );
  }
}
