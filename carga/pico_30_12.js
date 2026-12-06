// F17.8 (PGX-374): teste de carga do pico de 30/12 (k6). SOMENTE contra o projeto de ensaio
// (cota-certa-ensaio) ou o Supabase local, com a massa de carga/preparar_carga.sql.
//
// Linha do tempo relativa a F = fecha_em do manifesto (minutos reais x ESCALA):
//   convite_e_reserva  F-60 .. F-5    abre o convite (Edge obter_convite e, com BASE, /b/:codigo),
//                                     reserva 1 ou 2 cotas e informa o pagamento
//   conciliacao        F-30 .. F+120  cada organizador, a cada 30 s, confirma os pagamentos informados
//   fechamento         F+5            confere por ler_painel que todo bolão de carga está fechado ou montado
//   leitura            F    .. F+30   ler_painel (organizador), ler_transparencia (participante) e,
//                                     com BASE, /v/:codigo
// O k6 precisa ser iniciado antes de F-60*ESCALA; os cenários esperam o próprio horário.
//
// Variáveis de ambiente:
//   SUPABASE_URL, ANON_KEY   URL do projeto e chave PÚBLICA (anon). Nunca a service_role.
//   MANIFESTO                caminho do JSON gerado por preparar_carga.sql (-v manifesto=...)
//   CARGA_SENHA              senha dos usuários fictícios (a mesma do preparo); nunca versionada
//   CAPTCHA_TOKEN            token aceito pelo captcha do projeto. Só funciona com o segredo de
//                            TESTE do Turnstile (sempre passa); ver docs/lancamento/resultado-carga.md
//   BASE                     opcional: URL da Web (Pages) para /b e /v
//   ESCALA                   opcional (padrão 1): comprime a linha do tempo; as taxas não mudam
//   BOLOES                   opcional: usa só os N primeiros bolões do manifesto
//   PARTICIPANTES_K6         opcional: quantos participantes fazem login (padrão: todos)
//   PICO_RESERVA, PICO_LEITURA  opcionais: taxas de pico (iterações/s); padrão proporcional
import http from 'k6/http';
import exec from 'k6/execution';
import { check, sleep } from 'k6';
import { Counter, Rate, Trend } from 'k6/metrics';
import encoding from 'k6/encoding';

const env = (k, padrao) => (__ENV[k] === undefined || __ENV[k] === '' ? padrao : __ENV[k]);
const exigir = (k) => {
  const v = env(k);
  if (v === undefined) throw new Error(`defina ${k}`);
  return v;
};

const URL_SB = exigir('SUPABASE_URL').replace(/\/+$/, '');
const ANON = exigir('ANON_KEY');
const SENHA = exigir('CARGA_SENHA');
const CAPTCHA = env('CAPTCHA_TOKEN', '');
const BASE = env('BASE', '').replace(/\/+$/, '');
const ESCALA = Number(env('ESCALA', '1'));
const manifesto = JSON.parse(open(exigir('MANIFESTO')));
const BOLOES = manifesto.boloes.slice(0, Number(env('BOLOES', manifesto.boloes.length)));
const N = BOLOES.length;
const P = Math.min(Number(env('PARTICIPANTES_K6', manifesto.participantes)), manifesto.participantes);
if (!(ESCALA > 0) || N === 0 || P === 0) throw new Error('ESCALA > 0, manifesto com bolões e participantes');
if (/^sb_secret_/.test(ANON) || /service_role/.test(atob64(ANON.split('.')[1] || ''))) {
  throw new Error('ANON_KEY e uma chave secreta (service_role/sb_secret_): recusado');
}

const F = Date.parse(manifesto.fecha_em);
// Capacidade de reservas de 2 cotas que ainda cabem (a pré-venda já ocupou 2 * reservas_previas).
const capacidade = Math.floor((N * (manifesto.cotas - 2 * manifesto.reservas_previas)) / 2);
const min = (m) => m * 60 * ESCALA; // minutos da linha do tempo -> segundos reais

function atob64(s) {
  try {
    return encoding.b64decode(s, 'rawurl', 's');
  } catch (_) {
    return '';
  }
}

// Início de cada cenário em segundos a partir do início do k6 (calculado no init).
const agora = Date.now();
// O init roda de novo em cada VU e no resumo: aqui só se calcula; a guarda de horário fica no setup().
const inicio = (minutosAntesDeF) => `${Math.max(0, Math.round((F - agora) / 1000 + min(minutosAntesDeF)))}s`;
const dur = (m) => `${Math.max(1, Math.round(min(m)))}s`;

// Taxas: a reserva distribui ~90% da capacidade em 55 min, com o pico (2x a média) no fim.
const mediaReserva = Math.max(1 / 60, (0.9 * capacidade) / Math.max(1, min(55)));
const picoReserva = Number(env('PICO_RESERVA', Math.max(1, Math.ceil(2 * mediaReserva))));
const picoLeitura = Number(env('PICO_LEITURA', Math.max(1, Math.ceil(N / 10))));

export const options = {
  setupTimeout: '30m',
  scenarios: {
    convite_e_reserva: {
      executor: 'ramping-arrival-rate',
      exec: 'conviteEReserva',
      startTime: inicio(-60),
      timeUnit: '1s',
      startRate: 0,
      preAllocatedVUs: 200,
      maxVUs: 2000,
      stages: [
        { target: Math.max(1, Math.ceil(picoReserva / 4)), duration: dur(20) },
        { target: Math.max(1, Math.ceil(picoReserva / 2)), duration: dur(20) },
        { target: picoReserva, duration: dur(10) },
        { target: picoReserva, duration: dur(5) },
      ],
    },
    conciliacao: {
      executor: 'constant-arrival-rate',
      exec: 'conciliacao',
      startTime: inicio(-30),
      duration: dur(150),
      rate: N,
      timeUnit: `${Math.max(1, Math.round(30 * ESCALA))}s`,
      preAllocatedVUs: Math.min(N, 100),
      maxVUs: Math.max(N, 1),
    },
    fechamento: {
      executor: 'shared-iterations',
      exec: 'fechamento',
      startTime: inicio(5),
      vus: Math.min(N, 20),
      iterations: N,
      maxDuration: '10m',
    },
    leitura: {
      executor: 'ramping-arrival-rate',
      exec: 'leitura',
      startTime: inicio(0),
      timeUnit: '1s',
      startRate: 1,
      preAllocatedVUs: 300,
      maxVUs: 3000,
      stages: [
        { target: picoLeitura, duration: dur(5) },
        { target: picoLeitura, duration: dur(20) },
        { target: 1, duration: dur(5) },
      ],
    },
  },
  thresholds: {
    'http_req_duration{tipo:rpc}': ['p(95)<800', 'p(99)<2000'],
    http_req_failed: ['rate<0.005'],
    'reservar_5xx': ['count==0'],
    'erros_inesperados': ['rate<0.005'],
    'boloes_abertos_apos_fechamento': ['count==0'],
    'boloes_conferidos': [`count==${N}`],
    'checks': ['rate>0.99'],
  },
};

const reservar5xx = new Counter('reservar_5xx');
const errosInesperados = new Rate('erros_inesperados');
const recusasNegocio = new Counter('recusas_negocio');
const limitados = new Counter('limitados_429');
const abertosApos = new Counter('boloes_abertos_apos_fechamento');
const conferidos = new Counter('boloes_conferidos');
const confirmados = new Counter('pagamentos_confirmados');
const tReserva = new Trend('tempo_reserva_ponta', true);

// Recusas que a regra de negócio prevê sob concorrência; qualquer outro código é erro inesperado.
const NEGOCIO_ESPERADO = new Set([
  'cotas_esgotadas', 'limite_por_pessoa', 'limite_participantes', 'bolao_nao_aberto', 'prazo_encerrado',
]);
const ok2xx = http.expectedStatuses({ min: 200, max: 299 });
const rpcComRecusa = http.expectedStatuses({ min: 200, max: 299 }, 400);
// Os códigos do manifesto existem: 404 em /b ou obter_convite é erro (rota ou código errado).
const publico = http.expectedStatuses({ min: 200, max: 299 }, 429);
// /v de bolão ainda sem selo pode responder 404 (sem lista para verificar).
const publicoV = http.expectedStatuses({ min: 200, max: 299 }, 404, 429);

const fone = (prefixo, i) => `${prefixo}${String(i).padStart(7, '0')}`;

function login(phone) {
  const corpo = { phone, password: SENHA };
  if (CAPTCHA) corpo.gotrue_meta_security = { captcha_token: CAPTCHA };
  return {
    method: 'POST',
    url: `${URL_SB}/auth/v1/token?grant_type=password`,
    body: JSON.stringify(corpo),
    params: { headers: { apikey: ANON, 'Content-Type': 'application/json' }, tags: { tipo: 'auth' }, responseCallback: ok2xx },
  };
}

function entrarEmLote(fones) {
  const tokens = [];
  for (let i = 0; i < fones.length; i += 25) {
    const lote = fones.slice(i, i + 25);
    const rs = http.batch(lote.map(login));
    rs.forEach((r, j) => {
      if (r.status !== 200) {
        throw new Error(`login ${lote[j].slice(0, 6)}... falhou: HTTP ${r.status} ${String(r.body).slice(0, 120)}`);
      }
      tokens.push(r.json('access_token'));
    });
  }
  return tokens;
}

export function setup() {
  // Os tokens vêm todos daqui e não são renovados (renovar o mesmo usuário em vários VUs dispara a
  // detecção de reuso do refresh token). Se expirarem antes do fim (F+120*ESCALA), aborta já.
  const sonda = entrarEmLote([fone(manifesto.prefixo_organizador, BOLOES[0].i)])[0];
  const exp = Number(JSON.parse(atob64(sonda.split('.')[1]) || '{}').exp || 0) * 1000;
  const fim = F + min(120) * 1000 + 5 * 60000;
  if (exp < fim) {
    throw new Error(`tokens expiram em ${new Date(exp).toISOString()}, antes do fim do teste ` +
      `(${new Date(fim).toISOString()}): suba o JWT expiry do Auth do ensaio durante a janela ` +
      '(docs/lancamento/resultado-carga.md) ou reduza ESCALA');
  }
  const limite = F - min(60) * 1000;
  if (Date.now() > limite + 60000) {
    throw new Error(`inicie o k6 ate ${new Date(limite).toISOString()} (F-60*ESCALA)`);
  }
  const orgs = entrarEmLote(BOLOES.map((b) => fone(manifesto.prefixo_organizador, b.i)));
  const parts = entrarEmLote(Array.from({ length: P }, (_, k) => fone(manifesto.prefixo_participante, k + 1)));
  return { orgs, parts };
}

function rpc(nome, args, token, callback = ok2xx) {
  const r = http.post(`${URL_SB}/rest/v1/rpc/${nome}`, JSON.stringify(args), {
    headers: { apikey: ANON, Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
    tags: { tipo: 'rpc', rpc: nome, name: `rpc/${nome}` },
    responseCallback: callback,
  });
  return r;
}

function codigoErro(r) {
  try {
    return r.json('message');
  } catch (_) {
    return '';
  }
}

const avisados = new Set();
function avisar(r, nome) {
  const chave = `${nome}:${r.status}:${codigoErro(r)}`;
  if (avisados.has(chave)) return;
  avisados.add(chave);
  console.warn(`inesperado ${chave} ${String(r.body).slice(0, 160)}`);
}

function registrar(r, nome) {
  if (r.status >= 500) {
    avisar(r, nome);
    if (nome === 'reservar_cotas') reservar5xx.add(1);
    errosInesperados.add(1);
    return false;
  }
  if (r.status === 400 && NEGOCIO_ESPERADO.has(codigoErro(r))) {
    recusasNegocio.add(1, { rpc: nome, codigo: codigoErro(r) });
    errosInesperados.add(0);
    return false;
  }
  const bom = r.status >= 200 && r.status < 300;
  if (!bom) avisar(r, nome);
  errosInesperados.add(!bom);
  return bom;
}

// Rota pública: 429 é limite por IP (contado à parte); fora 2xx, qualquer outro status é inesperado.
function publicoOk(r, rota) {
  if (r.status === 429) {
    limitados.add(1, { rota });
    return false;
  }
  const bom = r.status >= 200 && r.status < 300;
  if (!bom) avisar(r, rota);
  errosInesperados.add(!bom);
  return bom;
}

const sorteio = (n) => Math.floor(Math.random() * n);
const uuid = () =>
  'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, (c) => {
    const r = sorteio(16);
    return (c === 'x' ? r : (r & 3) | 8).toString(16);
  });

export function conviteEReserva(dados) {
  const b = BOLOES[sorteio(N)];
  const k = sorteio(P);
  const token = dados.parts[k];
  const t0 = Date.now();
  if (BASE) {
    const pg = http.get(`${BASE}/b/${b.codigo}`, { tags: { tipo: 'web', name: 'web/b' }, responseCallback: publico });
    check(pg, { '/b responde': (r) => r.status === 200 || r.status === 429 });
    publicoOk(pg, 'web/b');
  }
  const conv = http.get(`${URL_SB}/functions/v1/obter_convite?codigo=${b.codigo}`, {
    headers: { apikey: ANON, Authorization: `Bearer ${token}` },
    tags: { tipo: 'edge', name: 'edge/obter_convite' },
    responseCallback: publico,
  });
  check(conv, { 'obter_convite 200': (r) => r.status === 200 || r.status === 429 });
  publicoOk(conv, 'obter_convite');

  const res = rpc('reservar_cotas', {
    p_codigo: b.codigo, p_quantidade: 1 + sorteio(2), p_nome: `Participante Carga ${k + 1}`,
    p_dividida_com: null, p_declarou_18: true, p_versao_combinados: 1, p_chave_idempotencia: `k6-res-${uuid()}`,
  }, token, rpcComRecusa);
  check(res, { 'reservar_cotas sem 5xx': (r) => r.status < 500 });
  if (!registrar(res, 'reservar_cotas')) return;
  const inf = rpc('informar_pagamento', { p_reserva_id: res.json('reserva_id') }, token);
  check(inf, { 'informar_pagamento 2xx': (r) => r.status >= 200 && r.status < 300 });
  registrar(inf, 'informar_pagamento');
  tReserva.add(Date.now() - t0);
}

export function conciliacao(dados) {
  const i = exec.scenario.iterationInTest % N;
  const b = BOLOES[i];
  const token = dados.orgs[i];
  const lista = rpc('listar_pessoas', { p_bolao_id: b.id, p_filtro: 'informados' }, token);
  check(lista, { 'listar_pessoas 2xx': (r) => r.status === 200 });
  if (!registrar(lista, 'listar_pessoas')) return;
  const itens = (lista.json('pessoas') || [])
    .filter((p) => p.reserva_id && p.estado_exibicao === 'informado')
    .slice(0, 20)
    .map((p) => ({ reserva_id: p.reserva_id, decisao: 'confirmar' }));
  if (itens.length === 0) return;
  const conc = rpc('conciliar_pagamentos_manuais', {
    p_bolao_id: b.id, p_itens: itens, p_chave: `k6-conc-${uuid()}`,
  }, token);
  check(conc, { 'conciliar 2xx': (r) => r.status === 200 });
  if (registrar(conc, 'conciliar_pagamentos_manuais')) confirmados.add(itens.length);
}

export function fechamento(dados) {
  const i = exec.scenario.iterationInTest;
  if (i >= N) return;
  const r = rpc('ler_painel', { p_bolao_id: BOLOES[i].id }, dados.orgs[i]);
  check(r, { 'ler_painel 2xx': (x) => x.status === 200 });
  registrar(r, 'ler_painel');
  conferidos.add(1);
  // Depois do fechamento o bolão está fechado ou já montado; aberto, rascunho ou cancelado é falha.
  const estado = r.status === 200 ? r.json('bolao.estado') : null;
  if (!['fechado', 'montado'].includes(estado)) abertosApos.add(1, { bolao: BOLOES[i].codigo, estado: String(estado) });
}

export function leitura(dados) {
  const i = sorteio(N);
  const b = BOLOES[i];
  const escolha = sorteio(10);
  if (escolha < 3) {
    const r = rpc('ler_painel', { p_bolao_id: b.id }, dados.orgs[i]);
    check(r, { 'ler_painel 2xx': (x) => x.status === 200 });
    registrar(r, 'ler_painel');
  } else if (escolha < 9 || !BASE) {
    // A transparência é para quem está no bolão: participantes da pré-venda seguem (b-1)*s+k.
    const s = Math.max(1, manifesto.reservas_previas);
    const k = (((b.i - 1) * s + sorteio(s)) % manifesto.participantes);
    const token = k < P ? dados.parts[k] : dados.orgs[i];
    const r = rpc('ler_transparencia', { p_bolao_id: b.id }, token);
    check(r, { 'ler_transparencia 2xx': (x) => x.status === 200 });
    registrar(r, 'ler_transparencia');
  } else {
    const r = http.get(`${BASE}/v/${b.codigo}`, { tags: { tipo: 'web', name: 'web/v' }, responseCallback: publicoV });
    if (r.status === 429) limitados.add(1, { rota: 'v' });
    check(r, { '/v sem 5xx': (x) => x.status < 500 });
  }
  sleep(0.1);
}
