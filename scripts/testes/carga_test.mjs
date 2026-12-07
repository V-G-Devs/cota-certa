// F17.8 (PGX-374), sem rede: o script k6 do pico precisa chamar RPCs que existem nas migrações,
// com os nomes de parâmetro que o PostgREST espera (um nome errado vira 404 PGRST202 só na carga).
// Uso: node scripts/testes/carga_test.mjs [arquivo_k6]
import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

// Texto entre o delimitador de abertura em `inicio` e o fechamento correspondente (aninhado).
function balanceado(texto, inicio, abre, fecha) {
  let nivel = 0;
  for (let i = inicio; i < texto.length; i++) {
    if (texto[i] === abre) nivel++;
    else if (texto[i] === fecha && --nivel === 0) return texto.slice(inicio + 1, i);
  }
  return null;
}

// Separa por vírgulas de nível zero (ignora as de numeric(10,2), arrays e objetos).
function partes(texto) {
  const saida = [];
  let nivel = 0;
  let atual = '';
  for (const c of texto) {
    if ('([{'.includes(c)) nivel++;
    if (')]}'.includes(c)) nivel--;
    if (c === ',' && nivel === 0) {
      saida.push(atual);
      atual = '';
    } else atual += c;
  }
  if (atual.trim()) saida.push(atual);
  return saida;
}

// Última definição de cada função public.* com os nomes dos parâmetros.
export function assinaturas(sql) {
  const mapa = new Map();
  for (const m of sql.matchAll(/create\s+(?:or\s+replace\s+)?function\s+public\.([a-z_0-9]+)\s*\(/gi)) {
    const lista = balanceado(sql, m.index + m[0].length - 1, '(', ')') ?? '';
    const params = partes(lista).map((p) => p.trim().split(/\s+/)[0]).filter((p) => p.startsWith('p_'));
    mapa.set(m[1], params);
  }
  return mapa;
}

// Chamadas rpc('nome', { ... }) do k6; corpo null quando o argumento não é um objeto literal.
export function chamadas(js) {
  const saida = [];
  for (const m of js.matchAll(/\brpc\(\s*'([a-z_0-9]+)'\s*,\s*/g)) {
    const inicio = m.index + m[0].length;
    const corpo = js[inicio] === '{' ? balanceado(js, inicio, '{', '}') : null;
    // Só as chaves do nível de cima do objeto são parâmetros da RPC.
    const usados = corpo === null ? null
      : partes(corpo).map((p) => /^\s*(p_[a-z_0-9]+)\s*:/.exec(p)?.[1]).filter(Boolean);
    saida.push({ nome: m[1], usados });
  }
  return saida;
}

export function conferir(js, mapa) {
  const falhas = [];
  const lista = chamadas(js);
  for (const { nome, usados } of lista) {
    const esperados = mapa.get(nome);
    if (!esperados) falhas.push(`${nome} nao existe nas migracoes`);
    else if (usados === null) falhas.push(`${nome}: argumento nao e objeto literal; nao da para conferir`);
    else {
      const faltando = usados.filter((p) => !esperados.includes(p));
      if (faltando.length) falhas.push(`${nome} sem parametro(s) ${faltando.join(', ')}; espera ${esperados.join(', ')}`);
    }
  }
  if (lista.length === 0) falhas.push('nenhuma chamada rpc() encontrada no script k6');
  // O k6 só pode usar a chave pública.
  if (/service_role_key|SERVICE_ROLE_KEY/.test(js)) falhas.push('script k6 menciona a service_role');
  return { falhas, total: lista.length };
}

// Autoteste do próprio conferidor: casos que o regex simples deixava passar.
function autoteste() {
  const sql = `create or replace function public.f(p_a numeric(10,2), p_b int default 1) returns int
    create function public.g(p_x jsonb) returns int`;
  const mapa = assinaturas(sql);
  const casos = [
    ['assinatura com numeric(10,2)', JSON.stringify(mapa.get('f')) === '["p_a","p_b"]'],
    ['objeto aninhado nao esconde parametro errado',
      conferir("rpc('g', { p_x: [{ a: 1 }], p_y: 2 }, t)", mapa).falhas.some((f) => f.includes('p_y'))],
    ['chave de objeto interno nao conta como parametro',
      conferir("rpc('g', { p_x: { p_z: 1 } }, t)", mapa).falhas.length === 0],
    ['argumento variavel e recusado', conferir("rpc('g', corpo, t)", mapa).falhas.length === 1],
    ['service_role recusada', conferir("rpc('g', { p_x: 1 }); SERVICE_ROLE_KEY", mapa).falhas.length === 1],
  ];
  const ruins = casos.filter(([, ok]) => !ok).map(([nome]) => nome);
  for (const nome of ruins) console.error(`FALHA autoteste: ${nome}`);
  return ruins.length;
}

const raiz = new URL('../../', import.meta.url);
// fileURLToPath decodifica %20: pastas com espaço (C:\dev\Cota Certa) quebravam com .pathname.
const caminho = (rel) => fileURLToPath(new URL(rel, raiz));
let falhas = autoteste();
const k6 = readFileSync(process.argv[2] ?? caminho('carga/pico_30_12.js'), 'utf8');
const dirMig = caminho('supabase/migrations/');
const migracoes = readdirSync(dirMig).filter((f) => f.endsWith('.sql')).sort()
  .map((f) => readFileSync(join(dirMig, f), 'utf8')).join('\n');
const resultado = conferir(k6, assinaturas(migracoes));
for (const f of resultado.falhas) console.error(`FALHA: ${f}`);
falhas += resultado.falhas.length;
if (falhas) process.exit(1);
console.log(`CARGA K6 OK (${resultado.total} chamadas rpc conferidas)`);
