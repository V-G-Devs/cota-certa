// F17.8 (PGX-374), sem rede: o script k6 do pico precisa chamar RPCs que existem nas migrações,
// com os nomes de parâmetro que o PostgREST espera (um nome errado vira 404 PGRST202 só na carga).
// Uso: node scripts/testes/carga_test.mjs [arquivo_k6]
import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';

const raiz = new URL('../../', import.meta.url);
const arquivo = process.argv[2] ?? new URL('carga/pico_30_12.js', raiz).pathname.replace(/^\/([A-Za-z]:)/, '$1');
const k6 = readFileSync(arquivo, 'utf8');
const dirMig = new URL('supabase/migrations/', raiz).pathname.replace(/^\/([A-Za-z]:)/, '$1');
const migracoes = readdirSync(dirMig).filter((f) => f.endsWith('.sql')).sort()
  .map((f) => readFileSync(join(dirMig, f), 'utf8')).join('\n');

// Última definição de cada função public.* com os nomes dos parâmetros.
const assinaturas = new Map();
for (const m of migracoes.matchAll(/create\s+(?:or\s+replace\s+)?function\s+public\.([a-z_0-9]+)\s*\(([^)]*)\)/gi)) {
  const params = m[2].split(',').map((p) => p.trim().split(/\s+/)[0]).filter((p) => p.startsWith('p_'));
  assinaturas.set(m[1], params);
}

let falhas = 0;
let chamadas = 0;
for (const m of k6.matchAll(/rpc\(\s*'([a-z_0-9]+)'\s*,\s*\{([^}]*)\}/g)) {
  chamadas++;
  const [, nome, corpo] = m;
  const usados = [...corpo.matchAll(/\b(p_[a-z_0-9]+)\s*:/g)].map((x) => x[1]);
  const esperados = assinaturas.get(nome);
  if (!esperados) {
    console.error(`FALHA: ${nome} nao existe nas migracoes`);
    falhas++;
    continue;
  }
  const faltando = usados.filter((p) => !esperados.includes(p));
  if (faltando.length) {
    console.error(`FALHA: ${nome} sem parametro(s) ${faltando.join(', ')}; espera ${esperados.join(', ')}`);
    falhas++;
  }
}
if (chamadas === 0) {
  console.error('FALHA: nenhuma chamada rpc() encontrada no script k6');
  falhas++;
}
// O k6 só pode usar a chave pública.
if (/service_role_key|SERVICE_ROLE_KEY/.test(k6)) {
  console.error('FALHA: script k6 menciona a service_role');
  falhas++;
}
if (falhas) process.exit(1);
console.log(`CARGA K6 OK (${chamadas} chamadas rpc conferidas)`);
