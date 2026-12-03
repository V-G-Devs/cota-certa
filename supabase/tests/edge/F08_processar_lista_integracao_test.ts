// F08 (integração, banco local de verdade): a Edge `processar_lista` com as dependências reais
// (`depsBanco`) contra o Postgres local. Fecha o bolão, monta a provisória, confirma mais uma cota,
// finaliza, remonta a final com o ranking congelado e sela no banco. Confere a paridade:
// - `entrada_hash` do banco = `calcularEntradaHash` do domínio TS;
// - o selo gravado pelo banco = `calcularSelo` do domínio TS sobre a mesma lista (TS ↔ SQL);
// - a lista final se reproduz no TS a partir da semente revelada e do ranking congelado.
// Rodar com o banco local no ar: `deno test --allow-net --allow-env --allow-read supabase/tests/edge/`.
import { assert, assertEquals, assertMatch } from "jsr:@std/assert@1";
import postgres from "npm:postgres@3";
import { depsBanco } from "../../functions/processar_lista/banco.ts";
import { processar } from "../../functions/processar_lista/processar.ts";
import { calcularSelo, paraUtcSelo } from "../../functions/_shared/dominio/selo.ts";
import { calcularEntradaHash } from "../../functions/_shared/dominio/semente.ts";
import { montarJogos } from "../../functions/_shared/dominio/montagem.ts";
import { ordenarRanking } from "../../functions/_shared/dominio/ranking.ts";

// Banco local do `supabase start` (credencial pública de desenvolvimento, não é segredo).
const DB_URL = Deno.env.get("DB_URL_LOCAL") ??
  "postgresql://postgres:postgres@127.0.0.1:54322/postgres";
const SEMENTE = "00".repeat(31) + "2a";

Deno.test("processar_lista com o banco: provisória, final congelada e selo igual ao TS", async () => {
  const sql = postgres(DB_URL, { max: 1, prepare: false, onnotice: () => {} });
  const sufixo = String(Date.now()).slice(-6);
  const fones = [0, 1, 2, 3].map((i) => `+55699${sufixo}${i}`);
  try {
    // Organizador e três participantes; dois com 2 cotas pagas e um com 2 cotas a confirmar.
    await sql`
      insert into auth.users (id, instance_id, aud, role, phone, phone_confirmed_at, created_at, updated_at)
      select gen_random_uuid(), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
             f, now(), now(), now()
        from unnest(${fones}::text[]) f`;
    const perfis = await sql<{ id: string }[]>`
      select p.id from public.perfil p join auth.users u on u.id = p.auth_id
       where u.phone = any(${fones}::text[]) order by u.phone`;
    const [org, p1, p2, p3] = perfis.map((p) => p.id);

    const [{ id: bolao }] = await sql<{ id: string }[]>`
      insert into public.bolao (
        organizador_id, concurso_id, nome, cor, estado, tipo, canal_registro, modo_pix, modo_numeros,
        formato, cota_ct, total_cotas, max_por_pessoa, fecha_em, config_versao_id, semente_cifrada
      )
      select ${org}::uuid, c.id, 'Bolao integracao F08', 'floresta', 'aberto', 'amigos', 'loterica', 'simples',
             'sugestoes', 'so6', 2500, 6, 2, now() - interval '3 hours', cfg.id, interno.cifrar(${SEMENTE})
        from (select id from public.concurso where modalidade = 'megasena' order by numero limit 1) c,
             (select id from public.config_loteria where modalidade = 'megasena' and versao = 1) cfg
      returning id`;
    await sql`
      update public.bolao set compromisso_semente = interno.compromisso_semente(id, decode(${SEMENTE}, 'hex'))
       where id = ${bolao}::uuid`;
    await sql`insert into public.bolao_papel (bolao_id, perfil_id, papel) values (${bolao}::uuid, ${org}::uuid, 'organizador')`;

    const parts: string[] = [];
    for (const [i, perfil] of [p1, p2, p3].entries()) {
      const [{ id }] = await sql<{ id: string }[]>`
        insert into public.participante (bolao_id, perfil_id, nome_curto, status, origem)
        values (${bolao}::uuid, ${perfil}::uuid, ${"Part " + i}, 'ativo', 'app') returning id`;
      parts.push(id);
      await sql`
        insert into public.cota (bolao_id, numero, titular_id, estado, valor_ct)
        values (${bolao}::uuid, ${2 * i + 1}, ${id}::uuid, ${i < 2 ? "paga" : "reservada"}, 2500),
               (${bolao}::uuid, ${2 * i + 2}, ${id}::uuid, ${i < 2 ? "paga" : "reservada"}, 2500)`;
    }
    await sql`
      insert into public.sugestao (bolao_id, participante_id, dezenas, surpresinha) values
        (${bolao}::uuid, ${parts[0]}::uuid, '{4,8,15,16,23,42}', false),
        (${bolao}::uuid, ${parts[1]}::uuid, '{4,8,15,33,44,55}', false),
        (${bolao}::uuid, ${parts[2]}::uuid, '{1,2,3,57,58,59}', false)`;

    // Fechamento no horário: entrada_hash do banco = TS.
    await sql`select interno.fechar_bolao_servico(${bolao}::uuid)`;
    const [fech] = await sql<{ entrada_canonica: string; entrada_hash: string }[]>`
      select entrada_canonica, encode(entrada_hash, 'hex') as entrada_hash
        from public.fechamento where bolao_id = ${bolao}::uuid`;
    const entrada = JSON.parse(fech.entrada_canonica);
    assertEquals(
      await calcularEntradaHash({
        compromissoHex: entrada.compromisso,
        formato: entrada.formato,
        modoNumeros: entrada.modo_numeros,
        ranking: entrada.ranking,
      }),
      fech.entrada_hash,
      "entrada_hash SQL = TS",
    );
    assertEquals(entrada.ranking.length, 9, "ranking congelado só com quem pagou até o fechamento");

    // Candidata provisória: 4 cotas pagas = 10.000 → 16 jogos de 6, sobra 400.
    const deps = depsBanco(sql);
    const prov = await processar({ bolao_id: bolao, base: "provisoria" }, deps);
    assertEquals(prov.jogos, 16);
    const repetida = await processar({ bolao_id: bolao, base: "provisoria" }, deps);
    assertEquals(repetida.lista_id, prov.lista_id, "mesma base não monta duas vezes");

    // Terceira pessoa confirmada durante as 2 h: a base muda, o ranking da montagem não.
    await sql`update public.cota set estado = 'paga' where bolao_id = ${bolao}::uuid and titular_id = ${
      parts[2]
    }::uuid`;
    await sql`update public.bolao set conciliacao_ate = now() - interval '1 second' where id = ${bolao}::uuid`;
    await sql`select interno.finalizar_conciliacao(${bolao}::uuid)`;
    const final = await processar({ bolao_id: bolao, base: "final" }, deps);
    assertEquals(final.jogos, 25, "6 cotas = 15.000 → 25 jogos de 6");

    // Selo no banco e conferência pelo domínio TS sobre a mesma lista.
    const [selo] = await sql<{ r: { hash: string; codigo_publico: string; selada_em: string } }[]>`
      select interno.selar(${bolao}::uuid, ${final.lista_id}::uuid, 'automatico') as r`;
    const jogos = await sql<{ ordem: number; dezenas: number[]; custo_ct: string }[]>`
      select ordem, dezenas::int[] as dezenas, custo_ct from public.jogo
       where lista_id = ${final.lista_id}::uuid order by ordem`;
    const [ctx] = await sql<
      { concurso: number; config_versao: number; selada_em: Date; semente: string }[]
    >`
      select c.numero as concurso, cfg.versao as config_versao, l.selada_em,
             encode(l.semente_revelada, 'hex') as semente
        from public.lista_jogos l join public.bolao b on b.id = l.bolao_id
        join public.concurso c on c.id = b.concurso_id
        join public.config_loteria cfg on cfg.id = b.config_versao_id
       where l.id = ${final.lista_id}::uuid`;
    const ts = await calcularSelo({
      bolaoId: bolao,
      concurso: ctx.concurso,
      configVersao: ctx.config_versao,
      formato: "so6",
      seladaEm: paraUtcSelo(ctx.selada_em),
      jogos: jogos.map((j) => ({
        ordem: j.ordem,
        dezenas: j.dezenas,
        custoCt: Number(j.custo_ct),
      })),
    });
    assertEquals(selo.r.hash, ts.hashHex, "hash do selo SQL = TS");
    assertEquals(selo.r.codigo_publico, ts.codigoPublico);
    assertMatch(selo.r.codigo_publico, /^[0-9A-F]{4}-[0-9A-F]{4}$/);
    assertEquals(ctx.semente, SEMENTE, "semente revelada no selo");

    // Reprodução: com a semente revelada e o ranking congelado, o TS remonta a mesma lista.
    const votos = entrada.ranking.map(([dezena, v]: [number, number]) => ({ dezena, votos: v }));
    const reproduzida = await montarJogos({
      formato: "so6",
      modoNumeros: "sugestoes",
      orcamentoCt: 15000,
      precoBaseCt: 600,
      maxDezenas: 15,
      universo: 60,
      sementeHex: ctx.semente,
      ranking: await ordenarRanking(votos, ctx.semente),
      jogosManuais: [],
    });
    assertEquals(reproduzida.jogos.map((j) => j.dezenas), jogos.map((j) => j.dezenas));
    assert(reproduzida.jogos.length === 25);
  } finally {
    // Limpeza: lista selada e auditoria são imutáveis por trigger; desliga triggers só nesta sessão.
    await sql.begin(async (tx) => {
      await tx`set local session_replication_role = replica`;
      await tx`create temp table b_ on commit drop as
        select b.id from public.bolao b join public.perfil p on p.id = b.organizador_id
          join auth.users u on u.id = p.auth_id where u.phone = ${fones[0]}`;
      await tx`delete from public.ocorrencia_privado where ocorrencia_id in (select id from public.ocorrencia where bolao_id in (select id from b_))`;
      await tx`delete from public.ocorrencia where bolao_id in (select id from b_)`;
      await tx`delete from public.jogo where lista_id in (select id from public.lista_jogos where bolao_id in (select id from b_))`;
      await tx`delete from public.lista_jogos where bolao_id in (select id from b_)`;
      await tx`delete from public.cota_elegivel where fechamento_id in (select id from public.fechamento where bolao_id in (select id from b_))`;
      await tx`delete from public.fechamento where bolao_id in (select id from b_)`;
      await tx`delete from public.sugestao where bolao_id in (select id from b_)`;
      await tx`delete from public.cota where bolao_id in (select id from b_)`;
      await tx`delete from public.notificacao where bolao_id in (select id from b_)`;
      await tx`delete from public.evento_auditoria where bolao_id in (select id from b_)`;
      await tx`delete from public.participante where bolao_id in (select id from b_)`;
      await tx`delete from public.bolao_papel where bolao_id in (select id from b_)`;
      await tx`delete from public.bolao where id in (select id from b_)`;
      await tx`delete from public.perfil where auth_id in (select id from auth.users where phone = any(${fones}::text[]))`;
      await tx`delete from auth.users where phone = any(${fones}::text[])`;
    });
    await sql.end({ timeout: 5 });
  }
});
