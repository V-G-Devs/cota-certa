import type { DadosPublicos } from "../_shared/infra/verificacao_publica.ts";

const situacoes = {
  paga_incluida: "paga e incluída nos jogos",
  reservada_nao_paga: "reservada, pendente de pagamento",
  ficou_de_fora: "ficou de fora no fim do prazo de confirmação",
};

export function previaVerificacao(dados: DadosPublicos | null, urlPublica: string) {
  const imagem_url = urlPublica.replace(/\/+$/, "") + "/og/verificacao.png";
  const cota = dados?.cota;
  if (!cota || cota.situacao === "inativa" || cota.numero == null || cota.total_cotas == null) {
    return {
      titulo: "Código não encontrado · Cota Certa",
      descricao: "Confira o código de verificação da cota.",
      imagem_url,
    };
  }
  const selo = dados?.lista?.codigo_publico;
  const descricao = [
    `Cota ${cota.numero} de ${cota.total_cotas}`,
    situacoes[cota.situacao],
    selo && /^[0-9A-F]{4}-[0-9A-F]{4}$/.test(selo) ? `lista ${selo}` : null,
  ].filter(Boolean).join(" · ");
  return { titulo: "Cota verificada · Cota Certa", descricao, imagem_url };
}

export function comPrevia(tratar: (req: Request) => Promise<Response>, urlPublica: string) {
  return async (req: Request): Promise<Response> => {
    const resposta = await tratar(req);
    if (
      req.method !== "GET" || new URL(req.url).searchParams.get("formato") !== "previa" ||
      (resposta.status !== 200 && resposta.status !== 404)
    ) {
      return resposta;
    }
    const dados = resposta.status === 200 ? await resposta.json() as DadosPublicos : null;
    const headers = new Headers(resposta.headers);
    headers.set("Cache-Control", "public, max-age=60");
    return Response.json(previaVerificacao(dados, urlPublica), { headers });
  };
}
