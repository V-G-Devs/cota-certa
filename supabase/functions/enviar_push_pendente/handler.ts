import { createHash, timingSafeEqual } from "node:crypto";

type DestinoPush = { endpoint: string; p256dh: string; auth: string };
type StatusPush = "ok" | "expirado" | "erro";
export type EnviadorPush = (dest: DestinoPush, payload: string) => Promise<StatusPush>;

/** Só serviços de push conhecidos, por https e sem porta nem credencial (evita SSRF pela assinatura). */
export function endpointAceito(url: URL): boolean {
  const host = url.hostname;
  return url.protocol === "https:" && !url.port && !url.username && !url.password &&
    (host === "fcm.googleapis.com" || host.endsWith(".push.services.mozilla.com") ||
      host.endsWith(".push.apple.com") || host.endsWith(".notify.windows.com"));
}

/** 404/410: assinatura expirada no navegador (desativa o dispositivo); demais falhas: nova tentativa. */
export function statusDaResposta(status: number): StatusPush {
  if (status === 404 || status === 410) return "expirado";
  return status >= 200 && status < 300 ? "ok" : "erro";
}

type AvisoPendente = {
  notificacao_id: string;
  lote_id?: string;
  titulo: string;
  corpo: string;
  link: string;
  dispositivos: (DestinoPush & { dispositivo_id: string })[];
};

export function criarHandler(dep: {
  tokenEsperado: string;
  rpc(nome: string, params: Record<string, unknown>): Promise<unknown>;
  enviar: EnviadorPush;
}): (req: Request) => Promise<Response> {
  const hash = (valor: string) => createHash("sha256").update(valor).digest();
  const esperado = hash(`Bearer ${dep.tokenEsperado}`);
  return async (req) => {
    if (req.method !== "POST") return new Response(null, { status: 405 });
    const recebido = hash(req.headers.get("Authorization") ?? "");
    if (!dep.tokenEsperado || !timingSafeEqual(recebido, esperado)) {
      return new Response(null, { status: 401 });
    }

    try {
      const lote = await dep.rpc("lote_push_pendente", { p_limite: 100 }) as AvisoPendente[];
      const entregas = lote.flatMap((aviso) => {
        const payload = JSON.stringify({
          id: aviso.notificacao_id,
          titulo: aviso.titulo,
          corpo: aviso.corpo,
          link: aviso.link,
        });
        return aviso.dispositivos.map((destino) => ({ aviso, destino, payload }));
      });
      const resultados = [];
      for (let i = 0; i < entregas.length; i += 20) {
        const parte = await Promise.all(
          entregas.slice(i, i + 20).map(
            async ({ aviso, destino, payload }) => {
              let status: StatusPush;
              try {
                status = await dep.enviar(destino, payload);
              } catch {
                status = "erro";
              }
              return {
                notificacao_id: aviso.notificacao_id,
                lote_id: aviso.lote_id,
                dispositivo_id: destino.dispositivo_id,
                status,
              };
            },
          ),
        );
        resultados.push(...parte);
      }
      if (resultados.length) {
        await dep.rpc("registrar_resultado_push", { p_resultados: resultados });
      }
      const enviados = resultados.filter((r) => r.status === "ok").length;
      return Response.json({ enviados, falhas: resultados.length - enviados });
    } catch {
      return Response.json({ erro: "envio_indisponivel" }, { status: 503 });
    }
  };
}
