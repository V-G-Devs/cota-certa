# Fixtures do carimbo de tempo (RFC 3161)

- `resposta.tsr`: resposta real de um TSA público, pedida sem nonce (hash `b8d8e22f…abcaa`).
- `resposta_nonce.tsr`: resposta de um TSA de teste local (`openssl ts -reply`), com nonce
  `0b8414422fe78a59`, para o mesmo hash; o certificado do TSA vem no token e foi emitido por
  `raiz_teste.pem`. `outra_raiz.pem` é uma raiz que não emitiu o TSA.
- Só certificados e respostas públicas ficam aqui; as chaves privadas de teste não são versionadas.
- `resposta_digicert.tsr`: resposta real de `http://timestamp.digicert.com` (09/12/2026), com nonce,
  para o SHA-256 de `teste cota certa\n`. O token traz a "DigiCert Trusted Root G4" cruzada, emitida
  pela "Assured ID Root CA". `raiz_digicert_g4.pem` é a G4 autoassinada, a raiz que configuramos.
