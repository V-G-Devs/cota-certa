// F09 (integração, stack local de verdade com Edge Functions): a Edge gerar_folha_pdf recebe o JWT de
// quem pediu e chama ler_folha_registro com ele; a RPC decide o acesso. Bolão montado criado direto no
// banco (lista selada com 25 jogos). Confere: sem sessão e com a chave anônima → 403; pessoa de fora
// → 403 sem_permissao; organizador e co-organizador → PDF A4 com 2 páginas e o código do selo no nome.
// Rodar com o stack completo (`supabase start`, com edge-runtime):
// `deno test --allow-net --allow-env --allow-read supabase/tests/edge/`.
import { assertEquals, assertMatch } from "jsr:@std/assert@1";
import postgres from "npm:postgres@3";
import { PDFDocument } from "npm:pdf-lib@1.17.1";

// Valores públicos do stack local de desenvolvimento (não são segredos).
const DB_URL = Deno.env.get("DB_URL_LOCAL") ??
  "postgresql://postgres:postgres@127.0.0.1:54322/postgres";
const URL_API = Deno.env.get("SUPABASE_URL") ?? Deno.env.get("API_URL") ?? "http://127.0.0.1:54321";
const CHAVE = Deno.env.get("SUPABASE_ANON_KEY") ?? Deno.env.get("PUBLISHABLE_KEY") ?? "";
const JWT_SECRET = Deno.env.get("JWT_SECRET") ??
  "super-secret-jwt-token-with-at-least-32-characters-long";

function b64url(dados: Uint8Array | string): string {
  const bytes = typeof dados === "string" ? new TextEncoder().encode(dados) : dados;
  return btoa(String.fromCharCode(...bytes)).replace(/\+/g, "-").replace(/\//g, "_").replace(
    /=+$/,
    "",
  );
}

/** JWT HS256 do usuário local, como o Auth emitiria depois do código por SMS. */
async function jwtDe(authId: string): Promise<string> {
  const agora = Math.floor(Date.now() / 1000);
  const corpo = b64url(JSON.stringify({ alg: "HS256", typ: "JWT" })) + "." + b64url(JSON.stringify({
    sub: authId,
    role: "authenticated",
    aud: "authenticated",
    iat: agora,
    exp: agora + 600,
    amr: [{ method: "otp", timestamp: agora }],
  }));
  const chave = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(JWT_SECRET),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const assinatura = new Uint8Array(
    await crypto.subtle.sign("HMAC", chave, new TextEncoder().encode(corpo)),
  );
  return `${corpo}.${b64url(assinatura)}`;
}

async function pedirPdf(bolaoId: string, authorization: string | null): Promise<Response> {
  return await fetch(`${URL_API}/functions/v1/gerar_folha_pdf?bolao_id=${bolaoId}`, {
    headers: { apikey: CHAVE, ...(authorization ? { authorization } : {}) },
  });
}

Deno.test("gerar_folha_pdf com o JWT de quem pede (F09)", async (t) => {
  const sql = postgres(DB_URL, { max: 1, prepare: false, onnotice: () => {} });
  const sufixo = String(Date.now()).slice(-6);
  const fones = ["0", "1", "2"].map((i) => `+55698${sufixo}${i}`);
  const limpar = async () => {
    await sql.begin(async (tx) => {
      await tx`set local session_replication_role = replica`;
      const boloes =
        tx`select b.id from public.bolao b join public.perfil p on p.id = b.organizador_id
                          join auth.users u on u.id = p.auth_id where u.phone = ${fones[0]}`;
      await tx`delete from public.registro_jogo where jogo_id in (select j.id from public.jogo j
                 join public.lista_jogos l on l.id = j.lista_id where l.bolao_id in (${boloes}))`;
      await tx`delete from public.jogo where lista_id in (select id from public.lista_jogos where bolao_id in (${boloes}))`;
      await tx`delete from public.lista_jogos where bolao_id in (${boloes})`;
      await tx`delete from public.fechamento where bolao_id in (${boloes})`;
      await tx`delete from public.notificacao where bolao_id in (${boloes})`;
      await tx`delete from public.evento_auditoria where bolao_id in (${boloes})`;
      await tx`delete from public.bolao_papel where bolao_id in (${boloes})`;
      await tx`delete from public.bolao where id in (${boloes})`;
      await tx`delete from public.perfil where auth_id in (select id from auth.users where phone = any(${fones}::text[]))`;
      await tx`delete from auth.users where phone = any(${fones}::text[])`;
    });
  };
  try {
    await sql`
      insert into auth.users (id, instance_id, aud, role, phone, phone_confirmed_at, created_at, updated_at)
      select gen_random_uuid(), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
             f, now(), now(), now()
        from unnest(${fones}::text[]) f`;
    await sql`
      update public.perfil p set nome = 'Org Folha PDF', nome_curto = 'Org', verificado_em = now()
        from auth.users u where u.id = p.auth_id and u.phone = any(${fones}::text[])`;
    const pessoas = await sql<{ auth_id: string; perfil: string }[]>`
      select u.id as auth_id, p.id as perfil from auth.users u join public.perfil p on p.auth_id = u.id
       where u.phone = any(${fones}::text[]) order by u.phone`;
    const [org, coorg, fora] = pessoas;

    // Bolão fechado com a conciliação finalizada e a candidata final de 25 jogos; depois o selo.
    const [{ id: bolao }] = await sql<{ id: string }[]>`
      insert into public.bolao (
        organizador_id, concurso_id, nome, cor, estado, tipo, canal_registro, modo_pix, modo_numeros,
        formato, cota_ct, total_cotas, max_por_pessoa, fecha_em, fechado_em, conciliacao_ate,
        selo_limite_em, config_versao_id, semente_cifrada
      )
      select ${org.perfil}::uuid, c.id, 'Bolão da folha', 'floresta', 'fechado', 'amigos', 'loterica',
             'simples', 'sugestoes', 'so6', 15000, 1, 1, now() - interval '4 hours',
             now() - interval '4 hours', now() - interval '2 hours', now() + interval '1 hour', cfg.id,
             interno.cifrar(repeat('00', 31) || '09')
        from (select id from public.concurso where modalidade = 'megasena' order by numero limit 1) c,
             (select id from public.config_loteria where modalidade = 'megasena' and versao = 1) cfg
      returning id`;
    await sql`
      update public.bolao set compromisso_semente = interno.compromisso_semente(id, decode(repeat('00', 31) || '09', 'hex'))
       where id = ${bolao}::uuid`;
    await sql`
      insert into public.bolao_papel (bolao_id, perfil_id, papel)
      values (${bolao}::uuid, ${org.perfil}::uuid, 'organizador'),
             (${bolao}::uuid, ${coorg.perfil}::uuid, 'coorganizador')`;
    await sql`
      insert into public.fechamento (bolao_id, corte_em, entrada_canonica, entrada_hash, algoritmo_versao,
        total_pago_ct, taxas_dedutiveis_ct, orcamento_ct, finalizado_em, base_final_hash)
      values (${bolao}::uuid, now() - interval '4 hours', '{}', extensions.digest('{}', 'sha256'), 'montagem-v1',
              15000, 0, 15000, now() - interval '2 hours', extensions.digest('base-f09-pdf', 'sha256'))`;
    const [{ id: lista }] = await sql<{ id: string }[]>`
      insert into public.lista_jogos (bolao_id, fechamento_id, versao, base, base_hash, formato, custo_ct, sobra_ct)
      select ${bolao}::uuid, f.id, 1, 'final', f.base_final_hash, 'so6', 15000, 0
        from public.fechamento f where f.bolao_id = ${bolao}::uuid
      returning id`;
    await sql`
      insert into public.jogo (lista_id, ordem, dezenas, custo_ct, origem)
      select ${lista}::uuid, n, array[n, n + 10, n + 20, n + 30, n + 31, n + 32]::smallint[], 600, 'ranking'
        from generate_series(1, 25) n`;

    await t.step("antes do selo: 409 lista_nao_selada", async () => {
      const r = await pedirPdf(bolao, `Bearer ${await jwtDe(org.auth_id)}`);
      assertEquals([r.status, (await r.json()).codigo], [409, "lista_nao_selada"]);
    });

    const [{ codigo }] = await sql<{ codigo: string }[]>`
      select interno.selar(${bolao}::uuid, ${lista}::uuid, 'automatico') ->> 'codigo_publico' as codigo`;

    await t.step("sem sessão e com a chave anônima: 403", async () => {
      const semSessao = await pedirPdf(bolao, null);
      assertEquals(semSessao.status, 403);
      await semSessao.body?.cancel();
      const anonimo = await pedirPdf(bolao, `Bearer ${CHAVE}`);
      assertEquals(anonimo.status, 403);
      await anonimo.body?.cancel();
    });

    await t.step("pessoa de fora do bolão: 403 sem_permissao", async () => {
      const r = await pedirPdf(bolao, `Bearer ${await jwtDe(fora.auth_id)}`);
      assertEquals([r.status, (await r.json()).codigo], [403, "sem_permissao"]);
    });

    for (const [papel, pessoa] of [["organizador", org], ["co-organizador", coorg]] as const) {
      await t.step(`${papel}: PDF A4 com 2 páginas e o código do selo`, async () => {
        const r = await pedirPdf(bolao, `Bearer ${await jwtDe(pessoa.auth_id)}`);
        assertEquals(r.status, 200, await r.clone().text());
        assertEquals(r.headers.get("content-type"), "application/pdf");
        assertEquals(
          r.headers.get("content-disposition"),
          `attachment; filename="folha-${codigo}.pdf"`,
        );
        const pdf = await PDFDocument.load(new Uint8Array(await r.arrayBuffer()));
        assertEquals(pdf.getPageCount(), 2, "25 jogos em páginas de 22 linhas");
        assertEquals(Math.round(pdf.getPage(0).getWidth()), 595);
        assertMatch(pdf.getTitle() ?? "", new RegExp(codigo));
      });
    }
  } finally {
    await limpar();
    await sql.end();
  }
});
