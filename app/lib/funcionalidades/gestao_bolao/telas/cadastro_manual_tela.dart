import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../convite/dados/modelos_convite.dart' show ReservaFeita;
import '../../convite/estado/reserva_pendente_provider.dart' show chaveIdempotenciaReserva;
import '../../painel/estado/painel_providers.dart';
import '../dados/gestao_repositorio.dart';

/// "Cadastrar participante" (F05.12, D-13.7): pessoa sem celular verificado; o organizador informa o
/// nome, a quantidade e o 18+ declarado. Uma chave de idempotência por formulário (repetir não duplica).
class CadastroManualTela extends ConsumerStatefulWidget {
  const CadastroManualTela({super.key, required this.bolaoId});
  final String bolaoId;

  @override
  ConsumerState<CadastroManualTela> createState() => _CadastroManualTelaState();
}

class _CadastroManualTelaState extends ConsumerState<CadastroManualTela> {
  final _nome = TextEditingController();
  int _quantidade = 1;
  bool _dezoito = false;
  bool _enviando = false;
  String? _aviso;
  String _chave = chaveIdempotenciaReserva();
  ({String nome, ReservaFeita reserva})? _feita;

  @override
  void initState() {
    super.initState();
    _nome.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  bool get _pronto => !_enviando && _dezoito && _nome.text.trim().length >= 2;

  Future<void> _cadastrar() async {
    final nome = _nome.text.trim();
    setState(() {
      _enviando = true;
      _aviso = null;
    });
    // a tela pode fechar antes da resposta: o container vale depois do dispose, o ref não
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      final r = await container.read(gestaoRepositorioProvider).cadastrarManual(
            bolaoId: widget.bolaoId,
            nome: nome,
            quantidade: _quantidade,
            declarou18: _dezoito,
            chave: _chave,
          );
      container.invalidate(painelProvider(widget.bolaoId));
      if (!mounted) return;
      setState(() {
        _feita = (nome: nome, reserva: r);
        _nome.clear();
        _quantidade = 1;
        _dezoito = false;
        _chave = chaveIdempotenciaReserva();
      });
    } on ErroApp catch (e) {
      if (mounted) setState(() => _aviso = e.mensagem);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(painelProvider(widget.bolaoId)).value;
    final maximo = math.max(1, math.min(p?.maxPorPessoa ?? 1, p?.livres ?? 1));
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Voltar',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/bolao/${widget.bolaoId}'),
        ),
        title: const Text('Cadastrar participante', style: TextStyle(fontSize: 16)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            const FaixaAviso('Sem celular verificado. Você entrega o bilhete para ela.'),
            const SizedBox(height: 12),
            if (_feita != null) ...[
              FaixaAviso(
                '${_feita!.reserva.numeros.length == 1 ? 'Cota' : 'Cotas'} ${_feita!.reserva.numeros.join(', ')} '
                '${_feita!.reserva.numeros.length == 1 ? 'reservada' : 'reservadas'} para ${_feita!.nome}',
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              key: const Key('manual-nome'),
              controller: _nome,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nome da pessoa'),
            ),
            Row(
              children: [
                const Expanded(child: Text('Quantas cotas?', style: TextStyle(fontWeight: FontWeight.w700))),
                IconButton(
                  key: const Key('manual-menos'),
                  tooltip: 'Menos uma cota',
                  onPressed: _quantidade > 1 ? () => setState(() => _quantidade--) : null,
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                Text('$_quantidade', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                IconButton(
                  key: const Key('manual-mais'),
                  tooltip: 'Mais uma cota',
                  onPressed: _quantidade < maximo ? () => setState(() => _quantidade++) : null,
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
            CheckboxListTile(
              key: const Key('manual-18'),
              contentPadding: EdgeInsets.zero,
              value: _dezoito,
              onChanged: (v) => setState(() => _dezoito = v ?? false),
              title: const Text('A pessoa declarou ter 18 anos ou mais'),
            ),
            if (_aviso != null) ...[
              FaixaAviso(_aviso!, tipo: TipoFaixa.erro),
              const SizedBox(height: 8),
            ],
            FilledButton(
              onPressed: _pronto ? _cadastrar : null,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              child: const Text('Cadastrar e reservar'),
            ),
          ],
        ),
      ),
    );
  }
}
