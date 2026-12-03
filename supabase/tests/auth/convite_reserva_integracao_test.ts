// F05 (integração, stack local de verdade com Edge Functions): o organizador publica; o visitante lê
// /b/CODIGO pela Edge obter_convite sem conta (só contagens, sem nomes nem telefones); o participante
// reserva pela RPC e a mesma Edge, com o JWT dele, mostra a própria situação; a Edge da prévia
// devolve os dados Open Graph; dez códigos errados do mesmo IP recebem 429 (Review Focus 5).
// Rodar com o stack completo (`supabase start`, com edge-runtime).
import { assert, assertEquals, assertMatch } from "jsr:@std/assert@1";
import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
import { CAPTCHA, CODIGO, FONE_6, FONE_7, novo, URL } from "./_cliente.ts";

const CHAVE = Deno.env.get("SUPABASE_ANON_KEY") ?? Deno.env.get("PUBLISHABLE_KEY") ?? "";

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

/** GET direto na Edge (como o navegador do visitante). O IP vai em `cf-connecting-ip`, como a
 * plataforma do Supabase faz no hospedado; `forjado` simula um x-forwarded-for escrito pelo cliente. */
async function getEdge(
  nome: string,
  query: string,
  ip: string,
  jwt?: string,
  forjado?: string,
): Promise<{ status: number; corpo: Record<string, unknown> }> {
  const r = await fetch(`${URL}/functions/v1/${nome}?${query}`, {
    headers: {
      apikey: CHAVE,
      authorization: `Bearer ${jwt ?? CHAVE}`,
      "cf-connecting-ip": ip,
      ...(forjado ? { "x-forwarded-for": forjado } : {}),
    },
  });
  return { status: r.status, corpo: await r.json() };
}

const ipAleatorio = () => `10.${crypto.getRandomValues(new Uint8Array(3)).join(".")}`;

Deno.test("convite público → reserva → situação do logado → prévia → limite por IP", async (t) => {
  const org = await entrar(FONE_6);
  const bruno = await entrar(FONE_7);
  const sufixo = crypto.randomUUID();
  const ip = ipAleatorio();

  const concursos = await org.rpc("listar_concursos_disponiveis");
  assertEquals(concursos.error, null);
  const criado = await org.rpc("criar_bolao", {
    p_nome: "Bolão do Convite 2026",
    p_concurso_id: concursos.data[0].id,
    p_cor: "floresta",
    p_chave_idempotencia: `convite-${sufixo}`,
  });
  assertEquals(criado.error, null);
  const bolaoId: string = criado.data.bolao_id;
  const codigo: string = criado.data.codigo;
  const edicao = await org.rpc("editar_rascunho", {
    p_bolao_id: bolaoId,
    p_campos: {
      chave_pix_tipo: "cpf",
      chave_pix: "529.982.247-25",
      nome_recebedor: "Carlos A. Silva",
      cota_ct: 2500,
      total_cotas: 20,
      max_por_pessoa: 4,
    },
  });
  assertEquals(edicao.error, null);
  const pub = await org.rpc("publicar_bolao", {
    p_bolao_id: bolaoId,
    p_chave_idempotencia: `convite-pub-${sufixo}`,
  });
  assertEquals(pub.error, null);

  await t.step("visitante lê o convite em minúsculas, sem conta", async () => {
    const r = await getEdge("obter_convite", `codigo=${codigo.toLowerCase()}%20`, ip);
    assertEquals(r.status, 200);
    assertEquals(r.corpo.situacao, "ok");
    assertEquals((r.corpo.contagens as { disponiveis: number }).disponiveis, 20);
    assertEquals(r.corpo.minha_situacao, null);
  });

  await t.step("participante reserva 2 cotas pela RPC (toque duplo devolve a mesma)", async () => {
    const pedido = {
      p_codigo: codigo,
      p_quantidade: 2,
      p_nome: "Bruno Lima Souza",
      p_dividida_com: null,
      p_declarou_18: true,
      p_versao_combinados: 1,
      p_chave_idempotencia: `reserva-${sufixo}`,
    };
    const r1 = await bruno.rpc("reservar_cotas", pedido);
    assertEquals(r1.error, null);
    assertEquals(r1.data.numeros, [1, 2]);
    assertEquals(r1.data.total_ct, 5000);
    const r2 = await bruno.rpc("reservar_cotas", pedido);
    assertEquals(r2.data.reserva_id, r1.data.reserva_id);
    const tabela = await bruno.from("cota").select("*");
    assert(tabela.error, "cliente não lê a tabela de cotas");
  });

  await t.step("visitante vê só números; logado vê a própria situação", async () => {
    const anon = await getEdge("obter_convite", `codigo=${codigo}`, ip);
    const contagens = anon.corpo.contagens as { reservadas: number; participantes: number };
    assertEquals(contagens.reservadas, 2);
    assertEquals(contagens.participantes, 1);
    const texto = JSON.stringify(anon.corpo);
    assert(!/Bruno|Souza|5569900000007|phone|telefone/i.test(texto), "sem nome nem telefone");

    const { data } = await bruno.auth.getSession();
    const logado = await getEdge(
      "obter_convite",
      `codigo=${codigo}`,
      ip,
      data.session!.access_token,
    );
    const minha = logado.corpo.minha_situacao as { cotas: number; papel: string };
    assertEquals(minha.cotas, 2);
    assertEquals(minha.papel, "participante");
  });

  await t.step("prévia Open Graph com contagem e capa versionada", async () => {
    const r = await getEdge("gerar_previa_convite", `codigo=${codigo}`, ip);
    assertEquals(r.status, 200);
    assertEquals(r.corpo.titulo, "Bolão do Convite 2026");
    assert(String(r.corpo.descricao).includes("2 de 20 cotas reservadas"));
    assertMatch(String(r.corpo.imagem_url), new RegExp(`codigo=${codigo}&capa=1&v=0$`));
    assert(!/Bruno/.test(JSON.stringify(r.corpo)));
  });

  await t.step("RF5: dez códigos errados do mesmo IP → o 11º e o certo recebem 429", async () => {
    const ipVarredura = ipAleatorio();
    for (let i = 0; i < 10; i++) {
      const r = await getEdge("obter_convite", `codigo=ERRADO${i}X`, ipVarredura);
      assertEquals(r.status, 404);
    }
    assertEquals((await getEdge("obter_convite", "codigo=ERRADO10X", ipVarredura)).status, 429);
    const certo = await getEdge("obter_convite", `codigo=${codigo}`, ipVarredura);
    assertEquals([certo.status, certo.corpo.erro], [429, "muitas_tentativas"]);
    const forjado = await getEdge(
      "obter_convite",
      `codigo=${codigo}`,
      ipVarredura,
      undefined,
      ipAleatorio(),
    );
    assertEquals(forjado.status, 429, "x-forwarded-for forjado não troca a chave do limite");
    assertEquals((await getEdge("obter_convite", `codigo=${codigo}`, ip)).status, 200);
  });

  await org.auth.signOut();
  await bruno.auth.signOut();
});
