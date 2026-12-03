// @ts-types="npm:@types/web-push@3.6.4"
import webPush from "npm:web-push@3.6.7";
import { comBanco, type Sql } from "../_shared/infra/banco.ts";
import { criarHandler, type EnviadorPush } from "./handler.ts";

function endpointAceito(url: URL): boolean {
  const host = url.hostname;
  return url.protocol === "https:" && !url.port && !url.username && !url.password &&
    (host === "fcm.googleapis.com" || host.endsWith(".push.services.mozilla.com") ||
      host.endsWith(".push.apple.com") || host.endsWith(".notify.windows.com"));
}

const vapid = {
  publicKey: Deno.env.get("VAPID_PUBLIC_KEY") ?? "",
  privateKey: Deno.env.get("VAPID_PRIVATE_KEY") ?? "",
  subject: Deno.env.get("VAPID_SUBJECT") ?? "",
};

const enviar: EnviadorPush = async (dest, payload) => {
  const url = new URL(dest.endpoint);
  if (!endpointAceito(url)) return "erro";
  const req = webPush.generateRequestDetails(
    { endpoint: url.href, keys: { p256dh: dest.p256dh, auth: dest.auth } },
    payload,
    { vapidDetails: vapid, TTL: 12 * 60 * 60 },
  );
  const headers = new Headers();
  for (const [nome, valor] of Object.entries(req.headers)) {
    headers.set(nome, String(valor));
  }
  const res = await fetch(url, {
    method: req.method,
    headers,
    body: req.body ? new Uint8Array(req.body) : undefined,
    redirect: "error",
    signal: AbortSignal.timeout(5000),
  });
  await res.body?.cancel();
  if (res.status === 404 || res.status === 410) return "expirado";
  return res.ok ? "ok" : "erro";
};

Deno.serve(criarHandler({
  tokenEsperado: Deno.env.get("TAREFAS_TOKEN") ?? Deno.env.get("TOKEN_TAREFAS") ?? "",
  enviar,
  rpc: (nome, params) =>
    comBanco((sql) =>
      sql.begin(async (tx) => {
        await tx`set local role service_role`;
        if (nome === "lote_push_pendente") {
          if (!vapid.publicKey || !vapid.privateKey || !vapid.subject) {
            throw new Error("VAPID indisponível");
          }
          const [linha] = await tx`select interno.lote_push_pendente(${params
            .p_limite as number}) as lote`;
          return linha.lote;
        }
        const resultados = sql.json(params.p_resultados as Parameters<Sql["json"]>[0]);
        await tx`select interno.registrar_resultado_push(${resultados})`;
        return null;
      })
    ),
}));
