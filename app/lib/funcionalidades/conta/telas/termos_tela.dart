import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/tema.dart';
import '../../auth/estado/redirecionamento.dart';
import '../dados/modelos.dart';
import '../estado/minha_conta.dart';
import 'folha_documento.dart';
import 'texto_documento.dart';

/// X03 Termos, privacidade e 18+ (`/conta/termos`). Primeiro acesso: nome (se vazio), 18+ e
/// aceite das versões vigentes (L-62). Nova versão para quem já aceitou: "Agora não" (L-63).
/// `modo=leitura`: só os textos e as datas de aceite.
class TermosTela extends ConsumerStatefulWidget {
  const TermosTela({super.key, this.redirectTo, this.modoLeitura = false});
  final String? redirectTo;
  final bool modoLeitura;

  @override
  ConsumerState<TermosTela> createState() => _TermosTelaState();
}

class _TermosTelaState extends ConsumerState<TermosTela> {
  final _nome = TextEditingController();
  bool _maior = false;
  bool _aceito = false;
  bool _salvando = false;
  String? _erro;

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  String get _destino => destinoSeguro(widget.redirectTo);

  bool _nomeValido(String n) {
    final t = n.trim();
    return t.length >= 3 && t.length <= 60;
  }

  Future<void> _salvar(MinhaConta conta, List<DocumentoVigente> docs) async {
    setState(() {
      _salvando = true;
      _erro = null;
    });
    final repo = ref.read(contaRepositorioProvider);
    try {
      if (conta.nome == null) {
        await repo.atualizarPerfil(nome: _nome.text.trim(), revisao: conta.revisao);
        ref.invalidate(minhaContaProvider);
      }
      await repo.registrarAceites(versoes: {for (final d in docs) d.tipo: d.versao}, declarou18: _maior);
      ref.invalidate(minhaContaProvider);
      ref.invalidate(documentosVigentesProvider);
      try {
        await ref.read(minhaContaProvider.future);
      } catch (_) {
        // a conta recarrega sozinha depois; o aceite já foi gravado
      }
      if (!mounted) return;
      // o destino pode devolver para cá (mesma rota, mesmo estado): não fica preso em "salvando"
      setState(() {
        _salvando = false;
        _maior = false;
        _aceito = false;
      });
      context.go(_destino);
    } on ErroApp catch (e) {
      if (!mounted) return;
      if (e.codigo == 'versao_desatualizada') {
        ref.invalidate(documentosVigentesProvider);
        _aceito = false; // aceite vale para a versão lida: precisa marcar de novo
      }
      if (e.codigo == 'revisao_conflito') ref.invalidate(minhaContaProvider);
      setState(() {
        _erro = e.mensagem;
        _salvando = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final conta = ref.watch(minhaContaProvider);
    final docs = ref.watch(documentosVigentesProvider);

    Widget corpo;
    if (docs.hasError || conta.hasError) {
      corpo = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Não foi possível carregar os termos.', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () {
                  ref.invalidate(documentosVigentesProvider);
                  ref.invalidate(minhaContaProvider);
                },
                child: const Text('Tentar de novo'),
              ),
            ],
          ),
        ),
      );
    } else if (!docs.hasValue || !conta.hasValue || conta.value == null) {
      corpo = const Center(child: CircularProgressIndicator());
    } else {
      corpo = _conteudo(conta.value!, docs.value!, recarregando: docs.isLoading);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Termos e privacidade'),
        automaticallyImplyLeading: false,
        leading: widget.modoLeitura
            ? IconButton(
                tooltip: 'Voltar',
                icon: const Icon(Icons.arrow_back),
                onPressed: () => context.canPop() ? context.pop() : context.go('/perfil'),
              )
            : null,
        backgroundColor: CoresCotaCerta.nuvem,
      ),
      body: SafeArea(child: corpo),
    );
  }

  Widget _conteudo(MinhaConta conta, List<DocumentoVigente> docs, {required bool recarregando}) {
    final pedirNome = !widget.modoLeitura && conta.nome == null;
    final pode = _maior && _aceito && !_salvando && !recarregando && (!pedirNome || _nomeValido(_nome.text));
    const muted = TextStyle(fontSize: 14, color: CoresCotaCerta.textoSecundario);

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!widget.modoLeitura)
                  Text(
                    conta.jaAceitou
                        ? 'Os documentos mudaram. Leia a versão nova e aceite para reservar cotas e publicar bolões.'
                        : 'Antes de começar, leia e aceite os documentos do Cota Certa.',
                    style: muted.copyWith(fontSize: 16),
                  ),
                const SizedBox(height: 16),
                for (final d in docs) ...[
                  _CartaoDocumento(doc: d, mostrarTexto: widget.modoLeitura),
                  const SizedBox(height: 12),
                ],
                if (!widget.modoLeitura) ...[
                  if (pedirNome) ...[
                    const SizedBox(height: 4),
                    TextField(
                      key: const Key('campo-nome'),
                      controller: _nome,
                      textCapitalization: TextCapitalization.words,
                      autofillHints: const [AutofillHints.name],
                      maxLength: 60,
                      decoration: InputDecoration(
                        labelText: 'Seu nome',
                        helperText: 'Aparece para o organizador e no bolão.',
                        filled: true,
                        fillColor: CoresCotaCerta.papel,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ],
                  CheckboxListTile(
                    value: _maior,
                    onChanged: _salvando ? null : (v) => setState(() => _maior = v ?? false),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Tenho 18 anos ou mais'),
                  ),
                  CheckboxListTile(
                    value: _aceito,
                    onChanged: _salvando ? null : (v) => setState(() => _aceito = v ?? false),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Li e aceito os Termos de uso e a Política de privacidade'),
                  ),
                  const SizedBox(height: 4),
                  const Text('O Cota Certa é só para maiores de 18 anos.', style: muted),
                  if (_erro != null) ...[const SizedBox(height: 12), FaixaAviso(_erro!, tipo: TipoFaixa.erro)],
                ],
              ],
            ),
          ),
        ),
        if (!widget.modoLeitura)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: pode ? () => _salvar(conta, docs) : null,
                    child: _salvando
                        ? const SizedBox.square(
                            dimension: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.5, color: CoresCotaCerta.papel),
                          )
                        : const Text('Aceitar e continuar'),
                  ),
                ),
                if (conta.jaAceitou)
                  TextButton(onPressed: _salvando ? null : () => context.go(_destino), child: const Text('Agora não')),
              ],
            ),
          ),
      ],
    );
  }
}

class _CartaoDocumento extends StatelessWidget {
  const _CartaoDocumento({required this.doc, required this.mostrarTexto});
  final DocumentoVigente doc;
  final bool mostrarTexto;

  @override
  Widget build(BuildContext context) {
    final aceitoEm = doc.aceitoEm;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: CoresCotaCerta.papel, borderRadius: BorderRadius.circular(18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${doc.titulo} · versão ${doc.versao}',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          const SizedBox(height: 4),
          Text(
            aceitoEm != null ? 'Aceito em ${formatarDataHora(aceitoEm)}' : 'Ainda não aceito',
            style: const TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario),
          ),
          if (mostrarTexto) ...[
            const SizedBox(height: 12),
            TextoDocumento(doc.conteudo), // PGX-442
          ] else
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => mostrarDocumento(context, doc.tipo),
                style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 44)),
                child: Text('Ler ${doc.titulo.toLowerCase()}'),
              ),
            ),
        ],
      ),
    );
  }
}
