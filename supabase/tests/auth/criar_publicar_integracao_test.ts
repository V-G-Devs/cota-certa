// F04 (integração, stack local de verdade com Edge Functions): login por código → aceite → criar →
// chave Pix → simular (Edge) → Pix de teste (Edge) → publicar → meus bolões → painel. Outro usuário
// recebe 403 nas duas Edges. Rodar com o stack completo (`supabase start`, com edge-runtime).
import { assert, assertEquals, assertMatch } from "jsr:@std/assert@1";
import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
import { CAPTCHA, CODIGO, FONE_4, FONE_5, novo } from "./_cliente.ts";

async function entrar(fone: string): Promise<SupabaseClient> {
  const c = novo();
  const envio = await c.auth.signInWithOtp({ phone: fone, options: { captchaToken: CAPTCHA } });
  assertEquals(envio.error, null);
  const { error } = await c.auth.verifyOtp({ phone: fone, token: CODIGO, type: "sms" });
  assertEquals(error, null);
  const docs = await c.rpc("ler_documentos_vigentes");
  assertEquals(docs.error, null);
  const versoes = Object.fromEntries(
    docs.data.map((d: { tipo: string; versao: number }) => [d.tipo, d.versao]),
  );
  const aceite = await c.rpc("registrar_aceites_conta", {
    p_versoes: versoes,
    p_declarou_18: true,
  });
  assertEquals(aceite.error, null);
  return c;
}

/** Status e corpo de uma Edge que respondeu erro (supabase-js joga FunctionsHttpError). */
async function erroDaEdge(e: unknown): Promise<[number, string]> {
  const resposta = (e as { context?: Response }).context;
  assert(resposta, "esperava um erro HTTP da Edge");
  return [resposta.status, (await resposta.json()).erro];
}

Deno.test("criar → chave → simular → Pix de teste → publicar → meus bolões", async (t) => {
  const org = await entrar(FONE_4);
  const outro = await entrar(FONE_5);
  const chave = `integracao-${crypto.randomUUID()}`;

  const concursos = await org.rpc("listar_concursos_disponiveis");
  assertEquals(concursos.error, null);
  assert(concursos.data.length > 0, "seed com um concurso aberto");

  const criado = await org.rpc("criar_bolao", {
    p_nome: "Bolão da Firma 2026",
    p_concurso_id: concursos.data[0].id,
    p_cor: "floresta",
    p_chave_idempotencia: chave,
  });
  assertEquals(criado.error, null);
  const bolaoId: string = criado.data.bolao_id;
  assertMatch(criado.data.codigo, /^[A-Z0-9]{4,12}$/);

  await t.step("chave Pix gravada só como máscara", async () => {
    const r = await org.rpc("editar_rascunho", {
      p_bolao_id: bolaoId,
      p_campos: {
        chave_pix_tipo: "cpf",
        chave_pix: "529.982.247-25",
        nome_recebedor: "Carlos A. Silva",
      },
    });
    assertEquals(r.error, null);
    assertEquals(r.data.chave_pix.mascara, "***.982.247-**");
    assert(!JSON.stringify(r.data).includes("52998224725"));
  });

  await t.step("Edge simular_jogos: 40 x R$ 25 compra 166 jogos de 6", async () => {
    const { data, error } = await org.functions.invoke("simular_jogos", {
      body: { bolao_id: bolaoId },
    });
    assertEquals(error, null);
    assertEquals(data.jogos, 166);
    assertEquals(data.sobraCt, 400);
    const eq = await org.functions.invoke("simular_jogos", {
      body: { bolao_id: bolaoId, formato: "equilibrado" },
    });
    assertEquals(eq.error, null);
    assert(eq.data.suficiente);
  });

  await t.step("Edge gerar_pix_teste: R$ 0,01 para a própria chave", async () => {
    const { data, error } = await org.functions.invoke("gerar_pix_teste", {
      body: { bolao_id: bolaoId },
    });
    assertEquals(error, null);
    assertEquals(data.valor_ct, 1);
    assertEquals(data.nome_recebedor, "Carlos A. Silva");
    assertEquals(data.mascara, "***.982.247-**");
    assert(data.copia_e_cola.includes("0111529982247255204000053039865404" + "0.01"));
    assert(data.copia_e_cola.includes("5914CARLOS A SILVA6006BRASIL"));
    assertEquals(Object.keys(data).sort(), [
      "copia_e_cola",
      "mascara",
      "nome_recebedor",
      "valor_ct",
    ]);
  });

  await t.step("outro usuário recebe 403 nas duas Edges", async () => {
    const pix = await outro.functions.invoke("gerar_pix_teste", { body: { bolao_id: bolaoId } });
    assertEquals(await erroDaEdge(pix.error), [403, "sem_permissao"]);
    const sim = await outro.functions.invoke("simular_jogos", { body: { bolao_id: bolaoId } });
    assertEquals(await erroDaEdge(sim.error), [403, "sem_permissao"]);
  });

  await t.step("publicar congela e compromete a semente", async () => {
    const r = await org.rpc("publicar_bolao", {
      p_bolao_id: bolaoId,
      p_chave_idempotencia: `${chave}-pub`,
    });
    assertEquals(r.error, null);
    assertEquals(r.data.estado, "aberto");
    assertMatch(r.data.compromisso_hex, /^[0-9a-f]{64}$/);
  });

  await t.step("listar_meus_boloes mostra o bolão aberto com contagens", async () => {
    const r = await org.rpc("listar_meus_boloes");
    assertEquals(r.error, null);
    const item = r.data.itens.find((i: { bolao_id: string }) => i.bolao_id === bolaoId);
    assert(item, "bolão publicado na lista");
    assertEquals(item.estado, "aberto");
    assertEquals(item.contagens.livres, 40);
    const alheio = await outro.rpc("listar_meus_boloes");
    assert(!alheio.data.itens.some((i: { bolao_id: string }) => i.bolao_id === bolaoId));
  });

  await t.step("painel do organizador", async () => {
    const r = await org.rpc("ler_painel", { p_bolao_id: bolaoId });
    assertEquals(r.error, null);
    assertEquals(r.data.papel, "organizador");
    assertEquals(r.data.etapas[0].situacao, "atual");
  });

  await org.auth.signOut();
  await outro.auth.signOut();
});
