/** SHA-256: `string` vira bytes UTF-8. Devolve os 32 bytes. */
export async function sha256Bytes(texto: string | Uint8Array): Promise<Uint8Array> {
  const bytes = typeof texto === "string" ? new TextEncoder().encode(texto) : texto;
  return new Uint8Array(await crypto.subtle.digest("SHA-256", bytes as BufferSource));
}

/** SHA-256 em hexadecimal minúsculo (64 caracteres). */
export async function sha256Hex(texto: string | Uint8Array): Promise<string> {
  const bytes = await sha256Bytes(texto);
  return Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
}
