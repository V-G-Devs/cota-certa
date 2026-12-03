// Capa 1200×630 do convite (og_edge, carregado sob demanda pelo index.ts). Só nome do bolão, valor,
// prazo e contagem; nada de pessoa. Se falhar, o handler redireciona para a capa padrão.
import * as React from "https://esm.sh/react@18.2.0";
import { ImageResponse } from "https://deno.land/x/og_edge@0.0.6/mod.ts";
import type { ResumoConvite } from "../obter_convite/convite.ts";
import { formatarPrazo, formatarReais, reservadasDe } from "./previa.ts";

export function gerarCapa(resumo: ResumoConvite): Response {
  const b = resumo.bolao!;
  const total = b.total_cotas ?? 0;
  const reservadas = reservadasDe(resumo);
  const pct = total > 0 ? Math.min(100, Math.round((reservadas / total) * 100)) : 0;
  const aberto = b.estado === "aberto";
  return new ImageResponse(
    (
      <div
        style={{
          width: "100%",
          height: "100%",
          display: "flex",
          flexDirection: "column",
          justifyContent: "space-between",
          background: "#0A1F1A",
          color: "#F4F1EA",
          padding: "64px",
          fontSize: 32,
        }}
      >
        <div style={{ display: "flex", color: "#3DDC97", fontSize: 30 }}>Cota Certa · Convite</div>
        <div style={{ display: "flex", fontSize: 72, fontWeight: 700 }}>{b.nome}</div>
        <div style={{ display: "flex", flexDirection: "column" }}>
          <div style={{ display: "flex" }}>
            {aberto
              ? `${formatarReais(b.cota_ct ?? 0)} por cota · fecha em ${formatarPrazo(b.fecha_em)}`
              : b.estado === "cancelado"
              ? "Bolão cancelado"
              : "Bolão fechado"}
          </div>
          {aberto && (
            <div style={{ display: "flex", flexDirection: "column", marginTop: 24 }}>
              <div
                style={{
                  display: "flex",
                  width: "100%",
                  height: 24,
                  background: "#24413A",
                  borderRadius: 12,
                }}
              >
                <div
                  style={{
                    display: "flex",
                    width: `${pct}%`,
                    height: 24,
                    background: "#3DDC97",
                    borderRadius: 12,
                  }}
                />
              </div>
              <div style={{ display: "flex", marginTop: 12 }}>
                {`${reservadas} de ${total} reservadas`}
              </div>
            </div>
          )}
        </div>
      </div>
    ),
    { width: 1200, height: 630 },
  );
}
