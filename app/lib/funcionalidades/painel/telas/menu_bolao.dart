import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../dados/painel_repositorio.dart';

/// Item do menu de gestão do bolão: abre uma [rota] ou roda uma [acao] (ex.: confirmação).
class ItemMenuBolao {
  final String rotulo;
  final String? rota;
  final VoidCallback? acao;
  final bool visivel;
  const ItemMenuBolao({required this.rotulo, this.rota, this.acao, required this.visivel})
      : assert((rota == null) != (acao == null), 'rota ou ação, um dos dois');
}

/// Menu "⋮" do painel. Sem item visível, não aparece.
class MenuBolao extends StatelessWidget {
  const MenuBolao({super.key, required this.painel, required this.itens});
  final PainelBolao painel;
  final List<ItemMenuBolao> itens;

  @override
  Widget build(BuildContext context) {
    final visiveis = itens.where((i) => i.visivel).toList();
    if (visiveis.isEmpty) return const SizedBox.shrink();
    return PopupMenuButton<ItemMenuBolao>(
      key: const Key('menu-bolao'),
      tooltip: 'Gerenciar bolão',
      icon: const Icon(Icons.more_vert),
      // push: o voltar do sistema retorna ao painel em vez de fechar o app (PGX-439).
      onSelected: (i) => i.acao != null ? i.acao!() : context.push(i.rota!),
      itemBuilder: (_) => [for (final i in visiveis) PopupMenuItem(value: i, child: Text(i.rotulo))],
    );
  }
}

/// Itens da F04 (só o organizador gerencia; o co-organizador vê o painel sem ações, D-13.7).
List<ItemMenuBolao> itensMenuF04(PainelBolao p) => [
  ItemMenuBolao(rotulo: 'Convite e QR', rota: '/bolao/${p.id}/publicado', visivel: p.organizador),
];

/// Itens da F06 (PGX-462): pagamentos, cobrança e chave Pix, que antes só abriam por aviso.
List<ItemMenuBolao> itensMenuF06(PainelBolao p) {
  final aberto = p.estado == 'aberto';
  return [
    ItemMenuBolao(
      rotulo: 'Pessoas e pagamentos',
      rota: '/bolao/${p.id}/pessoas',
      visivel: p.organizador && p.estado != 'rascunho',
    ),
    ItemMenuBolao(rotulo: 'Cobrar no grupo', rota: '/bolao/${p.id}/cobrar', visivel: p.organizador && aberto),
    ItemMenuBolao(rotulo: 'Trocar chave Pix', rota: '/bolao/${p.id}/chave-pix', visivel: p.organizador && aberto),
  ];
}

/// Itens da F05 (D-13.7, rotas D-13.23): só o organizador. [novoCodigo] abre a confirmação.
List<ItemMenuBolao> itensMenuF05(PainelBolao p, {required VoidCallback novoCodigo}) => [
  ItemMenuBolao(rotulo: 'Aprovar pedidos', rota: '/bolao/${p.id}/pedidos', visivel: p.organizador),
  ItemMenuBolao(rotulo: 'Cadastrar participante', rota: '/bolao/${p.id}/pessoas/manual', visivel: p.organizador),
  ItemMenuBolao(rotulo: 'Co-organizador', rota: '/bolao/${p.id}/co-organizador', visivel: p.organizador),
  ItemMenuBolao(
    rotulo: 'Novo código de convite',
    acao: novoCodigo,
    visivel: p.organizador && p.codigo != null && p.estado != 'cancelado',
  ),
];
