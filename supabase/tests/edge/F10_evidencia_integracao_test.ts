// F10 (integração, stack local de verdade com Storage e Edge Functions): autorizar_upload emite a URL
// assinada só para organizador e co-organizador; o arquivo sobe por essa URL (nunca por insert do
// cliente); publicar_evidencia confere o papel ANTES de tocar no Storage, recalcula o hash, grava o
// bilhete com o horário do servidor e a versão borrada em caminho próprio; reenviar a mesma foto
// devolve o bilhete existente e limpa os objetos da tentativa. Políticas do Storage pela API:
// Só o organizador assina URL do original. Membros leem a versão borrada e usam upload assinado.
// Rodar com o stack completo (`supabase start`, com storage-api e edge-runtime):
// `deno test --allow-net --allow-env --allow-read supabase/tests/edge/`.
import { assert, assertEquals, assertNotEquals } from "jsr:@std/assert@1";
import postgres from "npm:postgres@3";

// Valores públicos do stack local de desenvolvimento (não são segredos).
const DB_URL = Deno.env.get("DB_URL_LOCAL") ??
  "postgresql://postgres:postgres@127.0.0.1:54322/postgres";
const URL_API = Deno.env.get("SUPABASE_URL") ?? Deno.env.get("API_URL") ?? "http://127.0.0.1:54321";
const CHAVE = Deno.env.get("SUPABASE_ANON_KEY") ?? Deno.env.get("PUBLISHABLE_KEY") ?? "";
const JWT_SECRET = Deno.env.get("JWT_SECRET") ??
  "super-secret-jwt-token-with-at-least-32-characters-long";

const FOTO = Deno.readFileSync(
  new URL("../../functions/publicar_evidencia/fixtures/bilhete.jpg", import.meta.url),
);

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

async function sha256Hex(bytes: Uint8Array): Promise<string> {
  const d = new Uint8Array(await crypto.subtle.digest("SHA-256", bytes as BufferSource));
  return Array.from(d, (b) => b.toString(16).padStart(2, "0")).join("");
}

async function chamar(
  funcao: string,
  jwt: string,
  corpo: unknown,
): Promise<{ status: number; json: Record<string, unknown> }> {
  const r = await fetch(`${URL_API}/functions/v1/${funcao}`, {
    method: "POST",
    headers: { apikey: CHAVE, authorization: `Bearer ${jwt}`, "content-type": "application/json" },
    body: JSON.stringify(corpo),
  });
  return { status: r.status, json: await r.json() };
}

async function subirPorUrlAssinada(path: string, token: string): Promise<number> {
  const r = await fetch(
    `${URL_API}/storage/v1/object/upload/sign/bilhetes-originais/${path}?token=${token}`,
    {
      method: "PUT",
      headers: { apikey: CHAVE, "content-type": "image/jpeg", "x-upsert": "false" },
      body: FOTO as BodyInit,
    },
  );
  await r.body?.cancel();
  return r.status;
}

async function assinarLeitura(bucket: string, path: string, jwt: string): Promise<number> {
  const r = await fetch(`${URL_API}/storage/v1/object/sign/${bucket}/${path}`, {
    method: "POST",
    headers: { apikey: CHAVE, authorization: `Bearer ${jwt}`, "content-type": "application/json" },
    body: JSON.stringify({ expiresIn: 60 }),
  });
  await r.body?.cancel();
  return r.status;
}

Deno.test("autorizar_upload e publicar_evidencia com papéis reais e Storage (F10)", async (t) => {
  const sql = postgres(DB_URL, { max: 1, prepare: false, onnotice: () => {} });
  const sufixo = String(Date.now()).slice(-6);
  const fones = ["0", "1", "2", "3"].map((i) => `+55697${sufixo}${i}`);
  const limpar = async () => {
    await sql.begin(async (tx) => {
      await tx`set local session_replication_role = replica`;
      const boloes =
        tx`select b.id from public.bolao b join public.perfil p on p.id = b.organizador_id
                          join auth.users u on u.id = p.auth_id where u.phone = ${fones[0]}`;
      await tx`delete from storage.objects where bucket_id in ('bilhetes-originais', 'bilhetes-publicos')
                 and split_part(name, '/', 1) in (select id::text from (${boloes}) b)`;
      await tx`delete from public.bilhete_jogo where bilhete_id in (select id from public.bilhete where bolao_id in (${boloes}))`;
      await tx`delete from public.bilhete where bolao_id in (${boloes})`;
      await tx`delete from public.arquivo where bolao_id in (${boloes})`;
      await tx`delete from public.carimbo_tempo where bolao_id in (${boloes})`;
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
      insert into auth.users (id, instance_id, aud, role, phone, phone_confirmed_at, created_at, updated_at,
        confirmation_token, recovery_token, email_change_token_new, email_change, phone_change,
        phone_change_token, email_change_token_current, reauthentication_token)
      select gen_random_uuid(), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
             f, now(), now(), now(), '', '', '', '', '', '', '', ''
        from unnest(${fones}::text[]) f`;
    // As Edges resolvem o ator por auth.getUser(jwt): o GoTrue não lê tokens nulos em auth.users.
    await sql`
      update public.perfil p set nome = 'Pessoa Fotos', nome_curto = 'Fotos', verificado_em = now()
        from auth.users u where u.id = p.auth_id and u.phone = any(${fones}::text[])`;
    const pessoas = await sql<{ auth_id: string; perfil: string }[]>`
      select u.id as auth_id, p.id as perfil from auth.users u join public.perfil p on p.auth_id = u.id
       where u.phone = any(${fones}::text[]) order by u.phone`;
    const [org, coorg, part, fora] = pessoas;
    const jwt = {
      org: await jwtDe(org.auth_id),
      coorg: await jwtDe(coorg.auth_id),
      part: await jwtDe(part.auth_id),
      fora: await jwtDe(fora.auth_id),
    };

    // Bolão selado com 5 jogos (mesmo preparo da integração da F09).
    const [{ id: bolao }] = await sql<{ id: string }[]>`
      insert into public.bolao (
        organizador_id, concurso_id, nome, cor, estado, tipo, canal_registro, modo_pix, modo_numeros,
        formato, cota_ct, total_cotas, max_por_pessoa, fecha_em, fechado_em, conciliacao_ate,
        selo_limite_em, config_versao_id, semente_cifrada
      )
      select ${org.perfil}::uuid, c.id, 'Bolão das fotos', 'floresta', 'fechado', 'amigos', 'loterica',
             'simples', 'sugestoes', 'so6', 3000, 1, 1, now() - interval '4 hours',
             now() - interval '4 hours', now() - interval '2 hours', now() + interval '1 hour', cfg.id,
             interno.cifrar(repeat('00', 31) || '0a')
        from (select id from public.concurso where modalidade = 'megasena' order by numero limit 1) c,
             (select id from public.config_loteria where modalidade = 'megasena' and versao = 1) cfg
      returning id`;
    await sql`
      update public.bolao set compromisso_semente = interno.compromisso_semente(id, decode(repeat('00', 31) || '0a', 'hex'))
       where id = ${bolao}::uuid`;
    await sql`
      insert into public.bolao_papel (bolao_id, perfil_id, papel)
      values (${bolao}::uuid, ${org.perfil}::uuid, 'organizador'),
             (${bolao}::uuid, ${coorg.perfil}::uuid, 'coorganizador'),
             (${bolao}::uuid, ${part.perfil}::uuid, 'participante')`;
    await sql`
      insert into public.fechamento (bolao_id, corte_em, entrada_canonica, entrada_hash, algoritmo_versao,
        total_pago_ct, taxas_dedutiveis_ct, orcamento_ct, finalizado_em, base_final_hash)
      values (${bolao}::uuid, now() - interval '4 hours', '{}', extensions.digest('{}', 'sha256'), 'montagem-v1',
              3000, 0, 3000, now() - interval '2 hours', extensions.digest('base-f10-fotos', 'sha256'))`;
    const [{ id: lista }] = await sql<{ id: string }[]>`
      insert into public.lista_jogos (bolao_id, fechamento_id, versao, base, base_hash, formato, custo_ct, sobra_ct)
      select ${bolao}::uuid, f.id, 1, 'final', f.base_final_hash, 'so6', 3000, 0
        from public.fechamento f where f.bolao_id = ${bolao}::uuid
      returning id`;
    await sql`
      insert into public.jogo (lista_id, ordem, dezenas, custo_ct, origem)
      select ${lista}::uuid, n, array[n, n + 10, n + 20, n + 30, n + 31, n + 32]::smallint[], 600, 'ranking'
        from generate_series(1, 5) n`;
    await sql`select interno.selar(${bolao}::uuid, ${lista}::uuid, 'automatico')`;
    const jogos = await sql<{ id: string }[]>`
      select id from public.jogo where lista_id = ${lista}::uuid order by ordem`;
    const hash = await sha256Hex(FOTO);

    await t.step("participante e pessoa de fora não recebem URL de envio (403)", async () => {
      for (const quem of [jwt.part, jwt.fora]) {
        const r = await chamar("autorizar_upload", quem, {
          bolao_id: bolao,
          mime: "image/jpeg",
          bytes: FOTO.length,
        });
        assertEquals([r.status, r.json.codigo], [403, "sem_permissao"], JSON.stringify(r.json));
      }
    });

    await t.step("formato e tamanho checados no servidor (400)", async () => {
      const heic = await chamar("autorizar_upload", jwt.coorg, {
        bolao_id: bolao,
        mime: "image/heic",
        bytes: 1000,
      });
      assertEquals([heic.status, heic.json.codigo], [400, "formato_nao_suportado"]);
      const grande = await chamar("autorizar_upload", jwt.coorg, {
        bolao_id: bolao,
        mime: "image/jpeg",
        bytes: 16 * 1024 * 1024,
      });
      assertEquals([grande.status, grande.json.codigo], [400, "arquivo_grande_demais"]);
    });

    let pathOriginal = "";
    let arquivoOriginal = "";
    await t.step("co-organizador envia pela URL assinada e publica (D-13.7)", async () => {
      const aut = await chamar("autorizar_upload", jwt.coorg, {
        bolao_id: bolao,
        mime: "image/jpeg",
        bytes: FOTO.length,
      });
      assertEquals(aut.status, 200, JSON.stringify(aut.json));
      pathOriginal = String(aut.json.path);
      arquivoOriginal = String(aut.json.arquivo_id);
      assertEquals(pathOriginal, `${bolao}/${arquivoOriginal}.jpg`);
      assertEquals(await subirPorUrlAssinada(pathOriginal, String(aut.json.token)), 200);

      // Participante com o caminho do original e hash errado: barrado antes do Storage, nada é apagado.
      const intruso = await chamar("publicar_evidencia", jwt.part, {
        bolao_id: bolao,
        arquivo_id: arquivoOriginal,
        path: pathOriginal,
        sha256_cliente: "0".repeat(64),
        jogo_ids: [jogos[0].id],
        origem_captura: null,
        area_codigo: { x: 0.1, y: 0.1, largura: 0.3, altura: 0.2 },
      });
      assertEquals([intruso.status, intruso.json.codigo], [403, "sem_permissao"]);
      const [{ n }] = await sql<{ n: number }[]>`
        select count(*)::int as n from storage.objects where bucket_id = 'bilhetes-originais' and name = ${pathOriginal}`;
      assertEquals(n, 1, "original continua no Storage");

      const antes = Date.now();
      const pub = await chamar("publicar_evidencia", jwt.coorg, {
        bolao_id: bolao,
        arquivo_id: arquivoOriginal,
        path: pathOriginal,
        sha256_cliente: hash,
        jogo_ids: [jogos[0].id, jogos[1].id],
        origem_captura: "galeria",
        area_codigo: { x: 0.1, y: 0.1, largura: 0.3, altura: 0.2 },
      });
      assertEquals(pub.status, 200, JSON.stringify(pub.json));
      assertEquals(pub.json.duplicado, false);
      assertEquals(pub.json.classificacao, "no_prazo");
      const recebido = Date.parse(String(pub.json.recebido_em));
      assert(Math.abs(recebido - antes) < 60_000, "recebido_em é o relógio do servidor");

      const [b] = await sql<
        {
          origem: string;
          hash_hex: string;
          orig_key: string;
          red_key: string;
          red_bucket: string;
          jogos: number;
        }[]
      >`
        select b.origem_captura as origem, encode(b.hash_original, 'hex') as hash_hex,
               ao.storage_key as orig_key, ar.storage_key as red_key, ar.bucket as red_bucket,
               (select count(*)::int from public.bilhete_jogo bj where bj.bilhete_id = b.id) as jogos
          from public.bilhete b
          join public.arquivo ao on ao.id = b.arquivo_original_id
          join public.arquivo ar on ar.id = b.arquivo_redigido_id
         where b.bolao_id = ${bolao}::uuid`;
      assertEquals([b.origem, b.hash_hex, b.orig_key, b.jogos], ["galeria", hash, pathOriginal, 2]);
      assertEquals(b.red_bucket, "bilhetes-publicos");
      assertNotEquals(b.red_key, b.orig_key);
      const [{ m }] = await sql<{ m: number }[]>`
        select count(*)::int as m from storage.objects where bucket_id = 'bilhetes-publicos' and name = ${b.red_key}`;
      assertEquals(m, 1, "versão borrada gravada no bucket público");
    });

    await t.step(
      "reenviar a mesma foto devolve o bilhete existente e limpa a tentativa",
      async () => {
        const aut = await chamar("autorizar_upload", jwt.coorg, {
          bolao_id: bolao,
          mime: "image/jpeg",
          bytes: FOTO.length,
        });
        assertEquals(await subirPorUrlAssinada(String(aut.json.path), String(aut.json.token)), 200);
        const pub = await chamar("publicar_evidencia", jwt.coorg, {
          bolao_id: bolao,
          arquivo_id: aut.json.arquivo_id,
          path: aut.json.path,
          sha256_cliente: hash,
          jogo_ids: [jogos[0].id],
          origem_captura: "camera",
          area_codigo: { x: 0.1, y: 0.1, largura: 0.3, altura: 0.2 },
        });
        assertEquals([pub.status, pub.json.duplicado], [200, true]);
        const [{ bilhetes, originais, publicos }] = await sql<
          { bilhetes: number; originais: number; publicos: number }[]
        >`
        select (select count(*)::int from public.bilhete where bolao_id = ${bolao}::uuid) as bilhetes,
               (select count(*)::int from storage.objects where bucket_id = 'bilhetes-originais'
                  and split_part(name, '/', 1) = ${bolao}) as originais,
               (select count(*)::int from storage.objects where bucket_id = 'bilhetes-publicos'
                  and split_part(name, '/', 1) = ${bolao}) as publicos`;
        assertEquals([bilhetes, originais, publicos], [1, 1, 1]);
      },
    );

    await t.step(
      "Storage pela API: original só para o organizador, borrada para membros",
      async () => {
        const [{ red_key }] = await sql<{ red_key: string }[]>`
        select ar.storage_key as red_key from public.bilhete b
          join public.arquivo ar on ar.id = b.arquivo_redigido_id where b.bolao_id = ${bolao}::uuid`;
        assertEquals(await assinarLeitura("bilhetes-originais", pathOriginal, jwt.org), 200);
        assertNotEquals(await assinarLeitura("bilhetes-originais", pathOriginal, jwt.coorg), 200);
        assertNotEquals(await assinarLeitura("bilhetes-originais", pathOriginal, jwt.part), 200);
        assertEquals(await assinarLeitura("bilhetes-publicos", red_key, jwt.coorg), 200);
        assertEquals(await assinarLeitura("bilhetes-publicos", red_key, jwt.part), 200);
        assertNotEquals(await assinarLeitura("bilhetes-publicos", red_key, jwt.fora), 200);

        // Ninguém envia direto ao bucket, nem a organização.
        const direto = await fetch(
          `${URL_API}/storage/v1/object/bilhetes-originais/${bolao}/direto.jpg`,
          {
            method: "POST",
            headers: {
              apikey: CHAVE,
              authorization: `Bearer ${jwt.coorg}`,
              "content-type": "image/jpeg",
            },
            body: FOTO as BodyInit,
          },
        );
        await direto.body?.cancel();
        assertNotEquals(direto.status, 200);
      },
    );
  } finally {
    await limpar();
    await sql.end();
  }
});
