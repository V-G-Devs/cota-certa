import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/idempotencia.dart';
import '../dados/modelos.dart';
import '../estado/registro_providers.dart';

class DialogoValorPago extends ConsumerStatefulWidget {
  const DialogoValorPago({super.key, required this.folha});
  final FolhaRegistro folha;

  @override
  ConsumerState<DialogoValorPago> createState() => _DialogoValorPagoState();
}

class _DialogoValorPagoState extends ConsumerState<DialogoValorPago> {
  late final _valor = TextEditingController(
    text: formatarCentavos(widget.folha.esperadoCt),
  );
  final _chaves = ChavesDeAcao();
  bool _ocupado = false;
  ErroApp? _erro;

  @override
  void dispose() {
    _valor.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    final valorCt = lerCentavos(_valor.text);
    if (valorCt == null) {
      setState(
        () => _erro = ErroApp(
          'valor_pago_invalido',
          mensagemDoCodigo('valor_pago_invalido'),
        ),
      );
      return;
    }
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    final acao = 'valor:$valorCt';
    try {
      final resultado = await ref
          .read(registroRepositorioProvider)
          .concluir(
            widget.folha.bolaoId,
            valorCt,
            [],
            null,
            _chaves.para(acao),
          );
      if (!mounted) return;
      _chaves.concluir(acao);
      ref.invalidate(folhaProvider(widget.folha.bolaoId));
      Navigator.of(context).pop(resultado);
    } on ErroApp catch (erro) {
      if (mounted) setState(() => _erro = erro);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  String _mensagem(ErroApp erro) {
    if (erro.codigo != 'registro_incompleto' || erro.detalhe == null) {
      return erro.mensagem;
    }
    try {
      final ordens = jsonDecode(erro.detalhe!);
      if (ordens is List &&
          ordens.isNotEmpty &&
          ordens.every((ordem) => ordem is int)) {
        return 'Faltam os jogos ${ordens.join(', ')}';
      }
    } on FormatException {
      // A mensagem do catálogo cobre respostas sem a lista de ordens.
    }
    return erro.mensagem;
  }

  void _irPara(String sufixo) {
    final roteador = GoRouter.of(context);
    Navigator.of(context).pop();
    roteador.go('/bolao/${widget.folha.bolaoId}/$sufixo');
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Informar valor pago na lotérica'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Total esperado: ${formatarCentavos(widget.folha.esperadoCt)}'),
        TextField(
          controller: _valor,
          enabled: !_ocupado,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Valor pago em reais'),
        ),
        if (_erro case final erro?) ...[
          const SizedBox(height: 12),
          Text(_mensagem(erro)),
          if (erro.codigo == 'registro_incompleto')
            TextButton(
              onPressed: () => _irPara('registro/nao-registrados'),
              child: const Text('Alguns jogos não foram registrados'),
            ),
          if (erro.codigo == 'nenhuma_aposta_registrada')
            TextButton(
              onPressed: () => _irPara('cancelar'),
              child: const Text('Cancelar bolão'),
            ),
        ],
      ],
    ),
    actions: [
      TextButton(
        onPressed: _ocupado ? null : () => Navigator.of(context).pop(),
        child: const Text('Voltar'),
      ),
      FilledButton(
        onPressed: _ocupado ? null : _enviar,
        child: const Text('Concluir registro'),
      ),
    ],
  );
}
